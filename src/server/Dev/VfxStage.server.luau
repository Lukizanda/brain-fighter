--!strict
----------------------------------------------------------------------
-- VfxStage
----------------------------------------------------------------------
-- Studio-only audition stage for VfxConfig effects. Builds a bright and a
-- dark backdrop in front of the first player and replays each effect once
-- against each, so one screenshot shows both.
--
-- Drive it from the SERVER with workspace attributes:
--   VfxStage          "impact_freeze,cast_blue_t3"  ("" or nil = off)
--   VfxStageInterval  seconds between repeats (optional)
--   VfxStageDistance  studs from the player to the row (optional)
--   VfxStageStatus    "frozen,chilled,burning,shield" (optional)
--
-- Any change rebuilds the stage relative to where the player is then.
-- Only point effects are played: no projectiles, shockwaves or beams.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
	return
end

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local VfxBroadcast = require(ReplicatedStorage.Shared.Vfx.VfxBroadcast)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local C = require(script.Parent.VfxStageConstants)

local log = Logger.new("VfxStage")

local stage: Folder? = nil
local generation = 0

-- Comma-separated attribute value -> trimmed, non-empty names.
local function readList(attribute: string): { string }
	local names: { string } = {}
	local raw = workspace:GetAttribute(attribute)
	if typeof(raw) == "string" then
		for _, piece in string.split(raw, ",") do
			local name = string.match(piece, "^%s*(.-)%s*$")
			if name and name ~= "" then
				table.insert(names, name)
			end
		end
	end
	return names
end

local function readNumber(attribute: string, default: number): number
	local value = workspace:GetAttribute(attribute)
	return if typeof(value) == "number" then value else default
end

local function addSlab(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = C.MATERIAL
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
end

-- Yields. Returns nil if the engine could not build the rig.
local function createRig(statuses: { string }): Model?
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = C.RIG_COLOR
	description.TorsoColor = C.RIG_COLOR
	description.LeftArmColor = C.RIG_COLOR
	description.RightArmColor = C.RIG_COLOR
	description.LeftLegColor = C.RIG_COLOR
	description.RightLegColor = C.RIG_COLOR
	local ok, result = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(
			description,
			Enum.HumanoidRigType.R15
		)
	end)
	if not ok then
		log:warn("Could not create a status rig:", result)
		return nil
	end
	local rig = result :: Model
	rig.Name = "VfxStageRig"
	for _, name in statuses do
		local status = C.STATUSES[name]
		if status then
			rig:SetAttribute(status.attribute, status.value)
		else
			log:warn(`Unknown status "{name}", skipped`)
		end
	end
	local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true
	CollectionService:AddTag(rig, C.RIG_TAG)
	return rig
end

local function clear()
	generation += 1
	if stage then
		stage:Destroy()
		stage = nil
	end
end

local function build()
	clear()
	local myGeneration = generation

	if #readList(C.EFFECTS_ATTRIBUTE) == 0 then
		return
	end
	local effectIds: { string } = {}
	for _, id in readList(C.EFFECTS_ATTRIBUTE) do
		if VfxConfig.EFFECTS[id] then
			table.insert(effectIds, id)
		else
			log:warn(`Unknown effect id "{id}", skipped`)
		end
	end
	local statuses = readList(C.STATUS_ATTRIBUTE)

	local player = Players:GetPlayers()[1]
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		log:warn("No player character to build in front of; set the attribute again once spawned")
		return
	end

	local slots = #effectIds + (if #statuses > 0 then 1 else 0)
	if slots == 0 then
		return
	end

	local forward = (root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	local groundY = root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight + C.FLOOR_LIFT
	local distance = readNumber(C.DISTANCE_ATTRIBUTE, C.DEFAULT_DISTANCE)
	local origin = Vector3.new(root.Position.X, groundY, root.Position.Z) + forward * distance
	-- Local +X is the player's right, local -Z is away from the player.
	local row = CFrame.lookAt(origin, origin + forward)

	local folder = Instance.new("Folder")
	folder.Name = C.FOLDER_NAME
	folder.Parent = workspace
	stage = folder

	local boardWidth = slots * C.SLOT_SPACING
	local totalWidth = 2 * boardWidth + C.CENTER_GAP
	addSlab(
		folder,
		"Floor",
		Vector3.new(totalWidth, C.FLOOR_THICKNESS, C.FLOOR_DEPTH),
		row * CFrame.new(0, -C.FLOOR_THICKNESS / 2, 0),
		C.FLOOR_COLOR
	)

	-- Left edge of each board: bright on the player's left, dark on the right.
	local boards = {
		{ name = "BrightBoard", left = -totalWidth / 2, color = C.BRIGHT_COLOR },
		{ name = "DarkBoard", left = C.CENTER_GAP / 2, color = C.DARK_COLOR },
	}
	local points: { { id: string, position: Vector3 } } = {}
	local rigSpots: { CFrame } = {}
	for _, board in boards do
		addSlab(
			folder,
			board.name,
			Vector3.new(boardWidth, C.BOARD_HEIGHT, C.BOARD_THICKNESS),
			row * CFrame.new(board.left + boardWidth / 2, C.BOARD_HEIGHT / 2, -C.BOARD_GAP),
			board.color
		)
		for index = 1, slots do
			local x = board.left + (index - 0.5) * C.SLOT_SPACING
			local id = effectIds[index]
			if id then
				table.insert(points, { id = id, position = row * Vector3.new(x, C.EFFECT_HEIGHT, 0) })
			else
				table.insert(rigSpots, row * CFrame.new(x, 0, 0))
			end
		end
	end

	for _, spot in rigSpots do
		local rig = createRig(statuses)
		if myGeneration ~= generation then
			if rig then
				rig:Destroy()
			end
			return
		end
		if rig then
			local rigRoot = rig:FindFirstChild("HumanoidRootPart") :: BasePart
			local rigHumanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
			local height = rigHumanoid.HipHeight + rigRoot.Size.Y / 2
			-- Turned around so the rig faces the player.
			rig:PivotTo(spot * CFrame.new(0, height, 0) * CFrame.Angles(0, math.pi, 0))
			rig.Parent = folder
		end
	end

	log:info(`Stage up: {#effectIds} effect(s) at {distance} studs`)
	while myGeneration == generation and #points > 0 do
		for _, point in points do
			VfxBroadcast.playAt(point.id, point.position)
		end
		task.wait(math.max(C.MIN_INTERVAL, readNumber(C.INTERVAL_ATTRIBUTE, C.DEFAULT_INTERVAL)))
	end
end

-- Attributes set together in one frame cause one rebuild.
local rebuildQueued = false
local function queueRebuild()
	if rebuildQueued then
		return
	end
	rebuildQueued = true
	task.defer(function()
		rebuildQueued = false
		build()
	end)
end

-- The interval is re-read on every repeat, so it needs no rebuild.
for _, attribute in { C.EFFECTS_ATTRIBUTE, C.DISTANCE_ATTRIBUTE, C.STATUS_ATTRIBUTE } do
	workspace:GetAttributeChangedSignal(attribute):Connect(queueRebuild)
end
queueRebuild()

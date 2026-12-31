--!strict

----------------------------------------------------------------------
-- HealSignVfxController
----------------------------------------------------------------------
-- Green pluses climbing round everyone a Pootunia is healing. Driven by the
-- PootuniaConstants.HEALING_UNTIL_ATTRIBUTE stamp on the character: the server
-- renews it with each heal tick and never has to clear it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local CharacterAttributeWatcher = require(ReplicatedStorage.Shared.Vfx.CharacterAttributeWatcher)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local Settings = require(ReplicatedStorage.Shared.Settings)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)
local spawnEffect = require(ReplicatedStorage.Shared.Vfx.spawnEffect)

local TURN = math.pi * 2
local MIN_SIZE_STUDS = 0.05
local FOLDER_NAME = "HealSignVfx"

type Sign = {
	folder: Folder,
	-- Two crossed bars each.
	pluses: { { BasePart } },
	startedAt: number,
	untilAt: number,
	nextSoundAt: number,
}

local signs: { [Model]: Sign } = {}
local stepping: RBXScriptConnection? = nil

local function bar(parent: Instance): BasePart
	local part = Instance.new("Part")
	part.Name = "HealBar"
	part.Color = C.SIGN_COLOR
	part.Material = Enum.Material.SmoothPlastic
	makeInert(part, true)
	part.Parent = parent
	return part
end

local function remove(rig: Model)
	local sign = signs[rig]
	if sign then
		signs[rig] = nil
		sign.folder:Destroy()
	end
end

local function pose(rig: Model, sign: Sign, now: number, facing: CFrame)
	local root = CharacterRefs.rootOf(rig)
	if not root then
		return
	end
	local age = now - sign.startedAt
	local shown = math.clamp(math.min(age, sign.untilAt - now) / C.SIGN_FADE_SEC, 0, 1)
	for index, bars in sign.pluses do
		local share = (index - 1) / #sign.pluses
		local climb = (age / C.SIGN_RISE_SEC + share) % 1
		local angle = (share + age * C.SIGN_TURNS_PER_SEC) * TURN
		local scale = math.sin(climb * math.pi) * shown
		local at = CFrame.new(
			root.Position
				+ Vector3.new(
					math.cos(angle) * C.SIGN_ORBIT_STUDS,
					C.SIGN_FROM_STUDS + (C.SIGN_TO_STUDS - C.SIGN_FROM_STUDS) * climb,
					math.sin(angle) * C.SIGN_ORBIT_STUDS
				)
		) * facing
		local length = math.max(C.SIGN_LENGTH_STUDS * scale, MIN_SIZE_STUDS)
		local thickness = math.max(C.SIGN_THICKNESS_STUDS * scale, MIN_SIZE_STUDS)
		bars[1].Size = Vector3.new(length, thickness, thickness)
		bars[2].Size = Vector3.new(thickness, length, thickness)
		bars[1].CFrame = at
		bars[2].CFrame = at
	end
end

local function playSound(rig: Model, sign: Sign, now: number)
	sign.nextSoundAt = now + C.HEAL_SOUND_EVERY_SEC
	local root = CharacterRefs.rootOf(rig)
	local effect = VfxConfig.EFFECTS[C.Vfx.HEAL_START]
	if root and effect then
		spawnEffect(effect, root)
	end
end

local function stepAll()
	local now = workspace:GetServerTimeNow()
	-- They face the camera, or a plus seen from the side is a stick.
	local camera = workspace.CurrentCamera
	local facing = if camera then camera.CFrame.Rotation else CFrame.identity
	for rig, sign in signs do
		if now >= sign.untilAt then
			remove(rig)
		else
			pose(rig, sign, now, facing)
			if now >= sign.nextSoundAt then
				playSound(rig, sign, now)
			end
		end
	end
	if stepping and next(signs) == nil then
		stepping:Disconnect()
		stepping = nil
	end
end

local function add(rig: Model, untilAt: number, now: number)
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	local pluses: { { BasePart } } = {}
	for _ = 1, if Settings.isReducedVfx() then C.SIGN_REDUCED_COUNT else C.SIGN_COUNT do
		table.insert(pluses, { bar(folder), bar(folder) })
	end
	local sign: Sign = { folder = folder, pluses = pluses, startedAt = now, untilAt = untilAt, nextSoundAt = now }
	signs[rig] = sign
	stepAll()
	folder.Parent = workspace
	if not stepping then
		stepping = RunService.RenderStepped:Connect(stepAll)
	end
end

local watcher = CharacterAttributeWatcher.new({
	label = "HealSignVfxController",
	attributes = { C.HEALING_UNTIL_ATTRIBUTE },
	-- The duel bot heals too.
	includeTaggedRigs = true,
	includeLocalPlayer = true,
	handlers = {
		onRefresh = function(rig: Model, humanoid: Humanoid)
			local untilAt = rig:GetAttribute(C.HEALING_UNTIL_ATTRIBUTE)
			local now = workspace:GetServerTimeNow()
			if type(untilAt) ~= "number" or untilAt <= now or humanoid.Health <= 0 then
				remove(rig)
				return
			end
			local sign = signs[rig]
			if sign then
				sign.untilAt = untilAt
			else
				add(rig, untilAt, now)
			end
		end,
		onDetach = remove,
		onDied = remove,
	},
})

watcher:enable()

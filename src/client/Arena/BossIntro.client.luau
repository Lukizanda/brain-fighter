--!strict

----------------------------------------------------------------------
-- BossIntro
----------------------------------------------------------------------
-- The boss's opening as the player sees it: the camera on the sleeping boss,
-- its story in captions, the roar with its name, then back to the player.
--
-- The server runs the entrance (BossService) and holds the players still
-- (StartHold); this only watches, so it plays exactly while this player is
-- held in an arena whose BossPoint carries the tell, joins part-way for a late
-- arrival, and gives the screen back the moment either goes. The body animates
-- itself (BossPoses/Ceremony).
--
-- While it plays this is the one writer of the camera: `Scriptable` stands
-- Roblox's camera scripts down, and they go on from the view it leaves.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossLocator = require(ReplicatedStorage.Shared.Boss.BossLocator)
local EntranceConstants = require(ReplicatedStorage.Shared.Boss.BossEntranceConstants)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local BossIntroBuilder = require(ReplicatedStorage.Shared.Hud.BossIntroBuilder)
local BossIntroConfig = require(ReplicatedStorage.Shared.Hud.BossIntroConfig)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local C = require(script.Parent.BossIntroConstants)

local log = Logger.new("BossIntro")

local LEVEL = Vector3.new(1, 0, 1)

type Show = {
	point: BasePart,
	endsAt: number,
	-- Everyone here has seen the story: only the name.
	isRepeat: boolean,
	-- How far the player's own camera was from them.
	zoom: number,
	caption: string,
}

local player = Players.LocalPlayer
local gui = BossIntroBuilder.build()
gui.screenGui.DisplayOrder = HudConstants.LAYERS.Cutscene
gui.screenGui.Parent = player:WaitForChild("PlayerGui")

local connections: { RBXScriptConnection } = {}
local characterConnection: RBXScriptConnection? = nil
local show: Show? = nil
-- The latest tip owns its hide timer.
local tips = 0

-- HudGate hides the elements with a ScreenGui of their own; the rest share one,
-- which nothing else switches.
local function setHudShown(shown: boolean)
	HudGate.setCutscene(not shown)
	HudLayoutManager:getScreenGui().Enabled = shown
end

local function heldRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if character and root and root:IsA("BasePart") and character:GetAttribute(Arena.START_HOLD_ATTRIBUTE) ~= nil then
		return root
	end
	return nil
end

local function tellHere(): BasePart?
	for _, point in CollectionService:GetTagged(EntranceConstants.TAG) do
		if point:IsA("BasePart") and Arena.idOf(point) == Arena.idOf(player) then
			return point
		end
	end
	return nil
end

-- ---------------------------------------------------------------
-- Camera
-- ---------------------------------------------------------------

local function ease(k: number): number
	return k * k * (3 - 2 * k)
end

-- The shot due `left` seconds before the end, around the boss at `at`.
local function shotView(at: CFrame, left: number, startedLeft: number): CFrame
	local index = 1
	for i, shot in C.SHOTS do
		if left <= shot.fromEndSec then
			index = i
		end
	end
	local shot = C.SHOTS[index]
	local following = C.SHOTS[index + 1]
	local from = math.min(shot.fromEndSec, startedLeft)
	local to = if following then following.fromEndSec else 0
	local k = ease(math.clamp((from - left) / math.max(from - to, 0.01), 0, 1))
	local look = at:PointToWorldSpace(shot.lookFrom:Lerp(shot.lookTo, k))
	local eye = at:PointToWorldSpace(shot.from:Lerp(shot.to, k))
	return CFrame.lookAt(eye, look)
end

-- The boss slamming down is felt by the camera: down, then settling.
local function jolt(left: number): Vector3
	local since = EntranceConstants.ROAR_BEFORE_END_SEC - left
	if since < 0 then
		return Vector3.zero
	end
	local swing = math.sin(since * C.JOLT_HZ * 2 * math.pi) * math.exp(-C.JOLT_DECAY * since)
	return -Vector3.yAxis * swing * C.JOLT_STUDS
end

-- Nothing solid between the camera and what it looks at.
local function clearOfWalls(view: CFrame, target: Vector3, ignore: { Instance }): CFrame
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	local offset = view.Position - target
	local hit = workspace:Raycast(target, offset, params)
	if not hit then
		return view
	end
	local distance = math.max((hit.Position - target).Magnitude - C.WALL_MARGIN_STUDS, 0)
	return view.Rotation + (target + offset.Unit * distance)
end

-- Behind the player, looking at the boss: where their own camera goes on from.
local function playerView(root: BasePart, target: Vector3, zoom: number): CFrame
	local head = root.Parent and root.Parent:FindFirstChild("Head")
	local focus = if head and head:IsA("BasePart") then head.Position else root.Position
	local level = (target - focus) * LEVEL
	local facing = if level.Magnitude > 0 then level.Unit else root.CFrame.LookVector
	local direction = facing - Vector3.yAxis * math.tan(math.rad(GameModeConstants.START_FACING_PITCH_DEG))
	return CFrame.lookAlong(focus - direction.Unit * zoom, direction)
end

-- ---------------------------------------------------------------
-- The show
-- ---------------------------------------------------------------

local function captionAt(left: number): string
	local text = ""
	for _, line in BossIntroConfig.STORY do
		if left <= line.fromEndSec then
			text = line.text
		end
	end
	return text
end

local function showTip()
	tips += 1
	local mine = tips
	gui:setTipShown(true)
	task.delay(BossIntroConfig.TIP_SEC, function()
		if tips == mine then
			gui:setTipShown(false)
		end
	end)
end

-- They left: it is not about where they are now.
local function dropTip()
	tips += 1
	gui:setTipShown(false)
end

local function stop()
	local current = show
	if not current then
		return
	end
	show = nil
	RunService:UnbindFromRenderStep(C.RENDER_STEP_NAME)
	gui:setBars(false)
	gui:setCaption("")
	gui:setNameShown(false)
	setHudShown(true)

	local camera = workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if camera then
		if root and root:IsA("BasePart") and Arena.idOf(player) == Arena.idOf(current.point) then
			camera.CFrame = playerView(root, current.point.Position, current.zoom)
			showTip()
		end
		camera.CameraType = Enum.CameraType.Custom
	end
	log:info("The player has their view back")
end

local startedLeft = 0

local function render()
	local current = show
	local root = heldRoot()
	local camera = workspace.CurrentCamera
	if not current or not root or not camera then
		stop()
		return
	end
	local left = current.endsAt - workspace:GetServerTimeNow()
	-- Past the end the last frame holds until the server lets go.
	left = math.max(left, 0)

	-- The boss, or where it is about to be: it may still be streaming in.
	local boss = BossLocator.livingBossFor(Arena.idOf(current.point))
	local bossRoot = boss and boss:FindFirstChild("HumanoidRootPart")
	local at = if bossRoot and bossRoot:IsA("BasePart")
		then bossRoot.CFrame
		else CFrame.lookAlong(current.point.Position, (root.Position - current.point.Position) * LEVEL)

	local ignore: { Instance } = {}
	if boss then
		table.insert(ignore, boss)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local view = clearOfWalls(shotView(at, left, startedLeft), at.Position, ignore) + jolt(left)
	if left < C.RETURN_SEC then
		local k = ease(1 - left / C.RETURN_SEC)
		view = view:Lerp(playerView(root, current.point.Position, current.zoom), k)
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = view

	local roaring = left <= EntranceConstants.ROAR_BEFORE_END_SEC
	local caption = if current.isRepeat or roaring then "" else captionAt(left)
	if caption ~= current.caption then
		current.caption = caption
		gui:setCaption(caption)
	end
	gui:setNameShown(roaring and left > C.RETURN_SEC)
end

local function refresh()
	local point = if heldRoot() then tellHere() else nil
	if not point then
		stop()
		return
	end
	local endsAt = point:GetAttribute(EntranceConstants.ENDS_AT_ATTRIBUTE)
	local camera = workspace.CurrentCamera
	if show or not camera or typeof(endsAt) ~= "number" then
		return
	end
	local isRepeat = point:GetAttribute(EntranceConstants.REPEAT_ATTRIBUTE) == true
	local zoom = (camera.CFrame.Position - camera.Focus.Position).Magnitude
	show = {
		point = point,
		endsAt = endsAt,
		isRepeat = isRepeat,
		zoom = if zoom > 1 and zoom < player.CameraMaxZoomDistance then zoom else C.RETURN_DISTANCE_STUDS,
		caption = "",
	}
	startedLeft = endsAt - workspace:GetServerTimeNow()
	setHudShown(false)
	gui:setBars(true)
	-- After Roblox's camera step, so nothing draws over it this frame.
	RunService:BindToRenderStep(C.RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 2, render)
	log:info(string.format("Watching the boss wake up (%.1f s left%s)", startedLeft, if isRepeat then ", seen before" else ""))
end

-- ---------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------

local function watch(character: Model)
	if characterConnection then
		characterConnection:Disconnect()
	end
	characterConnection = character:GetAttributeChangedSignal(Arena.START_HOLD_ATTRIBUTE):Connect(refresh)
	refresh()
end

table.insert(connections, CollectionService:GetInstanceAddedSignal(EntranceConstants.TAG):Connect(refresh))
table.insert(connections, CollectionService:GetInstanceRemovedSignal(EntranceConstants.TAG):Connect(refresh))
table.insert(connections, player:GetAttributeChangedSignal(Arena.ID_ATTRIBUTE):Connect(function()
	dropTip()
	refresh()
end))
table.insert(connections, player.CharacterAdded:Connect(watch))
if player.Character then
	watch(player.Character)
end

script.Destroying:Connect(function()
	for _, connection in connections do
		connection:Disconnect()
	end
	if characterConnection then
		characterConnection:Disconnect()
	end
	stop()
	gui:destroy()
end)

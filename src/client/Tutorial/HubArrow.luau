--!strict

----------------------------------------------------------------------
-- HubArrow
----------------------------------------------------------------------
-- After the tutorial, points from the hub to the Boss Fight door: over the
-- door while it is on screen, at the edge of the view otherwise. Goes away
-- for good once the player comes within a portal panel's range of it.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudKit = require(ReplicatedStorage.Shared.Hud.HudKit)
local Config = require(ReplicatedStorage.Shared.Hud.TutorialPromptConfig)
local Lobby = require(ReplicatedStorage.Shared.Lobby)
local Settings = require(ReplicatedStorage.Shared.Settings)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)

local POINT_DOWN = 180
local HALF = 0.5

export type Arrow = {
	show: (self: Arrow) -> (),
	hide: (self: Arrow) -> (),
	destroy: (self: Arrow) -> (),
}

local HubArrow = {}

-- The hub portal that leads straight into an arena: the Boss Fight door.
local function findDoor(): BasePart?
	for _, portal in CollectionService:GetTagged(Lobby.PORTAL_TAG) do
		local target = portal:GetAttribute(Lobby.Attributes.TargetArenaId)
		if
			portal:IsA("BasePart")
			and portal:IsDescendantOf(workspace)
			and Arena.idOf(portal) == Arena.LOBBY_ID
			and type(target) == "string"
			and target ~= ""
			and target ~= Arena.LOBBY_ID
		then
			return portal
		end
	end
	return nil
end

function HubArrow.new(): Arrow
	local player = Players.LocalPlayer

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "TutorialArrow"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.DisplayOrder = HudConstants.LAYERS.Hud
	screenGui.Parent = player:WaitForChild("PlayerGui")
	HudGate.bindScreenGui(screenGui, HudGate.Policy.Always)

	local label = HudKit.label({
		name = "Arrow",
		text = Config.ARROW_GLYPH,
		size = Config.ARROW_TEXT_SIZE,
		color = Config.ARROW_COLOR,
		autoLocalize = false,
	})
	label.AnchorPoint = Vector2.new(HALF, HALF)
	label.Size = Config.ARROW_SIZE
	label.Visible = false
	label.Parent = screenGui
	-- On the label itself, so positions below stay in unscaled screen pixels.
	local uiScale = Instance.new("UIScale")
	uiScale.Parent = label

	local connection: RBXScriptConnection? = nil
	local clock = 0

	local arrow = {} :: Arrow

	local function place(door: BasePart)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local size = screenGui.AbsoluteSize
		local scale = math.max(size.Y / HudConstants.REFERENCE_HEIGHT, HudConstants.MIN_SCALE)
		uiScale.Scale = scale

		local point = door.Position + Vector3.yAxis * Config.ARROW_LIFT_STUDS
		local screen = camera:WorldToScreenPoint(point)
		local bob = if Settings.isReducedVfx()
			then 0
			else math.sin(clock * math.pi * 2 * Config.PULSE_HZ) * Config.ARROW_BOB * scale

		local margin = Config.ARROW_SCREEN_MARGIN
		local onScreen = screen.Z > 0
			and screen.X > size.X * margin
			and screen.X < size.X * (1 - margin)
			and screen.Y > size.Y * margin
			and screen.Y < size.Y * (1 - margin)
		if onScreen then
			label.Rotation = POINT_DOWN
			label.Position = UDim2.fromOffset(screen.X, screen.Y + bob)
			return
		end

		-- Camera space: +X is right, +Y is up. Behind the camera the sideways
		-- part still says which way to turn.
		local relative = camera.CFrame:PointToObjectSpace(point)
		local direction = Vector2.new(relative.X, -relative.Y)
		direction = if direction.Magnitude > 0 then direction.Unit else Vector2.yAxis
		label.Rotation = math.deg(math.atan2(direction.X, -direction.Y))
		label.Position = UDim2.fromOffset(
			size.X * (HALF + direction.X * Config.ARROW_RING.X) + direction.X * bob,
			size.Y * (HALF + direction.Y * Config.ARROW_RING.Y) + direction.Y * bob
		)
	end

	local function onStep(dt: number)
		clock += dt
		local door = findDoor()
		local character = player.Character
		local root = if character then CharacterRefs.rootOf(character) else nil
		if not (door and root) then
			label.Visible = false
			return
		end
		if (root.Position - door.Position).Magnitude <= Lobby.PANEL_RANGE_STUDS then
			arrow:hide()
			return
		end
		place(door)
		label.Visible = true
	end

	function arrow:show()
		if not connection then
			connection = RunService.RenderStepped:Connect(onStep)
		end
	end

	function arrow:hide()
		if connection then
			connection:Disconnect()
			connection = nil
		end
		label.Visible = false
	end

	function arrow:destroy()
		self:hide()
		screenGui:Destroy()
	end

	return arrow
end

return HubArrow

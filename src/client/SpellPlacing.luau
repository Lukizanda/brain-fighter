--!strict

----------------------------------------------------------------------
-- SpellPlacing
----------------------------------------------------------------------
-- The step between charging a spell that is put somewhere and casting it: a
-- marker on the floor ahead of the player, white where the spell can go and
-- red where it cannot, and a tap anywhere that casts it there.
--
-- The marker keeps a fixed distance along the camera's heading, so it is
-- aimed by looking and walking, the same with a mouse and with a finger. All
-- taps on the world are taken while it is up (TapInput.take): a letter cannot
-- be popped by the tap that places. Nothing is spent until the cast, so
-- giving up costs nothing.
--
-- SpellCastController starts it and does the casting; SpellMenuGui ends it
-- when another charge begins.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local PlacePromptBuilder = require(ReplicatedStorage.Shared.Hud.PlacePromptBuilder)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local PlaceSpot = require(ReplicatedStorage.Shared.Skills.PlaceSpot)
local groundUnder = require(ReplicatedStorage.Shared.Skills.groundUnder)
local CosmeticRing = require(ReplicatedStorage.Shared.Vfx.CosmeticRing)
local FizzleSound = require(script.Parent.FizzleSound)
local TapInput = require(script.Parent.TapInput)

local log = Logger.new("SpellPlacing")

local MARKER_RADIUS_STUDS = 4
local MARKER_STROKE_STUDS = 0.5
local MARKER_FILL_TRANSPARENCY = 0.55
local GOOD_COLOR = Color3.fromRGB(255, 255, 255)
local BAD_COLOR = Color3.fromRGB(235, 40, 40)
-- A darker, wider ring underneath, or white is lost on a pale floor.
local RIM_COLOR = Color3.fromRGB(24, 28, 38)
local RIM_EXTRA_STUDS = 0.3
local RIM_TRANSPARENCY = 0.35
-- The white ring lies this much over the rim.
local MARKER_LIFT_STUDS = 0.05
local FLOOR_PROBE_STUDS = 16

export type Request = {
	-- How far ahead of the player the marker is.
	aheadStuds: number,
	-- What stands there: this wide across the player's view and this deep.
	-- Without it the marker is a circle.
	footprint: Vector2?,
	-- Cast at this spot. False when the cast did not go out.
	place: (spot: Vector3) -> boolean,
}

local SpellPlacing = {}

local stopCurrent: (() -> ())? = nil

function SpellPlacing.isActive(): boolean
	return stopCurrent ~= nil
end

-- Give up, if a spell is being placed.
function SpellPlacing.cancel(why: string)
	if stopCurrent then
		log:info("placing cancelled: " .. why)
		stopCurrent()
	end
end

-- Straight ahead as the player sees it.
local function heading(root: BasePart): Vector3
	local camera = workspace.CurrentCamera
	local look = if camera then camera.CFrame.LookVector else root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	return if flat.Magnitude > 0 then flat.Unit else Vector3.zAxis
end

function SpellPlacing.begin(request: Request)
	SpellPlacing.cancel("another spell")

	local player = Players.LocalPlayer
	local character = player.Character
	if not character or not CharacterRefs.isAlive(character) then
		return
	end
	local arenaId = Arena.idOf(player)

	local footprint = request.footprint
	local rim = CosmeticRing.new(Vector3.zero, {
		radius = MARKER_RADIUS_STUDS + RIM_EXTRA_STUDS,
		box = if footprint then footprint + Vector2.one * RIM_EXTRA_STUDS * 2 else nil,
		color = RIM_COLOR,
		strokeStuds = MARKER_STROKE_STUDS + RIM_EXTRA_STUDS * 2,
		outlineTransparency = RIM_TRANSPARENCY,
	})
	local ring = CosmeticRing.new(Vector3.zero, {
		radius = MARKER_RADIUS_STUDS,
		box = footprint,
		color = GOOD_COLOR,
		strokeStuds = MARKER_STROKE_STUDS,
		outlineTransparency = 0,
		fillTransparency = MARKER_FILL_TRANSPARENCY,
	})
	ring.setFill(1)

	local prompt = PlacePromptBuilder.build()
	-- Under the HUD: a portal's or the Leave button's question comes first.
	prompt.screenGui.DisplayOrder = HudConstants.LAYERS.Hud - 1
	HudLayoutManager:attachScale(prompt.screenGui)
	prompt.screenGui.Parent = player:WaitForChild("PlayerGui")

	local spot: Vector3? = nil
	local connections: { RBXScriptConnection } = {}
	local releaseTaps: (() -> ())? = nil

	local function stop()
		stopCurrent = nil
		for _, connection in connections do
			connection:Disconnect()
		end
		if releaseTaps then
			releaseTaps()
		end
		rim.destroy()
		ring.destroy()
		prompt:destroy()
	end
	stopCurrent = stop

	local function aim()
		local root = CharacterRefs.rootOf(character)
		if not root or not CharacterRefs.isAlive(character) then
			SpellPlacing.cancel("the caster is gone")
			return
		end
		if Arena.idOf(player) ~= arenaId then
			SpellPlacing.cancel("left the arena")
			return
		end
		local facing = heading(root)
		local ahead = root.Position + facing * request.aheadStuds
		-- Measured from here, so the marker is always just within its reach.
		spot = PlaceSpot.find(character, ahead, request.aheadStuds + 1)
		local drawnAt = spot or groundUnder(ahead, {}, FLOOR_PROBE_STUDS)
		rim.moveTo(drawnAt, facing)
		ring.moveTo(drawnAt + Vector3.yAxis * MARKER_LIFT_STUDS, facing)
		ring.setColor(if spot then GOOD_COLOR else BAD_COLOR)
		prompt:setValid(spot ~= nil)
	end

	releaseTaps = TapInput.take(function()
		if stopCurrent ~= stop then
			return
		end
		local at = spot
		if not at then
			FizzleSound.play()
			log:info("no room for it there")
			return
		end
		if request.place(at) then
			-- The cast may itself have ended this.
			if stopCurrent == stop then
				stop()
			end
		else
			FizzleSound.play()
		end
	end)
	table.insert(connections, prompt.cancelled:Connect(function()
		SpellPlacing.cancel("the player gave up")
	end))
	table.insert(connections, RunService.RenderStepped:Connect(aim))
	aim()
end

return SpellPlacing

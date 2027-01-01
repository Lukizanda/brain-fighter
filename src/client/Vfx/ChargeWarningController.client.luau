--!strict

----------------------------------------------------------------------
-- ChargeWarningController
----------------------------------------------------------------------
-- Draws the warning that a rival is charging Inferno: a red glow on the edge
-- of this player's screen, on the side the rival is from their camera.
--
-- The server decides all of it (server/SpellCast/ChargeWarning): a rig whose
-- warning attribute names this player is one to point at, for as long as it
-- does. This only follows the two of them and fades.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local ChargeWarningBuilder = require(ReplicatedStorage.Shared.Hud.ChargeWarningBuilder)
local ChargeWarningConfig = require(ReplicatedStorage.Shared.Hud.ChargeWarningConfig)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local ChargeWarningConstants = require(ReplicatedStorage.Shared.SpellCast.ChargeWarningConstants)
local CharacterAttributeWatcher = require(ReplicatedStorage.Shared.Vfx.CharacterAttributeWatcher)

local ATTRIBUTE = ChargeWarningConstants.ATTRIBUTE

local log = Logger.new("ChargeWarningController")
local player = Players.LocalPlayer

local handle = ChargeWarningBuilder.build()
handle.screenGui.DisplayOrder = HudConstants.LAYERS.Feedback
handle.screenGui.Parent = player:WaitForChild("PlayerGui")

-- The rig warned about; nil while there is none.
local source: Model? = nil
local strength = 0

local watcher = CharacterAttributeWatcher.new({
	label = "ChargeWarningController",
	attributes = { ATTRIBUTE },
	-- The duel bot is warned about as a player is.
	includeTaggedRigs = true,
	includeLocalPlayer = false,
	handlers = {
		onRefresh = function(rig: Model, _humanoid: Humanoid, _initial: boolean)
			if rig:GetAttribute(ATTRIBUTE) == player.UserId then
				if source ~= rig then
					log:info(string.format("warned: %s is charging", rig.Name))
				end
				source = rig
			elseif source == rig then
				source = nil
			end
		end,
		onDetach = function(rig: Model, _humanoid: Humanoid)
			if source == rig then
				source = nil
			end
		end,
	},
})
local started = watcher :: any
started:enable()

-- Puts the glow on the screen edge facing `at`: ahead is the top edge, behind
-- the bottom one.
local function pointAt(camera: Camera, at: Vector3)
	local offset = camera.CFrame:PointToObjectSpace(at)
	local bearing = math.atan2(offset.X, -offset.Z)
	local x, y = math.sin(bearing), -math.cos(bearing)
	-- Out from the middle of the screen until the first edge.
	local reach = 0.5 / math.max(math.abs(x), math.abs(y))
	handle:place(Vector2.new(0.5 + x * reach, 0.5 + y * reach), math.deg(bearing))
end

-- Where the rig last was, so a warning that ends fades where it stood.
local lastAt: Vector3? = nil

local renderConnection = RunService.RenderStepped:Connect(function(dt: number)
	local rig = source
	if rig then
		lastAt = rig:GetPivot().Position
		strength = math.min(1, strength + dt / ChargeWarningConfig.FADE_IN_SEC)
	elseif strength > 0 then
		strength = math.max(0, strength - dt / ChargeWarningConfig.FADE_OUT_SEC)
	else
		return
	end
	local camera = workspace.CurrentCamera
	if camera and lastAt then
		pointAt(camera, lastAt)
	end
	handle:setStrength(strength)
end)

script.Destroying:Connect(function()
	renderConnection:Disconnect()
	watcher:destroy()
	handle:destroy()
end)

log:info("ready")

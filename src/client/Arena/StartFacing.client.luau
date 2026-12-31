--!strict

----------------------------------------------------------------------
-- StartFacing
----------------------------------------------------------------------
-- Turns the camera to face the opponent, once, when the server puts this
-- player on their mark (`Arena.START_HOLD_ATTRIBUTE`). Without it they look
-- whichever way they walked into the portal.
--
-- Roblox's camera scripts own `Camera.CFrame` and go on from the direction
-- they find in it, so this one write turns the view and is not undone. The
-- player can look around straight after.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local log = Logger.new("StartFacing")

local player = Players.LocalPlayer
local watching: RBXScriptConnection? = nil

local function face(character: Model)
	local facing = character:GetAttribute(Arena.START_HOLD_ATTRIBUTE)
	local camera = workspace.CurrentCamera
	if typeof(facing) ~= "Vector3" or not camera then
		return
	end
	local level = facing * Vector3.new(1, 0, 1)
	if level.Magnitude == 0 then
		return
	end
	local direction = level.Unit - Vector3.yAxis * math.tan(math.rad(GameModeConstants.START_FACING_PITCH_DEG))
	camera.CFrame = CFrame.lookAlong(camera.CFrame.Position, direction)
	log:info("Facing the opponent")
end

local function watch(character: Model)
	if watching then
		watching:Disconnect()
	end
	watching = character:GetAttributeChangedSignal(Arena.START_HOLD_ATTRIBUTE):Connect(function()
		face(character)
	end)
	face(character)
end

player.CharacterAdded:Connect(watch)
if player.Character then
	watch(player.Character)
end

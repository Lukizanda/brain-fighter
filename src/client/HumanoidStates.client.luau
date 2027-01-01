--!strict

----------------------------------------------------------------------
-- HumanoidStates
----------------------------------------------------------------------
-- Keeps the local character on its feet. A Humanoid ships with its
-- FallingDown and Ragdoll states on: tilt the root past a threshold, or
-- shove it hard, and the engine drops the balancing force, stops every
-- animation and leaves the rig lying flat for a second or three before
-- GettingUp. The boss's slam knockup and a dash into a wall both do that.
--
-- The Humanoid's state machine runs on the client that simulates the
-- character, so the flags are written here, once per character.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local log = Logger.new("HumanoidStates")
local player = Players.LocalPlayer

-- The states a character never enters.
local DISABLED_STATES: { Enum.HumanoidStateType } = {
	Enum.HumanoidStateType.FallingDown,
	Enum.HumanoidStateType.Ragdoll,
}

local function onCharacterAdded(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	for _, state in DISABLED_STATES do
		humanoid:SetStateEnabled(state, false)
	end
	log:info("trip states disabled for new character")
end

player.CharacterAdded:Connect(onCharacterAdded)

if player.Character then
	onCharacterAdded(player.Character)
end

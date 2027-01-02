--!strict

----------------------------------------------------------------------
-- LowHealthGui
----------------------------------------------------------------------
-- Turns the red screen edges on while this player's health is low, in an
-- arena. The heart beats at the same time (GameplayHudGui); LowHealth decides
-- for both.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local LowHealth = require(ReplicatedStorage.Shared.Hud.LowHealth)
local LowHealthEdgeBuilder = require(ReplicatedStorage.Shared.Hud.LowHealthEdgeBuilder)
local Settings = require(ReplicatedStorage.Shared.Settings)

local player = Players.LocalPlayer

local handle = LowHealthEdgeBuilder.build()
-- Under everything else, the boss's speech bubble (Hud - 1) included.
handle.screenGui.DisplayOrder = HudConstants.LAYERS.Hud - 2
handle.screenGui.Parent = player:WaitForChild("PlayerGui")
HudGate.bindScreenGui(handle.screenGui, HudGate.Policy.ArenaOnly)

local healthConnection: RBXScriptConnection? = nil

local function watch(character: Model)
	if healthConnection then
		healthConnection:Disconnect()
	end
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local function push()
		handle:setLow(LowHealth.isLow(humanoid.Health, humanoid.MaxHealth), Settings.isReducedVfx())
	end
	healthConnection = humanoid.HealthChanged:Connect(push)
	push()
end

if player.Character then
	watch(player.Character)
end
player.CharacterAdded:Connect(watch)

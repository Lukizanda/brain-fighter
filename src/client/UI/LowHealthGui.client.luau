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

local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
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

local connections: { RBXScriptConnection } = {}

local function watch(character: Model)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local function push()
		local pool = character:GetAttribute(HealthConstants.SHIELD_ATTRIBUTE)
		local shield = if typeof(pool) == "number" then pool else 0
		handle:setLow(LowHealth.isLow(humanoid.Health, humanoid.MaxHealth, shield), Settings.isReducedVfx())
	end
	table.insert(connections, humanoid.HealthChanged:Connect(push))
	table.insert(connections, character:GetAttributeChangedSignal(HealthConstants.SHIELD_ATTRIBUTE):Connect(push))
	push()
end

if player.Character then
	watch(player.Character)
end
player.CharacterAdded:Connect(watch)

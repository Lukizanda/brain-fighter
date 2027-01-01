--!strict

----------------------------------------------------------------------
-- BotDuelTipGui
----------------------------------------------------------------------
-- A lost bot duel's tip, under the round-over card and gone with it: after
-- the intermission, or as soon as the player leaves the arena. The server
-- sends the cause of the killing blow; the words are `BotDuelTips`'.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BotDuelTips = require(ReplicatedStorage.Shared.BotDuel.BotDuelTips)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local BotDuelTipBuilder = require(ReplicatedStorage.Shared.Hud.BotDuelTipBuilder)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

local player = Players.LocalPlayer
local remote = ReplicatedStorage.Shared.BotDuel.Remotes.BotDuelLossTip :: RemoteEvent

local handle = BotDuelTipBuilder.build()
handle.screenGui.DisplayOrder = HudConstants.LAYERS.Modal
handle.screenGui.Parent = player:WaitForChild("PlayerGui")
-- `Enabled` is the gate's from here on; this script toggles the panel.
HudGate.bindScreenGui(handle.screenGui, HudGate.Policy.ArenaOnly)
HudLayoutManager:attachScale(handle.screenGui)

-- The latest tip owns the hide timer.
local shown = 0

remote.OnClientEvent:Connect(function(cause: any)
	if type(cause) ~= "string" then
		return
	end
	shown += 1
	local mine = shown
	handle:setTip(Locale.text(BotDuelTips.forCause(cause)))
	handle:setShown(true)
	task.delay(GameModeConstants.INTERMISSION_DURATION, function()
		if shown == mine then
			handle:setShown(false)
		end
	end)
end)

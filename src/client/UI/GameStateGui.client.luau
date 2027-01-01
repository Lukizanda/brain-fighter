--!strict

----------------------------------------------------------------------
-- GameStateGui
----------------------------------------------------------------------
-- Shows overlay screens for round state transitions:
--   - "Waiting for players" message
--   - Countdown overlay
--   - End-of-round results (outcome title, winner + top players)
-- Listens to GameStateChanged and ScoreUpdate RemoteEvents.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local RoundOutcomeCopy = require(ReplicatedStorage.Shared.Hud.RoundOutcomeCopy)
local GameStateBuilder = require(ReplicatedStorage.Shared.Hud.GameStateBuilder)

-- The fields of the GameStateChanged payload this script reads
-- (RoundManager._broadcastState).
type GameStatePayload = {
	roundState: string,
	timeRemaining: number?,
	winnerName: string?,
	outcome: string?,
	returnsToHub: boolean?,
}

local log = Logger.new("GameStateGui")

local player = Players.LocalPlayer
local gameModeRemotes = ReplicatedStorage.Shared.GameMode.Remotes
local gameStateChangedRemote = gameModeRemotes.GameStateChanged :: RemoteEvent
local scoreUpdateRemote = gameModeRemotes.ScoreUpdate :: RemoteEvent

local RoundState = GameModeConstants.RoundState

----------------------------------------------------------------------
-- UI Construction
----------------------------------------------------------------------
local handle = GameStateBuilder.build()
handle.screenGui.DisplayOrder = HudConstants.LAYERS.Modal -- above scoreboard
handle.screenGui.Parent = player:WaitForChild("PlayerGui")

-- Round and competition chrome: no meaning in the hub.
HudGate.bindScreenGui(handle.screenGui, HudGate.Policy.ArenaOnly)
HudLayoutManager:attachScale(handle.screenGui)

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
gameStateChangedRemote.OnClientEvent:Connect(function(state: GameStatePayload)
	local roundState = state.roundState

	if roundState == RoundState.PostRound then
		handle:setOutcome(state.outcome, state.winnerName)
		handle:setNextRoundText(RoundOutcomeCopy.countdownLineFor(state.returnsToHub, state.timeRemaining or 0))
		-- This arrives every second; the card fades in once.
		if not handle:isShown() then
			handle:show()
		end

	elseif roundState == RoundState.Countdown then
		handle:hide()

	elseif roundState == RoundState.Active then
		if handle:isShown() then
			handle:hide()
		end
	end

	-- Update countdown during post-round
	if roundState == RoundState.PostRound and handle:isShown() then
		handle:setNextRoundText(RoundOutcomeCopy.countdownLineFor(state.returnsToHub, state.timeRemaining or 0))
	end
end)

-- A cutscene holds the card back (HudGate): it fades in as the screen returns.
handle.screenGui:GetPropertyChangedSignal("Enabled"):Connect(function()
	if handle.screenGui.Enabled and handle:isShown() then
		handle:show()
	end
end)

scoreUpdateRemote.OnClientEvent:Connect(function(scores: { [number]: GameStateBuilder.ScoreEntry })
	handle:setScores(scores, player.UserId)
end)

log:info("Initialized")

--!strict

----------------------------------------------------------------------
-- GameStateGui
----------------------------------------------------------------------
-- Shows overlay screens for round state transitions:
--   - "Waiting for players" message
--   - Countdown overlay
--   - End-of-round results (outcome title, winner + top players)
--   - After a beaten boss, the player's Brain score counting up, with sounds
-- Listens to the GameStateChanged, ScoreUpdate and BrainScored RemoteEvents.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local BrainScoreBuilder = require(ReplicatedStorage.Shared.Hud.BrainScoreBuilder)
local BrainScoreConfig = require(ReplicatedStorage.Shared.Hud.BrainScoreConfig)
local BrainScoreTypes = require(ReplicatedStorage.Shared.PlayerStats.BrainScoreTypes)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local InputCategorizer = require(ReplicatedStorage.Shared.Core.InputCategorizer)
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

local brainScoredRemote = ReplicatedStorage.Shared.PlayerStats.Remotes.BrainScored :: RemoteEvent

local RoundState = GameModeConstants.RoundState
local RoundOutcome = GameModeConstants.RoundOutcome

----------------------------------------------------------------------
-- UI Construction
----------------------------------------------------------------------
-- Made once and kept: a new Sound is silent while it loads.
local function newSound(spec: BrainScoreConfig.SoundSpec): Sound
	local sound = Instance.new("Sound")
	sound.Name = BrainScoreConfig.SOUND_NAME
	sound.SoundId = spec.soundId
	sound.Volume = spec.volume
	sound.PlaybackSpeed = spec.speed
	sound.Parent = SoundService
	return sound
end

local partSounds: { Sound } = {}
for index, spec in BrainScoreConfig.PART_SOUNDS do
	partSounds[index] = newSound(spec)
end
local totalSound = newSound(BrainScoreConfig.TOTAL_SOUND)
local bestSound = newSound(BrainScoreConfig.BEST_SOUND)

local function onBeat(beat: BrainScoreBuilder.Beat, index: number)
	local sound = if beat == "part" then partSounds[index] elseif beat == "total" then totalSound else bestSound
	sound:Play()
end

local handle = GameStateBuilder.build(onBeat)
handle.screenGui.DisplayOrder = HudConstants.LAYERS.Modal -- above scoreboard
handle.screenGui.Parent = player:WaitForChild("PlayerGui")

-- Round and competition chrome: no meaning in the hub.
HudGate.bindScreenGui(handle.screenGui, HudGate.Policy.ArenaOnly)
HudLayoutManager:attachScale(handle.screenGui)

local function refreshTouch()
	handle:setTouch(HudLayoutManager:isTouch())
end
refreshTouch()
InputCategorizer.lastInputCategoryChanged:Connect(refreshTouch)

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local lastRoundState: string? = nil
-- This fight's Brain score. Sent as the boss dies, before the round is over.
local brainScore: BrainScoreTypes.Message? = nil

local function showScoreOf(outcome: string?)
	handle:setScore(if outcome == RoundOutcome.BossDefeated then brainScore else nil)
end

brainScoredRemote.OnClientEvent:Connect(function(message: BrainScoreTypes.Message)
	brainScore = message
	if lastRoundState == RoundState.PostRound then
		showScoreOf(RoundOutcome.BossDefeated)
	end
end)

gameStateChangedRemote.OnClientEvent:Connect(function(state: GameStatePayload)
	local roundState = state.roundState
	if roundState ~= RoundState.PostRound and roundState ~= lastRoundState then
		brainScore = nil
	end
	lastRoundState = roundState

	if roundState == RoundState.PostRound then
		handle:setOutcome(state.outcome, state.winnerName)
		showScoreOf(state.outcome)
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

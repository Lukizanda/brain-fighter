--!strict

----------------------------------------------------------------------
-- RecorderConstants
----------------------------------------------------------------------
-- Names and numbers of the playtest recorder (PlaytestRecorder). The
-- attributes shared with the client bot are PlaytestContract's.
--
-- Dev tooling: no game system requires this module.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlaytestContract = require(ReplicatedStorage.Shared.Playtest.PlaytestContract)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

local RecorderConstants = {}

-- Workspace attributes: the bot's on-switch, its arena, and the count of
-- finished fights the recorder publishes.
RecorderConstants.BOT_ATTRIBUTE = PlaytestContract.BOT_ATTRIBUTE
RecorderConstants.ARENA_ATTRIBUTE = PlaytestContract.ARENA_ATTRIBUTE
RecorderConstants.FIGHTS_DONE_ATTRIBUTE = "PlaytestFightsDone"
RecorderConstants.DEFAULT_ARENA = PlaytestContract.DEFAULT_ARENA

-- Where reports go: workspace.PlaytestReport.Fight_<n> (a StringValue).
RecorderConstants.REPORT_FOLDER = "PlaytestReport"
RecorderConstants.REPORT_PREFIX = "Fight_"

-- The boss model's tag and its state-machine attribute (BossController).
RecorderConstants.BOSS_TAG = SkillConstants.BOSS_TAG
RecorderConstants.BOSS_STATE_ATTRIBUTE = "CurrentState"

RecorderConstants.SAMPLE_EVERY_SEC = 1
-- PlaytestMetrics indexes damage by tier 1..3; a higher tier counts as 3.
RecorderConstants.MAX_DAMAGE_TIER = 3

-- A defused bomb's boss damage reaches the recorder twice (PlayerDamaged and the boss's
-- HealthChanged, in either order); the two are paired when they arrive
-- within this long of each other and their damage agrees within this many
-- health points.
RecorderConstants.ATTRIBUTION_WINDOW_SEC = 0.5
RecorderConstants.DAMAGE_MATCH_TOLERANCE = 1

-- Scramble bombs: a defuse is a `boss_damage` with this spell name at this
-- tier (FightSim's "Bomb"); a burst's player damage carries it as its source.
-- The bomb events are looked up under ServerScriptService.Server.Boss.Events
-- and waited for this long.
RecorderConstants.BOMB_SPELL = "Bomb"
RecorderConstants.BOMB_DAMAGE_TIER = 1
RecorderConstants.BOMB_EVENT_WAIT_SEC = 10
-- Seekers: a burst's player damage and death carry this source (FightSim's
-- name for it, which PlaytestMetrics counts as seeker damage / deaths).
RecorderConstants.SEEKER_BURST_SOURCE = "Seeker"
-- A removed seeker is told apart (burst, pop) by the BombBurst event that
-- arrives in the same frame; one nobody claims within this long is taken to be
-- a pop. A puzzle's end is also written this long after its model went, so the
-- word's events have arrived.
RecorderConstants.SEEKER_RESOLVE_SEC = 0.5
-- How a burst came about is judged from the removed part: it is "expired"
-- within this long before its SeekerExpiresAt, and "player" within the
-- trigger distance plus this many studs of the recorded player (a frame of
-- flight). The Brain's numbers are read from BossConfig; these are the values
-- used when a boss type does not set them.
RecorderConstants.SEEKER_EXPIRE_SLACK_SEC = 0.3
RecorderConstants.SEEKER_CLASSIFY_SLACK_STUDS = 1.5
RecorderConstants.SEEKER_LIFETIME_FALLBACK_SEC = 6
RecorderConstants.SEEKER_TRIGGER_FALLBACK_STUDS = 3

RecorderConstants.OUTCOME_WIN = "win"
-- A round that ended with the boss alive: everyone out in sudden death, or an
-- empty arena.
RecorderConstants.OUTCOME_LOSS = "loss"

return RecorderConstants

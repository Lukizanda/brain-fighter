--!strict

----------------------------------------------------------------------
-- BrainScore — one player's score for one beaten Brain
----------------------------------------------------------------------
-- Pure. Who is asked about, and where the facts come from, is StatsRules' and
-- BossFights' business: this takes a player who was in the arena at the end.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BrainScoreTypes = require(ReplicatedStorage.Shared.PlayerStats.BrainScoreTypes)
local C = require(script.Parent.BrainScoreConstants)

export type Deeds = {
	-- The boss's health share when they became a fighter; nil if they never did.
	joinedFraction: number?,
	deaths: number,
	-- Different words memorized.
	words: number,
	damage: number,
}

local PERCENT = 100

local BrainScore = {}

-- Nil when they helped enough for a team score.
function BrainScore.refusalFor(deeds: Deeds): BrainScoreTypes.Refusal?
	local joinedFraction = deeds.joinedFraction
	local reason: "late" | "idle"
	if joinedFraction and joinedFraction < C.HELP_JOIN_FRACTION then
		reason = "late"
	elseif not joinedFraction or (deeds.damage < C.HELP_DAMAGE and deeds.words < C.HELP_WORDS) then
		reason = "idle"
	else
		return nil
	end
	return {
		reason = reason,
		minBossPercent = math.round(C.HELP_JOIN_FRACTION * PERCENT),
		minWords = C.HELP_WORDS,
	}
end

-- Whole seconds, so the points match the time a player is shown.
function BrainScore.of(kind: BrainScoreTypes.Kind, lengthSec: number, deeds: Deeds): BrainScoreTypes.Score
	local seconds = math.floor(lengthSec)
	local speedPoints = math.max(0, C.SPEED_PAR_SEC - seconds) * C.POINTS_PER_SEC
	local alivePoints = math.max(0, C.ALIVE_POINTS - deeds.deaths * C.POINTS_LOST_PER_DEATH)
	local wordPoints = math.min(deeds.words, C.MAX_WORDS) * C.POINTS_PER_WORD
	return {
		kind = kind,
		seconds = seconds,
		deaths = deeds.deaths,
		words = deeds.words,
		speedPoints = speedPoints,
		alivePoints = alivePoints,
		wordPoints = wordPoints,
		total = speedPoints + alivePoints + wordPoints,
		isNewBest = false,
	}
end

return BrainScore

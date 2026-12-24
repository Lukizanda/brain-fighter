--!strict

----------------------------------------------------------------------
-- BossScaleRules
----------------------------------------------------------------------
-- The boss scaling arithmetic, with no boss, round or player in it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Boss.BossScaleConstants)

local BossScaleRules = {}

function BossScaleRules.maxHealth(unscaled: number, fighters: number): number
	return unscaled * (1 + C.HEALTH_PER_EXTRA_FIGHTER * (math.max(fighters, 1) - 1))
end

function BossScaleRules.isLateJoin(healthFraction: number): boolean
	return healthFraction < C.LATE_JOIN_FRACTION
end

function BossScaleRules.isIdle(now: number, lastActionAt: number): boolean
	return now - lastActionAt > C.FIGHTER_IDLE_SEC
end

-- Whole seconds one joiner adds, given what the round has already been given.
function BossScaleRules.timeForJoiner(healthFraction: number, addedSoFarSec: number): number
	local share = math.floor(C.TIME_PER_JOIN_FULL_SEC * math.clamp(healthFraction, 0, 1))
	local wanted = math.max(C.MIN_TIME_PER_JOIN_SEC, share)
	return math.max(0, math.min(wanted, C.MAX_TIME_ADDED_PER_ROUND_SEC - addedSoFarSec))
end

-- Which slice of health, as "0-25" ... "75-100".
function BossScaleRules.healthBand(healthFraction: number): string
	local bands = C.HEALTH_BANDS
	local band = math.clamp(math.ceil(healthFraction * bands), 1, bands)
	local width = 100 / bands
	return string.format("%d-%d", (band - 1) * width, band * width)
end

return BossScaleRules

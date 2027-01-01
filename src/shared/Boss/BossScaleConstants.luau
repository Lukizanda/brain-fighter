--!strict

----------------------------------------------------------------------
-- BossScaleConstants
----------------------------------------------------------------------
-- How a boss fight grows with its fighters (wiki/design/boss-scaling.md).
-- Every number is a starting value from arithmetic, not simulation.
----------------------------------------------------------------------

local BossScaleConstants = {
	-- Max health is the unscaled health times 1 + this per fighter past one.
	HEALTH_PER_EXTRA_FIGHTER = 0.75,
	-- A fighter with no pop, word, cast or boss hit for this long stops
	-- counting until they act.
	FIGHTER_IDLE_SEC = 60,
	-- Becoming a fighter while the boss is below this share of its health
	-- adds no health and no time.
	LATE_JOIN_FRACTION = 0.10,
	-- A joiner adds this much time times the boss's remaining fraction,
	-- never less than the minimum.
	TIME_PER_JOIN_FULL_SEC = 45,
	MIN_TIME_PER_JOIN_SEC = 15,
	MAX_TIME_ADDED_PER_ROUND_SEC = 120,
	-- Added time never leaves more than this on the clock: a whole round
	-- (GameModeConstants.PVE_ROUND_TIME_LIMIT_SEC).
	MAX_ROUND_SEC_LEFT = 330,
	-- Equal slices of boss health that analytics reports a scale under.
	HEALTH_BANDS = 4,
}

return BossScaleConstants

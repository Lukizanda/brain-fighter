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
	-- First acting while the boss is below this share of its health adds none.
	LATE_START_FRACTION = 0.10,
	-- Equal slices of boss health that analytics reports a scale under.
	HEALTH_BANDS = 4,
}

return BossScaleConstants

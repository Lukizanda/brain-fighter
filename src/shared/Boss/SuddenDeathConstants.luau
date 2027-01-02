--!strict

----------------------------------------------------------------------
-- SuddenDeathConstants
----------------------------------------------------------------------
-- Every number of the boss fight's sudden death (wiki/design/sudden-death.md):
-- when the clock has run out, meteors fall on the players until the boss is
-- beaten or nobody is left. `SuddenDeathRules` turns these into a pace.
--
-- When it starts is the mode's clock (GameModeConstants
-- PVE_ROUND_TIME_LIMIT_SEC); how the falling looks is the client's
-- (client/Vfx/MeteorConstants).
----------------------------------------------------------------------

local SuddenDeathConstants = {
	-- On the boss: when it began, in `workspace:GetServerTimeNow()` time.
	STARTED_AT_ATTRIBUTE = "SuddenDeathAt",

	-- ── A meteor ───────────────────────────────────────────────
	-- From the circle appearing to the hit.
	WARNING_SEC = 1.5,
	-- The first comes this long after the start: the announcement is read first.
	FIRST_METEOR_SEC = 4,
	-- Someone who comes back late is left alone this long.
	NEW_TARGET_SEC = 3,
	-- Nobody is hit from further above or below the circle than this. Generous
	-- both ways: neither a jump nor a hop off a ledge is an escape.
	HIT_ABOVE_STUDS = 14,
	HIT_BELOW_STUDS = 14,
	-- How far down the ground is looked for. A player with none under them
	-- (falling off the island) is tried again shortly.
	GROUND_PROBE_STUDS = 60,
	NO_GROUND_RETRY_SEC = 0.5,
	CAUSE = "Meteor",

	-- ── The pace, by seconds since the start ───────────────────
	-- Between two meteors on the same player.
	START_INTERVAL_SEC = 5,
	END_INTERVAL_SEC = 1,
	-- The pace is at its fastest here, and the circles begin to grow.
	FASTEST_AT_SEC = 90,
	-- And here they are at their biggest. At full walking speed a player gets
	-- 24 studs away in WARNING_SEC, rolling all the way about 38, under Flame
	-- Cloak 48, so from some point on nobody can outrun one.
	BIGGEST_AT_SEC = 180,
	START_RADIUS = 8,
	END_RADIUS = 50,
	-- Three hits at first. At the end one is enough, so healing and shields do
	-- not keep anyone up.
	START_DAMAGE = 34,
	END_DAMAGE = 100,

	-- ── Limits ─────────────────────────────────────────────────
	-- In the air at once in one arena. One player has at most two; this is for a
	-- full team on phones.
	MAX_LIVE = 10,
}

return table.freeze(SuddenDeathConstants)

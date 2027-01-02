--!strict

----------------------------------------------------------------------
-- BrainScoreConstants — what beating the Brain is worth
----------------------------------------------------------------------
-- wiki/design/leaderboards.md § The Brain score. Starting values, to tune after
-- people have played. Stalling must never pay: keep a word worth less speed
-- than it takes to spell one.
----------------------------------------------------------------------

return table.freeze({
	-- Raise after changing these points or the boss's balance: old scores stop
	-- counting, in the saves and on the boards. The boards' names change with it,
	-- and each new name needs its own erasure template in Creator Hub.
	VERSION = 1,

	-- Fixed, not the round's clock: late joiners add time to that.
	SPEED_PAR_SEC = 330,
	POINTS_PER_SEC = 10,

	ALIVE_POINTS = 900,
	POINTS_LOST_PER_DEATH = 300,

	POINTS_PER_WORD = 20,
	MAX_WORDS = 25,

	-- Helping enough for a team score. The boss's health share on becoming a
	-- fighter, and damage or different words.
	HELP_JOIN_FRACTION = 0.25,
	HELP_DAMAGE = 150,
	HELP_WORDS = 3,
})

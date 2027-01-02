--!strict

----------------------------------------------------------------------
-- PlayerStatsConstants
----------------------------------------------------------------------

-- The second argument of StatsChanged: what happened.
export type Kind = "word" | "bossKill" | "duelWin"

return table.freeze({
	-- Against the same opponent, per UTC day and server.
	MAX_DUEL_WINS_PER_OPPONENT_PER_DAY = 3,
	DUELLISTS = 2,
	MS_PER_SEC = 1000,
	KIND = table.freeze({
		Word = "word" :: Kind,
		BossKill = "bossKill" :: Kind,
		DuelWin = "duelWin" :: Kind,
	}),
})

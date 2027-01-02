--!strict

----------------------------------------------------------------------
-- BrainScoreTypes — what the server tells a player about a beaten Brain
----------------------------------------------------------------------
-- Payload of Remotes.BrainScored, sent once as the boss dies: a Score, or why
-- there is none. Numbers only; the client formats and translates.
----------------------------------------------------------------------

-- Solo: nobody else ever became a fighter.
export type Kind = "solo" | "team"

export type Score = {
	kind: Kind,
	-- What was done ...
	seconds: number,
	deaths: number,
	words: number,
	-- ... and the points for it.
	speedPoints: number,
	alivePoints: number,
	wordPoints: number,
	total: number,
	-- Beats the player's own best ever of this kind. A first score does too.
	isNewBest: boolean,
}

-- "late": became a fighter when the boss was nearly beaten. "idle": did too little.
export type Refusal = {
	reason: "late" | "idle",
	-- What it takes, for the line that says so.
	minBossPercent: number,
	minWords: number,
}

export type Message = { score: Score?, refusal: Refusal? }

return nil

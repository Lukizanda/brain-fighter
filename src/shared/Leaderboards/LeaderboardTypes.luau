--!strict

----------------------------------------------------------------------
-- LeaderboardTypes — what the server tells clients about the boards
----------------------------------------------------------------------
-- Numbers only; the client formats and translates.
--
-- `value` is points for the two Brain scores and a count of wins for duelsWon.
-- Higher is always better.
----------------------------------------------------------------------

export type RankingId = "soloScore" | "teamScore" | "duelsWon"

-- At least one name; `more` teammates are not named.
export type Teammates = { names: { string }, more: number }

export type Row = {
	-- Equal values share a rank: 1, 2, 2, 4. Use the row's index for its place on
	-- the paper and `rank` for the number and the medal.
	rank: number,
	userId: number,
	-- LeaderboardConstants.UNKNOWN_NAME while the name cannot be fetched.
	displayName: string,
	value: number,
	-- teamScore only: who helped in that win. Nil with nobody to name.
	teammates: Teammates?,
}

export type Board = {
	-- False until this server has read the weekly board once: "loading", not
	-- "empty". Players on this server may be in `weekly` before that.
	isLoaded: boolean,
	-- This week, best first, at most ROW_COUNT rows.
	weekly: { Row },
	-- False until the all-time board has been read once. `allTime` is empty until
	-- then: the best player here is not the best ever.
	isAllTimeLoaded: boolean,
	-- The best ever, best first, at most ROW_COUNT rows.
	allTime: { Row },
	-- The first all-time row. Nil when nobody has a score or it is not read yet.
	champion: Row?,
}

-- Payload of BoardsChanged.
export type Boards = { [RankingId]: Board }

export type OwnLine = {
	-- This week's or best-ever value; 0 when there is none.
	value: number,
	-- Nil when the player is not among the rows.
	rank: number?,
	-- The fewest points or wins to add that put the player on the board. Nil when
	-- they are on it, and when it has an open spot (any score will do).
	gap: number?,
}

-- Payload of OwnLinesChanged.
export type OwnLines = {
	-- False while the player's saved data is loading, or if it never loads.
	isLoaded: boolean,
	-- This week.
	lines: { [RankingId]: OwnLine },
	allTimeLines: { [RankingId]: OwnLine },
}

return nil

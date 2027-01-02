--!strict

----------------------------------------------------------------------
-- LeaderboardTypes — what the server tells clients about the boards
----------------------------------------------------------------------
-- Numbers only; the client formats and translates.
--
-- `value` is milliseconds for fastestSolo (lower is better) and a count for
-- the other two (higher is better).
----------------------------------------------------------------------

export type RankingId = "fastestSolo" | "differentWords" | "duelsWon"

export type Row = {
	-- Equal values share a rank: 1, 2, 2, 4. Use the row's index for its place on
	-- the paper and `rank` for the number and the medal.
	rank: number,
	userId: number,
	-- LeaderboardConstants.UNKNOWN_NAME while the name cannot be fetched.
	displayName: string,
	value: number,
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
	-- This week's or best-ever value. Nil for fastestSolo without a time; a count is 0.
	value: number?,
	-- Nil when the player is not among the rows.
	rank: number?,
	-- The smallest improvement that puts the player on the board: milliseconds
	-- to shave off, or words or wins to add. Nil when they are on it, when it has
	-- an open spot (any score will do), and for fastestSolo without a time.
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

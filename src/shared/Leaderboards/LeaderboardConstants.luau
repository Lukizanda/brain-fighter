--!strict

----------------------------------------------------------------------
-- LeaderboardConstants — what the server and the client both need
----------------------------------------------------------------------

local LeaderboardTypes = require(script.Parent.LeaderboardTypes)

-- Left to right on the noticeboard.
local RANKINGS: { LeaderboardTypes.RankingId } = { "fastestSolo", "differentWords", "duelsWon" }

return table.freeze({
	RANKINGS = table.freeze(RANKINGS),
	ROW_COUNT = 10,
	-- Reads the same in every language.
	UNKNOWN_NAME = "???",
})

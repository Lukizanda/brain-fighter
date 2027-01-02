--!strict

----------------------------------------------------------------------
-- leaderboard_scores — encoding, order, ties and the gap to the board
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local leaderboards = ServerScriptService.Server.Leaderboards
local BoardRows = require(leaderboards.BoardRows)
local BrainScoreConstants = require(ServerScriptService.Server.PlayerStats.BrainScoreConstants)
local ScoreCodec = require(leaderboards.ScoreCodec)
local StoreConstants = require(leaderboards.LeaderboardStoreConstants)

local WEEK = 2974
local LIMIT = 10
local WORST, BEST = 1, 9_999_999

local function same(label: string, got: any, want: any)
	if got ~= want then
		error(`{label}: {got}, expected {want}`, 0)
	end
end

local function idsOf(rows: { BoardRows.RankedEntry }): string
	local parts: { string } = {}
	for _, row in rows do
		table.insert(parts, `{row.rank}:{row.userId}`)
	end
	return table.concat(parts, " ")
end

type Case = { name: string, run: () -> ...any }

local cases: { Case } = {
	{ name = "as the plan writes them", run = function()
		same("a weekly score", ScoreCodec.encode("weekly", 2880, WEEK), 29_740_002_880)
		same("an all-time score", ScoreCodec.encode("allTime", 2880, WEEK), 2880)
		same("key", ScoreCodec.keyOf(9_876_543_210), "User_9876543210")
		same("user id", ScoreCodec.userIdOf("User_9876543210"), 9_876_543_210)
		same("a Studio test player", ScoreCodec.userIdOf(ScoreCodec.keyOf(-1)), -1)
		same("someone else's key", ScoreCodec.userIdOf("Alex"), nil)
	end },
	{ name = "the stores", run = function()
		local names: { string } = {}
		for _, spec in StoreConstants.STORES do
			table.insert(names, spec.name)
		end
		same("names", table.concat(names, " "), (string.gsub("Leaderboard_Weekly_SoloScore_vN Leaderboard_Weekly_TeamScore_vN "
			.. "Leaderboard_Weekly_DuelsWon Leaderboard_AllTime_SoloScore_vN Leaderboard_AllTime_TeamScore_vN "
			.. "Leaderboard_AllTime_DuelsWon", "vN", "v" .. BrainScoreConstants.VERSION)))
	end },
	{ name = "there and back", run = function()
		for _, scope in { "weekly", "allTime" } :: { any } do
			for _, value in { 1, 2, 4700, 9_999_999 } do
				local score = ScoreCodec.encode(scope, value, WEEK) :: number
				same(`{scope} {value}`, ScoreCodec.decode(scope, score), value)
				local low, high = ScoreCodec.rangeOf(scope, WEEK)
				same(`{scope} {value} is in range`, score >= low and score <= high, true)
			end
		end
	end },
	{ name = "nothing to rank", run = function()
		same("no score", ScoreCodec.encode("weekly", nil, WEEK), nil)
		same("zero", ScoreCodec.encode("weekly", 0, WEEK), nil)
	end },
	{ name = "no value leaves its week", run = function()
		local low, high = ScoreCodec.rangeOf("weekly", WEEK)
		same("a huge value", ScoreCodec.encode("weekly", 50_000_000, WEEK), high)
		local nextLow = ScoreCodec.rangeOf("weekly", WEEK + 1)
		same("weeks do not overlap", nextLow > high and low < high, true)
	end },
	{ name = "order and ties", run = function()
		local stored = {
			{ userId = 5, score = 20 },
			{ userId = 9, score = 30 },
			{ userId = 2, score = 20 },
			{ userId = 7, score = 10 },
		}
		same("shared second place", idsOf(BoardRows.build(stored, {}, WORST, BEST, LIMIT)), "1:9 2:2 2:5 4:7")
		same("this server's scores", idsOf(BoardRows.build(stored, { [7] = 40, [9] = 1, [3] = 20 }, WORST, BEST, LIMIT)),
			"1:7 2:9 3:2 3:3 3:5")
		same("outside the range", idsOf(BoardRows.build(stored, { [1] = 99 }, 15, 25, LIMIT)), "1:2 1:5")
	end },
	{ name = "a tie at tenth place", run = function()
		local stored: { BoardRows.Entry } = {}
		-- Handed over worst id first, as a store might.
		for userId = 14, 1, -1 do
			table.insert(stored, { userId = userId, score = if userId <= 8 then 50 + userId else 5 })
		end
		local rows = BoardRows.build(stored, {}, WORST, BEST, LIMIT)
		same("rows", #rows, LIMIT)
		same("ninth and tenth", `{rows[9].rank}:{rows[9].userId} {rows[10].rank}:{rows[10].userId}`, "9:9 9:10")
		same("gap of a higher id that ties", BoardRows.gapTo(rows, LIMIT, 11, 5), 1)
		same("gap of a lower id one behind", BoardRows.gapTo(rows, LIMIT, 0, 4), 1)
		same("gap of a higher id one behind", BoardRows.gapTo(rows, LIMIT, 20, 4), 2)
		same("gap with an open row", BoardRows.gapTo({ rows[1] }, LIMIT, 20, 4), nil)
	end },
}

return {
	name = "leaderboard_scores",

	verify = function(): (boolean, string?)
		local problems: { string } = {}
		for _, case in cases do
			local ok, err = pcall(case.run)
			if not ok then
				table.insert(problems, `{case.name}: {err}`)
			end
		end
		if #problems > 0 then
			return false, table.concat(problems, "; ")
		end
		return true, `{#cases} cases`
	end,
}

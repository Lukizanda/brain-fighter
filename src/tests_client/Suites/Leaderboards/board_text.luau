--!strict

----------------------------------------------------------------------
-- board_text — what the noticeboard says in every state
----------------------------------------------------------------------
-- Times, gaps, rows (full, part full, empty, loading, tied, unknown name) and
-- the viewer's own line, in this client's language.
--
-- NOT covered: whether the text fits its paper (noticeboard_paper).
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardConstants = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardConstants)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

local ROWS = LeaderboardConstants.ROW_COUNT
local VIEWER = 7
local UNKNOWN = LeaderboardConstants.UNKNOWN_NAME

local function same(label: string, got: any, want: any)
	if got ~= want then
		error(`{label}: got "{got}", expected "{want}"`, 0)
	end
end

local function boardOf(values: { number }, ranks: { number }?): any
	local weekly = {}
	for index, value in values do
		weekly[index] = {
			rank = if ranks then ranks[index] else index,
			userId = index,
			displayName = if index == 1 then UNKNOWN else "Player" .. index,
			value = value,
		}
	end
	return { isLoaded = true, weekly = weekly, isAllTimeLoaded = false, allTime = {}, champion = nil }
end

return {
	name = "board_text",

	run = function(_ctx: any)
		local folder = Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("Leaderboards")
		local BoardText = require(folder:WaitForChild("BoardText") :: ModuleScript) :: any
		local C = require(folder:WaitForChild("NoticeboardConfig") :: ModuleScript) :: any

		for milliseconds, want in {
			[0] = "0:00.0",
			[99] = "0:00.0",
			[9950] = "0:09.9",
			[59999] = "0:59.9",
			[60000] = "1:00.0",
			[102300] = "1:42.3",
			[754321] = "12:34.3",
		} do
			same(`time {milliseconds}`, BoardText.time(milliseconds), want)
		end
		for milliseconds, want in { [1] = "0.1", [100] = "0.1", [101] = "0.2", [6200] = "6.2", [59950] = "60.0" } do
			same(`gap {milliseconds}`, BoardText.gapSeconds(milliseconds), want)
		end
		same("a count", BoardText.value("duelsWon", 31), "31")

		-- loading: no board yet, or one the server has not read, even with a local player on it
		same("no board", BoardText.rows("duelsWon", "weekly", nil, VIEWER), nil)
		local unread = boardOf({ 5 })
		unread.isLoaded = false
		same("unread board", BoardText.rows("duelsWon", "weekly", unread, VIEWER), nil)

		-- full, with a tie for 2nd
		local full = boardOf({ 90, 80, 80, 70, 60, 50, 40, 30, 20, 10 }, { 1, 2, 2, 4, 5, 6, 7, 8, 9, 10 })
		local rows = BoardText.rows("differentWords", "weekly", full, VIEWER)
		same("full: rows", #rows, ROWS)
		same("tie: rank", rows[3].rank, 2)
		same("tie: silver twice", rows[3].medal, 2)
		same("tie: no bronze", rows[4].medal, nil)
		same("unknown name", rows[1].name, UNKNOWN)
		same("viewer's row", rows[VIEWER].isViewer, true)
		same("someone else's row", rows[1].isViewer, false)

		-- part full and empty
		rows = BoardText.rows("fastestSolo", "weekly", boardOf({ 61250, 74800 }), VIEWER)
		same("part full: rows", #rows, ROWS)
		same("part full: time", rows[2].value, "1:14.8")
		same("part full: open", rows[3].kind, "open")
		same("part full: its number", rows[3].rank, 3)
		rows = BoardText.rows("fastestSolo", "weekly", boardOf({}), VIEWER)
		same("empty: rows", #rows, ROWS)
		for index, row in rows do
			same(`empty: row {index}`, row.kind, "open")
		end

		-- the viewer's own line
		local function own(ranking: string, board: any, line: any, isLoaded: boolean?): (string, string)
			local text = BoardText.ownLine(
				ranking,
				"weekly",
				board,
				{ isLoaded = isLoaded ~= false, lines = { [ranking] = line }, allTimeLines = {} }
			)
			return text.left, text.right
		end
		local function expectOwn(label: string, left: string, right: string, wantLeft: string, wantRight: string)
			same(label .. ", left", left, wantLeft)
			same(label .. ", right", right, wantRight)
		end
		local text, format = Locale.text, Locale.format
		local times = boardOf({ 1000, 2000, 3000, 4000, 5000, 6000, 7000, 8000, 9000, 127800 })
		local empty = boardOf({})

		local before = BoardText.ownLine("duelsWon", "weekly", full, nil)
		expectOwn("nothing sent", before.left, before.right, "", "")
		local left, right = own("duelsWon", full, { value = 0 }, false)
		expectOwn("data not loaded", left, right, text(C.OWN_NOT_LOADED), "")
		left, right = own("fastestSolo", times, {})
		expectOwn("no time, full", left, right, text(C.OWN_NO_TIME), format(C.BEAT_TIME, { "2:07.8" }))
		left, right = own("fastestSolo", empty, {})
		expectOwn("no time, open", left, right, text(C.OWN_NO_TIME), text(C.ANY_TIME))
		left, right = own("fastestSolo", times, { value = 134000, gap = 6200 })
		expectOwn("too slow", left, right, format(C.OWN_TIME, { "2:14.0" }), format(C.GAP_TIME, { "6.2" }))
		left, right = own("fastestSolo", times, { value = 2000, rank = 2 })
		expectOwn("on the board", left, right, format(C.OWN_TIME, { "0:02.0" }), format(C.ON_BOARD, { 2 }))
		left, right = own("differentWords", full, { value = 1, gap = 10 })
		expectOwn("one word", left, right, text(C.OWN_WORD), format(C.GAP_WORDS, { 10 }))
		left, right = own("duelsWon", full, { value = 1, gap = 9 })
		expectOwn("one win", left, right, text(C.OWN_WIN), format(C.GAP_WINS, { 9 }))
		left, right = own("duelsWon", empty, { value = 0 })
		expectOwn("no wins, open", left, right, format(C.OWN_WINS, { 0 }), format(C.GAP_WINS, { 1 }))
		left, right = own("duelsWon", unread, { value = 3 })
		expectOwn("board loading", left, right, format(C.OWN_WINS, { 3 }), "")

		-- the all-time board reads its own half of what the server sends
		local both = boardOf({ 5 })
		same("all-time loading", BoardText.rows("duelsWon", "allTime", both, VIEWER), nil)
		both.isAllTimeLoaded = true
		both.allTime = boardOf({ 50, 40 }).weekly
		rows = BoardText.rows("duelsWon", "allTime", both, VIEWER)
		same("all-time first", rows[1].value, "50")
		same("all-time open", rows[3].kind, "open")
		local ever = BoardText.ownLine("duelsWon", "allTime", both, {
			isLoaded = true,
			lines = { duelsWon = { value = 5, rank = 1 } },
			allTimeLines = { duelsWon = { value = 40, rank = 2 } },
		})
		expectOwn("all-time own", ever.left, ever.right, format(C.OWN_WINS, { 40 }), format(C.ON_BOARD, { 2 }))
	end,
}

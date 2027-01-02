--!strict

----------------------------------------------------------------------
-- board_text — what the noticeboard says in every state
----------------------------------------------------------------------
-- Rows (full, part full, empty, loading, tied, unknown name) and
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

		-- loading: no board yet, or one the server has not read, even with a local player on it
		same("no board", BoardText.rows("weekly", nil, VIEWER), nil)
		local unread = boardOf({ 5 })
		unread.isLoaded = false
		same("unread board", BoardText.rows("weekly", unread, VIEWER), nil)

		-- full, with a tie for 2nd
		local full = boardOf({ 90, 80, 80, 70, 60, 50, 40, 30, 20, 10 }, { 1, 2, 2, 4, 5, 6, 7, 8, 9, 10 })
		local rows = BoardText.rows("weekly", full, VIEWER)
		same("full: rows", #rows, ROWS)
		same("tie: rank", rows[3].rank, 2)
		same("tie: silver twice", rows[3].medal, 2)
		same("tie: no bronze", rows[4].medal, nil)
		same("unknown name", rows[1].name, UNKNOWN)
		same("viewer's row", rows[VIEWER].isViewer, true)
		same("someone else's row", rows[1].isViewer, false)

		-- teammates
		same("nobody named", rows[2].with, nil)
		full.weekly[2].teammates = { names = { "Ben" }, more = 0 }
		full.weekly[3].teammates = { names = { "Ben", "Cho", "Dee" }, more = 0 }
		full.weekly[4].teammates = { names = { "Ben", "Cho", "Dee" }, more = 2 }
		rows = BoardText.rows("weekly", full, VIEWER)
		same("one teammate", rows[2].with, Locale.format(C.WITH, { "Ben" }))
		same("three teammates", rows[3].with, Locale.format(C.WITH, { "Ben, Cho, Dee" }))
		same("five teammates", rows[4].with, Locale.format(C.WITH_MORE, { "Ben, Cho", 3 }))

		-- part full and empty
		rows = BoardText.rows("weekly", boardOf({ 3640, 2880 }), VIEWER)
		same("part full: rows", #rows, ROWS)
		same("part full: points", rows[2].value, "2880")
		same("part full: open", rows[3].kind, "open")
		same("part full: its number", rows[3].rank, 3)
		rows = BoardText.rows("weekly", boardOf({}), VIEWER)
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
		local scores = boardOf({ 3900, 3800, 3700, 3600, 3500, 3400, 3300, 3200, 3100, 2880 })
		local empty = boardOf({})

		local before = BoardText.ownLine("duelsWon", "weekly", full, nil)
		expectOwn("nothing sent", before.left, before.right, "", "")
		local left, right = own("duelsWon", full, { value = 0 }, false)
		expectOwn("data not loaded", left, right, text(C.OWN_NOT_LOADED), "")
		for _, ranking in { "soloScore", "teamScore" } do
			left, right = own(ranking, scores, { value = 0, gap = 2881 })
			expectOwn("no score, full", left, right, text(C.OWN_NO_SCORE), format(C.BEAT_SCORE, { 2880 }))
			left, right = own(ranking, empty, { value = 0 })
			expectOwn("no score, open", left, right, text(C.OWN_NO_SCORE), text(C.ANY_SCORE))
			left, right = own(ranking, scores, { value = 2340, gap = 541 })
			expectOwn("too few points", left, right, format(C.OWN_SCORE, { 2340 }), format(C.GAP_SCORE, { 541 }))
			left, right = own(ranking, scores, { value = 3800, rank = 2 })
			expectOwn("on the board", left, right, format(C.OWN_SCORE, { 3800 }), format(C.ON_BOARD, { 2 }))
			left, right = own(ranking, empty, { value = 3800 })
			expectOwn("about to appear", left, right, format(C.OWN_SCORE, { 3800 }), "")
		end
		left, right = own("duelsWon", full, { value = 1, gap = 9 })
		expectOwn("one win", left, right, text(C.OWN_WIN), format(C.GAP_WINS, { 9 }))
		left, right = own("duelsWon", empty, { value = 0 })
		expectOwn("no wins, open", left, right, format(C.OWN_WINS, { 0 }), format(C.GAP_WINS, { 1 }))
		left, right = own("duelsWon", unread, { value = 3 })
		expectOwn("board loading", left, right, format(C.OWN_WINS, { 3 }), "")

		-- the all-time board reads its own half of what the server sends
		local both = boardOf({ 5 })
		same("all-time loading", BoardText.rows("allTime", both, VIEWER), nil)
		both.isAllTimeLoaded = true
		both.allTime = boardOf({ 50, 40 }).weekly
		rows = BoardText.rows("allTime", both, VIEWER)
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

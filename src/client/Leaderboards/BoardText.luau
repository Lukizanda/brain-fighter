--!strict

----------------------------------------------------------------------
-- BoardText — what each row and the viewer's own line say
----------------------------------------------------------------------
-- Turns the server's numbers into what a paper shows, with no instances, so
-- every state can be tested. NoticeboardBuilder draws the result.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardConstants = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardConstants)
local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

local Config = require(script.Parent.NoticeboardConfig)

local MS_PER_TENTH = 100
local TENTHS_PER_SEC = 10
local SEC_PER_MIN = 60
-- What an open spot asks of a player who has nothing yet.
local FIRST_STEP = 1

export type PlayerRow = {
	kind: "player",
	rank: number,
	-- 1 to 3 for a medal, by rank: two players tied for 2nd both wear silver.
	medal: number?,
	userId: number,
	name: string,
	value: string,
	isViewer: boolean,
}
export type OpenRow = { kind: "open", rank: number, medal: number? }
export type Row = PlayerRow | OpenRow

export type OwnText = { left: string, right: string }

-- Which of the two boards: this week, or ever.
export type Scope = Config.Scope

local BoardText = {}

-- "1:42.3". Cut, not rounded, as a stopwatch shows it.
function BoardText.time(milliseconds: number): string
	local tenths = milliseconds // MS_PER_TENTH
	local seconds = tenths // TENTHS_PER_SEC
	return string.format("%d:%02d.%d", seconds // SEC_PER_MIN, seconds % SEC_PER_MIN, tenths % TENTHS_PER_SEC)
end

-- "6.2". Rounded up, so that shaving off what it says is always enough.
function BoardText.gapSeconds(milliseconds: number): string
	local tenths = math.ceil(milliseconds / MS_PER_TENTH)
	return string.format("%d.%d", tenths // TENTHS_PER_SEC, tenths % TENTHS_PER_SEC)
end

function BoardText.value(ranking: LeaderboardTypes.RankingId, value: number): string
	return if ranking == "fastestSolo" then BoardText.time(value) else string.format("%d", value)
end

local function medalFor(rank: number): number?
	return if Config.MEDALS[rank] then rank else nil
end

-- The server's rows, or nil while the board is loading.
local function loadedRows(scope: Scope, board: LeaderboardTypes.Board?): { LeaderboardTypes.Row }?
	if not board then
		return nil
	elseif scope == "weekly" then
		return if board.isLoaded then board.weekly else nil
	end
	return if board.isAllTimeLoaded then board.allTime else nil
end

-- Always ROW_COUNT rows, or nil while the board is loading.
function BoardText.rows(
	ranking: LeaderboardTypes.RankingId,
	scope: Scope,
	board: LeaderboardTypes.Board?,
	viewerId: number
): { Row }?
	local loaded = loadedRows(scope, board)
	if not loaded then
		return nil
	end
	local rows: { Row } = {}
	for index = 1, LeaderboardConstants.ROW_COUNT do
		local row = loaded[index]
		if row then
			rows[index] = {
				kind = "player" :: "player",
				rank = row.rank,
				medal = medalFor(row.rank),
				userId = row.userId,
				name = row.displayName,
				value = BoardText.value(ranking, row.value),
				isViewer = row.userId == viewerId,
			}
		else
			rows[index] = { kind = "open" :: "open", rank = index, medal = medalFor(index) }
		end
	end
	return rows
end

local function ownValue(ranking: LeaderboardTypes.RankingId, value: number?): string
	if ranking == "fastestSolo" then
		return if value
			then Locale.format(Config.OWN_TIME, { BoardText.time(value) })
			else Locale.text(Config.OWN_NO_TIME)
	end
	local count = value or 0
	if ranking == "differentWords" then
		return if count == 1 then Locale.text(Config.OWN_WORD) else Locale.format(Config.OWN_WORDS, { count })
	end
	return if count == 1 then Locale.text(Config.OWN_WIN) else Locale.format(Config.OWN_WINS, { count })
end

local function wayOn(
	ranking: LeaderboardTypes.RankingId,
	line: LeaderboardTypes.OwnLine,
	loaded: { LeaderboardTypes.Row }
): string
	if line.rank then
		return Locale.format(Config.ON_BOARD, { line.rank })
	end
	local last = loaded[LeaderboardConstants.ROW_COUNT]
	if ranking == "fastestSolo" then
		if line.gap then
			return Locale.format(Config.GAP_TIME, { BoardText.gapSeconds(line.gap) })
		elseif line.value then
			return "" -- about to appear in an open spot
		end
		return if last
			then Locale.format(Config.BEAT_TIME, { BoardText.time(last.value) })
			else Locale.text(Config.ANY_TIME)
	end
	local needed = line.gap or FIRST_STEP
	if not line.gap and (line.value or 0) > 0 then
		return ""
	end
	return Locale.format(if ranking == "differentWords" then Config.GAP_WORDS else Config.GAP_WINS, { needed })
end

-- The viewer's best, this week or ever, and how far it is from the board. Blank until the
-- server has answered. Saved data that never loads stays on OWN_NOT_LOADED.
function BoardText.ownLine(
	ranking: LeaderboardTypes.RankingId,
	scope: Scope,
	board: LeaderboardTypes.Board?,
	ownLines: LeaderboardTypes.OwnLines?
): OwnText
	if not ownLines then
		return { left = "", right = "" }
	end
	local line = (if scope == "weekly" then ownLines.lines else ownLines.allTimeLines)[ranking]
	if not (ownLines.isLoaded and line) then
		return { left = Locale.text(Config.OWN_NOT_LOADED), right = "" }
	end
	local loaded = loadedRows(scope, board)
	return {
		left = ownValue(ranking, line.value),
		right = if loaded then wayOn(ranking, line, loaded) else "",
	}
end

return BoardText

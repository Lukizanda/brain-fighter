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
	-- "with Ben, Cho"; nil for a row with nobody to name.
	with: string?,
	isViewer: boolean,
}
export type OpenRow = { kind: "open", rank: number, medal: number? }
export type Row = PlayerRow | OpenRow

export type OwnText = { left: string, right: string }

-- Which of the two boards: this week, or ever.
export type Scope = Config.Scope

local BoardText = {}

local function medalFor(rank: number): number?
	return if Config.MEDALS[rank] then rank else nil
end

local function withText(teammates: LeaderboardTypes.Teammates?): string?
	if not teammates then
		return nil
	end
	local names = teammates.names
	if teammates.more == 0 then
		return Locale.format(Config.WITH, { table.concat(names, ", ") })
	end
	-- Fewer names, or the count would be cut off the end of the line.
	local shown = math.min(#names, Config.WITH_MORE_NAMES)
	return Locale.format(Config.WITH_MORE, { table.concat(names, ", ", 1, shown), teammates.more + #names - shown })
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
				value = tostring(row.value),
				with = withText(row.teammates),
				isViewer = row.userId == viewerId,
			}
		else
			rows[index] = { kind = "open" :: "open", rank = index, medal = medalFor(index) }
		end
	end
	return rows
end

local function ownValue(ranking: LeaderboardTypes.RankingId, value: number): string
	if ranking == "duelsWon" then
		return if value == 1 then Locale.text(Config.OWN_WIN) else Locale.format(Config.OWN_WINS, { value })
	end
	return if value > 0 then Locale.format(Config.OWN_SCORE, { value }) else Locale.text(Config.OWN_NO_SCORE)
end

local function wayOn(
	ranking: LeaderboardTypes.RankingId,
	line: LeaderboardTypes.OwnLine,
	loaded: { LeaderboardTypes.Row }
): string
	if line.rank then
		return Locale.format(Config.ON_BOARD, { line.rank })
	elseif not line.gap and line.value > 0 then
		return "" -- about to appear in an open spot
	elseif ranking == "duelsWon" then
		return Locale.format(Config.GAP_WINS, { line.gap or FIRST_STEP })
	elseif line.value > 0 and line.gap then
		return Locale.format(Config.GAP_SCORE, { line.gap })
	end
	local last = loaded[LeaderboardConstants.ROW_COUNT]
	return if last then Locale.format(Config.BEAT_SCORE, { last.value }) else Locale.text(Config.ANY_SCORE)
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

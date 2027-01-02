--!strict

----------------------------------------------------------------------
-- NoticeboardConfig — the words, colours and sizes on the two noticeboards
----------------------------------------------------------------------
-- The timber, felt and papers are level art (tools/levelart/lobby/
-- noticeboard.luau); this is everything drawn on them. The look is option B in
-- wiki/design/leaderboards.md. Sizes are canvas pixels, PIXELS_PER_STUD to a stud.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudTheme = require(ReplicatedStorage.Shared.Hud.HudTheme)
local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)
local L = Locale.line

export type Heading = { title: Locale.Line, rule: Locale.Line }

local HEADINGS: { [LeaderboardTypes.RankingId]: Heading } = {
	soloScore = {
		title = L("board.solo_title", "Best Brain score"),
		rule = L("board.solo_rule", "Solo"),
	},
	teamScore = {
		title = L("board.team_title", "Best team score"),
		rule = L("board.team_rule", "Two or more players"),
	},
	duelsWon = {
		title = L("board.duels_title", "Most duels won"),
		rule = L("board.duels_rule", "Against real players"),
	},
}

export type Scope = "weekly" | "allTime"
export type BoardSpec = {
	scope: Scope,
	-- The model in the art that this board is drawn on.
	model: string,
	title: Locale.Line,
	-- On the right of the title.
	note: Locale.Line?,
}

local BOARDS: { BoardSpec } = {
	{
		scope = "weekly",
		model = "Board_Weekly",
		title = L("board.title", "This Week's Results"),
		note = L("board.reset", "New results start Monday"),
	},
	{ scope = "allTime", model = "Board_AllTime", title = L("board.title_all_time", "All-Time Best"), note = nil },
}

export type MedalColors = { face: Color3, edge: Color3 }

-- Dull metals, as in the trophy cabinet. Never the bright gold of a wild letter.
local MEDALS: { MedalColors } = {
	{ face = Color3.fromRGB(179, 134, 58), edge = Color3.fromRGB(125, 90, 30) },
	{ face = Color3.fromRGB(141, 149, 166), edge = Color3.fromRGB(94, 102, 120) },
	{ face = Color3.fromRGB(154, 98, 66), edge = Color3.fromRGB(107, 63, 40) },
}

return table.freeze({
	BOARDS = BOARDS,

	-- Where the art is: workspace.LobbyArt.Lobby_Noticeboard, a model for each board,
	-- parts found by name.
	ART_ROOT = "LobbyArt",
	ART_PASS = "Lobby_Noticeboard",
	FELT_PART = "Felt",
	PAPER_PART_PREFIX = "Paper_",
	ART_WAIT_SEC = 30,

	PIXELS_PER_STUD = 50,
	-- Past this the text is a smudge: not drawn.
	MAX_DISTANCE = 250,
	-- Full brightness, so ink stays readable in the hall's shade.
	LIGHT_INFLUENCE = 0,

	FONT = HudTheme.FONT.DISPLAY,
	INK = HudTheme.COLOR.INK,
	WHITE = HudTheme.COLOR.TEXT,
	RULE_TRANSPARENCY = 0.15,
	OPEN_TRANSPARENCY = 0.38,

	-- On the felt, above the papers.
	HEADER_X = 41,
	HEADER_Y = 5,
	HEADER_HEIGHT = 110,
	HEADER_TITLE_SHARE = 0.55,
	TITLE_SIZE = 84,
	NOTE_SIZE = 52,

	-- On a paper, top to bottom.
	HEADINGS = HEADINGS,
	PAD_X = 32,
	HEADING_Y = 14,
	HEADING_HEIGHT = 62,
	HEADING_SIZE = 58,
	RULE_Y = 74,
	RULE_HEIGHT = 42,
	RULE_SIZE = 38,
	ROWS_Y = 120,
	ROW_HEIGHT = 68,
	ROW_TEXT_SIZE = 50,
	RANK_WIDTH = 66,
	AVATAR_X = 78,
	AVATAR_SIZE = 58,
	AVATAR_BACK = Color3.fromRGB(201, 208, 220),
	AVATAR_IMAGE = "rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150",
	NAME_X = 150,
	VALUE_WIDTH = 170,
	-- A row that names teammates: the player's name is smaller and moves up.
	WITH = L("board.with", "with {1}"),
	WITH_MORE = L("board.with_more", "with {1} and {2:int} more"),
	WITH_MORE_NAMES = 2,
	WITH_TEXT_SIZE = 28,
	WITH_Y = 38,
	WITH_HEIGHT = 28,
	WITH_TRANSPARENCY = 0.25,
	NAME_ABOVE_TEXT_SIZE = 42,
	NAME_ABOVE_HEIGHT = 42,
	NAME_GAP = 12,
	OPEN_SPOT = L("board.open_spot", "This spot is open"),
	OPEN_X = 84,
	OPEN_TEXT_SIZE = 44,
	LOADING = L("board.loading", "Loading..."),
	LOADING_SIZE = 50,
	-- Behind the viewer's own name.
	VIEWER_ROW_COLOR = Color3.fromRGB(207, 222, 216),
	VIEWER_ROW_OVERHANG = 10,
	ROW_RADIUS = 12,

	MEDALS = MEDALS,
	MEDAL_SIZE = 46,
	MEDAL_Y = 4,
	MEDAL_RIM = 4,
	MEDAL_TEXT_SIZE = 32,
	RIBBON_SIZE = Vector2.new(15, 28),
	RIBBON_X = 9,
	RIBBON_Y = 50,
	RIBBON_TILT = 14,

	-- The viewer's own line, across the foot of the paper.
	OWN_Y = 810,
	OWN_HEIGHT = 78,
	OWN_COLOR = Color3.fromRGB(63, 96, 91),
	OWN_RADIUS = 14,
	OWN_PAD_X = 20,
	OWN_GAP = 16,
	OWN_TEXT_SIZE = 42,

	OWN_NOT_LOADED = L("board.own_not_loaded", "Your scores haven't loaded"),
	OWN_SCORE = L("board.own_score", "Your best: {1:int}"),
	OWN_NO_SCORE = L("board.own_no_score", "You: no score yet"),
	OWN_WIN = L("board.own_win", "You: 1 win"),
	OWN_WINS = L("board.own_wins", "You: {1:int} wins"),
	ON_BOARD = L("board.on_board", "On the board: #{1:int}"),
	GAP_SCORE = L("board.gap_score", "{1:int} more to get on"),
	BEAT_SCORE = L("board.beat_score", "Beat {1:int} to get on"),
	ANY_SCORE = L("board.any_score", "Any score gets on"),
	GAP_WINS = L("board.gap_wins", "Win {1:int} to get on"),
})

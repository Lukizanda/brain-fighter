--!strict

----------------------------------------------------------------------
-- ChampionConfig — the words and sizes on the trophy cabinet's three plates
----------------------------------------------------------------------
-- The rail and its blank plates are level art (tools/levelart/lobby/
-- trophy_plates.luau); this is everything drawn on them. Sizes are canvas
-- pixels, PIXELS_PER_STUD to a stud: a card is 600 by 150.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)
local L = Locale.line

local NoticeboardConfig = require(script.Parent.NoticeboardConfig)

local TITLES: { [LeaderboardTypes.RankingId]: Locale.Line } = {
	soloScore = L("cup.solo_title", "All-Time Solo Champion"),
	teamScore = L("cup.team_title", "All-Time Team Champion"),
	duelsWon = L("cup.duels_title", "All-Time Duel Champion"),
}

return table.freeze({
	-- Where the art is. `Card_1` is under the reader's left cup, and the cards take
	-- the rankings in board order (LeaderboardConstants.RANKINGS).
	ART_ROOT = NoticeboardConfig.ART_ROOT,
	ART_PASS = "Lobby_TrophyPlates",
	CARD_PART_PREFIX = "Card_",
	ART_WAIT_SEC = NoticeboardConfig.ART_WAIT_SEC,

	PIXELS_PER_STUD = 150,
	-- Past this the text is a smudge: not drawn.
	MAX_DISTANCE = 120,
	LIGHT_INFLUENCE = NoticeboardConfig.LIGHT_INFLUENCE,

	FONT = NoticeboardConfig.FONT,
	INK = NoticeboardConfig.INK,
	TITLE_TRANSPARENCY = 0.15,
	QUIET_TRANSPARENCY = 0.3,

	PAD_X = 18,
	TITLE_Y = 6,
	TITLE_HEIGHT = 56,
	TITLE_SIZE = 50,
	LINE_Y = 64,
	LINE_HEIGHT = 80,
	NAME_SIZE = 70,
	VALUE_SIZE = 56,
	VALUE_WIDTH = 215,
	-- One line tall: with room for two, scaled text breaks at the space.
	VALUE_HEIGHT = 56,
	NAME_GAP = 12,
	NOTE_SIZE = 56,

	TITLES = TITLES,
	POINTS = L("cup.points", "{1:int} points"),
	WIN = L("cup.win", "1 win"),
	WINS = L("cup.wins", "{1:int} wins"),
	EMPTY = L("cup.empty", "This cup is waiting for a name"),
	LOADING = NoticeboardConfig.LOADING,
})

--!strict

----------------------------------------------------------------------
-- ScoreboardConfig
----------------------------------------------------------------------
-- Tunable constants for the Tab-to-open scoreboard.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local ScoreboardConfig = {
	TOGGLE_KEY = Enum.KeyCode.Y,
	HEADER_HEIGHT = 22,
	ROW_HEIGHT = 34,
	-- Name, Kills, Deaths, Assists, K/D. "Asistencias" needs the room.
	COLUMN_WIDTHS = { 0.36, 0.14, 0.18, 0.20, 0.12 },
	HEADERS = {
		L("scoreboard.player", "Player"),
		L("scoreboard.kills", "Kills"),
		L("scoreboard.deaths", "Deaths"),
		L("scoreboard.assists", "Assists"),
		L("scoreboard.kd", "K/D"),
	},

	PANEL_SIZE = UDim2.fromOffset(500, 400),
	PANEL_RADIUS = HudTheme.RADIUS.LARGE,
	PADDING_Y = UDim.new(0, 12),
	PADDING_X = UDim.new(0, 14),

	TITLE_TEXT = L("scoreboard.title", "SCOREBOARD"),
	TITLE_COLOR = HudTheme.COLOR.GOLD,
	TITLE_TEXT_SIZE = HudTheme.TYPE.HEADLINE,
	TITLE_HEIGHT = 40,
	-- Between the title, the column headings and the rows.
	SECTION_GAP = 4,

	HEADER_TEXT_COLOR = HudTheme.COLOR.TEXT_ON_CARD_MUTED,
	HEADER_TEXT_SIZE = HudTheme.TYPE.CAPTION,

	ROW_GAP = UDim.new(0, 8),
	ROW_RADIUS = HudTheme.RADIUS.SMALL,
	ROW_RIM = HudTheme.STROKE.THIN,
	ROW_COLOR = HudTheme.COLOR.HIGHLIGHT,
	-- Pale gold: the local player's own row.
	ROW_LOCAL_COLOR = HudTheme.COLOR.GOLD_TOP:Lerp(HudTheme.COLOR.CARD, 0.5),
	ROW_TEXT_COLOR = HudTheme.COLOR.TEXT_ON_CARD,
	ROW_FONT = HudTheme.FONT.DISPLAY,
	ROW_NAME_TEXT_SIZE = HudTheme.TYPE.BODY,
	ROW_VALUE_TEXT_SIZE = HudTheme.TYPE.CAPTION,
	ROW_PADDING = 6,
	SCROLL_BAR_THICKNESS = 4,

	BADGE_SIZE = 22,
	BADGE_TEXT_SIZE = HudTheme.TYPE.CAPTION,
	-- Gold, silver, bronze, then everyone else.
	BADGE_COLORS = {
		HudTheme.COLOR.GOLD,
		HudTheme.COLOR.TEXT_MUTED,
		HudTheme.COLOR.GOLD_EDGE:Lerp(HudTheme.COLOR.CARD_EDGE, 0.4),
	},
	BADGE_OTHER_COLOR = HudTheme.COLOR.NEUTRAL_TOP,
	BADGE_RIM = HudTheme.STROKE.TEXT_SMALL,
	INK = HudTheme.COLOR.INK,
}

return ScoreboardConfig

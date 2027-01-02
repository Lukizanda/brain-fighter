--!strict

----------------------------------------------------------------------
-- GameStateConfig
----------------------------------------------------------------------
-- Tunable constants for the end-of-round results overlay.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

-- Footprint of the whole card, the banner that overlaps its top edge included.
local CARD_WIDTH = 450
local CARD_HEIGHT = 350

-- The card after a beaten boss (BrainScoreBuilder).
local SCORE_CARD_WIDTH = 520
local SCORE_CARD_HEIGHT = 366
local NOTE_HEIGHT = 48
local LIST_PADDING = 8

local GameStateConfig = {
	SHOW_HIDE_TWEEN_SEC = 0.3,

	CENTER_SIZE = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT),
	-- With the breakdown of the Brain score in place of the players, or with the
	-- line for somebody who has no score above them.
	SCORE_CENTER_SIZE = UDim2.fromOffset(SCORE_CARD_WIDTH, SCORE_CARD_HEIGHT),
	NOTE_CENTER_SIZE = UDim2.fromOffset(SCORE_CARD_WIDTH, CARD_HEIGHT + NOTE_HEIGHT + LIST_PADDING),
	-- Those two cards on a phone, where the HUD's own scale leaves them tiny.
	TOUCH_SCALE = 1.7,
	NOTE_HEIGHT = NOTE_HEIGHT,
	NOTE_TEXT_SIZE = HudTheme.TYPE.BODY,
	CARD_RADIUS = HudTheme.RADIUS.LARGE,
	-- From the top of the footprint down to the top of the cream card.
	CARD_TOP_OFFSET = 34,

	-- The title's banner. Title and winner-line copy live in
	-- Hud/RoundOutcomeCopy, shared with the timer strip.
	BANNER_SIZE = UDim2.fromOffset(320, 56),
	BANNER_CENTRE_Y = 36,
	BANNER_RADIUS = HudTheme.RADIUS.MEDIUM,
	BANNER_TILT_DEG = -3,
	BANNER_TEXT_INSET = 24,
	TITLE_TEXT_SIZE = HudTheme.TYPE.HEADLINE,
	TITLE_COLOR = HudTheme.COLOR.GOLD,

	-- Inside the card, under the banner.
	CONTENT_PADDING_TOP = UDim.new(0, 38),
	CONTENT_PADDING_BOTTOM = UDim.new(0, 12),
	CONTENT_PADDING_SIDE = UDim.new(0, 18),
	CONTENT_LIST_PADDING = UDim.new(0, LIST_PADDING),

	WINNER_HEIGHT = 24,
	WINNER_FONT = HudTheme.FONT.BODY,
	WINNER_COLOR = HudTheme.COLOR.TEXT_ON_CARD,
	WINNER_TEXT_SIZE = HudTheme.TYPE.BODY,

	TOP_PLAYERS_MAX_SHOWN = 5,
	TOP_PLAYERS_ROW_HEIGHT = 32,
	TOP_PLAYERS_LIST_PADDING = UDim.new(0, 8),
	-- Five rows and the four gaps between them.
	TOP_PLAYERS_HEIGHT = 192,

	ROW_RADIUS = HudTheme.RADIUS.SMALL,
	ROW_COLOR = HudTheme.COLOR.HIGHLIGHT,
	-- Pale gold: the local player's own row.
	ROW_LOCAL_COLOR = HudTheme.COLOR.GOLD_TOP:Lerp(HudTheme.COLOR.CARD, 0.5),
	ROW_PADDING = 8,
	ROW_TEXT_COLOR = HudTheme.COLOR.TEXT_ON_CARD,
	ROW_FONT = HudTheme.FONT.DISPLAY,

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

	NAME_TEXT_SIZE = HudTheme.TYPE.BODY,
	STATS_FORMAT = L("results.stats", "{1:int} K / {2:int} D / {3:int} A"),
	STATS_WIDTH = 170,
	STATS_TEXT_SIZE = HudTheme.TYPE.CAPTION,

	NEXT_ROUND_HEIGHT = 20,
	NEXT_ROUND_FONT = HudTheme.FONT.BODY_REGULAR,
	NEXT_ROUND_TEXT_COLOR = HudTheme.COLOR.TEXT_ON_CARD_MUTED,
	NEXT_ROUND_TEXT_SIZE = HudTheme.TYPE.CAPTION,

	INK = HudTheme.COLOR.INK,
	ROW_RIM = HudTheme.STROKE.THIN,
}

return GameStateConfig

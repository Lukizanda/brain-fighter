--!strict

----------------------------------------------------------------------
-- KillFeedConfig
----------------------------------------------------------------------
-- Tunable constants for the top-right kill feed strip.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local KillFeedConfig = {
	MAX_VISIBLE_ENTRIES = 5,
	ENTRY_LIFETIME = 5, -- seconds before the entry begins fading
	FADE_DURATION = 0.4,
	ENTRY_HEIGHT = 25,
	-- A shallow bevel: the entry is too small for a full one.
	ENTRY_EDGE = HudTheme.EDGE.PRESSED,
	ENTRY_PADDING = 5,
	ROW_GAP = 6,
	ROW_SIDE_PADDING = 8,

	NAME_FONT = HudTheme.FONT.DISPLAY,
	WEAPON_FONT = HudTheme.FONT.BODY,
	NAME_TEXT_SIZE = HudTheme.TYPE.CAPTION,
	WEAPON_TEXT_SIZE = HudTheme.TYPE.CAPTION,

	NEUTRAL_NAME_COLOR = HudTheme.COLOR.TEXT,
	NAME_OUTLINE = HudTheme.COLOR.INK,
	LOCAL_PLAYER_OUTLINE = HudTheme.COLOR.GOLD_EDGE,
	WEAPON_TEXT_COLOR = HudTheme.COLOR.TEXT_MUTED,
	ENVIRONMENT_LABEL = L("killfeed.environment", "Environment"),
	UNKNOWN_LABEL = L("killfeed.unknown", "Unknown"),
	SELF_ELIM_TEXT = L("killfeed.oops", "[Oops!]"),
	CAUSE_FORMAT = L("killfeed.cause", "[{1}]"),

	ENTRY_CORNER_RADIUS = HudTheme.RADIUS.SMALL,
}

return KillFeedConfig

--!strict

----------------------------------------------------------------------
-- BotDuelTipConfig
----------------------------------------------------------------------
-- Look of the tip a lost bot duel ends with. Pixel values are authored at
-- HudConstants.REFERENCE_HEIGHT, like the rest of the HUD.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local BotDuelTipConfig = {
	-- Under the round-over card.
	PANEL_SIZE = UDim2.fromOffset(620, 110),
	PANEL_POSITION = UDim2.fromScale(0.5, 0.76),
	PANEL_ANCHOR = Vector2.new(0.5, 0.5),
	CORNER_RADIUS = HudTheme.RADIUS.MEDIUM,
	PADDING = UDim.new(0, 12),

	TITLE_TEXT = L("tip.title", "TIP"),
	TITLE_HEIGHT = 26,
	TITLE_COLOR = HudTheme.COLOR.GOLD,
	TITLE_TEXT_SIZE = HudTheme.TYPE.LABEL,

	TIP_FONT = HudTheme.FONT.BODY,
	TIP_COLOR = HudTheme.COLOR.TEXT_ON_CARD,
	TIP_TEXT_SIZE = HudTheme.TYPE.LABEL,
}

return BotDuelTipConfig

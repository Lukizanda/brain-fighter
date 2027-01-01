--!strict

----------------------------------------------------------------------
-- BotDuelTipConfig
----------------------------------------------------------------------
-- Look of the tip a lost bot duel ends with. Pixel values are authored at
-- HudConstants.REFERENCE_HEIGHT, like the rest of the HUD.
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local BotDuelTipConfig = {
	-- Under the round-over card.
	PANEL_SIZE = UDim2.fromOffset(620, 110),
	PANEL_POSITION = UDim2.fromScale(0.5, 0.76),
	PANEL_ANCHOR = Vector2.new(0.5, 0.5),
	PANEL_COLOR = Color3.fromRGB(20, 24, 34),
	PANEL_TRANSPARENCY = 0.15,
	CORNER_RADIUS = UDim.new(0, 10),
	PADDING = UDim.new(0, 14),

	TITLE_TEXT = L("tip.title", "TIP"),
	TITLE_HEIGHT = 24,
	TITLE_FONT = Enum.Font.GothamBold,
	TITLE_COLOR = Color3.fromRGB(255, 205, 90),
	TITLE_TEXT_SIZE = 20,

	TIP_FONT = Enum.Font.Gotham,
	TIP_COLOR = Color3.fromRGB(240, 240, 245),
	TIP_TEXT_SIZE = 24,
}

return BotDuelTipConfig

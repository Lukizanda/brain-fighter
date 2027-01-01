--!strict

----------------------------------------------------------------------
-- PlacePromptConfig
----------------------------------------------------------------------
-- Look and words of the prompt shown while a spell is being placed. Pixel
-- values are authored at HudConstants.REFERENCE_HEIGHT.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local PlacePromptConfig = {
	READY_TEXT = L("place.ready", "Tap to place"),
	BLOCKED_TEXT = L("place.blocked", "No room here"),
	CANCEL_TEXT = "X",

	-- Between the character and the letters.
	PANEL_POSITION = UDim2.fromScale(0.5, 0.72),
	PANEL_ANCHOR = Vector2.new(0.5, 0.5),
	PANEL_SIZE = UDim2.fromOffset(400, 80),
	PANEL_RADIUS = HudTheme.RADIUS_PILL,

	TEXT_SIZE = HudTheme.TYPE.HEADLINE,
	READY_COLOR = HudTheme.COLOR.TEXT_ON_CARD,
	BLOCKED_COLOR = HudTheme.COLOR.DANGER,

	CANCEL_SIZE_PX = 80,
}

return PlacePromptConfig

--!strict

----------------------------------------------------------------------
-- PlacePromptConfig
----------------------------------------------------------------------
-- Look and words of the prompt shown while a spell is being placed. Pixel
-- values are authored at HudConstants.REFERENCE_HEIGHT.
----------------------------------------------------------------------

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
	PANEL_COLOR = Color3.fromRGB(20, 24, 34),
	PANEL_TRANSPARENCY = 0.2,

	FONT = Enum.Font.GothamBold,
	TEXT_SIZE = 34,
	READY_COLOR = Color3.fromRGB(255, 255, 255),
	BLOCKED_COLOR = Color3.fromRGB(255, 120, 120),

	CANCEL_SIZE_PX = 80,
	CANCEL_COLOR = Color3.fromRGB(70, 78, 98),
}

return PlacePromptConfig

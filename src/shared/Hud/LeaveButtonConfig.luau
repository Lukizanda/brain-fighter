--!strict

----------------------------------------------------------------------
-- LeaveButtonConfig
----------------------------------------------------------------------
-- Tunable constants for the arena's "Leave" button. Quiet on purpose: it is
-- there for a player looking for the way out, not an offer. Pixel values are
-- authored at HudConstants.REFERENCE_HEIGHT and scaled by the HUD.
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)
local L = Locale.line

local LeaveButtonConfig = {
	SIZE              = UDim2.fromOffset(110, 48),
	CORNER            = UDim.new(0, 12),
	FILL_COLOR        = Color3.fromRGB(22, 24, 30),
	FILL_TRANSPARENCY = 0.45,
	FONT              = Enum.Font.GothamMedium,
	TEXT              = L("leave.button", "Leave"),
	TEXT_SIZE         = 24,
	TEXT_COLOR        = Color3.fromRGB(214, 218, 228),
	-- Top of the TopRight stack, the slot the settings gear has in the hub.
	LAYOUT_ORDER      = -1,

	CONFIRM_TITLE     = L("leave.confirm_title", "Leave the fight?"),
	CONFIRM_STATUS    = L("leave.confirm_status", "You will go back to the lobby."),
	CONFIRM_PRIMARY   = L("leave.confirm_leave", "Leave"),
	CONFIRM_CANCEL    = L("leave.keep_fighting", "Keep fighting"),
}

return LeaveButtonConfig

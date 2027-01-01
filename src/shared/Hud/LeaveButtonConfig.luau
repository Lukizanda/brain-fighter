--!strict

----------------------------------------------------------------------
-- LeaveButtonConfig
----------------------------------------------------------------------
-- Tunable constants for the arena's Leave button, a door with an
-- arrow out of it (the user, 2027-01-02). Quiet on purpose: it is
-- there for a player looking for the way out, not an offer. Pixel values are
-- authored at HudConstants.REFERENCE_HEIGHT and scaled by the HUD.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local SettingsConfig = require(script.Parent.SettingsConfig)
local Locale = require(script.Parent.Parent.Localization.Locale)
local L = Locale.line

local LeaveButtonConfig = {
	-- The settings gear's footprint; the two share a slot.
	SIZE              = SettingsConfig.GEAR_SIZE,
	VARIANT           = "neutral" :: HudTheme.Variant,

	-- The icon, drawn from Frames so there is nothing to upload. Offsets are
	-- from the middle of the button's face.
	ICON_COLOR        = HudTheme.COLOR.TEXT,
	ICON_HOLE_COLOR   = HudTheme.COLOR.INK,
	ICON_RIM          = HudTheme.STROKE.TEXT_SMALL,
	DOOR_SIZE         = Vector2.new(18, 28),
	DOOR_OFFSET       = Vector2.new(-7, 0),
	DOOR_RADIUS       = 3,
	-- How far the dark opening sits inside the door's frame.
	DOOR_FRAME        = 4,
	ARROW_SHAFT_SIZE  = Vector2.new(18, 5),
	ARROW_SHAFT_OFFSET = Vector2.new(4, 0),
	-- The head is two bars meeting at the tip.
	ARROW_BAR_SIZE    = Vector2.new(12, 5),
	ARROW_BAR_OFFSET  = Vector2.new(10, 3),
	ARROW_BAR_ANGLE   = 45,

	-- Top of the TopRight stack, the slot the settings gear has in the hub.
	LAYOUT_ORDER      = -1,

	CONFIRM_TITLE     = L("leave.confirm_title", "Leave the fight?"),
	CONFIRM_STATUS    = L("leave.confirm_status", "You will go back to the lobby."),
	CONFIRM_PRIMARY   = L("leave.confirm_leave", "Leave"),
	CONFIRM_CANCEL    = L("leave.keep_fighting", "Keep fighting"),
}

return LeaveButtonConfig

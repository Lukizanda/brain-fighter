--!strict

----------------------------------------------------------------------
-- PortalPanelConfig
----------------------------------------------------------------------
-- Tunable constants for the portal confirm panel and the floating portal
-- sign. Pixel values are authored at HudConstants.REFERENCE_HEIGHT (1080)
-- and scaled by the HUD's UIScale at runtime.
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)
local L = Locale.line

local PortalPanelConfig = {
	----------------------------------------------------------------------
	-- Panel
	----------------------------------------------------------------------
	-- Tall enough for both text rows, both buttons, the gaps and the padding.
	-- `setNotes` adds the notes' own height.
	SIZE                = UDim2.fromOffset(520, 322),
	-- Sits below centre so it does not cover the thing you walked up to.
	POSITION            = UDim2.fromScale(0.5, 0.66),
	ANCHOR              = Vector2.new(0.5, 0.5),
	CORNER_RADIUS       = UDim.new(0, 18),
	FILL_COLOR          = Color3.fromRGB(22, 24, 30),
	FILL_TRANSPARENCY   = 0.12,
	BORDER_COLOR        = Color3.fromRGB(255, 255, 255),
	BORDER_THICKNESS    = 3,
	BORDER_TRANSPARENCY = 0.62,
	PADDING             = UDim.new(0, 22),

	TITLE_FONT          = Enum.Font.GothamBold,
	TITLE_TEXT_SIZE     = 40,
	TITLE_COLOR         = Color3.fromRGB(255, 255, 255),
	TITLE_HEIGHT        = 48,

	STATUS_FONT         = Enum.Font.Gotham,
	STATUS_TEXT_SIZE    = 26,
	STATUS_COLOR        = Color3.fromRGB(186, 192, 206),
	STATUS_HEIGHT       = 40,

	-- The short list under the status, on portals that have one.
	NOTES_FONT          = Enum.Font.GothamMedium,
	NOTES_TEXT_SIZE     = 24,
	NOTES_COLOR         = Color3.fromRGB(255, 226, 150),
	NOTES_LINE_HEIGHT   = 30,

	BUTTON_HEIGHT       = 74,
	BUTTON_GAP          = 14,
	BUTTON_CORNER       = UDim.new(0, 12),
	BUTTON_FONT         = Enum.Font.GothamBold,
	BUTTON_TEXT_SIZE    = 30,

	PRIMARY_COLOR       = Color3.fromRGB(216, 128, 52),
	PRIMARY_TEXT        = Color3.fromRGB(255, 255, 255),
	PRIMARY_LABEL       = L("portal.enter", "Enter"), -- replaced per-portal via setPrimaryText
	CANCEL_COLOR        = Color3.fromRGB(52, 56, 66),
	CANCEL_TEXT         = Color3.fromRGB(214, 218, 228),
	CANCEL_LABEL        = L("portal.not_now", "Not now"),

	-- The primary button, by what pressing it does. `PRIMARY_LABEL` above is
	-- the plain "Enter".
	PREPARING_LABEL     = L("portal.preparing", "Preparing..."),
	START_LABEL         = L("portal.start", "Start"),
	JOIN_QUEUE_LABEL    = L("portal.join_queue", "Join queue"),
	LEAVE_QUEUE_LABEL   = L("portal.leave_queue", "Leave queue"),
	BACK_TO_LOBBY_LABEL = L("portal.back_to_lobby", "Back to Lobby"),

	-- Head counts, on the sign and the panel status.
	PLAYING_OF_TEXT     = L("portal.playing_of", "{1:int}/{2:int} playing"),
	PLAYING_TEXT        = L("portal.playing", "{1:int} playing"),
	-- {1} is one of the two lines above, so both parameters are strings.
	WAITING_TEXT        = L("portal.waiting", "{1} - {2} waiting"),

	-- Top-to-bottom order inside the panel's UIListLayout.
	ORDER = {
		TITLE   = 1,
		STATUS  = 2,
		NOTES   = 3,
		PRIMARY = 4,
		CANCEL  = 5,
	},

	-- Fade in/out when the player steps on and off the pad. Short enough
	-- not to feel like a menu, long enough not to pop.
	TWEEN_SEC           = 0.16,

	----------------------------------------------------------------------
	-- Floating sign
	----------------------------------------------------------------------
	-- In studs, not pixels (2026-12-25): a pixel-sized sign stays the same
	-- size on screen however far away it is, so from the lobby spawn the
	-- three doors' signs, 42 studs apart, lay on top of each other.
	SIGN_SIZE           = UDim2.fromScale(26, 10),
	-- The same size for a sign mounted flat on a door (`SignMount`).
	MOUNTED_SIGN_SIZE_STUDS = Vector3.new(26, 10, 0.05),
	-- Text sharpness of a mounted sign.
	MOUNTED_SIGN_PIXELS_PER_STUD = 20,
	-- In the sign's own pixels, so 0.3 stud. A mounted sign's outline shrinks with
	-- distance; the default one vanished against the white doors from the spawn.
	MOUNTED_SIGN_OUTLINE_THICKNESS = 6,
	MOUNTED_SIGN_OUTLINE_COLOR = Color3.fromRGB(0, 0, 0),
	-- Studs the sign floats toward the camera from its anchor point, so a
	-- sign hung in front of a door is not buried in the door's frame.
	SIGN_TOWARD_CAMERA_STUDS = 5,
	SIGN_LABEL_SIZE     = 44,
	SIGN_COUNT_SIZE     = 28,
	SIGN_LABEL_COLOR    = Color3.fromRGB(255, 255, 255),
	SIGN_COUNT_COLOR    = Color3.fromRGB(198, 204, 218),
	-- The two rows split the sign's height; the name gets the larger share.
	SIGN_LABEL_HEIGHT_FRACTION      = 0.6,
	SIGN_COUNT_HEIGHT_FRACTION      = 0.4,
	-- Solid outlines: the signs hang against a pale sky and cream walls.
	SIGN_LABEL_STROKE_TRANSPARENCY  = 0,
	SIGN_COUNT_STROKE_TRANSPARENCY  = 0.2,
	SIGN_ORDER = {
		LABEL  = 1,
		COUNTS = 2,
	},
	-- A sign visible from across the hub but not from the next arena.
	SIGN_MAX_DISTANCE   = 220,
}

return PortalPanelConfig

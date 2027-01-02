--!strict

----------------------------------------------------------------------
-- PortalPanelConfig
----------------------------------------------------------------------
-- Tunable constants for the portal confirm panel and the floating portal
-- sign. Pixel values are authored at HudConstants.REFERENCE_HEIGHT (1080)
-- and scaled by the HUD's UIScale at runtime.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local Locale = require(script.Parent.Parent.Localization.Locale)
local L = Locale.line

local PortalPanelConfig = {
	----------------------------------------------------------------------
	-- Panel
	----------------------------------------------------------------------
	-- Tall enough for both text rows, both buttons, the gaps and the padding.
	-- `setNotes` and `setSoloText` add their rows' own height.
	SIZE                = UDim2.fromOffset(520, 322),
	-- Sits below centre so it does not cover the thing you walked up to. Held by
	-- its bottom edge: a taller card grows up, not over the spelling slots.
	POSITION            = UDim2.new(0.5, 0, 0.66, 161),
	ANCHOR              = Vector2.new(0.5, 1),
	CORNER_RADIUS       = HudTheme.RADIUS.LARGE,
	PADDING_X           = UDim.new(0, 22),
	PADDING_Y           = UDim.new(0, 16),

	TITLE_TEXT_SIZE     = HudTheme.TYPE.HEADLINE,
	TITLE_COLOR         = HudTheme.COLOR.GOLD,
	TITLE_HEIGHT        = 48,

	STATUS_FONT         = HudTheme.FONT.BODY,
	STATUS_TEXT_SIZE    = HudTheme.TYPE.LABEL,
	STATUS_COLOR        = HudTheme.COLOR.TEXT_ON_CARD_MUTED,
	STATUS_HEIGHT       = 40,

	-- The short list under the status, on portals that have one.
	NOTES_FONT          = HudTheme.FONT.BODY_REGULAR,
	NOTES_TEXT_SIZE     = HudTheme.TYPE.LABEL,
	NOTES_COLOR         = HudTheme.COLOR.TEXT_ON_CARD,
	NOTES_LINE_HEIGHT   = 30,

	BUTTON_HEIGHT       = 74,
	BUTTON_GAP          = 12,
	BUTTON_TEXT_SIZE    = HudTheme.TYPE.NUMERAL,

	-- The stripe along the card's top, in the portal's own colour once
	-- `setAccent` has said it.
	ACCENT_COLOR        = HudTheme.COLOR.GOLD,
	ACCENT_HEIGHT       = HudTheme.HIGHLIGHT_STRIP.HEIGHT,
	ACCENT_INSET        = UDim2.fromOffset(HudTheme.HIGHLIGHT_STRIP.INSET_X * 2, HudTheme.HIGHLIGHT_STRIP.INSET_Y),

	PRIMARY_LABEL       = L("portal.enter", "Enter"), -- replaced per-portal via setPrimaryText
	CANCEL_LABEL        = L("portal.not_now", "Not now"),

	-- The primary button, by what pressing it does. `PRIMARY_LABEL` above is
	-- the plain "Enter".
	PREPARING_LABEL     = L("portal.preparing", "Preparing..."),
	START_LABEL         = L("portal.start", "Start"),
	JOIN_QUEUE_LABEL    = L("portal.join_queue", "Join queue"),
	LEAVE_QUEUE_LABEL   = L("portal.leave_queue", "Leave queue"),
	BACK_TO_LOBBY_LABEL = L("portal.back_to_lobby", "Back to Lobby"),

	-- A door that offers both ways to play shows these two.
	TEAM_LABEL          = L("portal.team_up", "Team up"),
	SOLO_LABEL          = L("portal.solo", "Solo"),
	CANCEL_WAIT_LABEL   = L("portal.cancel_wait", "Cancel"),

	-- Head counts, on the sign and the panel status.
	PLAYING_OF_TEXT     = L("portal.playing_of", "{1:int}/{2:int} playing"),
	PLAYING_TEXT        = L("portal.playing", "{1:int} playing"),
	-- {1} is one of the two lines above, so both parameters are strings.
	WAITING_TEXT        = L("portal.waiting", "{1} - {2} waiting"),
	-- In their place on a team door, while somebody is ready there.
	TEAM_NEED_TEXT      = L("portal.team_need", "{1:int} ready, need {2:int} more"),
	TEAM_STARTING_TEXT  = L("portal.team_starting", "{1:int} ready, starting in {2:int}"),

	-- Top-to-bottom order inside the panel's UIListLayout.
	ORDER = {
		TITLE   = 1,
		STATUS  = 2,
		NOTES   = 3,
		PRIMARY = 4,
		SOLO    = 5,
		CANCEL  = 6,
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
	-- In the sign's own pixels, so a quarter of a stud. A mounted sign's outline
	-- shrinks with distance; a thin one vanished against the white doors from
	-- the spawn.
	MOUNTED_SIGN_OUTLINE_THICKNESS = HudTheme.STROKE.THICK,
	-- A turning sign's outline, as a share of its text size, so it does not
	-- swallow the letters from far away.
	SIGN_OUTLINE_RATIO = HudTheme.TEXT_STROKE_RATIO,
	-- Studs the sign floats toward the camera from its anchor point, so a
	-- sign hung in front of a door is not buried in the door's frame.
	SIGN_TOWARD_CAMERA_STUDS = 5,
	SIGN_LABEL_COLOR    = HudTheme.COLOR.TEXT,
	SIGN_COUNT_COLOR    = HudTheme.COLOR.TEXT_MUTED,
	-- The two rows split the sign's height; the name gets the larger share.
	SIGN_LABEL_HEIGHT_FRACTION      = 0.6,
	SIGN_COUNT_HEIGHT_FRACTION      = 0.4,
	SIGN_ORDER = {
		LABEL  = 1,
		COUNTS = 2,
	},
	-- A sign visible from across the hub but not from the next arena.
	SIGN_MAX_DISTANCE   = 220,
}

return PortalPanelConfig

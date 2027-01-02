--!strict

----------------------------------------------------------------------
-- TeamStatusConfig
----------------------------------------------------------------------
-- Look and words of the strip at the top of the hub that follows a team
-- gathering at a door. Pixel values are authored at
-- HudConstants.REFERENCE_HEIGHT, like the rest of the HUD.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local TeamStatusConfig = {
	-- Where the round timer sits in an arena; the two never show together.
	PANEL_SIZE = UDim2.fromOffset(560, 64),
	PANEL_POSITION = UDim2.new(0.5, 0, 0, 8),
	PANEL_ANCHOR = Vector2.new(0.5, 0),
	CORNER_RADIUS = HudTheme.RADIUS.MEDIUM,
	PADDING_X = 16,

	TEXT_SIZE = HudTheme.TYPE.LABEL,
	TEXT_COLOR = HudTheme.COLOR.TEXT_ON_CARD,

	CANCEL_LABEL = L("team.cancel", "Cancel"),
	CANCEL_SIZE = UDim2.fromOffset(130, 46),
	CANCEL_TEXT_SIZE = HudTheme.TYPE.LABEL,
	CANCEL_GAP = 12,

	-- To somebody who is ready. {1} is the door's name in the first two.
	NEED_MORE = L("team.need_more", "{1}: waiting for {2:int} more"),
	STARTING_IN = L("team.starting_in", "{1} starts in {2:int}"),
	DEPARTING = L("team.departing", "Here we go!"),
	-- To everybody else in the hub.
	CALL = L("team.call", "{1} wants a team for {2}!"),
	CALL_STARTING = L("team.call_starting", "{1} starts in {2:int}. Join in!"),
}

return TeamStatusConfig

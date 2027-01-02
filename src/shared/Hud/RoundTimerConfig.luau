--!strict

----------------------------------------------------------------------
-- RoundTimerConfig
----------------------------------------------------------------------
-- Tunable constants for the round state / timer scoreboard at the top of
-- the screen. Pixel values are authored at HudConstants.REFERENCE_HEIGHT
-- (1080) and scaled by the HUD's UIScale at runtime.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local SuddenDeathConfig = require(script.Parent.SuddenDeathConfig)
local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local RoundTimerConfig = {
	-- The most the scoreboard ever takes. The board itself is this wide for a
	-- line of words and CLOCK_WIDTH for the bare clock.
	CONTAINER_SIZE = UDim2.new(0, 300, 0, 50),
	CONTAINER_POSITION = UDim2.new(0.5, 0, 0, 6),
	CONTAINER_ANCHOR = Vector2.new(0.5, 0),
	CLOCK_WIDTH = 150,

	VALUE_TEXT_SIZE = HudTheme.TYPE.HEADLINE,

	WAITING_TEXT = L("round.waiting", "Waiting for players..."),
	WAITING_COLOR = HudTheme.COLOR.LED,

	COUNTDOWN_FORMAT = L("round.starting_in", "Starting in {1:int}..."),
	COUNTDOWN_SUB_TEXT = L("round.get_ready", "Get ready!"),
	COUNTDOWN_COLOR = HudTheme.COLOR.LED,

	-- Active: LED amber until the clock is short, orange, then red.
	ACTIVE_COLOR = HudTheme.COLOR.LED,
	WARN_AT_SEC = 60,
	WARN_COLOR = HudTheme.COLOR.LED_WARN,
	DANGER_AT_SEC = 30,
	DANGER_COLOR = HudTheme.COLOR.CRITICAL,

	-- In place of the clock, once it has run out.
	SUDDEN_DEATH_TEXT = SuddenDeathConfig.TITLE,
	STANDING_FORMAT = SuddenDeathConfig.STANDING,
	SUDDEN_DEATH_COLOR = HudTheme.COLOR.CRITICAL,

	POST_ROUND_COLOR = HudTheme.COLOR.HEALTH_TOP,

	-- "+N s" beside the clock when time is added.
	ADDED_FORMAT = L("round.time_added", "+{1:int} s"),
	-- From the top middle: just right of the clock board.
	ADDED_GAP = 8,
	ADDED_SIZE = UDim2.new(0, 90, 0, 50),
	ADDED_TEXT_SIZE = HudTheme.TYPE.LABEL,
	ADDED_COLOR = HudTheme.COLOR.GOLD,
	ADDED_SHOW_SEC = 3,
}

return RoundTimerConfig

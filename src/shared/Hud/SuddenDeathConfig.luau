--!strict

----------------------------------------------------------------------
-- SuddenDeathConfig
----------------------------------------------------------------------
-- The SUDDEN DEATH announcement, and the words the timer strip shares with it.
-- Pixel values are authored at HudConstants.REFERENCE_HEIGHT.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local Locale = require(script.Parent.Parent.Localization.Locale)
local VfxConfig = require(script.Parent.Parent.Vfx.VfxConfig)

local L = Locale.line

return table.freeze({
	GUI_NAME = "SuddenDeathGui",
	TITLE = L("sudden_death.title", "SUDDEN DEATH"),
	RULE = L("sudden_death.rule", "No more comebacks. Dodge the meteors!"),
	-- Of how many players; only with a team.
	STANDING = L("sudden_death.standing", "{1:int} of {2:int} still standing"),

	-- Gone before the first meteor lands (Boss/SuddenDeathConstants
	-- FIRST_METEOR_SEC and its warning).
	SHOW_SEC = 3.6,

	-- Under the timer, the boss bar and an attack warning.
	BANNER_POSITION = UDim2.fromScale(0.5, 0.385),
	BANNER_SIZE = UDim2.fromOffset(640, 148),
	BANNER_RADIUS = HudTheme.RADIUS.LARGE,
	BANNER_TILT_DEG = -2,
	TITLE_TEXT_SIZE = 72,
	TEXT_INSET = 28,
	-- The title has this share of the banner, the rule the rest.
	TITLE_SHARE = 0.66,
	RULE_LIFT = 8,
	RULE_TEXT_SIZE = HudTheme.TYPE.HEADLINE,
	-- The HUD's own scale leaves it small on a phone.
	TOUCH_SCALE = 1.35,

	SOUND_NAME = "SuddenDeathStart",
	SOUND_ID = VfxConfig.SFX.bossEntranceStart,
	SOUND_VOLUME = 0.9,
})

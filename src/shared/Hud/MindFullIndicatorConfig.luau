--!strict

----------------------------------------------------------------------
-- MindFullIndicatorConfig
----------------------------------------------------------------------
-- Default styling for the MindFull warning overlay.
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local HudTheme = require(script.Parent.HudTheme)

local MindFullIndicatorConfig = {
	WIDTH = 260,
	HEIGHT = 30, -- BossWarningConfig places its card under this
	CORNER_RADIUS = HudTheme.RADIUS.SMALL,
	TILT_DEGREES = -2,

	BACKGROUND_TRANSPARENCY = 0,

	-- {1} is the Memorize button's own word.
	TEXT = L("hud.mind_full", "MIND FULL! Press {1}"),
	FONT = HudTheme.FONT.DISPLAY,
	TEXT_SIZE = HudTheme.TYPE.BODY,
	-- A longer translation shrinks, never past this.
	TEXT_COLOR = HudTheme.COLOR.GOLD,
	TEXT_INSET_X = 8,

	TWEEN_IN  = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	TWEEN_OUT = TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
}

return MindFullIndicatorConfig

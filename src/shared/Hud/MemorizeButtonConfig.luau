--!strict

----------------------------------------------------------------------
-- MemorizeButtonConfig
----------------------------------------------------------------------
-- Default styling for the Memorize action button.
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local HudTheme = require(script.Parent.HudTheme)

local MemorizeButtonConfig = {
	WIDTH  = 280,
	HEIGHT = 88,
	CORNER_RADIUS = HudTheme.RADIUS_PILL,

	VARIANT = "primary" :: HudTheme.Variant, -- gold: the one thing to press
	TEXT_SIZE = HudTheme.TYPE.HEADLINE,

	-- Flash on the outcome: a tint over the face that fades out.
	SUCCESS_COLOR       = HudTheme.COLOR.HEALTH,
	FAILURE_COLOR       = HudTheme.COLOR.DANGER,
	FLASH_TRANSPARENCY  = 0.1,
	FLASH_DURATION      = 0.35,

	LABEL_DEFAULT = L("hud.absorb", "ABSORB"),

	-- Valid-word effects (scale breathe + pulsing stroke)
	VALID_SCALE_MAX          = 1.04,
	VALID_SCALE_TWEEN        = TweenInfo.new(0.80, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
	VALID_STROKE_NAME        = "ValidWordStroke",
	VALID_STROKE_COLOR       = HudTheme.COLOR.GOLD,
	VALID_STROKE_THICKNESS   = HudTheme.STROKE.THICK,
	-- How far the ring's frame sits outside the button: past its ink rim.
	VALID_STROKE_OUTSET      = HudTheme.STROKE.PANEL,
	VALID_STROKE_PULSE_TWEEN = TweenInfo.new(0.60, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
	-- The pulse tweens the stroke to half-faded and back; it never fully
	-- disappears, so the outline stays legible at the dim end of the cycle.
	VALID_STROKE_PULSE_TRANSPARENCY = 0.5,
}

return MemorizeButtonConfig

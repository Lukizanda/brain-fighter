--!strict

----------------------------------------------------------------------
-- HealthHeartConfig
----------------------------------------------------------------------
-- How the health heart looks (HealthHeartBuilder). Pixels are authored at
-- HudConstants.REFERENCE_HEIGHT.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)

local HealthHeartConfig = {
	-- The heart is two discs of this diameter on a square of this side, stood
	-- on its corner: about 1.71 of it wide and 1.56 tall.
	LOBE = 52,
	-- How far each layer behind the heart sticks out from it.
	RIM = HudTheme.STROKE.PANEL,
	SHIELD_RIM = 9,
	GLOW_RIM = 10,

	INK_COLOR = HudTheme.COLOR.INK,
	EMPTY_COLOR = Color3.fromRGB(58, 29, 44),
	FILL_TOP_COLOR = Color3.fromRGB(255, 139, 133),
	FILL_COLOR = HudTheme.COLOR.DANGER,
	SHIELD_TOP_COLOR = Color3.fromRGB(158, 217, 255),
	SHIELD_COLOR = HudTheme.COLOR.SHIELD,
	GLOW_COLOR = HudTheme.COLOR.CRITICAL,

	-- Health just lost stays pale for a moment, then drains too.
	LOST_COLOR = HudTheme.COLOR.CARD,
	LOST_LAG_SEC = 0.3,
	FILL_TWEEN = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),

	-- The gloss on the left lobe, in pixels from the heart's middle.
	GLOSS_SIZE = Vector2.new(20, 10),
	GLOSS_OFFSET = Vector2.new(-26, -28),
	GLOSS_ANGLE = -30,
	GLOSS_COLOR = HudTheme.COLOR.HIGHLIGHT,
	GLOSS_TRANSPARENCY = 0.35,

	NUMBER_SIZE = HudTheme.TYPE.HEADLINE,
	NUMBER_FORMAT = "%d",
	NUMBER_Y = -6, -- from the heart's middle, where it is widest

	-- Low health: it beats, and the red behind it comes and goes.
	BEAT_SCALE = 1.1,
}

return HealthHeartConfig

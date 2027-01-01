--!strict

----------------------------------------------------------------------
-- AttributeBarConfig
----------------------------------------------------------------------
-- Default styling for an AttributeBar. Per-bar config extends this
-- via table merge so individual bars can override color/size.
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local HudTheme = require(script.Parent.HudTheme)

local AttributeBarConfig = {
	-- Geometry (pixels). The bar is one navy pill: label, then the track.
	BAR_WIDTH = 360,
	BAR_HEIGHT = 38,
	TRACK_MARGIN = 8, -- between the pill's edge and the track, every side
	CORNER_RADIUS = HudTheme.RADIUS_PILL,
	TRACK_STROKE = HudTheme.STROKE.THIN,

	TRACK_COLOR = HudTheme.COLOR.HEALTH_TRACK,
	INK_COLOR = HudTheme.COLOR.INK,

	-- Delayed "damage" bar that lags behind the live value for a moment
	-- (visual cue: "you just lost X"). Fade controlled by DAMAGE_LAG_SECONDS.
	DAMAGE_BAR_COLOR = HudTheme.COLOR.CARD,
	DAMAGE_LAG_SECONDS = 0.3,

	-- The health bar's fill, by how full it is (MID_THRESHOLD, LOW_THRESHOLD).
	HEALTH_COLOR = HudTheme.COLOR.HEALTH,
	HEALTH_WARNING_COLOR = HudTheme.COLOR.WARNING,
	HEALTH_CRITICAL_COLOR = HudTheme.COLOR.CRITICAL,

	-- The fill's gradient top: a named one for health, else the fill colour
	-- lightened this far toward the highlight.
	HEALTH_TOP_COLOR = HudTheme.COLOR.HEALTH_TOP,
	FILL_TOP_LIGHTEN = 0.35,
	HIGHLIGHT_COLOR = HudTheme.COLOR.HIGHLIGHT,
	HIGHLIGHT_TRANSPARENCY = HudTheme.TRANSPARENCY.HIGHLIGHT,
	HIGHLIGHT_HEIGHT = 4,
	HIGHLIGHT_INSET_X = 8,
	HIGHLIGHT_INSET_Y = 3,

	-- Label (attribute name), left of the track
	LABEL_FONT = HudTheme.FONT.DISPLAY,
	LABEL_SIZE = HudTheme.TYPE.BODY,
	LABEL_COLOR = HudTheme.COLOR.TEXT,
	LABEL_INSET = 12, -- left offset
	LABEL_WIDTH = 84,
	LABEL_GAP = 6, -- between the label and the track

	-- Numeric readout, inside the track
	TEXT_FONT = HudTheme.FONT.DISPLAY,
	TEXT_SIZE = HudTheme.TYPE.BODY,
	TEXT_COLOR = HudTheme.COLOR.TEXT,
	NUMERIC_RIGHT_INSET = 8,
	NUMERIC_WIDTH_FRACTION = 0.5,
	NUMERIC_FORMAT = "%d",
	NUMERIC_PLACEHOLDER = "0",

	-- Shield strip: laid over the top edge of the fill, as long as the shield
	-- is worth on this bar, with its amount on the left.
	SHIELD_COLOR = HudTheme.COLOR.SHIELD,
	SHIELD_STRIP_HEIGHT = 6,
	SHIELD_TEXT_SIZE = HudTheme.TYPE.CAPTION,
	SHIELD_TEXT_LEFT_INSET = 8,
	SHIELD_NUMERIC_FORMAT = L("hud.shield", "SHIELD {1:int}"),
	-- Bar titles by `Config.name`; a name not listed is shown upper-cased.
	TITLES = {
		Health = L("hud.health", "HEALTH"),
	} :: { [string]: Locale.Line },
	-- The amount jumps to this scale when the shield grows, then settles.
	SHIELD_POP_SCALE = 1.5,
	SHIELD_POP_TWEEN = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),

	-- Fill tween
	FILL_TWEEN = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),

	-- Low-value flash (optional): pulse the fill when value crosses these thresholds
	LOW_THRESHOLD = 0.25, -- fraction below which the color shifts to critical
	MID_THRESHOLD = 0.5, -- fraction below which the color shifts to warning

	-- UI VFX tweens (Section 3.2)
	GAIN_SWEEP_TWEEN     = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	GAIN_SWEEP_FADE      = TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	GAIN_SWEEP_DELTA_MIN = 8,
	-- The sweep starts as a thin bright sliver at the left edge of the
	-- track and grows to the bar's current fill fraction.
	GAIN_SWEEP_START_WIDTH   = 2,
	GAIN_SWEEP_COLOR         = HudTheme.COLOR.HIGHLIGHT,
	GAIN_SWEEP_TRANSPARENCY  = 0.5,
	DRAIN_RIPPLE_TWEEN   = TweenInfo.new(0.30, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
	DRAIN_RIPPLE_COUNT   = 3,
	DRAIN_RIPPLE_STAGGER = 0.08,
	DRAIN_DELTA_MIN      = 10,
	-- Each ripple is a dot at the fill edge that expands and fades.
	-- CORNER_SCALE 0.5 is what makes the square frame read as a circle.
	DRAIN_RIPPLE_START_SIZE   = 8,
	DRAIN_RIPPLE_END_SIZE     = 24,
	DRAIN_RIPPLE_COLOR        = HudTheme.COLOR.HIGHLIGHT,
	DRAIN_RIPPLE_TRANSPARENCY = 0.3,
	DRAIN_RIPPLE_CORNER_SCALE = 0.5,
	CAP_GLOW_TWEEN       = TweenInfo.new(0.80, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
	CAP_STROKE_MIN       = 1,
	CAP_STROKE_MAX       = 3,
}

return AttributeBarConfig

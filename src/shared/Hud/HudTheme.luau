--!strict

----------------------------------------------------------------------
-- HudTheme
----------------------------------------------------------------------
-- The one visual vocabulary every HUD surface draws from: the type faces
-- and sizes, the colours that are not a letter colour, the radii, the
-- strokes, the bevel edge and the shared tweens. A `*Config.luau` reads
-- these; it does not declare its own grey or its own font. The letter
-- colours (red / green / blue / wild) stay in `Core/Colors` because they
-- are gameplay, not decoration.
--
-- Direction: "Toy Box" with the scoreboard accent — decided 2027-01-02,
-- wiki/design/ui-visual-direction.md. One rounded display face with an
-- ink stroke, navy bevelled panels, gold for the one thing to press,
-- cream cards, and an LED scoreboard for the round timer and duel score
-- only.
--
-- Pixel values are authored at HudConstants.REFERENCE_HEIGHT (1080) and
-- scaled by the HUD's UIScale, which also scales UIStroke thickness.
----------------------------------------------------------------------

local HudTheme = {}

-- ── Type ───────────────────────────────────────────────────────────
-- Fredoka One is a font the engine ships (`Enum.Font.FredokaOne`); the
-- boss intro and the speech bubble already render with it. Sarpanch is
-- the squared sports-display face the scoreboard digits use.
HudTheme.FONT = {
	DISPLAY = Enum.Font.FredokaOne,
	BODY = Enum.Font.GothamBold,
	BODY_REGULAR = Enum.Font.GothamMedium,
	SCOREBOARD = Enum.Font.Sarpanch,
}

-- Every face a config may name. The unit suite refuses any other.
HudTheme.ALLOWED_FONTS = {
	HudTheme.FONT.DISPLAY,
	HudTheme.FONT.BODY,
	HudTheme.FONT.BODY_REGULAR,
	HudTheme.FONT.SCOREBOARD,
} :: { Enum.Font }

-- Text sizes. CAPTION is the floor: nothing a player reads is smaller.
HudTheme.TYPE = {
	TITLE = 44,
	HEADLINE = 32,
	NUMERAL = 28,
	LABEL = 22,
	BODY = 18,
	CAPTION = 16,
}
HudTheme.MIN_TEXT_SIZE = HudTheme.TYPE.CAPTION

-- ── Colour ─────────────────────────────────────────────────────────
HudTheme.COLOR = {
	-- Every outline and every text stroke.
	INK = Color3.fromRGB(20, 33, 61),

	-- The navy panel: gradient top, body, and the bottom edge.
	PANEL_TOP = Color3.fromRGB(42, 85, 184),
	PANEL = Color3.fromRGB(29, 63, 143),
	PANEL_EDGE = Color3.fromRGB(17, 42, 102),

	-- The cream card: results, speech, tips. Text on it is INK.
	CARD_TOP = Color3.fromRGB(255, 250, 236),
	CARD = Color3.fromRGB(255, 246, 220),
	CARD_EDGE = Color3.fromRGB(201, 185, 138),

	-- Gold: the one thing to press, and the "valid" ring.
	GOLD_TOP = Color3.fromRGB(255, 224, 138),
	GOLD = Color3.fromRGB(251, 191, 36),
	GOLD_EDGE = Color3.fromRGB(185, 122, 6),

	-- Red: leave, cancel, danger.
	DANGER_TOP = Color3.fromRGB(255, 122, 122),
	DANGER = Color3.fromRGB(220, 38, 38),
	DANGER_EDGE = Color3.fromRGB(122, 14, 14),

	-- Grey-blue: secondary buttons (DASH, the gear, LOBBY).
	NEUTRAL_TOP = Color3.fromRGB(141, 151, 179),
	NEUTRAL = Color3.fromRGB(90, 101, 132),
	NEUTRAL_EDGE = Color3.fromRGB(46, 54, 80),

	-- A disabled button: flat, no edge, muted text.
	DISABLED = Color3.fromRGB(96, 100, 112),
	DISABLED_TEXT = Color3.fromRGB(190, 194, 204),

	TEXT = Color3.fromRGB(255, 255, 255),
	TEXT_MUTED = Color3.fromRGB(205, 212, 230),
	TEXT_ON_CARD = Color3.fromRGB(20, 33, 61),
	TEXT_ON_CARD_MUTED = Color3.fromRGB(58, 74, 122),

	-- Bars.
	HEALTH_TOP = Color3.fromRGB(126, 231, 135),
	HEALTH = Color3.fromRGB(34, 197, 94),
	HEALTH_TRACK = Color3.fromRGB(13, 59, 26),
	WARNING = Color3.fromRGB(250, 204, 21),
	CRITICAL = Color3.fromRGB(239, 68, 68),
	BOSS_TOP = Color3.fromRGB(255, 107, 107),
	BOSS = Color3.fromRGB(220, 38, 38),
	BOSS_TRACK = Color3.fromRGB(59, 10, 10),
	SHIELD = Color3.fromRGB(96, 190, 255),

	-- The scoreboard accent.
	LED = Color3.fromRGB(255, 176, 32),
	-- The clock's warning colour: orange, because the theme's yellow is
	-- too close to the amber digits to read as a change.
	LED_WARN = Color3.fromRGB(255, 120, 32),
	LED_DIM = Color3.fromRGB(58, 42, 16),
	LED_BOARD = Color3.fromRGB(17, 19, 24),
	LED_BEZEL = Color3.fromRGB(43, 47, 58),
	LED_CAPTION = Color3.fromRGB(207, 211, 220),

	-- An empty slot in a row (buffer tiles): see-through ink, light rim.
	SLOT = Color3.fromRGB(20, 33, 61),
	SLOT_RIM = Color3.fromRGB(255, 255, 255),

	-- The dim overlay behind a modal.
	DIM = Color3.fromRGB(0, 0, 0),
	-- The glossy highlight on a panel or a sphere.
	HIGHLIGHT = Color3.fromRGB(255, 255, 255),
}

HudTheme.TRANSPARENCY = {
	SLOT = 0.45,
	SLOT_RIM = 0.45,
	HIGHLIGHT = 0.72,
	DIM = 0.5,
	LED_GLOW = 0.55,
}

-- ── Shape ──────────────────────────────────────────────────────────
-- Three radii and the pill. Nothing else.
HudTheme.RADIUS = {
	SMALL = 12,
	MEDIUM = 18,
	LARGE = 26,
}
HudTheme.RADIUS_PILL = UDim.new(0.5, 0)

-- Outline thicknesses. TEXT is the stroke on display text; the others are
-- panel rims by weight.
HudTheme.STROKE = {
	THIN = 3,
	PANEL = 3,
	THICK = 5,
	TEXT = 4,
	TEXT_SMALL = 2,
}
-- A text stroke this fraction of the text size, between TEXT_SMALL and TEXT.
HudTheme.TEXT_STROKE_RATIO = 0.12

-- The bevel: how far the face sits above its edge, and how far it drops
-- when pressed.
HudTheme.EDGE = {
	BUTTON = 6,
	PANEL = 6,
	PRESSED = 2,
}

-- The highlight strip along a panel's top.
HudTheme.HIGHLIGHT_STRIP = {
	HEIGHT = 7,
	INSET_X = 10,
	INSET_Y = 4,
	-- Share of the width the strip takes on a pill or a circle.
	PILL_WIDTH_SCALE = 0.55,
}

-- ── Motion ─────────────────────────────────────────────────────────
HudTheme.TWEEN = {
	PRESS = TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	RELEASE = TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	POP_IN = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	FADE = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	PULSE = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
}
HudTheme.POP_IN_FROM_SCALE = 0.6

-- ── Button variants ────────────────────────────────────────────────
export type Variant = "primary" | "neutral" | "danger" | "panel" | "card"

export type VariantColors = {
	top: Color3,
	body: Color3,
	edge: Color3,
	text: Color3,
}

HudTheme.VARIANTS = {
	primary = { top = HudTheme.COLOR.GOLD_TOP, body = HudTheme.COLOR.GOLD, edge = HudTheme.COLOR.GOLD_EDGE, text = HudTheme.COLOR.TEXT },
	neutral = { top = HudTheme.COLOR.NEUTRAL_TOP, body = HudTheme.COLOR.NEUTRAL, edge = HudTheme.COLOR.NEUTRAL_EDGE, text = HudTheme.COLOR.TEXT },
	danger = { top = HudTheme.COLOR.DANGER_TOP, body = HudTheme.COLOR.DANGER, edge = HudTheme.COLOR.DANGER_EDGE, text = HudTheme.COLOR.TEXT },
	panel = { top = HudTheme.COLOR.PANEL_TOP, body = HudTheme.COLOR.PANEL, edge = HudTheme.COLOR.PANEL_EDGE, text = HudTheme.COLOR.TEXT },
	card = { top = HudTheme.COLOR.CARD_TOP, body = HudTheme.COLOR.CARD, edge = HudTheme.COLOR.CARD_EDGE, text = HudTheme.COLOR.TEXT_ON_CARD },
} :: { [string]: VariantColors }

function HudTheme.variant(name: Variant): VariantColors
	return HudTheme.VARIANTS[name]
end

-- The stroke a piece of display text of `textSize` carries.
function HudTheme.textStrokeFor(textSize: number): number
	return math.clamp(math.round(textSize * HudTheme.TEXT_STROKE_RATIO), HudTheme.STROKE.TEXT_SMALL, HudTheme.STROKE.TEXT)
end

return HudTheme

--!strict

----------------------------------------------------------------------
-- TutorialPromptConfig
----------------------------------------------------------------------
-- What the tutorial says and how its card, markers and hub arrow look.
-- Pixel values are authored at HudConstants.REFERENCE_HEIGHT.
--
-- Where the card sits: top centre, which the tutorial leaves free (no rounds,
-- so no timer and no boss bar). At MIN_SCALE on a short phone it ends in the
-- top sixth of the screen, above the letters; on a 4:3 tablet its sides stay
-- clear of the gear and the spell column. Skip hangs off its left.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local CARD_WIDTH = 760
local CARD_TOP = 12
local SKIP_GAP = 16

local TutorialPromptConfig = {
	GUI_NAME = "TutorialGui",

	-- ── Lines ─────────────────────────────────────────────────────
	-- {1} is the word to spell (the letters are English in every language)
	-- or the ABSORB button's own label.
	TAP_LETTERS = L("tutorial.tap_letters", "Tap the glowing letters to spell {1}!"),
	CLICK_LETTERS = L("tutorial.click_letters", "Click the glowing letters to spell {1}!"),
	DRAG_LETTERS = L("tutorial.drag_letters", "Drag the letters to spell {1}!"),
	RETRY = L("tutorial.retry", "Oops! Press {1} to start over"),
	ABSORB = L("tutorial.absorb", "Press {1} to turn your word into mana!"),
	CAST = L("tutorial.cast", "Hold the red circle, then let go to cast!"),
	DONE = L("tutorial.done", "Nice hit! Red hurts, green heals, blue protects."),
	DOOR = L("tutorial.door", "Go through the door!"),
	SKIP = L("tutorial.skip", "Skip"),

	-- How long the first Done line stays before the door line replaces it.
	DONE_LINE_SEC = 4,
	-- A Skip the server ignored (cooldown) can be pressed again after this.
	SKIP_RETRY_SEC = 3,

	-- ── Card ──────────────────────────────────────────────────────
	CARD_SIZE = UDim2.fromOffset(CARD_WIDTH, 120),
	CARD_ANCHOR = Vector2.new(0.5, 0),
	CARD_POSITION = UDim2.new(0.5, 0, 0, CARD_TOP),
	CARD_RADIUS = HudTheme.RADIUS.MEDIUM,
	CARD_PADDING = 18,
	TEXT_SIZE = 40,
	TEXT_COLOR = HudTheme.COLOR.TEXT_ON_CARD,

	-- ── Skip ──────────────────────────────────────────────────────
	SKIP_SIZE = UDim2.fromOffset(150, 62),
	SKIP_ANCHOR = Vector2.new(1, 0),
	SKIP_POSITION = UDim2.new(0.5, -(CARD_WIDTH / 2 + SKIP_GAP), 0, CARD_TOP),
	SKIP_VARIANT = "neutral" :: HudTheme.Variant,
	SKIP_TEXT_SIZE = HudTheme.TYPE.LABEL,

	-- ── Markers over ABSORB and the red circle ───────────────────
	-- A gold ring round the thing to press, with an ink edge outside it.
	RING_COLOR = HudTheme.COLOR.GOLD,
	RING_EDGE_COLOR = HudTheme.COLOR.INK,
	RING_THICKNESS = 8,
	RING_EDGE_THICKNESS = 12,
	RING_PADDING = 12,
	-- How far the ring breathes out, and how fast. Still with Reduced effects.
	RING_PULSE = 10,
	PULSE_HZ = 1.4,

	-- ── Glow on the next letter block ────────────────────────────
	-- The billboard is this many ball widths across; the ring takes a share of it.
	GLOW_BALL_WIDTHS = 2.2,
	GLOW_RING_SHARE = 0.72,
	GLOW_RING_PULSE_SHARE = 0.12,
	GLOW_FILL_TRANSPARENCY = 0.82,
	GLOW_MIN_THICKNESS = 4,
	-- World guis come out duller than the HUD; this brings the gold back.
	GLOW_BRIGHTNESS = 1.6,
	-- How often the next block is looked for again; a popped one comes back.
	GLOW_RESCAN_SEC = 0.1,

	-- ── Hub arrow to the Boss Fight door ─────────────────────────
	ARROW_GLYPH = "▲",
	ARROW_SIZE = UDim2.fromOffset(110, 110),
	ARROW_TEXT_SIZE = 96,
	ARROW_COLOR = HudTheme.COLOR.GOLD,
	-- Over the door while it is on screen, this far above the pad.
	ARROW_LIFT_STUDS = 9,
	-- Off screen it rides an ellipse this share of the screen from the middle,
	-- inside the stacks at the bottom and the right.
	ARROW_RING = Vector2.new(0.3, 0.3),
	-- On screen means this share of the screen in from every side.
	ARROW_SCREEN_MARGIN = 0.08,
	ARROW_BOB = 14,
}

return TutorialPromptConfig

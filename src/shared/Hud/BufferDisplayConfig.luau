--!strict

----------------------------------------------------------------------
-- BufferDisplayConfig
----------------------------------------------------------------------
-- Default styling for the BufferDisplay tile row.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)

local BufferDisplayConfig = {
	TILE_WIDTH  = 60,
	TILE_HEIGHT = 60,
	TILE_GAP    = 6,
	CAP       = 12, -- max slots (must match WordBuffer DEFAULT_CAP)
	CORNER_RADIUS = HudTheme.RADIUS.SMALL,
	-- Clear space above and below the row, so its rims and glow do not
	-- touch the button and the health bar stacked around it.
	ROW_PADDING = 8,

	-- A filled tile copies the letter block: dark ink face, a frame in the
	-- letter's colour, a short ink edge under it. The frame colour comes
	-- from `Colors.tint(color)` — the same palette the block faces and the
	-- spell menu use, so the tile a player banked is the colour of the block
	-- they popped, in whichever palette they chose (2026-09-20).
	FACE_COLOR       = HudTheme.COLOR.INK,
	RIM_COLOR        = HudTheme.COLOR.INK,
	RIM_THICKNESS    = HudTheme.STROKE.THIN,
	FRAME_THICKNESS  = HudTheme.STROKE.THICK,
	EDGE_HEIGHT      = HudTheme.EDGE.PANEL - 1,

	-- Empty-slot appearance (what `HudKit.slot` draws; restored on empty)
	EMPTY_COLOR            = HudTheme.COLOR.SLOT,
	EMPTY_TRANSPARENCY     = HudTheme.TRANSPARENCY.SLOT,
	EMPTY_RIM_COLOR        = HudTheme.COLOR.SLOT_RIM,
	EMPTY_RIM_TRANSPARENCY = HudTheme.TRANSPARENCY.SLOT_RIM,

	-- Letter text
	TEXT_FONT  = HudTheme.FONT.DISPLAY,
	TEXT_SIZE  = HudTheme.TYPE.HEADLINE,
	TEXT_COLOR = HudTheme.COLOR.TEXT,

	-- UI VFX tweens (Section 3.1)
	POP_TWEEN          = TweenInfo.new(0.10, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	POP_SCALE          = 1.20,
	PULSE_TWEEN        = TweenInfo.new(0.60, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
	PULSE_STROKE_COLOR = HudTheme.COLOR.GOLD,
	PULSE_STROKE_THICKNESS = HudTheme.STROKE.THIN,
	PULSE_STROKE_TRANSPARENCY = 0.5, -- dim end of the pulse
	MEMORIZE_FADE      = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	SHAKE_OFFSET_PX    = 4,
	SHAKE_CYCLES       = 3,
	SHAKE_DURATION_SEC = 0.18,
	REJECT_COLOR       = HudTheme.COLOR.DANGER,
	REJECT_TWEEN       = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),

	-- Valid-word glow (pulsing border stroke on filled tiles only)
	VALID_WORD_STROKE_NAME      = "ValidWordStroke",
	VALID_WORD_STROKE_COLOR     = HudTheme.COLOR.GOLD,
	VALID_WORD_STROKE_THICKNESS = HudTheme.STROKE.THIN,
	VALID_WORD_STROKE_TRANSPARENCY = 0.5, -- dim end of the pulse
	VALID_WORD_STROKE_PULSE     = TweenInfo.new(0.60, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),

	-- Interaction (Phase 4.7 drag-to-swap / tap-to-swap)
	DRAG_THRESHOLD_PX         = 8,
	GHOST_TRANSPARENCY        = 0.45,
	GHOST_ZINDEX              = 20,
	SELECTION_STROKE_NAME     = "SelectionStroke",
	SELECTION_STROKE_COLOR    = HudTheme.COLOR.HIGHLIGHT,
	SELECTION_STROKE_THICKNESS = HudTheme.STROKE.THIN,
	SNAP_FLASH_DURATION       = 0.18,
	SNAP_FLASH_COLOR          = HudTheme.COLOR.HIGHLIGHT,
	PULSE_STROKE_NAME         = "MindFullPulseStroke",
	-- VALID_WORD_STROKE_NAME is declared above under "Valid-word glow"

	-- Tile sparkle (TextLabel drift animation, no external assets)
	SPARKLE_CHAR      = "*",
	SPARKLE_COLOR     = HudTheme.COLOR.GOLD_TOP,
	SPARKLE_FONT      = HudTheme.FONT.BODY,
	SPARKLE_TEXT_SIZE = HudTheme.TYPE.LABEL,
	SPARKLE_RATE      = 8,    -- labels per second
	SPARKLE_DURATION  = 1.2,  -- seconds to drift + fade
	SPARKLE_DRIFT     = 45,   -- pixels upward
	SPARKLE_WOBBLE    = 20,   -- max horizontal drift pixels
	SPARKLE_ZINDEX    = 15,
}

return BufferDisplayConfig

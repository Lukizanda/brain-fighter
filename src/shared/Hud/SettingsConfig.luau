--!strict

----------------------------------------------------------------------
-- SettingsConfig
----------------------------------------------------------------------
-- Tunable constants for the settings panel and the gear button that
-- opens it. Pixel values are authored at HudConstants.REFERENCE_HEIGHT
-- (1080) and scaled by the HUD's UIScale at runtime.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local Locale = require(script.Parent.Parent.Localization.Locale)
local L = Locale.line

local SettingsConfig = {
	----------------------------------------------------------------------
	-- Gear button (lives in the TopRight region stack, hub only)
	----------------------------------------------------------------------
	-- Narrower than tall: the button's bottom edge is inside the height, so
	-- the face is a circle.
	GEAR_SIZE           = UDim2.fromOffset(50, 56),
	GEAR_VARIANT        = "neutral" :: HudTheme.Variant,
	-- Drawn from Frames (HudKit.iconPiece).
	GEAR_COLOR          = HudTheme.COLOR.TEXT,
	GEAR_HOLE_COLOR     = HudTheme.COLOR.INK,
	GEAR_RIM            = HudTheme.STROKE.TEXT_SMALL,
	GEAR_BARS           = 4, -- two teeth each
	GEAR_BAR_SIZE       = Vector2.new(32, 7),
	GEAR_BODY           = 24,
	GEAR_HOLE           = 10,
	-- Ahead of the kill feed (0) so it sits at the top of the stack; in the arena it is gated off anyway.
	GEAR_LAYOUT_ORDER   = -1,

	----------------------------------------------------------------------
	-- Panel
	----------------------------------------------------------------------
	SIZE                = UDim2.fromOffset(620, 546),
	POSITION            = UDim2.fromScale(0.5, 0.5),
	ANCHOR              = Vector2.new(0.5, 0.5),
	CORNER_RADIUS       = HudTheme.RADIUS.LARGE,
	VARIANT             = "card" :: HudTheme.Variant,
	PADDING             = UDim.new(0, 24),
	ROW_GAP             = 16,

	TITLE_TEXT          = L("settings.title", "Settings"),
	TITLE_FONT          = HudTheme.FONT.DISPLAY,
	TITLE_TEXT_SIZE     = HudTheme.TYPE.TITLE,
	TITLE_COLOR         = HudTheme.COLOR.TEXT_ON_CARD,
	TITLE_HEIGHT        = 48,

	-- Each row: a label on the left, a control on the right.
	ROW_HEIGHT          = 64,
	LABEL_FONT          = HudTheme.FONT.BODY,
	LABEL_TEXT_SIZE     = HudTheme.TYPE.LABEL,
	LABEL_COLOR         = HudTheme.COLOR.TEXT_ON_CARD,
	LABEL_WIDTH_SCALE   = 0.42,

	LABELS = {
		SfxVolume  = L("settings.sfx_volume", "Sound effects"),
		MusicVolume = L("settings.music_volume", "Music"),
		ReducedVfx = L("settings.reduced_effects", "Reduced effects"),
		Palette    = L("settings.letter_colours", "Letter colours"),
	},

	-- Sliders (SFX and music volume)
	SLIDER_TRACK_HEIGHT     = 16,
	SLIDER_TRACK_COLOR      = HudTheme.COLOR.CARD_EDGE,
	SLIDER_FILL_COLOR       = HudTheme.COLOR.GOLD,
	SLIDER_KNOB_SIZE        = 30,
	SLIDER_KNOB_COLOR       = HudTheme.COLOR.GOLD_TOP,
	SLIDER_RIM_COLOR        = HudTheme.COLOR.INK,
	SLIDER_RIM              = HudTheme.STROKE.THIN,
	SLIDER_VALUE_WIDTH      = 64,
	SLIDER_VALUE_FONT       = HudTheme.FONT.DISPLAY,
	SLIDER_VALUE_TEXT_SIZE  = HudTheme.TYPE.LABEL,
	SLIDER_VALUE_COLOR      = HudTheme.COLOR.TEXT_ON_CARD,
	SLIDER_VALUE_FORMAT     = "%d",

	-- Toggle (Reduced effects) and segmented choice (palette) share the
	-- option-button look; the chosen one is gold.
	OPTION_HEIGHT       = 48,
	OPTION_TEXT_SIZE    = HudTheme.TYPE.LABEL,
	OPTION_GAP          = 10,
	OPTION_WIDTH        = 160,
	OPTION_ON_VARIANT   = "primary" :: HudTheme.Variant,
	OPTION_OFF_VARIANT  = "neutral" :: HudTheme.Variant,
	TOGGLE_ON_LABEL     = L("settings.on", "On"),
	TOGGLE_OFF_LABEL    = L("settings.off", "Off"),
	TOGGLE_WIDTH        = 120,
	-- Palette choices in display order; `id` is a Colors.Palette name.
	PALETTE_OPTIONS = {
		{ id = "default",       label = L("settings.palette_default", "Default") },
		{ id = "high_contrast", label = L("settings.palette_high_contrast", "High contrast") },
	},
	-- Swatch strip under the palette buttons: the three spell colours and
	-- wild, drawn from the palette so the choice is visible before it is
	-- made anywhere else.
	SWATCH_SIZE         = 26,
	SWATCH_GAP          = 8,
	SWATCH_CORNER       = UDim.new(0, HudTheme.RADIUS.SMALL / 2),
	SWATCH_RIM_COLOR    = HudTheme.COLOR.INK,
	SWATCH_RIM          = HudTheme.STROKE.THIN,

	CLOSE_LABEL         = L("settings.done", "Done"),
	CLOSE_HEIGHT        = 60,

	-- Top-to-bottom order inside the panel's UIListLayout.
	ORDER = {
		TITLE      = 1,
		SFX        = 2,
		MUSIC      = 3,
		REDUCED    = 4,
		PALETTE    = 5,
		SWATCHES   = 6,
		CLOSE      = 7,
	},
}

return SettingsConfig

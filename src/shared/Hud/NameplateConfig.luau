--!strict

----------------------------------------------------------------------
-- NameplateConfig
----------------------------------------------------------------------
-- Tunable constants for the plate over a combatant's head: the name
-- line, the health bar under it, and the damage numbers that pop off it.
--
-- The bar carries no `current / max` text. It was unreadable at any range
-- worth reading a health bar at, and the floating damage number already
-- says what a hit was worth — which is the number a player actually wants.
-- The bar is left to do the one job it is good at from a distance: show a
-- fraction.
--
-- The plate is sized in STUDS, not pixels, so it stays proportionate to
-- the rig it belongs to at every range. A BillboardGui sized in Offset
-- holds a fixed *pixel* size however far away it is — which sounds
-- desirable and is not: from the lobby spawn, 137 studs out, a 220 px
-- plate was a banner covering a dummy the size of a thumbnail. Sized in
-- studs it shrinks with its rig, so it reads as part of the character.
--
-- Everything inside the plate is therefore in Scale too. Pixel trim
-- (a 6 px corner, a 2 px stroke) is meaningless against a canvas that is
-- only a couple of dozen units across at range, and would swallow it.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)

local NameplateConfig = {
	----------------------------------------------------------------------
	-- The plate
	----------------------------------------------------------------------
	-- Studs above the anchor part. The anchor is the rig's Head, so this
	-- is clearance over a head, not over the whole rig.
	HEIGHT_STUDS        = 2.6,
	PLATE_WIDTH_STUDS   = 5.2,

	-- The plate's height is these three stacked, in studs, and the builder
	-- adds them up — so each is independent. Change the font size without
	-- touching the bar, or open up the gap without either moving.
	--
	--   NAME_HEIGHT_STUDS   name row  <- this is the font size
	--   ROW_GAP_STUDS       breathing space
	--   BAR_HEIGHT_STUDS    the bar
	--
	-- The name label is `TextScaled`, so its glyphs grow to fill the row:
	-- the row height *is* the font size. A long name is the exception — it
	-- runs out of width first and shrinks to fit — so this is really the
	-- largest the name will be drawn, not a guarantee.
	NAME_HEIGHT_STUDS   = 0.66,
	ROW_GAP_STUDS       = 0.10,
	BAR_HEIGHT_STUDS    = 0.54,

	----------------------------------------------------------------------
	-- Name row
	----------------------------------------------------------------------
	NAME_FONT           = HudTheme.FONT.DISPLAY,
	NAME_COLOR          = HudTheme.COLOR.TEXT,

	-- The ink outline on the text and round the bar, as a share of the text
	-- size and of the bar's height: pixels would swallow the plate at range.
	OUTLINE_RATIO       = HudTheme.TEXT_STROKE_RATIO,

	----------------------------------------------------------------------
	-- Badge
	----------------------------------------------------------------------
	-- A slot for a small picture on the left of the name, standing on the
	-- bar's top edge and taller than the name so it reads across the lobby.
	-- The name neither moves nor shrinks for it: beside a name as wide as the
	-- plate, the badge hangs past the end of the bar.
	BADGE_WIDTH_STUDS   = 0.95,
	BADGE_HEIGHT_STUDS  = 1.3,
	BADGE_GAP_STUDS     = 0.14,
	-- Text size a name is measured at to find where it starts.
	NAME_MEASURE_SIZE   = 100,

	----------------------------------------------------------------------
	-- Health bar
	----------------------------------------------------------------------
	CORNER_RADIUS       = HudTheme.RADIUS_PILL,
	TRACK_COLOR         = HudTheme.COLOR.HEALTH_TRACK,

	-- The same three colours the player's own health bar uses, so a
	-- fraction reads the same on an opponent as it does on your HUD.
	FILL_COLOR          = HudTheme.COLOR.HEALTH,
	FILL_WARNING_COLOR  = HudTheme.COLOR.WARNING,
	FILL_CRITICAL_COLOR = HudTheme.COLOR.CRITICAL,
	MID_THRESHOLD       = 0.5,
	LOW_THRESHOLD       = 0.25,
	FILL_TWEEN          = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),

	-- Hide behind walls: combat reads need line of sight, the same call
	-- the old nametag made.
	ALWAYS_ON_TOP       = false,
	MAX_DISTANCE        = 200,

	----------------------------------------------------------------------
	-- Damage numbers
	----------------------------------------------------------------------
	-- One short-lived billboard per hit, rising and fading. Anchored to
	-- the same part as the plate and started just above it, so a number
	-- never launches from inside the bar.
	DAMAGE_SIZE         = UDim2.new(4.2, 0, 1.5, 0),
	DAMAGE_FONT         = HudTheme.FONT.DISPLAY,
	DAMAGE_COLOR        = HudTheme.COLOR.BOSS_TOP,
	DAMAGE_FORMAT       = "-%d",
	DAMAGE_START_OFFSET = 1.2,
	DAMAGE_RISE_STUDS   = 3.4,
	DAMAGE_TWEEN        = TweenInfo.new(0.9, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	-- Fading over the whole rise leaves the number unreadable for most of
	-- its life, so it holds opaque and then fades over the tail.
	DAMAGE_FADE_TWEEN   = TweenInfo.new(0.35, Enum.EasingStyle.Linear, Enum.EasingDirection.Out),
	DAMAGE_FADE_DELAY   = 0.55,
	-- Sideways scatter, so two hits in quick succession do not stack into
	-- one illegible number.
	DAMAGE_JITTER_STUDS = 1.1,

	----------------------------------------------------------------------
	-- Healing
	----------------------------------------------------------------------
	-- Rare on an opponent and rare on the dummy, but it exists so a heal
	-- is not silent when every other change to the bar is annotated.
	HEAL_COLOR          = HudTheme.COLOR.HEALTH_TOP,
	HEAL_FORMAT         = "+%d",
}

return NameplateConfig

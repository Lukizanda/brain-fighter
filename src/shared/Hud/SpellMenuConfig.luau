--!strict

----------------------------------------------------------------------
-- SpellMenuConfig
----------------------------------------------------------------------
-- Default styling for the three-color spell cast panel.
--
-- The panels are **circles**: mana fills outward from the centre and the
-- tier thresholds are concentric rings. Each one is drawn as a chunky toy
-- sphere (ink rim, ink bottom edge, glossy highlight) in the HudTheme
-- vocabulary. See wiki/systems/ChargeCast.md
-- § Circular panels for what that shape encodes honestly and what it
-- does not, and for the arc-gauge alternative held in reserve.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EnergyReservoirs = require(ReplicatedStorage.Shared.EnergyReservoirs)
local HudTheme = require(ReplicatedStorage.Shared.Hud.HudTheme)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

local L = Locale.line

local PANEL_DIAMETER = 150

-- The sphere inside a panel's square: the footprint less the ink rim on
-- both sides and the bottom edge below.
local BODY_DIAMETER = PANEL_DIAMETER - HudTheme.STROKE.THICK * 2 - HudTheme.EDGE.BUTTON

local SpellMenuConfig = {
	-- DashButtonConfig.SIZE reads this: the DASH circle sits under these in
	-- the BottomRight column and a different diameter reads as a mistake.
	--
	-- The column has to fit a short phone, where HudConstants.MIN_SCALE
	-- leaves about 950 reference px: three of these, DASH, the gaps and the
	-- 260 px lift over the native jump button. At 180 the top circle ran off
	-- the screen and over the Leave button (the user, on a phone, 2027-01-02).
	PANEL_DIAMETER = PANEL_DIAMETER,
	BODY_DIAMETER  = BODY_DIAMETER,
	BUTTON_GAP     = 10,
	-- Every layer in a panel is a circle: a square Frame carrying this
	-- corner radius. One constant, so the whole stack reverts to a rounded
	-- rectangle with a single edit if the circles do not work out.
	PANEL_CORNER_RADIUS = HudTheme.RADIUS_PILL,

	-- The toy-box shell: an ink rim round the disc, and a second ink circle
	-- dropped below it for the bottom edge.
	RIM_COLOR      = HudTheme.COLOR.INK,
	RIM_THICKNESS  = HudTheme.STROKE.THICK,
	EDGE_HEIGHT    = HudTheme.EDGE.BUTTON,

	-- The glossy spot near the top-left, over the fill. Position, size and
	-- rotation are relative to the disc.
	SHINE_COLOR        = HudTheme.COLOR.HIGHLIGHT,
	SHINE_TRANSPARENCY = HudTheme.TRANSPARENCY.HIGHLIGHT,
	SHINE_POSITION     = UDim2.fromScale(0.28, 0.22),
	SHINE_SIZE         = UDim2.fromScale(0.28, 0.14),
	SHINE_ROTATION     = -35,

	-- The disc *colour* is not authored here: it is `Colors.tint(color)`
	-- darkened by DISC_TINT_DARKEN, so the menu follows the same palette as
	-- the blocks and the buffer tiles and a palette switch repaints it live.
	-- How far the palette tint is pulled toward black for the disc base.
	-- The old literals (180,55,55 etc.) sat about this far below the block
	-- tints; keeping the ratio keeps the menu reading as the darker cousin.
	DISC_TINT_DARKEN = 0.18,
	DISC_DARKEN_TOWARD = HudTheme.COLOR.DIM,
	-- Lightening applied to the base to get the "lit" (castable) colour.
	LIT_LIGHTEN = 55,

	-- Fill: dim base layer (always-visible "empty" disc) and the animated
	-- disc that grows out of the centre.
	--
	-- The base sits over the solid ink of the sphere, so its transparency is
	-- how dark the empty part reads. It carries a second value for the
	-- below-T1 state, so a panel that cannot cast *recedes* into the ink as
	-- well as draining to grey.
	--
	-- Deliberately the dead value that moves rather than the live one.
	-- Making castable panels more opaque would brighten all three at once
	-- on a full reservoir, which is exactly when the HUD is already at its
	-- loudest; pushing the dead ones back costs nothing at that moment and
	-- pays out when only one colour is live.
	FILL_BASE_TRANSPARENCY      = 0.35,
	FILL_BASE_TRANSPARENCY_DEAD = 0.55,
	FILL_TWEEN = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	FILL_MAX   = EnergyReservoirs.CAP_PER_COLOR,

	-- How mana maps to the disc's diameter: fraction = (mana / CAP) ^ N.
	--
	--   N = 1    diameter tracks mana. The tier rings land at 8 / 17 / 33 /
	--            67% of the panel — exactly where the old bar's notches sat
	--            — so the 5/10/20/40 cost curve reads unchanged: the first
	--            three tiers are bunched near the middle and whip past,
	--            while T4 is a long way out. Because area grows as the
	--            square, the disc looks emptier than the numeral says.
	--   N = 0.5  area tracks mana. The disc leaps out of the centre on the
	--            first few points and then crawls, and the rings space out
	--            almost evenly — which flatters the cost curve by hiding
	--            that T4 costs double T3.
	--
	-- One lever with two call sites behind it (the fill disc and every ring
	-- that has to line up with it), because which of these reads better is
	-- a feel question and the answer is expected to move.
	FILL_RADIUS_EXPONENT = 1,

	-- The disc's shading ramp, as a *multiplier* over its BackgroundColor3
	-- rather than as two absolute colours.
	--
	-- It used to be a ColorSequence of the panel's own hue, which meant the
	-- colour lived in two places at once (BackgroundColor3 and the
	-- gradient, multiplied together). That made the below-T1 desaturation
	-- below impossible to express as a tween, because TweenService cannot
	-- tween a ColorSequence. With the gradient reduced to a neutral ramp,
	-- BackgroundColor3 carries all the hue and one tween drains it. On a
	-- disc the top-lit ramp also does the work of making it read as a
	-- sphere rather than a flat coin.
	FILL_GRADIENT_BOTTOM_TINT = HudTheme.COLOR.HIGHLIGHT:Lerp(HudTheme.COLOR.INK, 0.4),
	FILL_GRADIENT_TOP_TINT    = HudTheme.COLOR.HIGHLIGHT,
	-- 270 puts keypoint 0 at the bottom (darkened) and keypoint 1 at the
	-- top (untouched), which is the direction the tints above assume.
	FILL_GRADIENT_ROTATION    = 270,

	-- ── Text ──────────────────────────────────────────────────────────
	-- Display face with the ink stroke (HudKit.styleText).
	TEXT_COLOR = HudTheme.COLOR.TEXT,

	-- The spell's name, in the top half of the disc: two lines for a long one,
	-- and it shrinks to fit.
	LABEL_SIZE     = 26, -- over TYPE.LABEL: on a phone that left a name 8 px tall
	LABEL_HEIGHT   = 46,
	LABEL_WIDTH    = 0.84, -- share of the disc, about the chord at that height
	LABEL_Y        = 0.32, -- centre, as a share of the disc

	-- Persistent mana numeral ("35/60"), under the name. A hold
	-- has to show what it is about to spend while the player decides, and it
	-- counts down live against the reserve band as the charge climbs.
	NUMERAL_SIZE   = HudTheme.TYPE.NUMERAL,
	NUMERAL_HEIGHT = 30,
	NUMERAL_Y      = 0.65, -- centre, as a share of the disc
	NUMERAL_COLOR  = HudTheme.COLOR.TEXT,
	NUMERAL_DIM_COLOR = HudTheme.COLOR.DISABLED_TEXT,
	-- The reserved portion, shown while a charge is held. Matches
	-- CHARGE_RESERVE_COLOR so the number and the band read as one thing.
	NUMERAL_RESERVED_COLOR = HudTheme.COLOR.GOLD_TOP,
	NUMERAL_FORMAT = "%d/%d", -- spendable over FILL_MAX

	-- ── Tier rings ────────────────────────────────────────────────────
	-- Concentric rings at each TIER_COSTS threshold, drawn as a UIStroke on
	-- a circular Frame so the ring traces the corner radius exactly. The
	-- fill was continuous and therefore unreadable: memorizing CAT (5 red)
	-- moves a 0–60 fill by 8%, a barely visible nudge for what is actually
	-- a whole T1 cast. The ring it crosses is the event.
	--
	-- Heavier than the flat bar's notches, because a full-width horizontal
	-- line put a lot of ink on screen and the T1 ring — 8% of the panel
	-- across — puts down a small fraction of that. Weight is how it stays
	-- legible at MIN_SCALE.
	-- Dark rather than white, which is what the bar's notches were: a white
	-- line reads fine over a dim bar, but these rings spend most of their
	-- life sitting *on top of* a lit fill disc, where white on bright is
	-- almost nothing. A dark ring reads as a groove against both the fill
	-- and the empty base, and it is what makes the panel look turned rather
	-- than drawn.
	NOTCH_COLOR         = HudTheme.COLOR.INK,
	NOTCH_THICKNESS     = HudTheme.STROKE.THIN,
	NOTCH_TRANSPARENCY  = 0.45,
	-- The ring for the tier a held charge has currently reached, which
	-- inverts to white — the one moment it should be the brightest thing on
	-- the panel rather than the darkest.
	NOTCH_ACTIVE_COLOR        = HudTheme.COLOR.TEXT,
	NOTCH_ACTIVE_TRANSPARENCY = 0,
	NOTCH_THICKNESS_ACTIVE    = HudTheme.STROKE.THICK,
	NOTCH_TWEEN         = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),

	-- ── Below-T1 treatment ────────────────────────────────────────────
	-- A panel that cannot cast anything is drained toward grey, so
	-- "castable" is a state you can see across the whole HUD at a glance
	-- rather than a spell name you have to read. Snaps to full colour on
	-- the frame T1 becomes affordable, alongside the afford bounce.
	DESATURATED_GREY  = HudTheme.COLOR.DISABLED,
	-- 0 = untouched, 1 = fully grey.
	DESATURATED_BLEND = 0.72,
	DESATURATED_TWEEN = TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),

	-- ── Hold-to-charge ────────────────────────────────────────────────
	-- The annulus eaten out of the *outer* edge of the fill while a charge
	-- is held: the mana this release is about to spend. Nothing is drained
	-- until release (see wiki/systems/ChargeCast.md § Reserve, spend on
	-- release), so cancelling snaps the band away and costs nothing.
	--
	-- Built as a stroke on a circle sized to the post-spend radius, thick
	-- enough to reach the pre-spend radius — so the band always hugs the
	-- fill edge and eats inward, the radial reading of the band that used
	-- to sit at the top of the bar.
	CHARGE_RESERVE_COLOR        = HudTheme.COLOR.GOLD_TOP,
	CHARGE_RESERVE_TRANSPARENCY = 0.25,
	-- A UIStroke on a zero-size Frame does not render, and a T4 release
	-- spends the entire reservoir — so the inner edge is floored just off
	-- zero and the band survives its own extreme case.
	CHARGE_RESERVE_MIN_INNER_SCALE = 0.02,
	CHARGE_RESERVE_TWEEN        = TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	-- Snapping back on cancel is deliberately faster than growing: the
	-- refund should feel like nothing happened, not like an animation.
	CHARGE_RELEASE_TWEEN        = TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),

	-- At the affordability ceiling the panel pulses instead of climbing —
	-- "this is as big as it gets", with no text.
	--
	-- A halo around the rim rather than a wash over the whole panel: the
	-- wash competed with the fill disc for the same pixels, and a ring
	-- outside the largest possible fill competes with nothing. It is also
	-- its own instance rather than a UIScale pulse, because
	-- playAffordBounce already owns the panel's UIScale and two systems
	-- tweening one property is the fight concepts/SingleOwnership exists to
	-- stop.
	CHARGE_CEILING_PULSE_COLOR = HudTheme.COLOR.HIGHLIGHT,
	CHARGE_CEILING_RING_THICKNESS = HudTheme.STROKE.THICK + HudTheme.STROKE.THIN,
	CHARGE_CEILING_PULSE_MIN   = 0.75,
	CHARGE_CEILING_PULSE_MAX   = 0.15,
	CHARGE_CEILING_PULSE_TWEEN = TweenInfo.new(
		0.42,
		Enum.EasingStyle.Sine,
		Enum.EasingDirection.InOut,
		-1,
		true
	),

	-- ── Let go to cancel ──────────────────────────────────────────────
	-- A held charge casts while the pointer is near its button and cancels
	-- for free beyond that (SpellPressRules.isArmed). Both are multiples of
	-- the button's radius, so they shrink with it on a phone.
	--
	-- Leaving is the wider of the two: an accidental cancel costs the player
	-- a whole charge. It stops short of the next button's centre (2.11 radii
	-- away), so sliding onto a neighbour always cancels.
	CANCEL_RADIUS_SCALE = 1.6,
	-- Coming back needs a clear return, so a thumb on the edge cannot flicker.
	REARM_RADIUS_SCALE = 1.35,
	-- Shown over the drained disc, in place of the numeral, while letting go
	-- would cancel.
	CANCEL_MARK        = "X",
	CANCEL_MARK_SIZE   = 72,
	CANCEL_MARK_HEIGHT = 72,
	CANCEL_MARK_Y      = 0.32, -- centre, as a share of the disc
	CANCEL_LABEL        = L("spell_menu.cancel", "LET GO\nTO CANCEL"),
	CANCEL_LABEL_SIZE   = HudTheme.TYPE.LABEL,
	CANCEL_LABEL_HEIGHT = 56,
	CANCEL_LABEL_Y      = 0.68,
	-- Quick both ways: the player is deciding on it.
	CANCEL_TWEEN = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),

	-- ── Ready ring ────────────────────────────────────────────────────
	-- A panel that can afford at least T1 wears a gold ring just outside
	-- its ink rim, over a soft bloom in the panel's own hue inside it. The
	-- desaturation above says "this one is dead"; this says "this one is
	-- loaded, press it". Both breathe on one tween each, in phase.
	--
	-- The ring's thickness is what it adds outside the rim: thin, so a lit
	-- panel stays inside BUTTON_GAP.
	--
	-- Deliberately slow. The ceiling pulse below is 0.42s and means "act
	-- now, this is as big as it gets"; at ~1.2s this one is an idle
	-- heartbeat that should never compete with it for attention. The two
	-- never show together — the ring is suppressed for whichever colour is
	-- being pressed.
	READY_RING_COLOR           = HudTheme.COLOR.GOLD,
	READY_RING_THICKNESS       = HudTheme.STROKE.THIN,
	READY_RING_DIM             = 0.35,
	READY_RING_BRIGHT          = 0,
	READY_BLOOM_LIGHTEN        = 70,
	READY_BLOOM_THICKNESS      = HudTheme.STROKE.THICK * 2,
	READY_BLOOM_DIM            = 1,
	READY_BLOOM_BRIGHT         = 0.72,
	READY_GLOW_TWEEN = TweenInfo.new(
		1.2,
		Enum.EasingStyle.Sine,
		Enum.EasingDirection.InOut,
		-1,
		true
	),

	-- ── Ready motes ───────────────────────────────────────────────────
	-- Sparks orbiting just inside the rim while the panel can cast. The
	-- halo alone is a static shape that the eye stops seeing; motion is
	-- what survives peripheral vision, and the cast panels live in the
	-- corner of the screen where that is the only vision they get.
	--
	-- **Not a ParticleEmitter** — that is a 3D instance and does not exist
	-- in a ScreenGui. These are plain circular Frames on a transparent ring
	-- whose *Rotation* is tweened, so the orbit costs one tween per panel
	-- and no per-frame code. Being circles already, the panels made this
	-- the cheap option; on the old rectangles it would have needed a
	-- Heartbeat and a path.
	READY_MOTE_COUNT   = 6,
	READY_MOTE_SIZE    = 6,
	-- Sizes and twinkle periods are jittered per mote so the ring reads as
	-- six sparks rather than one rotating cog. Without it, three panels
	-- lit by the same Memorize twinkle in lockstep, which looks mechanical.
	READY_MOTE_SIZE_JITTER = 2,
	-- Share of the disc's diameter, from its centre: just inside the rim.
	READY_MOTE_RADIUS  = 0.46,
	-- Lit well past the halo: a spark reads as a spark by being near-white
	-- at its core, and only keeps the panel's hue at the edges.
	READY_MOTE_LIGHTEN = 130,
	READY_MOTE_DIM     = 0.85,
	READY_MOTE_BRIGHT  = 0.1,
	READY_MOTE_ORBIT_SECONDS   = 6,
	READY_MOTE_TWINKLE_SECONDS = 0.9,
	READY_MOTE_TWINKLE_JITTER  = 0.35,
	-- Linear and non-reversing: 360° is the same picture as 0°, so the
	-- repeat is seamless and an eased orbit would visibly stall at the loop.
	READY_MOTE_ORBIT_TWEEN_STYLE = Enum.EasingStyle.Linear,

	-- UI VFX tweens
	AFFORD_BOUNCE_TWEEN = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	AFFORD_BOUNCE_SCALE = 1.08,
	FIRED_FLASH_TWEEN   = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	FIRED_FLASH_COLOR   = HudTheme.COLOR.HIGHLIGHT,
	FIRED_DIM_TWEEN     = TweenInfo.new(0.40, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	-- How far the fill dips on release before recovering to the state's
	-- own transparency. A dip, not a fade — the panel must stay readable.
	FIRED_DIM_TRANSPARENCY = 0.05,
}

return SpellMenuConfig

--!strict

----------------------------------------------------------------------
-- SpellMenuBuilder
----------------------------------------------------------------------
-- Three circular spell cast panels (red / green / blue). Mana fills each
-- one outward from the centre; the four tier thresholds are concentric
-- rings; a persistent numeral sits in the middle.
--
-- **The gesture is press → hold → release** (Phase 5.8, hold-to-charge;
-- see wiki/systems/ChargeCast.md). Press a panel and the charge starts at
-- T1; keeping it down climbs through the tiers you can afford; release
-- fires whatever you reached. Release away from the panel cancels for free,
-- and the panel says so while the pointer is out there (SpellPressRules).
-- This replaces the tap-fires-highest-affordable button, which gave the
-- player no way to pick a tier at all.
--
-- Nothing is drained while the charge is held — the reserve band and the
-- counting-down numeral are a *promise*, not a debit. CastAction drains
-- exactly one tier cost on release, so cancelling costs nothing and there
-- is no refund path to get wrong.
--
-- The panels were vertical bars until the circles landed. Two things came
-- with the shape: a bar reads as a *meter* — status you watch — where a
-- disc in a column of round buttons reads as something you press and keep
-- pressing, which is what the gesture actually is; and the disc echoes
-- the charge orb that rises over the caster's head while it climbs.
-- What the shape gives up is honest magnitude: see
-- SpellMenuConfig.FILL_RADIUS_EXPONENT.
--
-- Panel layers (back to front) — every one is a circle:
--   Edge          — ink circle dropped below the sphere: its bottom edge
--   ReadyGlow     — gold ring outside the rim while the panel can cast
--   Body          — the solid sphere and its ink rim; holds the rest:
--     FillBase      — always-visible dim disc (the "empty" container look)
--     FillDisc      — solid colour + top-lit ramp, diameter = energy fraction
--     Shine         — glossy spot near the top-left
--     ChargeReserve — annulus at the fill's outer edge: what release spends
--     Ring_tN       — ring at TIER_COSTS[n] / FILL_MAX
--     ReadyBloom    — soft hue halo inside the rim, with the gold ring
--     ReadyMotes    — sparks orbiting inside the rim on the same lifecycle
--     CeilingPulse  — rim halo that breathes at the affordability ceiling
--     SpellName / Numeral — text overlays
--     CancelMark / CancelLabel — in their place while release cancels
--   TextButton    — press detection (highest ZIndex in the panel)
--
-- No ClipsDescendants anywhere, deliberately: it clips to the *rectangle*
-- and ignores UICorner, so it could not have masked a disc even if the
-- layers needed masking. They do not — each one is sized to its own
-- radius.
--
-- Returned handle:
--   .gui                 Frame to register with HudLayoutManager
--   .chargeStarted       RBXScriptSignal<color>
--   .chargeTierChanged   RBXScriptSignal<color, tier>
--   .chargeProgress      RBXScriptSignal<color, tier, alpha>
--   .castRequested       RBXScriptSignal<color, tier>
--   .chargeArmedChanged  RBXScriptSignal<color, armed> — would release cast?
--   .chargeCancelled     RBXScriptSignal<color>
--   :setReservoirs(snap)                refresh fill, rings, numeral
--   :setChargeAffordability(color, max) where the charge ceiling sits
--   :playAffordBounce(color) / :playFiredFlash(color)
--   :destroy()
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")

local HudKit        = require(ReplicatedStorage.Shared.Hud.HudKit)
local Defaults      = require(ReplicatedStorage.Shared.Hud.SpellMenuConfig)
local Locale        = require(ReplicatedStorage.Shared.Localization.Locale)
local SpellPressRules = require(ReplicatedStorage.Shared.Hud.SpellPressRules)
local Colors        = require(ReplicatedStorage.Shared.Core.Colors)

local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)

export type Snapshot = { red: number, green: number, blue: number }

export type Handle = {
	gui: Frame,
	chargeStarted: RBXScriptSignal,
	chargeTierChanged: RBXScriptSignal,
	chargeProgress: RBXScriptSignal,
	castRequested: RBXScriptSignal,
	chargeArmedChanged: RBXScriptSignal,
	chargeCancelled: RBXScriptSignal,
	setReservoirs: (self: Handle, snapshot: Snapshot) -> (),
	-- Drops the press in progress, as letting go outside the panel does.
	cancelPress: (self: Handle) -> (),
	setChargeAffordability: (self: Handle, color: string, maxTier: number) -> (),
	repaint: (self: Handle) -> (),
	playAffordBounce: (self: Handle, color: string) -> (),
	playFiredFlash: (self: Handle, color: string) -> (),
	destroy: (self: Handle) -> (),
}

type TierRing = { frame: Frame, stroke: UIStroke, frac: number }

-- Everything that says "this panel can cast": the ring, the bloom and
-- the orbiting motes. Kept together because they are only ever raised and
-- lowered as one thing.
--
-- Each mote carries its own TweenInfo rather than sharing one, because
-- the per-mote period jitter is what stops the ring reading as a cog.
-- Built once, since the jitter should be stable for the panel's lifetime
-- and not reroll every time the reservoir crosses T1.
type ReadyMote = { frame: Frame, twinkle: TweenInfo }

type ReadyGlow = {
	glow: Frame,
	glowStroke: UIStroke,
	bloom: Frame,
	bloomStroke: UIStroke,
	moteRing: Frame,
	moteSpin: TweenInfo,
	-- Signed target rotation: TweenInfo carries duration, not destination,
	-- so the spin *direction* has to live beside it.
	spinTo: number,
	motes: { ReadyMote },
}

local COLOR_ORDER: { string } = Colors.SPELL_COLORS :: any

-- A full orbit. Named because it is a rotation *target*, not a count —
-- the mote ring tweens to ±this and repeats, and 360° being the same
-- picture as 0° is what makes the loop seamless.
local FULL_TURN_DEGREES = 360

-- ZIndex ladder, written down because it has to hold under BOTH
-- ZIndexBehavior settings: Sibling (children compare within a parent) and
-- the legacy Global (every number compares against every other). The
-- values are chosen so the intended stacking survives either reading.
local Z_EDGE         = 1
local Z_READY_RING   = 2
local Z_BODY         = 3
local Z_FILL_BASE    = 4
local Z_FILL_DISC    = 5
local Z_SHINE        = 6
local Z_RESERVE      = 7
local Z_RING         = 8
local Z_BLOOM        = 9
local Z_MOTE         = 10
local Z_CEILING      = 11
local Z_TEXT         = 13
local Z_BUTTON       = 15

local function lightenColor(c: Color3, amount: number): Color3
	return Color3.fromRGB(
		math.clamp(math.round(c.R * 255 + amount), 0, 255),
		math.clamp(math.round(c.G * 255 + amount), 0, 255),
		math.clamp(math.round(c.B * 255 + amount), 0, 255)
	)
end

-- Every layer is a square Frame turned into a circle by the same corner
-- radius, anchored at its own centre so it grows symmetrically.
local function makeCircle(name: string, zIndex: number, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.BorderSizePixel = 0
	frame.ZIndex = zIndex

	local corner = Instance.new("UICorner")
	corner.CornerRadius = Defaults.PANEL_CORNER_RADIUS
	corner.Parent = frame

	frame.Parent = parent
	return frame
end

-- A ring is a circle with no fill and a UIStroke — the stroke traces the
-- corner radius, which is the cheapest true annulus the engine offers.
local function makeRing(
	name: string,
	color: Color3,
	thickness: number,
	transparency: number,
	zIndex: number,
	parent: Instance
): (Frame, UIStroke)
	local frame = makeCircle(name, zIndex, parent)
	frame.BackgroundTransparency = 1

	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame

	return frame, stroke
end

-- A UIStroke grows *outward* from its frame's bounds, so a ring meant to
-- sit centred on a radius has to be inset by its own thickness.
local function ringSize(frac: number, thickness: number): UDim2
	return UDim2.new(frac, -thickness, frac, -thickness)
end

local SpellMenuBuilder = {}

function SpellMenuBuilder.build(): Handle
	local container = Instance.new("Frame")
	container.Name = "SpellMenu"
	container.Size = UDim2.new(0, Defaults.PANEL_DIAMETER, 0, 0)
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, Defaults.BUTTON_GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = container

	local chargeStartedEvent   = Instance.new("BindableEvent")
	local chargeTierEvent      = Instance.new("BindableEvent")
	local chargeProgressEvent  = Instance.new("BindableEvent")
	local castEvent            = Instance.new("BindableEvent")
	local chargeArmedEvent     = Instance.new("BindableEvent")
	local chargeCancelledEvent = Instance.new("BindableEvent")
	chargeStartedEvent.Name   = "SpellMenuChargeStarted"
	chargeTierEvent.Name      = "SpellMenuChargeTierChanged"
	chargeProgressEvent.Name  = "SpellMenuChargeProgress"
	castEvent.Name            = "SpellMenuCast"
	chargeArmedEvent.Name     = "SpellMenuChargeArmedChanged"
	chargeCancelledEvent.Name = "SpellMenuChargeCancelled"

	local panels: { [string]: Frame }             = {}
	local fillBases: { [string]: Frame }          = {}
	local fillDiscs: { [string]: Frame }          = {}
	local reserveBands: { [string]: Frame }       = {}
	local reserveStrokes: { [string]: UIStroke }  = {}
	local ceilingRings: { [string]: Frame }       = {}
	local ceilingStrokes: { [string]: UIStroke }  = {}
	local readyGlows: { [string]: ReadyGlow }     = {}
	local rings: { [string]: { TierRing } }       = {}
	local numerals: { [string]: TextLabel }       = {}
	local spellNames: { [string]: TextLabel }     = {}
	local bodies: { [string]: Frame }             = {}
	local cancelTexts: { [string]: { TextLabel } } = {}

	local currentEnergy: { [string]: number } = { red = 0, green = 0, blue = 0 }
	-- Highest tier this reservoir can pay for right now. 0 = below T1.
	local chargeCeiling: { [string]: number } = { red = 0, green = 0, blue = 0 }

	-- Mana → the fill disc's diameter as a fraction of the panel. Every
	-- layer that has to line up with the fill edge — both tier rings and
	-- both edges of the reserve band — goes through here, so
	-- FILL_RADIUS_EXPONENT stays one lever instead of four call sites that
	-- have to agree with each other.
	local function radiusFractionFor(mana: number): number
		local frac = math.clamp(mana / Defaults.FILL_MAX, 0, 1)
		return frac ^ Defaults.FILL_RADIUS_EXPONENT
	end

	-- The two halves of "saturate at castable". A panel holding less than a
	-- T1 cast is drained toward grey; the moment T1 becomes affordable it
	-- snaps back to full colour. Both read litColors, which the build loop
	-- below fills in, so these must not be called before it runs.
	-- Disc colours come off the active palette at the moment they are
	-- asked for, so `repaint` after a palette switch needs no cache.
	local function bgFor(color: string): Color3
		return Colors.tint(color):Lerp(Defaults.DISC_DARKEN_TOWARD, Defaults.DISC_TINT_DARKEN)
	end

	local function litFor(color: string): Color3
		return lightenColor(bgFor(color), Defaults.LIT_LIGHTEN)
	end

	local function discColorFor(color: string, canCast: boolean): Color3
		local lit = litFor(color)
		return if canCast then lit else lit:Lerp(Defaults.DESATURATED_GREY, Defaults.DESATURATED_BLEND)
	end

	local function baseColorFor(color: string, canCast: boolean): Color3
		local bg = bgFor(color)
		return if canCast then bg else bg:Lerp(Defaults.DESATURATED_GREY, Defaults.DESATURATED_BLEND)
	end

	-- Alpha is a separate channel from saturation and the eye reads it
	-- separately: grey alone still holds its ground in the layout, where
	-- grey *and* faded falls back behind the panels that can actually cast.
	local function baseTransparencyFor(canCast: boolean): number
		return if canCast
			then Defaults.FILL_BASE_TRANSPARENCY
			else Defaults.FILL_BASE_TRANSPARENCY_DEAD
	end

	for i, color in COLOR_ORDER do
		local bgColor = bgFor(color :: any)
		-- BackgroundColor3 carries the whole hue now; the gradient below is
		-- a neutral ramp over it. See SpellMenuConfig.FILL_GRADIENT_* for
		-- why the colour had to come out of the ColorSequence.
		local litColor = litFor(color)

		-- Outer panel — transparent square container and the press footprint.
		local panel = Instance.new("Frame")
		panel.Name = "Panel_" .. color
		panel.LayoutOrder = i
		panel.Size = UDim2.fromOffset(Defaults.PANEL_DIAMETER, Defaults.PANEL_DIAMETER)
		panel.BackgroundTransparency = 1
		panel.BorderSizePixel = 0

		-- The sphere sits a rim's width down from the top, leaving room under
		-- it for the edge.
		local bodySize = UDim2.fromOffset(Defaults.BODY_DIAMETER, Defaults.BODY_DIAMETER)
		local bodyY = Defaults.RIM_THICKNESS + Defaults.BODY_DIAMETER / 2

		local function addShell(name: string, zIndex: number, y: number): Frame
			local shell = makeCircle(name, zIndex, panel)
			shell.Position = UDim2.new(0.5, 0, 0, y)
			shell.Size = bodySize
			shell.BackgroundColor3 = Defaults.RIM_COLOR
			local rim = Instance.new("UIStroke")
			rim.Color = Defaults.RIM_COLOR
			rim.Thickness = Defaults.RIM_THICKNESS
			rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			rim.Parent = shell
			return shell
		end
		addShell("Edge", Z_EDGE, bodyY + Defaults.EDGE_HEIGHT)
		local body = addShell("Body", Z_BODY, bodyY)

		-- FillBase: always-visible dim disc — conveys the "empty" shape
		local fillBase = makeCircle("FillBase", Z_FILL_BASE, body)
		fillBase.Size = UDim2.fromScale(1, 1)
		-- Built drained, because every reservoir starts empty and the edge
		-- detector in setReservoirs only fires on a *change*. Building
		-- saturated would leave three fully-coloured panels that cannot cast
		-- anything until the first word is memorized.
		fillBase.BackgroundColor3 = baseColorFor(color, false)
		fillBase.BackgroundTransparency = baseTransparencyFor(false)

		-- FillDisc: grows out of the centre as mana accumulates.
		local fillDisc = makeCircle("FillDisc", Z_FILL_DISC, body)
		fillDisc.Size = UDim2.fromScale(0, 0)
		fillDisc.BackgroundColor3 = litColor:Lerp(Defaults.DESATURATED_GREY, Defaults.DESATURATED_BLEND)

		-- FILL_GRADIENT_ROTATION puts key 0 at the bottom (darkened) and
		-- key 1 at the top (untouched). Neutral tints only — a UIGradient multiplies its parent's
		-- BackgroundColor3, so leaving hue out of it here is what lets the
		-- desaturation below be one tween. On a disc the top-lit ramp is
		-- also what stops it reading as a flat coin.
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = Defaults.FILL_GRADIENT_ROTATION
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Defaults.FILL_GRADIENT_BOTTOM_TINT),
			ColorSequenceKeypoint.new(1, Defaults.FILL_GRADIENT_TOP_TINT),
		})
		gradient.Parent = fillDisc

		local shine = makeCircle("Shine", Z_SHINE, body)
		shine.Position = Defaults.SHINE_POSITION
		shine.Size = Defaults.SHINE_SIZE
		shine.Rotation = Defaults.SHINE_ROTATION
		shine.BackgroundColor3 = Defaults.SHINE_COLOR
		shine.BackgroundTransparency = Defaults.SHINE_TRANSPARENCY

		-- ChargeReserve: the outer annulus of the fill that this release
		-- will spend. Sized to the post-spend radius with a stroke thick
		-- enough to reach the pre-spend radius, so it always hugs the fill
		-- edge and eats inward.
		local reserve, reserveStroke = makeRing(
			"ChargeReserve",
			Defaults.CHARGE_RESERVE_COLOR,
			0,
			Defaults.CHARGE_RESERVE_TRANSPARENCY,
			Z_RESERVE,
			body
		)
		reserve.Size = UDim2.fromScale(Defaults.CHARGE_RESERVE_MIN_INNER_SCALE, Defaults.CHARGE_RESERVE_MIN_INNER_SCALE)

		-- Tier rings. Red is the only school with a T4, so the count comes
		-- from the registry rather than from NUM_TIERS — a fourth ring on
		-- green would mark a spell that does not exist.
		local colorRings: { TierRing } = {}
		for tier = 1, SpellRegistry.tierCount(color :: SpellRegistry.Color) do
			local frac = radiusFractionFor(SpellRegistry.TIER_COSTS[tier])
			local ringFrame, ringStroke = makeRing(
				string.format("Ring_t%d", tier),
				Defaults.NOTCH_COLOR,
				Defaults.NOTCH_THICKNESS,
				Defaults.NOTCH_TRANSPARENCY,
				Z_RING,
				body
			)
			ringFrame.Size = ringSize(frac, Defaults.NOTCH_THICKNESS)
			colorRings[tier] = { frame = ringFrame, stroke = ringStroke, frac = frac }
		end
		rings[color] = colorRings

		-- ReadyGlow / ReadyBloom: the "this one is loaded" cue. The gold ring
		-- hangs off its own frame outside the ink rim, because one UIStroke
		-- renders per object; the bloom is a wide faint wash inside the rim.
		local bloomRing, bloomStroke = makeRing(
			"ReadyBloom",
			lightenColor(bgColor, Defaults.READY_BLOOM_LIGHTEN),
			Defaults.READY_BLOOM_THICKNESS,
			1,
			Z_BLOOM,
			body
		)
		local bloomInset = Defaults.READY_BLOOM_THICKNESS * 2
		bloomRing.Size = UDim2.new(1, -bloomInset, 1, -bloomInset)
		bloomRing.Visible = false

		local glowRing, glowStroke = makeRing(
			"ReadyGlow",
			Defaults.READY_RING_COLOR,
			Defaults.READY_RING_THICKNESS,
			1,
			Z_READY_RING,
			panel
		)
		local ringDiameter = Defaults.BODY_DIAMETER + Defaults.RIM_THICKNESS * 2
		glowRing.Position = UDim2.new(0.5, 0, 0, bodyY)
		glowRing.Size = UDim2.fromOffset(ringDiameter, ringDiameter)
		glowRing.Visible = false

		-- ReadyMotes: sparks orbiting just inside the rim. They hang off a
		-- full-size transparent ring whose Rotation is tweened, so the whole
		-- orbit is one tween and no per-frame code — which only works
		-- because the panel is a circle and "orbit" is therefore the same
		-- thing as "rotate the parent".
		local moteRing = makeCircle("ReadyMotes", Z_MOTE, body)
		moteRing.Size = UDim2.fromScale(1, 1)
		moteRing.BackgroundTransparency = 1
		moteRing.Visible = false

		local moteColor = lightenColor(bgColor, Defaults.READY_MOTE_LIGHTEN)
		local motes: { ReadyMote } = {}
		for m = 1, Defaults.READY_MOTE_COUNT do
			local angle = (m - 1) / Defaults.READY_MOTE_COUNT * math.pi * 2
			local size = Defaults.READY_MOTE_SIZE
				+ math.random() * Defaults.READY_MOTE_SIZE_JITTER

			local mote = makeCircle(string.format("Mote_%d", m), Z_MOTE, moteRing)
			mote.Size = UDim2.fromOffset(size, size)
			mote.Position = UDim2.fromScale(
				0.5 + math.cos(angle) * Defaults.READY_MOTE_RADIUS,
				0.5 + math.sin(angle) * Defaults.READY_MOTE_RADIUS
			)
			mote.BackgroundColor3 = moteColor
			mote.BackgroundTransparency = 1

			motes[m] = {
				frame = mote,
				twinkle = TweenInfo.new(
					Defaults.READY_MOTE_TWINKLE_SECONDS
						+ math.random() * Defaults.READY_MOTE_TWINKLE_JITTER,
					Enum.EasingStyle.Sine,
					Enum.EasingDirection.InOut,
					-1,
					true
				),
			}
		end

		readyGlows[color] = {
			glow = glowRing,
			glowStroke = glowStroke,
			bloom = bloomRing,
			bloomStroke = bloomStroke,
			moteRing = moteRing,
			moteSpin = TweenInfo.new(
				Defaults.READY_MOTE_ORBIT_SECONDS,
				Defaults.READY_MOTE_ORBIT_TWEEN_STYLE,
				Enum.EasingDirection.InOut,
				-1,
				false
			),
			-- Alternating direction, so three lit panels read as three
			-- separate things rather than one rigid mechanism.
			spinTo = if i % 2 == 0 then -FULL_TURN_DEGREES else FULL_TURN_DEGREES,
			motes = motes,
		}

		-- CeilingPulse: rim halo that breathes when a held charge has topped
		-- out. Inset by twice its thickness so the stroke's outer edge lands
		-- exactly on the panel rim instead of bleeding into the gap.
		local ceilingRing, ceilingStroke = makeRing(
			"CeilingPulse",
			Defaults.CHARGE_CEILING_PULSE_COLOR,
			Defaults.CHARGE_CEILING_RING_THICKNESS,
			1,
			Z_CEILING,
			body
		)
		local ceilingInset = Defaults.CHARGE_CEILING_RING_THICKNESS * 2
		ceilingRing.Size = UDim2.new(1, -ceilingInset, 1, -ceilingInset)
		ceilingRing.Visible = false

		-- The spell a hold would reach; refreshName writes it. Shrinks to fit
		-- a long name.
		local spellName = HudKit.label({
			name = "SpellName",
			size = Defaults.LABEL_SIZE,
			color = Defaults.TEXT_COLOR,
		})
		spellName.AnchorPoint = Vector2.new(0.5, 0.5)
		spellName.Position = UDim2.fromScale(0.5, Defaults.LABEL_Y)
		spellName.Size = UDim2.new(Defaults.LABEL_WIDTH, 0, 0, Defaults.LABEL_HEIGHT)
		HudKit.fitText(spellName, Defaults.LABEL_SIZE)
		spellName.ZIndex = Z_TEXT
		spellName.Parent = body

		-- Persistent mana numeral, under the name. A hold has to show what it is
		-- about to spend *while* the player decides, not after they have
		-- committed.
		local numeral = HudKit.label({
			name = "Numeral",
			text = string.format(Defaults.NUMERAL_FORMAT, 0, Defaults.FILL_MAX),
			size = Defaults.NUMERAL_SIZE,
			color = Defaults.NUMERAL_DIM_COLOR,
			autoLocalize = false,
		})
		numeral.AnchorPoint = Vector2.new(0.5, 0.5)
		numeral.Position = UDim2.fromScale(0.5, Defaults.NUMERAL_Y)
		numeral.Size = UDim2.new(1, 0, 0, Defaults.NUMERAL_HEIGHT)
		numeral.ZIndex = Z_TEXT
		numeral.Parent = body

		local function addCancelText(name: string, text: string, size: number, height: number, y: number): TextLabel
			local label = HudKit.label({
				name = name,
				text = text,
				size = size,
				color = Defaults.TEXT_COLOR,
			})
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.Position = UDim2.fromScale(0.5, y)
			label.Size = UDim2.new(1, 0, 0, height)
			label.Visible = false
			label.ZIndex = Z_TEXT
			label.Parent = body
			return label
		end
		local cancelMark = addCancelText("CancelMark", Defaults.CANCEL_MARK, Defaults.CANCEL_MARK_SIZE,
			Defaults.CANCEL_MARK_HEIGHT, Defaults.CANCEL_MARK_Y)
		cancelMark.AutoLocalize = false
		cancelTexts[color] = {
			cancelMark,
			addCancelText("CancelLabel", Locale.text(Defaults.CANCEL_LABEL), Defaults.CANCEL_LABEL_SIZE,
				Defaults.CANCEL_LABEL_HEIGHT, Defaults.CANCEL_LABEL_Y),
		}

		-- TextButton: full-square press target (highest ZIndex in panel).
		-- Square rather than circular on purpose: a near miss still presses.
		local btn = Instance.new("TextButton")
		btn.Name = "PressTarget"
		btn.Size = UDim2.fromScale(1, 1)
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ZIndex = Z_BUTTON
		btn.Parent = panel

		panel.Parent = container
		panels[color]         = panel
		fillBases[color]      = fillBase
		fillDiscs[color]      = fillDisc
		reserveBands[color]   = reserve
		reserveStrokes[color] = reserveStroke
		ceilingRings[color]   = ceilingRing
		ceilingStrokes[color] = ceilingStroke
		numerals[color]       = numeral
		spellNames[color]     = spellName
		bodies[color]         = body
	end

	local handle = {
		gui               = container,
		chargeStarted     = chargeStartedEvent.Event,
		chargeTierChanged = chargeTierEvent.Event,
		chargeProgress    = chargeProgressEvent.Event,
		castRequested     = castEvent.Event,
		chargeArmedChanged = chargeArmedEvent.Event,
		chargeCancelled   = chargeCancelledEvent.Event,
	} :: Handle

	local wasAffordable: { [string]: boolean } = { red = false, green = false, blue = false }
	-- The one-shot tweens still running, so destroy can cancel them.
	local vfxTweens: { [Tween]: true } = {}
	local function trackTween(tween: Tween)
		vfxTweens[tween] = true
		tween.Completed:Once(function()
			vfxTweens[tween] = nil
		end)
	end
	local connections: { RBXScriptConnection } = {}
	local ceilingTweens: { [string]: Tween } = {}
	-- Both strokes of one panel's halo. Started on the same frame with the
	-- same TweenInfo, so they stay in phase without being driven together.
	local readyTweens: { [string]: { Tween } } = {}

	------------------------------------------------------------------
	-- Charge visuals
	------------------------------------------------------------------

	local function pendingCostFor(tier: number): number
		return if tier >= 1 then SpellRegistry.TIER_COSTS[tier] else 0
	end

	local function refreshNumeral(color: string, pendingCost: number)
		local energy = currentEnergy[color] or 0
		local remaining = math.max(energy - pendingCost, 0)
		local numeral = numerals[color]
		numeral.Text = string.format(Defaults.NUMERAL_FORMAT, remaining, Defaults.FILL_MAX)
		numeral.TextColor3 = if pendingCost > 0
			then Defaults.NUMERAL_RESERVED_COLOR
			elseif wasAffordable[color] then Defaults.NUMERAL_COLOR
			else Defaults.NUMERAL_DIM_COLOR
	end

	-- No branch for "nothing reserved": a pendingCost of 0 collapses the
	-- band's two edges onto each other, which is a zero-thickness stroke,
	-- which draws nothing. The clear path and the grow path are the same
	-- arithmetic.
	local function refreshReserve(color: string, pendingCost: number, tweenInfo: TweenInfo)
		local energy = currentEnergy[color] or 0
		local outerFrac = radiusFractionFor(energy)
		local innerFrac = math.max(
			radiusFractionFor(math.max(energy - pendingCost, 0)),
			Defaults.CHARGE_RESERVE_MIN_INNER_SCALE
		)
		-- Diameter difference halved, because the stroke grows outward on
		-- both sides of the frame it hangs off.
		local thickness = math.max((outerFrac - innerFrac) * Defaults.BODY_DIAMETER / 2, 0)

		local sizeTween = TweenService:Create(reserveBands[color], tweenInfo, {
			Size = UDim2.fromScale(innerFrac, innerFrac),
		})
		local strokeTween = TweenService:Create(reserveStrokes[color], tweenInfo, {
			Thickness = thickness,
		})
		sizeTween:Play()
		strokeTween:Play()
		trackTween(sizeTween)
		trackTween(strokeTween)
	end

	local function refreshNotches(color: string, activeTier: number)
		for tier, ring in rings[color] do
			local isActive = tier == activeTier
			local thickness = if isActive
				then Defaults.NOTCH_THICKNESS_ACTIVE
				else Defaults.NOTCH_THICKNESS
			local frameTween = TweenService:Create(ring.frame, Defaults.NOTCH_TWEEN, {
				Size = ringSize(ring.frac, thickness),
			})
			local strokeTween = TweenService:Create(ring.stroke, Defaults.NOTCH_TWEEN, {
				Thickness = thickness,
				Color = if isActive then Defaults.NOTCH_ACTIVE_COLOR else Defaults.NOTCH_COLOR,
				Transparency = if isActive
					then Defaults.NOTCH_ACTIVE_TRANSPARENCY
					else Defaults.NOTCH_TRANSPARENCY,
			})
			frameTween:Play()
			strokeTween:Play()
			trackTween(frameTween)
			trackTween(strokeTween)
		end
	end

	local function stopReadyGlow(color: string)
		local existing = readyTweens[color]
		if not existing then return end
		for _, t in existing do
			t:Cancel()
		end
		readyTweens[color] = nil

		local parts = readyGlows[color]
		parts.glowStroke.Transparency = 1
		parts.bloomStroke.Transparency = 1
		parts.glow.Visible = false
		parts.bloom.Visible = false

		-- Rotation is reset rather than left where it stopped, so a panel
		-- that relights starts from a known pose instead of drifting from
		-- wherever the last cast happened to interrupt it.
		parts.moteRing.Rotation = 0
		parts.moteRing.Visible = false
		for _, mote in parts.motes do
			mote.frame.BackgroundTransparency = 1
		end
	end

	local function startReadyGlow(color: string)
		if readyTweens[color] then return end
		local parts = readyGlows[color]
		parts.glow.Visible = true
		parts.bloom.Visible = true
		parts.glowStroke.Transparency = Defaults.READY_RING_DIM
		parts.bloomStroke.Transparency = Defaults.READY_BLOOM_DIM

		local glowTween = TweenService:Create(parts.glowStroke, Defaults.READY_GLOW_TWEEN, {
			Transparency = Defaults.READY_RING_BRIGHT,
		})
		local bloomTween = TweenService:Create(parts.bloomStroke, Defaults.READY_GLOW_TWEEN, {
			Transparency = Defaults.READY_BLOOM_BRIGHT,
		})
		glowTween:Play()
		bloomTween:Play()

		parts.moteRing.Visible = true
		local spinTween = TweenService:Create(parts.moteRing, parts.moteSpin, {
			Rotation = parts.spinTo,
		})
		spinTween:Play()

		local started: { Tween } = { glowTween, bloomTween, spinTween }
		for _, mote in parts.motes do
			mote.frame.BackgroundTransparency = Defaults.READY_MOTE_DIM
			local twinkle = TweenService:Create(mote.frame, mote.twinkle, {
				BackgroundTransparency = Defaults.READY_MOTE_BRIGHT,
			})
			twinkle:Play()
			table.insert(started, twinkle)
		end
		readyTweens[color] = started
	end

	local function stopCeilingPulse(color: string)
		local existing = ceilingTweens[color]
		if existing then
			existing:Cancel()
			ceilingTweens[color] = nil
		end
		local stroke = ceilingStrokes[color]
		stroke.Transparency = 1
		ceilingRings[color].Visible = false
	end

	local function startCeilingPulse(color: string)
		if ceilingTweens[color] then return end
		local stroke = ceilingStrokes[color]
		ceilingRings[color].Visible = true
		stroke.Transparency = Defaults.CHARGE_CEILING_PULSE_MIN
		local t = TweenService:Create(stroke, Defaults.CHARGE_CEILING_PULSE_TWEEN, {
			Transparency = Defaults.CHARGE_CEILING_PULSE_MAX,
		})
		t:Play()
		ceilingTweens[color] = t
	end

	------------------------------------------------------------------
	-- Charge state machine
	------------------------------------------------------------------
	-- One press at a time by construction: a second colour cannot be
	-- charged while the first is held, which keeps "release fires what I
	-- was charging" true even on a multi-touch screen.

	type Press = {
		color: string,
		startClock: number,
		tier: number,
		-- False while the panel could not afford even T1 at press time. The
		-- press is still tracked so the release can fizzle, but no charge
		-- has started and no orb should be raised.
		started: boolean,
		-- What is holding the button down. Only its own release ends the press.
		input: InputObject,
		-- Would letting go now cast? False while the pointer is away.
		armed: boolean,
	}

	local press: Press? = nil
	local heartbeatConn: RBXScriptConnection? = nil

	-- One predicate rather than start/stop calls scattered through the
	-- press handlers: the halo means "you could press this", which stops
	-- being information the instant you do press it, and while a charge is
	-- held the rim belongs to the ceiling pulse. Both start and stop are
	-- idempotent, so every state change can just call this and let it
	-- settle.
	local function refreshReadyGlow(color: string)
		local held = press ~= nil and press.color == color
		if wasAffordable[color] and not held then
			startReadyGlow(color)
		else
			stopReadyGlow(color)
		end
	end

	-- Is `color` held with the pointer away, so that letting go cancels?
	-- False with no charge to lose.
	local function isCancelling(color: string): boolean
		return press ~= nil and press.color == color and press.tier >= 1 and not press.armed
	end

	-- Drained when the panel cannot cast, or would not if released now.
	local function looksLit(color: string): boolean
		return wasAffordable[color] == true and not isCancelling(color)
	end

	local function tweenDiscColors(color: string, tweenInfo: TweenInfo)
		local lit = looksLit(color)
		local discTween = TweenService:Create(fillDiscs[color], tweenInfo, {
			BackgroundColor3 = discColorFor(color, lit),
		})
		local baseTween = TweenService:Create(fillBases[color], tweenInfo, {
			BackgroundColor3 = baseColorFor(color, lit),
			BackgroundTransparency = baseTransparencyFor(wasAffordable[color]),
		})
		discTween:Play()
		baseTween:Play()
		trackTween(discTween)
		trackTween(baseTween)
	end

	-- The spell a release would fire while this colour is held, else the
	-- best one it can pay for (T1's name while it can pay for none).
	local function refreshName(color: string)
		local held = press ~= nil and press.color == color and press.tier >= 1
		local tier = if held then (press :: Press).tier else math.max(chargeCeiling[color], 1)
		local spell = SpellRegistry.getSpell(color :: SpellRegistry.Color, tier)
		spellNames[color].Text = Locale.text(spell.displayName)
	end

	local function refreshCancel(color: string)
		local cancelling = isCancelling(color)
		-- The numeral and the cancel texts are never up together, so either
		-- one says what is showing.
		if numerals[color].Visible == not cancelling then return end
		numerals[color].Visible = not cancelling
		spellNames[color].Visible = not cancelling
		for _, label in cancelTexts[color] do
			label.Visible = cancelling
		end
		tweenDiscColors(color, Defaults.CANCEL_TWEEN)
	end

	-- What letting go now would spend: nothing, when it would cancel.
	local function releaseCost(color: string, tier: number): number
		return if isCancelling(color) then 0 else pendingCostFor(tier)
	end

	local function applyChargeVisual(color: string, tier: number)
		local cancelling = isCancelling(color)
		local pendingCost = releaseCost(color, tier)
		refreshCancel(color)
		refreshReserve(color, pendingCost, Defaults.CHARGE_RESERVE_TWEEN)
		refreshNumeral(color, pendingCost)
		refreshName(color)
		refreshNotches(color, if cancelling then 0 else tier)
		if tier >= 1 and tier >= chargeCeiling[color] and not cancelling then
			startCeilingPulse(color)
		else
			stopCeilingPulse(color)
		end
	end

	local function clearChargeVisual(color: string)
		refreshCancel(color)
		refreshReserve(color, 0, Defaults.CHARGE_RELEASE_TWEEN)
		refreshNumeral(color, 0)
		refreshName(color)
		refreshNotches(color, 0)
		stopCeilingPulse(color)
	end

	-- Highest tier reachable right now, and how far along the climb to the
	-- next one we are. Mirrors CastAction.resolveSpecAtCharge — the builder
	-- cannot require CastAction (it would drag EnergyReservoirs and
	-- SpellExecutor into the HUD), so both read the same two registry
	-- functions rather than one reimplementing the other's arithmetic.
	local function tierAtHold(color: string, heldSec: number): (number, number)
		local ceiling = chargeCeiling[color] or 0
		local tier = 0
		for t = 1, ceiling do
			if SpellRegistry.chargeTimeFor(t) <= heldSec then
				tier = t
			else
				break
			end
		end
		if tier >= ceiling then
			return tier, 1
		end
		local from = SpellRegistry.chargeTimeFor(math.max(tier, 1))
		local to = SpellRegistry.chargeTimeFor(tier + 1)
		local span = to - from
		local alpha = if span > 0 then math.clamp((heldSec - from) / span, 0, 1) else 1
		return tier, alpha
	end

	local function evaluateCharge()
		local p = press
		if not p then return end

		local heldSec = os.clock() - p.startClock
		local tier, alpha = tierAtHold(p.color, heldSec)

		-- A charge can begin late: memorizing a word mid-press can lift a
		-- dead panel over T1, and the natural reading of that is that the
		-- charge starts then rather than that the press was wasted. Its clock
		-- starts then too: the server times a duel charge from this event.
		if not p.started and tier >= 1 then
			p.started = true
			p.startClock = os.clock()
			tier, alpha = tierAtHold(p.color, 0)
			chargeStartedEvent:Fire(p.color)
			if not p.armed then
				chargeArmedEvent:Fire(p.color, false)
			end
		end

		if tier ~= p.tier then
			p.tier = tier
			applyChargeVisual(p.color, tier)
			chargeTierEvent:Fire(p.color, tier)
		end

		if p.started then
			chargeProgressEvent:Fire(p.color, tier, alpha)
		end
	end

	local function stopHeartbeat()
		if heartbeatConn then
			heartbeatConn:Disconnect()
			heartbeatConn = nil
		end
	end

	-- The charge keeps climbing while the pointer is away. Dragging out is not
	-- a pause button: a clock that stopped would let a player park a charge at
	-- one tier, and rivals watching the orb would be told something untrue.
	local function setArmed(p: Press, armed: boolean)
		if p.armed == armed then return end
		p.armed = armed
		if not p.started then return end
		applyChargeVisual(p.color, p.tier)
		chargeArmedEvent:Fire(p.color, armed)
	end

	-- AbsolutePosition and InputObject.Position share an origin (both leave
	-- out the top bar), so they compare directly.
	local function trackPointer(p: Press, input: InputObject)
		local panel = panels[p.color]
		local centre = panel.AbsolutePosition + panel.AbsoluteSize / 2
		local pointer = Vector2.new(input.Position.X, input.Position.Y)
		setArmed(p, SpellPressRules.isArmed(pointer, centre, panel.AbsoluteSize.X, p.armed))
	end

	local function endPress(p: Press, mayCast: boolean)
		press = nil
		stopHeartbeat()

		local color = p.color
		clearChargeVisual(color)
		-- `press` is already nil above, so this re-raises the halo if the
		-- panel is still castable. If the release spent the reservoir dry it
		-- comes straight back down on the next setReservoirs.
		refreshReadyGlow(color)

		if p.tier >= 1 and mayCast then
			castEvent:Fire(color, p.tier)
		else
			-- Every cancel lands here: let go away from the panel, taken away
			-- by the system, or never reached T1 at all. The HUD fizzles, and
			-- nothing was drained, so there is nothing to give back.
			chargeCancelledEvent:Fire(color)
		end
	end

	local function beginPress(color: string, input: InputObject)
		if press then
			if not SpellPressRules.releaseWasMissed(press.input :: any, input :: any) then return end
			endPress(press, false)
		end
		press = { color = color, startClock = os.clock(), tier = 0, started = false, input = input, armed = true }
		refreshReadyGlow(color)
		stopHeartbeat()
		heartbeatConn = RunService.Heartbeat:Connect(evaluateCharge)
		-- Evaluate on the press frame, not on the next Heartbeat: T1's charge
		-- time is zero, so a tap has to resolve immediately or a fast click
		-- would release before the first tick and fizzle.
		evaluateCharge()
	end

	for _, color in COLOR_ORDER do
		local capturedColor = color
		local btn = panels[color]:FindFirstChild("PressTarget") :: TextButton
		table.insert(connections, btn.InputBegan:Connect(function(input: InputObject)
			if SpellPressRules.canPress(input :: any) then
				beginPress(capturedColor, input)
			end
		end))
	end

	-- Release is global rather than per-button, because the whole point of
	-- release-outside-to-cancel is that the pointer has left the button by
	-- then and its own InputEnded would never fire.
	--
	-- Safe against BlockTapController: that script pops a block on
	-- InputBegan, not on release, and the *press* that starts a charge lands
	-- on a TextButton and so arrives there with gameProcessedEvent = true.
	-- A cancelled charge therefore cannot pop the block behind the HUD.
	table.insert(connections, UserInputService.InputEnded:Connect(function(input: InputObject)
		local p = press
		if not p or not SpellPressRules.endsPress(p.input :: any, input :: any) then return end
		trackPointer(p, input)
		endPress(p, p.armed and not SpellPressRules.wasInterrupted(input :: any))
	end))

	table.insert(connections, UserInputService.InputChanged:Connect(function(input: InputObject)
		local p = press
		if p and SpellPressRules.movesPress(p.input :: any, input :: any) then
			trackPointer(p, input)
		end
	end))

	-- A release outside the game's window is never reported here.
	table.insert(connections, UserInputService.WindowFocusReleased:Connect(function()
		if press then
			endPress(press, false)
		end
	end))

	------------------------------------------------------------------
	-- Public API
	------------------------------------------------------------------

	-- Re-apply the disc colours from the active palette, keeping each
	-- colour's castable/drained state. Called by SpellMenuGui on
	-- Colors.paletteChanged; no tween — the switch should read as a
	-- change of ink, not an event.
	function handle:repaint()
		for _, color in COLOR_ORDER do
			local canCast = looksLit(color)
			fillDiscs[color].BackgroundColor3 = discColorFor(color, canCast)
			fillBases[color].BackgroundColor3 = baseColorFor(color, canCast)

			-- The bloom and motes were lit from the build-time tint; re-ink
			-- them so a lit panel does not keep the old hue.
			local bgColor = bgFor(color :: any)
			local parts = readyGlows[color]
			parts.bloomStroke.Color = lightenColor(bgColor, Defaults.READY_BLOOM_LIGHTEN)
			local moteColor = lightenColor(bgColor, Defaults.READY_MOTE_LIGHTEN)
			for _, mote in parts.motes do
				mote.frame.BackgroundColor3 = moteColor
			end
		end
	end

	function handle:setChargeAffordability(color: string, maxTier: number)
		local before = chargeCeiling[color]
		local ceiling = math.clamp(maxTier, 0, SpellRegistry.tierCount(color :: SpellRegistry.Color))
		chargeCeiling[color] = ceiling
		-- Mana gained mid-hold opens a tier, and the charge climbs to it from
		-- where it stood. Time spent topped out does not count: the rival has
		-- to see the big spell coming (server SpellCastConstants.WARNED_PAID_SEC).
		local p = press
		if p and p.color == color and p.started and before >= 1 and ceiling > before then
			p.startClock = math.max(p.startClock, os.clock() - SpellRegistry.chargeTimeFor(before))
		end
	end

	function handle:cancelPress()
		if press then
			endPress(press, false)
		end
	end

	function handle:setReservoirs(snapshot: Snapshot)
		for _, color in COLOR_ORDER do
			local energy = (snapshot :: any)[color] or 0
			currentEnergy[color] = energy

			local fraction = radiusFractionFor(energy)
			local fillTween = TweenService:Create(fillDiscs[color], Defaults.FILL_TWEEN, {
				Size = UDim2.fromScale(fraction, fraction),
			})
			fillTween:Play()
			trackTween(fillTween)

			local affordable = SpellRegistry.listAffordableSpells(
				color :: SpellRegistry.Color,
				energy
			)
			local canCast = #affordable > 0
			local topSpell = if canCast then affordable[#affordable] else nil

			handle:setChargeAffordability(color, if topSpell then topSpell.tier else 0)

			if canCast ~= wasAffordable[color] then
				-- One edge flag drives both the bounce and the grey→saturated
				-- flip, deliberately: a second detector for the colour change
				-- would be one more thing to get out of step with the bounce.
				wasAffordable[color] = canCast
				if canCast then
					handle:playAffordBounce(color)
				end
				tweenDiscColors(color, Defaults.DESATURATED_TWEEN)
			end

			refreshReadyGlow(color)
			refreshName(color)

			-- Keep the numeral and the reserve band honest against the new
			-- energy, including for a colour being held right now.
			local pendingCost = if press and press.color == color then releaseCost(color, press.tier) else 0
			refreshNumeral(color, pendingCost)
			refreshReserve(color, pendingCost, Defaults.FILL_TWEEN)
		end
	end

	function handle:playAffordBounce(color: string)
		local panel = panels[color]
		local scaleInst = panel:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		scaleInst.Parent = panel
		scaleInst.Scale = 1
		local t1 = TweenService:Create(scaleInst, Defaults.AFFORD_BOUNCE_TWEEN, { Scale = Defaults.AFFORD_BOUNCE_SCALE })
		t1:Play()
		trackTween(t1)
		-- TweenService's Completed fires with Enum.PlaybackState, not the
		-- legacy Enum.TweenStatus (which is for :TweenSize/:TweenPosition
		-- and spells its member "Canceled", one L). Indexing the missing
		-- TweenStatus.Cancelled threw inside the handler, so everything
		-- below it — including the tween back to the resting state — never
		-- ran, and the panel stayed stuck at its bounced/dimmed scale.
		t1.Completed:Connect(function(status: Enum.PlaybackState)
			if status == Enum.PlaybackState.Cancelled then return end
			if not scaleInst.Parent then return end
			local t2 = TweenService:Create(scaleInst, Defaults.AFFORD_BOUNCE_TWEEN, { Scale = 1 })
			t2:Play()
			trackTween(t2)
		end)
	end

	function handle:playFiredFlash(color: string)
		local body = bodies[color]
		local base = fillBases[color]

		-- White flash disc
		local overlay = makeCircle("FiredFlash", Z_BUTTON - 1, body)
		overlay.Size = UDim2.fromScale(1, 1)
		overlay.BackgroundColor3 = Defaults.FIRED_FLASH_COLOR
		overlay.BackgroundTransparency = 0
		local flashTween = TweenService:Create(overlay, Defaults.FIRED_FLASH_TWEEN, { BackgroundTransparency = 1 })
		flashTween:Play()
		trackTween(flashTween)
		flashTween.Completed:Connect(function()
			if overlay.Parent then overlay:Destroy() end
		end)

		-- Dim the FillBase briefly then recover
		local dimTween = TweenService:Create(base, Defaults.FIRED_DIM_TWEEN, {
			BackgroundTransparency = Defaults.FIRED_DIM_TRANSPARENCY,
		})
		dimTween:Play()
		trackTween(dimTween)
		-- Same Enum.PlaybackState note as playAffordBounce above.
		dimTween.Completed:Connect(function(status: Enum.PlaybackState)
			if status == Enum.PlaybackState.Cancelled then return end
			if not base.Parent then return end
			-- Recover to the *state's* transparency, resolved when the flash
			-- ends rather than sampled off the frame when it began. A cast is
			-- exactly the event that can drop a panel below T1, so the
			-- captured value would restore the castable alpha onto a panel
			-- that just went dead — and it would win, because it lands after
			-- the desaturation tween that setReservoirs started.
			local recoverTween = TweenService:Create(base, Defaults.FIRED_DIM_TWEEN, {
				BackgroundTransparency = baseTransparencyFor(wasAffordable[color]),
			})
			recoverTween:Play()
			trackTween(recoverTween)
		end)
	end

	function handle:destroy()
		stopHeartbeat()
		for _, conn in connections do
			conn:Disconnect()
		end
		table.clear(connections)
		for _, t in ceilingTweens do
			t:Cancel()
		end
		table.clear(ceilingTweens)
		for _, pair in readyTweens do
			for _, t in pair do
				t:Cancel()
			end
		end
		table.clear(readyTweens)
		for t in table.clone(vfxTweens) do
			t:Cancel()
		end
		table.clear(vfxTweens)
		chargeStartedEvent:Destroy()
		chargeTierEvent:Destroy()
		chargeProgressEvent:Destroy()
		castEvent:Destroy()
		chargeArmedEvent:Destroy()
		chargeCancelledEvent:Destroy()
		container:Destroy()
	end

	return handle
end

return SpellMenuBuilder

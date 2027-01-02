--!strict
----------------------------------------------------------------------
-- Effects/Red
----------------------------------------------------------------------
-- Red school, fire: Firebolt, Fireball, Inferno (casts, impacts, shots).
-- An entry here replaces the inline VfxConfig.EFFECTS entry of the same
-- id. Move an entry here when you rework it. This file cannot require
-- VfxConfig; take what you need from `context` (VfxTypes.EffectContext).
--
-- Firebolt's and Fireball's impacts share one build (Inferno starts from it):
--   body    flame flipbook drawn with alpha blending (see FLAME_BODY)
--   core    a few additive flame sprites, the short white-hot moment
--   embers  small additive sparks
--   smoke   charcoal, fading in behind the flame
--   solids  flying flame drops
-- Inferno is the event on top of that, staged over about 2 s: one
-- tall modelled flame (Vfx/VfxMesh) and a ring racing across the floor, then
-- smaller flames opening out round it, a throw of burning drops, and embers
-- rising out of the smoke. Its cast is a ring of small flames round the caster.
-- `bomb_burst` is the boss bombs' pop: Inferno's look before it was rebuilt.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VfxTypes = require(ReplicatedStorage.Shared.Vfx.VfxTypes)

-- The flame body is drawn on the FireSmoke template on purpose. It plays the
-- same flipbook as FireFlame but with LightEmission 0, so the orange covers
-- what is behind it. The additive FireFlame adds light to the backdrop, and
-- on the gym's cream walls that sums to pale yellow-white. EmitterSpec has no
-- LightEmission field, so the template is the only way to choose the blend.
local FLAME_BODY = "FireSmoke"
-- The smoke template is lit by the scene, which would dim the flame body in
-- a dusk arena. Fire is its own light, so the body ignores scene lighting.
local FLAME_BODY_LIGHT_INFLUENCE = 0
local FLAME_CORE = "FireFlame"
local EMBER = "FireEmber"
local SMOKE = "FireSmoke"

-- Nearly opaque for most of its life; the template's own curve is smoke's.
local BODY_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0.00, 0.00),
	NumberSequenceKeypoint.new(0.65, 0.05),
	NumberSequenceKeypoint.new(1.00, 1.00),
})

-- Invisible at birth, so the smoke never covers the flame on the hit frame.
local SMOKE_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0.00, 1.00),
	NumberSequenceKeypoint.new(0.25, 0.35),
	NumberSequenceKeypoint.new(0.70, 0.55),
	NumberSequenceKeypoint.new(1.00, 1.00),
})

-- Mid-tones that hold on cream and on dark without any glow.
local DROP_COLORS = {
	Color3.fromRGB(255, 128, 10),
	Color3.fromRGB(230, 66, 8),
	Color3.fromRGB(176, 38, 8),
}
-- A sphere stretched along its flight: a round flame tongue, not a block.
local DROP_PROPORTIONS = Vector3.new(0.45, 1, 0.45)

local SCORCH_COLORS = { Color3.fromRGB(255, 96, 0), Color3.fromRGB(120, 26, 6) }

-- Inferno's flames: red tips, orange inside them, yellow at the foot.
local FLAME_LAYERS: { VfxTypes.FlameLayer } = {
	{ color = Color3.fromRGB(222, 52, 10), width = 1, height = 1, turnDeg = 0 },
	{ color = Color3.fromRGB(255, 128, 10), width = 1.14, height = 0.74, turnDeg = 40 },
	{ color = Color3.fromRGB(255, 206, 50), width = 1.26, height = 0.5, turnDeg = 86 },
}
local DROP_FLAMES: { VfxTypes.FlameName } = { "lick" }
local CAST_FLAMES: { VfxTypes.FlameName } = { "lick", "fork" }
local PILLAR_FLAMES: { VfxTypes.FlameName } = { "blaze" }
-- Small and fast, so two layers say as much as three.
local FLAME_DROP_LAYERS: { VfxTypes.FlameLayer } = {
	{ color = Color3.fromRGB(230, 66, 8), width = 1.1, height = 1, turnDeg = 0 },
	{ color = Color3.fromRGB(255, 190, 40), width = 1.25, height = 0.55, turnDeg = 0 },
}
local SPARK_COLORS = { Color3.fromRGB(255, 170, 30), DROP_COLORS[1] }
local FIRE_RING_COLORS = { DROP_COLORS[1] }
-- Rings are lifted off painted floors, and the racing one above the scorch so
-- the two do not fight for the same plane.
local SCORCH_LIFT = Vector3.new(0, 0.2, 0)
local FIRE_RING_LIFT = Vector3.new(0, 0.28, 0)

local function flameDrops(
	count: number,
	size: NumberRange,
	lifetime: NumberRange,
	speed: NumberRange,
	spreadDeg: number,
	gravity: number,
	delaySec: number?
): VfxTypes.SolidSpec
	return {
		motion = "burst",
		shape = "leaf",
		proportions = DROP_PROPORTIONS,
		count = count,
		size = size,
		colors = DROP_COLORS,
		lifetime = lifetime,
		radius = 0.8,
		speed = speed,
		spreadDeg = spreadDeg,
		gravity = gravity,
		shrinkSec = 0.3,
		delaySec = delaySec,
	}
end

-- Inferno's own drops: little flames that fall foot first.
local function thrownFlames(
	count: number,
	size: NumberRange,
	lifetime: NumberRange,
	speed: NumberRange,
	spreadDeg: number,
	gravity: number,
	delaySec: number?
): VfxTypes.SolidSpec
	local spec = flameDrops(count, size, lifetime, speed, spreadDeg, gravity, delaySec) :: VfxTypes.SolidPieceSpec
	spec.shape = "flame"
	spec.proportions = nil
	spec.flames = DROP_FLAMES
	spec.layers = FLAME_DROP_LAYERS
	return spec
end

local function grow(from: number, peak: number, to: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, from),
		NumberSequenceKeypoint.new(0.4, peak),
		NumberSequenceKeypoint.new(1.0, to),
	})
end

local function ramp(from: number, to: number): NumberSequence
	return NumberSequence.new(from, to)
end

local function spread(degrees: number): Vector2
	return Vector2.new(degrees, degrees)
end

return function(context: VfxTypes.EffectContext): { [string]: VfxTypes.EffectSpec }
	local fire = context.fire

	return {
		-- Firebolt's hit, and every plain damage hit (boss bolts included, in
		-- volleys of 20). A 5-mana tap cast, so short and light.
		impact_damage = {
			emitters = {
				{
					template = SMOKE,
					colorSequence = fire.smoke,
					emitCount = 3,
					lifetime = NumberRange.new(0.40, 0.55),
					size = ramp(2.0, 4.2),
					speed = NumberRange.new(3, 6),
					spreadAngle = spread(120),
					transparency = SMOKE_FADE,
				},
				{
					template = FLAME_BODY,
					lightInfluence = FLAME_BODY_LIGHT_INFLUENCE,
					colorSequence = fire.flame,
					emitCount = 8,
					lifetime = NumberRange.new(0.22, 0.36),
					size = grow(1.8, 3.4, 2.4),
					speed = NumberRange.new(7, 13),
					spreadAngle = spread(180),
					transparency = BODY_FADE,
				},
				{
					template = FLAME_CORE,
					colorSequence = fire.flame,
					emitCount = 2,
					lifetime = NumberRange.new(0.10, 0.18),
					size = ramp(1.2, 2.2),
					speed = NumberRange.new(2, 5),
					spreadAngle = spread(180),
				},
				{
					template = EMBER,
					colorSequence = fire.ember,
					emitCount = 10,
					lifetime = NumberRange.new(0.25, 0.45),
					size = ramp(0.4, 0),
					speed = NumberRange.new(14, 24),
					spreadAngle = spread(180),
				},
			},
			solids = {
				flameDrops(5, NumberRange.new(0.6, 1.1), NumberRange.new(0.30, 0.50), NumberRange.new(12, 20), 120, 45),
			},
			sound = { soundId = context.sfx.damageHit, volume = 0.85, pitchRange = context.sfxJitter },
			totalDurationSec = 0.65,
			anchor = "targetHumanoidRootPart",
		},

		-- Fireball. No ground disc (the registry sets impactRing = false), so
		-- the fire alone has to suggest the 7-stud blast. Gone fast: it has no
		-- burn, and it is cast often enough that a long plume would haze a fight.
		impact_damage_t2 = {
			emitters = {
				{
					template = SMOKE,
					colorSequence = fire.smoke,
					emitCount = 12,
					lifetime = NumberRange.new(0.80, 1.15),
					size = ramp(4.0, 9.0),
					speed = NumberRange.new(9, 16),
					spreadAngle = spread(140),
					transparency = SMOKE_FADE,
				},
				{
					template = FLAME_BODY,
					lightInfluence = FLAME_BODY_LIGHT_INFLUENCE,
					colorSequence = fire.flame,
					emitCount = 20,
					lifetime = NumberRange.new(0.40, 0.65),
					size = grow(3.0, 6.0, 4.5),
					speed = NumberRange.new(10, 22),
					spreadAngle = spread(130),
					transparency = BODY_FADE,
				},
				{
					template = FLAME_CORE,
					colorSequence = fire.flame,
					emitCount = 5,
					lifetime = NumberRange.new(0.16, 0.28),
					size = ramp(2.0, 3.5),
					speed = NumberRange.new(4, 10),
					spreadAngle = spread(130),
				},
				{
					template = EMBER,
					colorSequence = fire.ember,
					emitCount = 30,
					lifetime = NumberRange.new(0.55, 1.05),
					size = ramp(0.55, 0),
					speed = NumberRange.new(24, 48),
					spreadAngle = spread(160),
				},
			},
			solids = {
				flameDrops(10, NumberRange.new(1.0, 1.7), NumberRange.new(0.55, 0.90), NumberRange.new(18, 30), 110, 45),
			},
			light = { color = fire.light, brightness = 2.0, durationSec = 0.3 },
			sound = { soundId = context.sfx.fireballExplosion, volume = 1.0 },
			totalDurationSec = 1.25,
			anchor = "targetHumanoidRootPart",
		},

		-- Inferno's cast: flames flaring out from the caster. Low and leaning
		-- out, and over in 0.7 s, so the caster can still see the hit.
		cast_red_t3 = {
			emitters = {
				{
					template = EMBER,
					colorSequence = fire.ember,
					emitCount = 24,
					lifetime = NumberRange.new(0.30, 0.55),
					size = ramp(0.45, 0),
					speed = NumberRange.new(14, 26),
					spreadAngle = spread(75),
				},
			} :: { VfxTypes.EmitterSpec },
			solids = {
				{
					motion = "crown",
					shape = "flame",
					flames = CAST_FLAMES,
					layers = FLAME_LAYERS,
					count = 7,
					size = NumberRange.new(3.4, 6),
					disorder = 0.6,
					staggerSec = 0.06,
					colors = DROP_COLORS,
					lifetime = NumberRange.new(0.5, 0.65),
					onGround = true,
					radius = 3.8,
					tiltDeg = 30,
					popSec = 0.08,
					shrinkSec = 0.25,
				},
				{
					motion = "ring",
					radius = 7,
					colors = FIRE_RING_COLORS,
					lifetime = NumberRange.new(0.5, 0.5),
					strokeStuds = 1.0,
					growSec = 0.15,
					fadeSec = 0.25,
					offset = FIRE_RING_LIFT,
				},
			} :: { VfxTypes.SolidSpec },
			-- The same cue and volume as every other tier 3 cast.
			sound = { soundId = context.sfx.castInferno, volume = 1.0 },
			totalDurationSec = 0.65,
			upward = true,
			anchor = "caster",
		},

		-- Inferno: the biggest fire event in the game. The flames that stay on
		-- the target are InfernoVfx.
		impact_damage_t3 = {
			emitters = {
				-- Narrow and fast, so it climbs clear of the target and hangs
				-- above the fire.
				{
					template = SMOKE,
					colorSequence = fire.smoke,
					emitCount = 22,
					lifetime = NumberRange.new(1.5, 2.4),
					size = ramp(4.0, 13.0),
					speed = NumberRange.new(14, 30),
					spreadAngle = spread(24),
					jet = true,
					transparency = SMOKE_FADE,
				},
				{
					template = FLAME_BODY,
					lightInfluence = FLAME_BODY_LIGHT_INFLUENCE,
					colorSequence = fire.flame,
					emitCount = 40,
					lifetime = NumberRange.new(0.65, 1.10),
					size = grow(4.0, 9.0, 6.0),
					speed = NumberRange.new(12, 44),
					spreadAngle = spread(18),
					jet = true,
					transparency = BODY_FADE,
				},
				{
					template = FLAME_CORE,
					colorSequence = fire.flame,
					emitCount = 8,
					lifetime = NumberRange.new(0.20, 0.38),
					size = ramp(3.0, 6.0),
					speed = NumberRange.new(6, 14),
					spreadAngle = spread(80),
				},
				{
					template = EMBER,
					colorSequence = fire.ember,
					emitCount = 50,
					lifetime = NumberRange.new(0.9, 1.9),
					size = ramp(0.7, 0),
					speed = NumberRange.new(20, 48),
					spreadAngle = spread(120),
				},
			} :: { VfxTypes.EmitterSpec },
			-- Most important first: past the piece cap the end of the list is
			-- what gets dropped.
			solids = {
				-- The pillar. Short-lived, because it hides the target.
				{
					motion = "crown",
					shape = "flame",
					flames = PILLAR_FLAMES,
					layers = FLAME_LAYERS,
					clearsCamera = true,
					count = 1,
					size = NumberRange.new(17, 19),
					colors = DROP_COLORS,
					lifetime = NumberRange.new(0.85, 0.85),
					onGround = true,
					radius = 0,
					popSec = 0.12,
					shrinkSec = 0.4,
				},
				{
					motion = "ring",
					radius = 14,
					colors = FIRE_RING_COLORS,
					lifetime = NumberRange.new(0.6, 0.6),
					startFraction = 0.15,
					growSec = 0.25,
					fadeSec = 0.3,
					strokeStuds = 1.8,
					offset = FIRE_RING_LIFT,
				},
				{
					motion = "ring",
					radius = 9,
					colors = SCORCH_COLORS,
					lifetime = NumberRange.new(2.1, 2.1),
					fillTransparency = 0.45,
					strokeStuds = 0.9,
					growSec = 0.18,
					fadeSec = 0.5,
					offset = SCORCH_LIFT,
				},
				-- The blast opening outward.
				{
					motion = "crown",
					shape = "flame",
					layers = FLAME_LAYERS,
					clearsCamera = true,
					count = 7,
					size = NumberRange.new(6, 11),
					disorder = 0.8,
					staggerSec = 0.16,
					colors = DROP_COLORS,
					lifetime = NumberRange.new(0.6, 0.9),
					onGround = true,
					radius = 6.5,
					tiltDeg = 18,
					delaySec = 0.06,
					popSec = 0.12,
					shrinkSec = 0.35,
				},
				-- Thrown high at 0.3 s, then a few low ones for the hit itself.
				thrownFlames(12, NumberRange.new(2.2, 3.8), NumberRange.new(1.10, 1.50), NumberRange.new(42, 60), 35, 75, 0.3),
				thrownFlames(6, NumberRange.new(1.8, 3), NumberRange.new(0.60, 0.90), NumberRange.new(24, 36), 80, 55),
				-- What is left: sparks drifting up off the scorched floor.
				{
					motion = "rise",
					shape = "ball",
					material = Enum.Material.Neon,
					count = 12,
					size = NumberRange.new(0.3, 0.6),
					colors = SPARK_COLORS,
					lifetime = NumberRange.new(1.0, 1.4),
					onGround = true,
					offset = Vector3.new(0, 1, 0),
					radius = 7,
					speed = NumberRange.new(2.5, 5),
					swayStuds = 0.6,
					delaySec = 0.4,
					staggerSec = 0.4,
					shrinkSec = 0.5,
				},
			} :: { VfxTypes.SolidSpec },
			light = { color = fire.light, brightness = 2.5, durationSec = 0.8 },
			sound = { soundId = context.sfx.infernoEruption, volume = 1.0 },
			totalDurationSec = 2.5,
			upward = true,
			anchor = "targetHumanoidRootPart",
		},

		-- A boss seeker's burst. Seekers pop often and in groups, so it stays
		-- this size however big Inferno gets.
		bomb_burst = {
			emitters = {
				{
					template = SMOKE,
					colorSequence = fire.smoke,
					emitCount = 18,
					lifetime = NumberRange.new(1.5, 2.4),
					size = ramp(5.0, 13.0),
					speed = NumberRange.new(6, 14),
					spreadAngle = spread(100),
					transparency = SMOKE_FADE,
				},
				{
					template = FLAME_BODY,
					lightInfluence = FLAME_BODY_LIGHT_INFLUENCE,
					colorSequence = fire.flame,
					emitCount = 32,
					lifetime = NumberRange.new(0.65, 1.10),
					size = grow(4.0, 9.0, 6.0),
					speed = NumberRange.new(20, 40),
					spreadAngle = spread(40),
					transparency = BODY_FADE,
				},
				{
					template = FLAME_CORE,
					colorSequence = fire.flame,
					emitCount = 8,
					lifetime = NumberRange.new(0.20, 0.38),
					size = ramp(3.0, 6.0),
					speed = NumberRange.new(6, 14),
					spreadAngle = spread(80),
				},
				{
					template = EMBER,
					colorSequence = fire.ember,
					emitCount = 44,
					lifetime = NumberRange.new(0.9, 1.9),
					size = ramp(0.7, 0),
					speed = NumberRange.new(20, 44),
					spreadAngle = spread(120),
				},
			} :: { VfxTypes.EmitterSpec },
			solids = {
				flameDrops(16, NumberRange.new(1.2, 2.2), NumberRange.new(0.90, 1.40), NumberRange.new(28, 48), 55, 55),
				{
					motion = "ring",
					radius = 6.5,
					colors = SCORCH_COLORS,
					lifetime = NumberRange.new(1.6, 1.6),
					fillTransparency = 0.45,
					strokeStuds = 0.8,
					growSec = 0.18,
				},
			} :: { VfxTypes.SolidSpec },
			light = { color = fire.light, brightness = 3.0, durationSec = 0.45 },
			sound = { soundId = context.sfx.infernoEruption, volume = 1.0 },
			totalDurationSec = 2.5,
			upward = true,
			anchor = "worldPosition",
		},
	}
end

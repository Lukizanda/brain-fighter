--!strict
----------------------------------------------------------------------
-- Effects/Red
----------------------------------------------------------------------
-- Red school, fire: Firebolt, Fireball, Inferno (casts, impacts, shots).
-- An entry here replaces the inline VfxConfig.EFFECTS entry of the same
-- id. Move an entry here when you rework it. This file cannot require
-- VfxConfig; take what you need from `context` (VfxTypes.EffectContext).
--
-- The three impacts share one build, and the tiers climb by shape:
--   body    flame flipbook drawn with alpha blending (see FLAME_BODY)
--   core    a few additive flame sprites, the short white-hot moment
--   embers  small additive sparks
--   smoke   charcoal, fading in behind the flame
--   solids  flying flame drops; Inferno adds a burning ring on the floor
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

local function flameDrops(
	count: number,
	size: NumberRange,
	lifetime: NumberRange,
	speed: NumberRange,
	spreadDeg: number,
	gravity: number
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
	}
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

		-- Inferno: a column thrown up off the target and a ring left burning on
		-- the floor. The flames that stay on the target are InfernoVfx.
		impact_damage_t3 = {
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
			},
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
			},
			light = { color = fire.light, brightness = 3.0, durationSec = 0.45 },
			sound = { soundId = context.sfx.infernoEruption, volume = 1.0 },
			totalDurationSec = 2.5,
			upward = true,
			anchor = "targetHumanoidRootPart",
		},
	}
end

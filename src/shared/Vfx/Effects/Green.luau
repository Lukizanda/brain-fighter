--!strict
----------------------------------------------------------------------
-- Effects/Green
----------------------------------------------------------------------
-- Green school, stone and growth: Mend, Stone Wall, Sanctuary.
-- An entry here replaces the inline VfxConfig.EFFECTS entry of the same
-- id. Move an entry here when you rework it. This file cannot require
-- VfxConfig; take what you need from `context` (VfxTypes.EffectContext).
--
-- Stone Wall has no entry: the wall itself reads in the gym, so its
-- effects are still the inline ones.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VfxTypes = require(ReplicatedStorage.Shared.Vfx.VfxTypes)

-- Two leaf greens and a pale one, so a spray keeps an edge on both cream
-- and dark walls. Rounded and lighter than a green letter block.
local LEAF_DEEP = Color3.fromRGB(36, 122, 50)
local LEAF_MID = Color3.fromRGB(88, 176, 46)
local LEAF_PALE = Color3.fromRGB(214, 238, 160)

-- Grey with a little green: stone, not a cactus.
local STONE = {
	Color3.fromRGB(122, 130, 110),
	Color3.fromRGB(94, 104, 88),
	Color3.fromRGB(150, 156, 132),
}
-- Outline, then fill.
local GROUND_RING = { Color3.fromRGB(40, 112, 46), Color3.fromRGB(132, 196, 80) }

-- The gym's painted floor sits above the collidable one, level with where a
-- ground ring draws by default, so the rings are raised over it.
local RING_LIFT = Vector3.new(0, 0.2, 0)

local LEAF_PROPORTIONS = Vector3.new(0.72, 1, 0.26)
local LEAF_SWAY_STUDS = 0.5
local LEAF_SWAY_HZ = 0.7
local LEAF_SPIN_DEG_PER_SEC = 60
local LEAF_POP_SEC = 0.1
local LEAF_SHRINK_SEC = 0.35

local HEAL_VOLUME = 0.75

-- Leaves that drift up from the floor round the point, starting `lift`
-- studs above it.
local function leaves(
	count: number,
	size: NumberRange,
	colors: { Color3 },
	radius: number,
	speed: NumberRange,
	lifetime: NumberRange,
	staggerSec: number,
	lift: number
): VfxTypes.SolidPieceSpec
	return {
		motion = "rise",
		shape = "leaf",
		count = count,
		size = size,
		proportions = LEAF_PROPORTIONS,
		colors = colors,
		lifetime = lifetime,
		radius = radius,
		speed = speed,
		swayStuds = LEAF_SWAY_STUDS,
		swayHz = LEAF_SWAY_HZ,
		spinDegPerSec = LEAF_SPIN_DEG_PER_SEC,
		staggerSec = staggerSec,
		popSec = LEAF_POP_SEC,
		shrinkSec = LEAF_SHRINK_SEC,
		onGround = true,
		offset = Vector3.new(0, lift, 0),
	}
end

-- Pale seeds that climb ahead of the leaves.
local function motes(
	count: number,
	size: NumberRange,
	radius: number,
	speed: NumberRange,
	lifetime: NumberRange,
	staggerSec: number,
	lift: number
): VfxTypes.SolidPieceSpec
	return {
		motion = "rise",
		shape = "ball",
		count = count,
		size = size,
		colors = { LEAF_PALE },
		lifetime = lifetime,
		radius = radius,
		speed = speed,
		swayStuds = 0.3,
		staggerSec = staggerSec,
		onGround = true,
		offset = Vector3.new(0, lift, 0),
	}
end

return function(context: VfxTypes.EffectContext): { [string]: VfxTypes.EffectSpec }
	-- The sparkle heal as it was before the rework. The boss eating letters
	-- and a scramble defuse keep it (their aliases in VfxConfig): neither
	-- should sprout leaves.
	local plainHeal: VfxTypes.EffectSpec = {
		emitters = {
			{
				template = "HealBurst",
				color = context.colors.green,
				durationSec = 1.8,
				rate = 12,
				lifetime = NumberRange.new(1.2, 1.8),
				size = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.0),
					NumberSequenceKeypoint.new(0.15, 0.35),
					NumberSequenceKeypoint.new(1.0, 0.0),
				}),
				speed = NumberRange.new(1, 3),
				spreadAngle = Vector2.new(22, 22),
				rotation = NumberRange.new(-180, 180),
				transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.2),
					NumberSequenceKeypoint.new(0.5, 0.0),
					NumberSequenceKeypoint.new(1.0, 1.0),
				}),
			},
		},
		sound = { soundId = context.sfx.healHit, volume = HEAL_VOLUME },
		totalDurationSec = 2.3,
		upward = true,
		anchor = "targetHumanoidRootPart",
	}

	return {
		plain_heal = plainHeal,

		-- Mend: a ring on the floor and a spray of leaves. Eleven pieces and
		-- gone in under 2 s, because it is cheap and cast often.
		impact_heal = {
			solids = {
				{
					motion = "ring",
					radius = 4.2,
					colors = GROUND_RING,
					lifetime = NumberRange.new(1.2, 1.2),
					fillTransparency = 0.45,
					growSec = 0.15,
					strokeStuds = 0.8,
					offset = RING_LIFT,
				},
				-- No stagger on the first leaves: they are what shows on the hit.
				leaves(5, NumberRange.new(3, 3.6), { LEAF_DEEP, LEAF_MID }, 3.8,
					NumberRange.new(2.8, 3.8), NumberRange.new(1.2, 1.5), 0, 1.5),
				leaves(3, NumberRange.new(2.7, 3.2), { LEAF_MID, LEAF_PALE }, 3.8,
					NumberRange.new(3.5, 4.8), NumberRange.new(1.1, 1.4), 0.2, 1),
				motes(2, NumberRange.new(0.7, 1), 3.8, NumberRange.new(4, 5.5),
					NumberRange.new(0.9, 1.3), 0.3, 2),
			},
			sound = { soundId = context.sfx.healHit, volume = HEAL_VOLUME },
			totalDurationSec = 1.8,
			anchor = "targetHumanoidRootPart",
		},

		-- Sanctuary (tier 3, picked by VfxConfig.resolveImpactId): standing
		-- stones round a wide ring, moss at their feet, a few seeds climbing.
		-- It plays round the caster with the camera close behind, so the
		-- stones stay below chest height; taller or nearer, they hide the
		-- player. No leaves overhead: a canopy filled the top of the caster's
		-- screen and, from 50 studs, floated apart from the stones as a
		-- second effect. The stones also leave room for the shield shell.
		impact_heal_t3 = {
			solids = {
				{
					motion = "ring",
					radius = 8,
					colors = GROUND_RING,
					lifetime = NumberRange.new(2.6, 2.6),
					fillTransparency = 0.5,
					growSec = 0.2,
					strokeStuds = 1.1,
					offset = RING_LIFT,
				},
				{
					-- The stretched sphere of "leaf" is the rounded stone here.
					motion = "crown",
					shape = "leaf",
					material = Enum.Material.Slate,
					count = 8,
					size = NumberRange.new(3.4, 4.4),
					proportions = Vector3.new(0.44, 1, 0.74),
					colors = STONE,
					lifetime = NumberRange.new(2.5, 2.7),
					radius = 6.4,
					tiltDeg = 8,
					twistDeg = 18,
					onGround = true,
					popSec = 0.22,
					shrinkSec = 0.45,
				},
				{
					motion = "crown",
					shape = "leaf",
					count = 9,
					size = NumberRange.new(1.5, 2.2),
					proportions = Vector3.new(0.6, 1, 0.8),
					colors = { LEAF_DEEP, LEAF_MID },
					lifetime = NumberRange.new(2.5, 2.7),
					radius = 7.2,
					tiltDeg = 38,
					twistDeg = 60,
					onGround = true,
					popSec = 0.25,
					shrinkSec = 0.45,
				},
				motes(5, NumberRange.new(0.8, 1.2), 6.4, NumberRange.new(4, 6),
					NumberRange.new(1.5, 2.1), 0.6, 2),
			},
			sound = { soundId = context.sfx.healHit, volume = HEAL_VOLUME },
			totalDurationSec = 2.8,
			anchor = "targetHumanoidRootPart",
		},
	}
end

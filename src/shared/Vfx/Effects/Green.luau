--!strict
----------------------------------------------------------------------
-- Effects/Green
----------------------------------------------------------------------
-- Green school, stone and growth: Mend, Stone Wall, Pootunia.
-- An entry here replaces the inline VfxConfig.EFFECTS entry of the same
-- id. Move an entry here when you rework it. This file cannot require
-- VfxConfig; take what you need from `context` (VfxTypes.EffectContext).
--
-- Stone Wall has no entry: the wall itself reads in the gym, so its
-- effects are still the inline ones.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PootuniaConstants = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local VfxTypes = require(ReplicatedStorage.Shared.Vfx.VfxTypes)

-- Two leaf greens and a pale one, so a spray keeps an edge on both cream
-- and dark walls. Rounded and lighter than a green letter block.
local LEAF_DEEP = Color3.fromRGB(36, 122, 50)
local LEAF_MID = Color3.fromRGB(88, 176, 46)
local LEAF_PALE = Color3.fromRGB(214, 238, 160)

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

local Pootunia = PootuniaConstants.Vfx

-- Pootunia: floor dust, onion skin, scent, stink.
local DUST = { Color3.fromRGB(214, 196, 164), Color3.fromRGB(186, 164, 128) }
local ONION = { Color3.fromRGB(204, 88, 170), Color3.fromRGB(246, 206, 230) }
local SCENT = { Color3.fromRGB(255, 176, 214), Color3.fromRGB(190, 232, 150) }
local STINK = { Color3.fromRGB(196, 214, 120), Color3.fromRGB(222, 200, 226) }
local PUFF = { Color3.fromRGB(255, 246, 214), LEAF_PALE }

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

-- Pieces thrown out of a point: Pootunia's soil, puffs and skins.
local function thrown(
	shape: VfxTypes.SolidShape,
	count: number,
	size: NumberRange,
	colors: { Color3 },
	speed: NumberRange,
	spreadDeg: number,
	gravity: number,
	lifetime: NumberRange
): VfxTypes.SolidPieceSpec
	return {
		motion = "burst",
		shape = shape,
		count = count,
		size = size,
		colors = colors,
		speed = speed,
		spreadDeg = spreadDeg,
		gravity = gravity,
		lifetime = lifetime,
		spinDegPerSec = 240,
		popSec = 0.05,
		shrinkSec = 0.2,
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

		-- Pootunia (client/Vfx/PootuniaVfx draws the plant and plays these).
		-- The big skins that fly off are the plant's own, so none are thrown
		-- here.
		[Pootunia.SPROUT] = {
			sound = { soundId = context.sfx.plantSprout, volume = 0.55 },
			solids = {
				thrown("ball", 8, NumberRange.new(1, 1.6), DUST,
					NumberRange.new(10, 14), 90, 6, NumberRange.new(0.4, 0.55)),
			},
			totalDurationSec = 0.8,
			anchor = "worldPosition",
		},
		-- Before the puff: the bomb leaves partway into the sound.
		[Pootunia.TOOT] = {
			sound = { soundId = context.sfx.seedShot, volume = 0.13, pitchRange = context.sfxJitter },
			totalDurationSec = 0.3,
			anchor = "worldPosition",
		},
		-- Played with "up" along the shot. Silent: TOOT is its sound.
		[Pootunia.SHOT] = {
			solids = {
				thrown("ball", 4, NumberRange.new(0.6, 1), PUFF,
					NumberRange.new(5, 9), 34, 0, NumberRange.new(0.3, 0.42)),
				thrown("leaf", 2, NumberRange.new(0.5, 0.7), ONION,
					NumberRange.new(6, 9), 45, 12, NumberRange.new(0.4, 0.6)),
			},
			totalDurationSec = 0.6,
			anchor = "worldPosition",
		},
		[Pootunia.HURT] = {
			sound = { soundId = context.sfx.plantHurt, volume = 0.6 },
			solids = {
				thrown("ball", 5, NumberRange.new(0.7, 1.2), PUFF,
					NumberRange.new(8, 12), 80, 4, NumberRange.new(0.35, 0.5)),
			},
			totalDurationSec = 0.6,
			anchor = "worldPosition",
		},
		[Pootunia.LEAK] = {
			solids = {
				thrown("ball", 2, NumberRange.new(0.45, 0.75), PUFF,
					NumberRange.new(4, 6), 70, -3, NumberRange.new(0.5, 0.7)),
			},
			totalDurationSec = 0.7,
			anchor = "worldPosition",
		},
		-- Slow and see-through: over the heal ring for as long as it stands.
		[Pootunia.SCENT] = {
			solids = {
				{
					motion = "burst",
					shape = "ball",
					count = 2,
					size = NumberRange.new(0.6, 1),
					colors = SCENT,
					speed = NumberRange.new(1.8, 2.8),
					spreadDeg = 88,
					gravity = -0.3,
					lifetime = NumberRange.new(2, 2.6),
					popSec = 0.4,
					shrinkSec = 0.8,
					transparency = NumberSequence.new(0.45, 0.8),
				},
			},
			totalDurationSec = 2.6,
			anchor = "worldPosition",
		},
		-- One sound for the flight and the pop, so BURST has none.
		[Pootunia.DEFLATE] = {
			sound = { soundId = context.sfx.plantDie, volume = 0.8 },
			solids = {
				thrown("ball", 6, NumberRange.new(0.8, 1.3), PUFF,
					NumberRange.new(6, 10), 90, 0, NumberRange.new(0.35, 0.5)),
			},
			totalDurationSec = 0.8,
			anchor = "worldPosition",
		},
		[Pootunia.BURST] = {
			solids = {
				thrown("ball", 5, NumberRange.new(1.2, 2), PUFF,
					NumberRange.new(5, 9), 180, 0, NumberRange.new(0.25, 0.35)),
				thrown("leaf", 7, NumberRange.new(0.9, 1.5), ONION,
					NumberRange.new(9, 15), 180, 26, NumberRange.new(0.35, 0.45)),
				thrown("leaf", 4, NumberRange.new(1, 1.5), { LEAF_DEEP, LEAF_MID },
					NumberRange.new(8, 13), 180, 26, NumberRange.new(0.35, 0.45)),
			},
			totalDurationSec = 0.6,
			anchor = "worldPosition",
		},
		[Pootunia.WILT] = {
			sound = { soundId = context.sfx.plantWilt, volume = 0.28 },
			solids = {
				thrown("ball", 3, NumberRange.new(0.7, 1.1), PUFF,
					NumberRange.new(2, 3.5), 40, -2, NumberRange.new(0.8, 1.1)),
			},
			totalDurationSec = 1.3,
			anchor = "worldPosition",
		},

		-- Where a bomb lands: a splat of skins in a puff of stink as wide as the
		-- blast. `seedHit` stands in until it has a sound of its own.
		[Pootunia.BOMB_BURST] = {
			sound = { soundId = context.sfx.seedHit, volume = 0.6, pitchRange = context.sfxJitter },
			solids = {
				thrown("ball", 7, NumberRange.new(1.6, 2.5), STINK,
					NumberRange.new(7, 11), 88, -4, NumberRange.new(0.45, 0.65)),
				thrown("leaf", 8, NumberRange.new(1, 1.6), ONION,
					NumberRange.new(12, 18), 75, 40, NumberRange.new(0.45, 0.65)),
			},
			totalDurationSec = 0.7,
			anchor = "worldPosition",
		},
		[Pootunia.HEAL_START] = {
			sound = { soundId = context.sfx.plantHeal, volume = 0.25 },
			totalDurationSec = 0.6,
			anchor = "caster",
		},
		[Pootunia.TARGET_PICKED] = {
			sound = { soundId = context.sfx.targetMark, volume = 1 },
			totalDurationSec = 0.2,
			anchor = "worldPosition",
		},
	}
end

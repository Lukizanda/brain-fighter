--!strict

----------------------------------------------------------------------
-- PootuniaConstants
----------------------------------------------------------------------
-- The vocabulary and look of Pootunia, the green tier 3 turret plant
-- (wiki/design/pvp-spells.md § Pootunia). Shared by the server code that runs
-- a plant and the client code that draws it. What it costs, hits for, heals
-- and how long it lasts belongs in SpellRegistry with every other spell.
--
-- The contract itself is at the top of client/Vfx/PootuniaVfx.
----------------------------------------------------------------------

-- The three beats of a shot before the bomb leaves; WINDUP_SEC is their sum.
local SWELL_SEC = 0.35
local SQUASH_SEC = 0.25
local EXTEND_SEC = 0.12

return {
	-- On the marker part that stands for a plant in the world.
	TAG = "Pootunia",
	MARKER_NAME = "Pootunia",
	-- ObjectValue under the marker: the Model or BasePart it is aiming at.
	TARGET_VALUE_NAME = "Target",

	-- Set on the marker before it is parented, so they arrive with it.
	Attribute = {
		-- UserId of the caster; 0 for the duel bot.
		OWNER_ID = "_plantOwnerId",
		HEAL_RADIUS = "_plantHealRadius",
		-- GetServerTimeNow() stamps.
		PLANTED_AT = "_plantPlantedAt",
		ENDS_AT = "_plantEndsAt",
		-- 0 to 1. Zero is a kill.
		HEALTH = "_plantHealth",
		-- Stamp of the latest shot; may be up to WINDUP_SEC ahead.
		SHOT_AT = "_plantShotAt",
		-- Vector3: where its seed is thrown from, when its caster has no hand
		-- to be seen.
		THROWN_FROM = "_plantThrownFrom",
	},

	-- One bomb, then its cloud: an anchored part on the floor where it will
	-- land. Set the attributes before parenting it; destroy it as the cloud ends.
	BOMB_TAG = "PootuniaBomb",
	BOMB_MARKER_NAME = "PootuniaBomb",
	BombAttribute = {
		-- Vector3: the plant's tip, TIP_HEIGHT_STUDS over its marker.
		FROM = "_bombFrom",
		-- GetServerTimeNow() stamps.
		FIRED_AT = "_bombFiredAt",
		LANDS_AT = "_bombLandsAt",
		CLOUD_ENDS_AT = "_bombCloudEndsAt",
		-- The blast and the cloud, in studs.
		RADIUS = "_bombRadius",
		-- As the plant's OWNER_ID.
		OWNER_ID = "_bombOwnerId",
	},

	-- On a character being healed: a stamp, renewed by each heal tick. The
	-- sign goes by itself when it passes.
	HEALING_UNTIL_ATTRIBUTE = "_plantHealingUntil",

	-- VfxConfig.EFFECTS keys, all in Effects/Green, where their sounds are.
	Vfx = {
		SPROUT = "pootunia_sprout",
		-- The sound of a shot, SHOT_SOUND_LEAD_SEC before SHOT, its puff.
		TOOT = "pootunia_toot",
		SHOT = "pootunia_shot",
		HURT = "pootunia_hurt",
		-- A hurt plant leaking, over and over.
		LEAK = "pootunia_leak",
		-- Killed: DEFLATE as it is let go, KILL_SWELL_SEC after the kill. Its
		-- sound runs through the pop, so BURST, at the pop, is silent.
		DEFLATE = "pootunia_deflate",
		BURST = "pootunia_burst",
		WILT = "pootunia_wilt",
		-- Where a bomb lands.
		BOMB_BURST = "pootunia_bomb_burst",
		-- Puffs drifting out over the heal ring, over and over.
		SCENT = "pootunia_scent",
		-- When a player starts being healed, and every HEAL_SOUND_EVERY_SEC.
		HEAL_START = "pootunia_heal_start",
		-- When a tap picks a target.
		TARGET_PICKED = "target_picked",
	},

	-- Where a bomb leaves the plant, straight above its marker: the tip at the
	-- full stretch of a shot, whatever the plant's health.
	TIP_HEIGHT_STUDS = 8.6,
	-- Keep the marker this long after writing HEALTH 0. Destroyed in the same
	-- frame, the zero never reaches a client and the plant shrinks away
	-- instead of bursting.
	KILL_LINGER_SEC = 0.5,
	-- The whole bulb at rest, for a hit box standing on the marker.
	BODY_SIZE = Vector3.new(4.4, 6.8, 4.4),

	----------------------------------------------------------------------
	-- The plant's life. What it is made of, and how tall, is in
	-- client/Vfx/PootuniaBody.
	----------------------------------------------------------------------
	-- First its caster throws a seed, which each client draws from when it
	-- hears of the plant. It leaves the hand as the arm comes up, and lands this
	-- long after...
	SEED_SEC = 0.4,
	-- ...but never later than this after the cast, or the plant would still be
	-- opening as it winds up for its first bomb.
	SEED_LANDS_BY_SEC = 0.75,
	SEED_SCALE = 1.6,
	-- The top of its arc over the straight line.
	SEED_RISE_STUDS = 3.5,
	SEED_TUMBLES = 1.5,
	SEED_TRAIL_COLOR = Color3.fromRGB(150, 220, 110),
	SEED_TRAIL_WIDTH_STUDS = 0.9,
	SEED_TRAIL_SEC = 0.2,
	-- Roblox's own R15 tool slash, from where the arm hangs to where it is up in
	-- front (0.2 to 0.5 s into it): an underarm toss. The hand lets go
	-- THROW_RELEASE_SEC after the start, 0.47 s into the animation.
	THROW_ANIMATION_ID = "rbxassetid://522635514",
	THROW_FROM_SEC = 0.2,
	THROW_SPEED = 1.5,
	THROW_RELEASE_SEC = 0.18,
	THROW_FADE_SEC = 0.05,

	-- The bulb pushes up out of the floor, the roots grab, the tip pops open.
	-- Each starts before the last has finished.
	RISE_SEC = 0.5,
	-- How deep it starts, a little more than its height.
	RISE_FROM_STUDS = 8,
	ROOTS_FROM_SEC = 0.32,
	ROOTS_SEC = 0.3,
	OPEN_FROM_SEC = 0.5,
	OPEN_SEC = 0.35,

	BREATHE_HZ = 0.45,
	BREATHE_SHARE = 0.03,
	SWAY_HZ = 0.3,
	SWAY_STUDS = 0.22,
	-- Higher turns faster.
	TURN_RATE = 6,

	-- A shot: it swells from the bottom up, squashes down and holds, then
	-- springs up tall and thin. The bomb leaves at full stretch, on the stamp,
	-- and it wobbles back to rest.
	WINDUP_SEC = SWELL_SEC + SQUASH_SEC + EXTEND_SEC,
	SWELL_SEC = SWELL_SEC,
	SQUASH_SEC = SQUASH_SEC,
	EXTEND_SEC = EXTEND_SEC,
	-- Of the squash, the share spent going down; the rest is the hold.
	SQUASH_SINK_SHARE = 0.55,
	-- Of the swell, the share after which the upper half follows the lower.
	SWELL_MID_FROM = 0.35,
	-- What each beat adds to the widths and the height at rest. `lean`: studs
	-- away from the target. `reach`: 1 puts the tip at TIP_HEIGHT_STUDS.
	ShotShape = {
		REST = { low = 0, mid = 0, top = 0, high = 0, lean = 0, flare = 0, reach = 0 },
		SWELLED = { low = 0.42, mid = 0.45, top = 0.15, high = 0.08, lean = 0.2, flare = -0.2, reach = 0 },
		SQUASHED = { low = 0.55, mid = 0.55, top = 0.35, high = -0.42, lean = 0.5, flare = -0.4, reach = 0 },
		STRETCHED = { low = -0.24, mid = -0.24, top = -0.05, high = 0, lean = 0, flare = 0.5, reach = 1 },
	},
	RECOIL_SEC = 0.55,
	RECOIL_BOUNCES = 1.75,
	-- Killed part way, it drops the shot this fast.
	SHOT_DROP_SEC = 0.1,
	-- The bomb leaves this far into the toot.
	SHOT_SOUND_LEAD_SEC = 0.08,
	-- A stamp older than this is not news: a late joiner draws no puff.
	SHOT_NEWS_SEC = 0.3,

	-- Hurt: skins come off in proportion, the last at this health, so half
	-- health leaves one of eight and shows a smaller, paler onion.
	BARE_AT_HEALTH = 0.44,
	PEEL_SEC = 0.2,
	HURT_SAG = 0.2,
	HURT_SHAKE_SEC = 0.5,
	-- A boss's laser hits faster than this; the shake and the cue do not repeat on each.
	HURT_GAP_SEC = 0.3,
	HURT_SHAKE_STUDS = 0.7,
	HURT_SHAKE_HZ = 6,
	LEAK_EVERY_SEC = 0.55,

	SCENT_EVERY_SEC = 0.9,

	LOOSE_SKIN_LIFE_SEC = 1.4,
	LOOSE_SKIN_SPEED = NumberRange.new(4, 7),
	LOOSE_SKIN_LIFT = NumberRange.new(3, 6),
	LOOSE_SKIN_GRAVITY = 13,
	LOOSE_SKIN_SPIN = NumberRange.new(2, 5),
	LOOSE_SKIN_SHRINK_SEC = 0.3,

	-- Killed: it swells and trembles for a beat, is let go like a balloon,
	-- then pops. Looks only; it stopped working at the kill. The beat also
	-- lets a Fireball's explosion fade before the balloon is heard.
	KILL_SWELL_SEC = 0.5,
	KILL_SWELL_WIDE = 1.22,
	KILL_SWELL_HIGH = 1.08,
	-- Holding it in: the neck is pinched.
	KILL_SWELL_PINCH = 0.7,
	KILL_TREMBLE_HZ = 14,
	KILL_TREMBLE_STUDS = 0.4,
	KILL_TREMBLE_SHARE = 0.03,
	-- The snap in the plantDie sound: a change here needs a new render.
	DEFLATE_SEC = 0.47,
	DEFLATE_RISE_STUDS = 5,
	DEFLATE_WANDER_STUDS = 2.6,
	DEFLATE_TURNS = 2,
	DEFLATE_TIP_DEG = 75,
	DEFLATE_TO_SCALE = 0.5,
	-- Skins it sheds on the way, one by one. The others go in the burst.
	DEFLATE_SHED = 4,
	-- The last skins are gone as the sound ends.
	BURST_SKIN_LIFE_SEC = 0.45,

	WILT_SEC = 1.3,
	-- Dry straw. Not brown: with this name, a brown mound reads as something
	-- else.
	WILT_COLOR = Color3.fromRGB(214, 196, 142),
	WILT_FADE = 0.8,
	WILT_HIGH = 0.68,
	WILT_WIDE = 1.05,
	WILT_LEAN_STUDS = 2,
	-- The share of the wilt after which it sinks away.
	WILT_SINK_FROM = 0.75,
	-- Removed by neither a kill nor its time (its owner fell, the round ended).
	VANISH_SEC = 0.25,

	-- In the way of this player's own character, it goes this see-through. High,
	-- because its pieces overlap and each one shows.
	SEE_THROUGH = 0.86,
	SEE_THROUGH_RATE = 10,
	SEE_THROUGH_MARGIN_STUDS = 0.6,

	----------------------------------------------------------------------
	-- The bombs
	----------------------------------------------------------------------
	-- The arc's top over the straight line from tip to floor. It has to clear
	-- an 8 stud cabinet with the target close behind it. The bomb tops out
	-- about 24 over the floor, and an arena's lamps have to hang above that.
	BOMB_RISE_STUDS = 20,
	-- Over 1 the bomb slows down along the floor, so it comes down steeply.
	BOMB_DRAG = 1.7,
	BOMB_TUMBLES = 1.5,
	-- It leaves the tip small and swells up.
	BOMB_GROW_SEC = 0.2,
	BOMB_GROW_FROM = 0.45,
	-- Of the baby onion in PootuniaBody.
	BOMB_SCALE = 1.8,
	-- Its middle is this far over the floor as it lands.
	BOMB_LAND_HEIGHT_STUDS = 1.2,
	BOMB_TRAIL_COLOR = Color3.fromRGB(196, 214, 120),
	BOMB_TRAIL_WIDTH_STUDS = 2,
	BOMB_TRAIL_SEC = 0.25,
	-- A marker removed this long before its landing has still landed: the
	-- clocks of two machines never quite agree.
	BOMB_EARLY_SEC = 0.12,
	-- Someone new to it draws no burst for one that landed longer ago.
	BOMB_NEWS_SEC = 0.3,
	-- The landing circle, whose outer edge is the exact blast. One that can
	-- hurt this player is strong pink; pink is neither Blizzard's blue, the
	-- heal's green, nor the boss's orange and violet. Their own side's is a
	-- thin pale one.
	BOMB_RING_LIFT_STUDS = 0.25,
	DangerRing = {
		color = Color3.fromRGB(214, 12, 92),
		fillColor = Color3.fromRGB(255, 84, 156),
		strokeStuds = 0.8,
		outlineTransparency = 0,
		fillTransparency = 0.45,
	},
	OwnSideRing = {
		color = Color3.fromRGB(255, 196, 222),
		fillColor = Color3.fromRGB(255, 196, 222),
		strokeStuds = 0.3,
		outlineTransparency = 0.35,
		fillTransparency = 0.8,
	},

	-- The stink cloud: soft gas over the whole circle, low enough to see a
	-- fighter's head and the letters over it. The circle's edge stays under it,
	-- its fill gone, until it stops hurting; then the gas thins out.
	Cloud = {
		TEXTURE = "rbxasset://textures/particles/smoke_main.dds",
		COLOR = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(214, 222, 96)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(150, 178, 58)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(122, 138, 70)),
		}),
		-- Under this over the floor.
		HEIGHT_STUDS = 1.5,
		-- Puffs start inside the circle, so their soft edge ends about on it.
		RADIUS_SHARE = 0.72,
		SIZE = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 2.5),
			NumberSequenceKeypoint.new(0.3, 5),
			NumberSequenceKeypoint.new(1, 6.5),
		}),
		RIVAL_TRANSPARENCY = 0.35,
		OWN_TRANSPARENCY = 0.6,
		LIFETIME = NumberRange.new(1.2, 1.9),
		RISE = NumberRange.new(0.3, 1.1),
		SPIN_DEG_PER_SEC = NumberRange.new(-35, 35),
		-- Puffs a second for each square stud, and at once as it bursts.
		RATE_PER_STUD2 = 0.17,
		BURST_PER_STUD2 = 0.14,
		REDUCED_SHARE = 0.5,
		LIGHT_INFLUENCE = 0.35,
	},

	----------------------------------------------------------------------
	-- The heal
	----------------------------------------------------------------------
	-- Thinner, paler and unfilled beside Blizzard's ring, which is dark blue
	-- and fills up. Only its own side sees it.
	HEAL_RING_COLOR = Color3.fromRGB(70, 168, 62),
	HEAL_RING_FILL_COLOR = Color3.fromRGB(150, 220, 110),
	HEAL_RING_STROKE_STUDS = 0.45,
	HEAL_RING_OUTLINE_TRANSPARENCY = 0.45,
	HEAL_RING_FILL_TRANSPARENCY = 0.82,
	-- The gym's painted floor sits above the collidable one.
	HEAL_RING_LIFT_STUDS = 0.2,
	HEAL_RING_GROW_SEC = 0.4,

	SIGN_COUNT = 3,
	SIGN_REDUCED_COUNT = 2,
	SIGN_LENGTH_STUDS = 0.75,
	SIGN_THICKNESS_STUDS = 0.26,
	SIGN_COLOR = Color3.fromRGB(64, 184, 56),
	SIGN_ORBIT_STUDS = 1.9,
	SIGN_FROM_STUDS = -2,
	SIGN_TO_STUDS = 2.6,
	SIGN_RISE_SEC = 1.6,
	SIGN_TURNS_PER_SEC = 0.12,
	SIGN_FADE_SEC = 0.3,
	HEAL_SOUND_EVERY_SEC = 2,

	----------------------------------------------------------------------
	-- The target marker
	----------------------------------------------------------------------
	Marker = {
		COLOR = Color3.fromRGB(255, 255, 255),
		EDGE_COLOR = Color3.fromRGB(24, 20, 34),
		-- Studs scale with distance; the pixels are a floor for a phone.
		EXTRA_PX = 22,
		CORNER_LENGTH = 0.3,
		CORNER_THICKNESS = 0.085,
		EDGE = 0.022,
		-- The arrow, as shares of the frame's side.
		CHEVRON_SIDE = 0.55,
		CHEVRON_GAP = 0.06,
		CHEVRON_BAR_LENGTH = 0.66,
		CHEVRON_BAR_THICKNESS = 0.24,
		CHEVRON_EDGE = 0.07,
		-- Toward the camera, so the target's own body does not cover it.
		FORWARD_STUDS = 2.5,
		POP_FROM_SCALE = 1.7,
		POP_SEC = 0.18,
		BOB = 0.06,
		BOB_SEC = 0.45,
		-- The frame's side, and where its foot is over the part given. With an
		-- `arrowFoot` the arrow stands there; without, just over the frame.
		Shape = {
			plant = { size = 5.6, foot = -0.3, arrowFoot = 8.1 :: number? },
			player = { size = 6, foot = -3, arrowFoot = nil :: number? },
		},
	},
}

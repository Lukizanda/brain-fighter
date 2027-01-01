--!strict

----------------------------------------------------------------------
-- BossConstants
----------------------------------------------------------------------
-- Tunable values for boss *behaviour*, as opposed to boss *identity*.
--
-- The split against [[BossConfig]] is deliberate: BossConfig is a
-- registry of boss types, and every number in it (maxHealth, attackRange,
-- a skill's projectile count) describes one particular boss and is meant
-- to differ between entries. The numbers here hold for every boss and are
-- read by the shared machinery — the spawner, the state table — which has
-- no type spec to consult at the point it needs them.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

local L = Locale.line

-- A placeholder part welded onto a boss built from the plain Patroller rig.
export type RigPartSpec = {
	name: string,
	size: Vector3,
	shape: Enum.PartType?,
	color: BrickColor,
	material: Enum.Material,
	transparency: number,
	localOffset: CFrame, -- from the root part
	partName: string, -- value for the BossPartName attribute
}

local BossConstants = {
	-- ============================================================
	-- Spawning
	-- ============================================================
	-- How far above the BossPoint's top surface a boss is placed. It is
	-- dropped rather than seated so the physics solver settles the rig on
	-- the floor itself; scaled rigs have hip heights that do not match
	-- their authored geometry and a seated spawn leaves them clipped in.
	SPAWN_Y_OFFSET = 12, -- studs

	-- Where the HP billboard sits. Two values because the anchor differs:
	-- a rig with a Head part gets the label just above it, and a rig
	-- without one (the custom BossBrain) is anchored at the root part and
	-- needs the extra height to clear the body, its cap and the neurons
	-- circling over it. That one stands on its anchor
	-- (LABEL_SIZE_OFFSET_ROOT): the label keeps its size on screen, so
	-- centred there it would cover the boss from far away.
	LABEL_OFFSET_HEAD = Vector3.new(0, 5, 0),
	LABEL_OFFSET_ROOT = Vector3.new(0, 14.5, 0),
	LABEL_SIZE_OFFSET_ROOT = Vector2.new(0, 0.5),
	LABEL_SIZE = UDim2.fromOffset(220, 55),
	LABEL_NAME = "BossLabel",
	LABEL_TEXT = L("boss.name", "PROFESSOR BRAIN"),
	LABEL_TEXT_COLOR = Color3.new(1, 1, 1),
	LABEL_BACKGROUND_COLOR = Color3.fromRGB(120, 0, 0),
	LABEL_BACKGROUND_TRANSPARENCY = 0.25,

	-- Only on a boss with no rig of its own (BossTypeSpec.rigName).
	RIG_PARTS = {
		{
			name = "ShieldPart",
			size = Vector3.new(8, 10, 0.5),
			color = BrickColor.new("Bright blue"),
			material = Enum.Material.Neon,
			transparency = 0.55,
			localOffset = CFrame.new(0, 0, -5),
			partName = "Shield",
		},
		{
			name = "LeftArmCore",
			size = Vector3.new(2.5, 2.5, 2.5),
			shape = Enum.PartType.Ball,
			color = BrickColor.new("Bright orange"),
			material = Enum.Material.Neon,
			transparency = 0.3,
			localOffset = CFrame.new(-5, 1.5, 0),
			partName = "LeftArm",
		},
	} :: { RigPartSpec },

	-- ============================================================
	-- Hunger (the boss eating letter blocks; numbers live in BossConfig)
	-- ============================================================
	-- Cause string on the heal request, for the Health log.
	HUNGER_HEAL_CAUSE = "BossHunger",
	-- VfxConfig.EFFECTS id played on the boss when a bite actually healed it.
	-- Borrows the heal burst's look; the sound is its own.
	HUNGER_HEAL_VFX = "boss_eat",

	-- ============================================================
	-- Bomb lob (Boss/Scripts/BossBombs; the rest is in BombConstants)
	-- ============================================================
	-- The attack name the boss's selection carries for a lob. It is not a
	-- skill in BossTypeSpec.skills: a lob delivers a bomb, not a SkillSpec.
	-- The windup borrows the FireballVolley's animation.
	VOLLEY_ATTACK = "FireballVolley",
	BOMB_LOB_ATTACK = "BombLob",
	-- The tracking beam from the eyes (Boss/Scripts/BossEyeLaser).
	EYE_LASER_ATTACK = "EyeLaser",
	GROUND_SLAM_ATTACK = "GroundSlam",
	-- The slam it jumps to (Boss/Scripts/BossLeap).
	LEAP_SLAM_ATTACK = "LeapSlam",
	-- The ranged attacks a due lob takes the place of.
	LOB_REPLACES = { FireballVolley = true, EyeLaser = true } :: { [string]: boolean },

	-- ============================================================
	-- Word ward (Boss/Scripts/BossWard; numbers live in BossConfig)
	-- ============================================================
	-- VfxConfig.EFFECTS ids played at the boss through VfxBroadcast as the
	-- ward goes up and as it breaks. Each borrows a look and has its own sound.
	WARD_UP_VFX = "boss_ward_up",
	WARD_DOWN_VFX = "boss_ward_break",
	-- While the ward holds, a ring at the orbit radius pulses round the boss
	-- this often, each lasting this long, in this colour.
	WARD_PULSE_EVERY_SEC = 1.5,
	WARD_RING_SEC = 0.6,
	WARD_RING_COLOR = Color3.fromRGB(120, 200, 255),
	-- The ward goes up when the boss's health is within this of the line
	-- (Humanoid.Health is a 32-bit float, so "exactly on it" is not safe).
	WARD_HEALTH_TOLERANCE = 0.01,

	-- ============================================================
	-- Attacks
	-- ============================================================
	-- Height above the root part that an attack is delivered from, so
	-- projectiles leave the body rather than the floor it stands on.
	ATTACK_ORIGIN_HEIGHT = 2, -- studs

	-- Where a leap may land (Boss/Scripts/BossLeap), in studs.
	LEAP = {
		-- The body: half its width, and from where to where over the floor it
		-- needs room. Anything lower than BODY_BOTTOM it just stands over.
		BODY_RADIUS = 5,
		BODY_BOTTOM = 2.5,
		BODY_TOP = 11,
		-- Floor is looked for at this many points round its edge, this far up
		-- and down.
		EDGE_RAYS = 8,
		EDGE_STEP_STUDS = 3,
		-- When the spot under the target will not do, others are tried on
		-- rings round it, this far apart and up to this far out, at this many
		-- points each. Less than the circle's radius, so the target still has
		-- to move.
		RING_STEP_STUDS = 2,
		MAX_OFF_STUDS = 8,
		RING_POINTS = 8,
		-- How far under the target and the boss to look for the floor, and how
		-- much higher or lower than the boss's it may be.
		FLOOR_DEPTH = 20,
		MAX_FLOOR_CHANGE = 4,
		-- The ground between is checked for gaps this often, and for anything
		-- standing this much higher than the boss's floor.
		PATH_STEP_STUDS = 4,
		PATH_MAX_RISE = 16,
		-- The jump (LeapPath): how high, and how much of it goes up and comes
		-- down. What is left between is the hang.
		ARC_STUDS = 30,
		RISE_SHARE = 0.5,
		FALL_SHARE = 0.2,
	},

	-- Fallback gap between attacks, used only when the active phase spec
	-- carries no attackCooldown of its own. Every shipped phase does, so
	-- this is the "a new phase forgot one" guard rather than a tuning dial.
	DEFAULT_ATTACK_COOLDOWN_SEC = 4,

	-- Cross-fade of the windup and walk tracks.
	ANIMATION_FADE_SEC = 0.1,

	-- ============================================================
	-- Published intent (read by the client puppet, wiki/design/boss-movement.md)
	-- ============================================================
	-- The boss Model's current phase index, set at spawn and on every
	-- phase change.
	PHASE_ATTRIBUTE = "Phase",
	-- The attack being prepared (EyeLaser / GroundSlam / LeapSlam / BombLob),
	-- set on entering AttackPrep and cleared on entering Cooldown, or before
	-- WindupEndsAt when the attack is taken back (the boss was frozen):
	-- whatever warns of it ends then.
	PENDING_ATTACK_ATTRIBUTE = "PendingAttack",
	-- When that attack lands, in workspace:GetServerTimeNow() time. For an
	-- aoe this includes the delivery's own windup, so it is the moment the
	-- circle fires.
	WINDUP_ENDS_AT_ATTRIBUTE = "WindupEndsAt",
	-- A leaping slam: where the boss's root leaves from and comes down
	-- (Vector3), and the height of the floor there. Set before PendingAttack,
	-- cleared with it.
	LEAP_FROM_ATTRIBUTE = "LeapFrom",
	LEAP_TO_ATTRIBUTE = "LeapTo",
	LEAP_FLOOR_Y_ATTRIBUTE = "LeapFloorY",
	-- The UserId of the player it is aimed at.
	LEAP_TARGET_ATTRIBUTE = "LeapTarget",
	-- The eye laser. These are set as its charge begins and cleared
	-- together when the beam ends, early or not; nil = no laser.
	-- Where it points (Vector3; the beam runs from the eyes through here and
	-- on to whatever it hits).
	LASER_AIM_ATTRIBUTE = "LaserAimAt",
	-- Who it chases (UserId, nil for nobody) and where it points measured from
	-- where the server aims at them (Vector3, EyeLaserRules.aimPointFor). The
	-- server sees a runner a few studs behind where they see themselves, so
	-- clients draw the burning beam at this gap from the player they see:
	-- drawn in world space it hits people it does not touch.
	LASER_TARGET_ATTRIBUTE = "LaserTarget",
	LASER_GAP_ATTRIBUTE = "LaserGap",
	-- When the beam ignites and when it burns out, in GetServerTimeNow() time.
	-- Before LaserFiresAt only the thin sight line shows.
	LASER_FIRES_AT_ATTRIBUTE = "LaserFiresAt",
	LASER_ENDS_AT_ATTRIBUTE = "LaserEndsAt",
	-- Seconds between two writes of LaserAimAt; clients smooth between them.
	LASER_AIM_PUBLISH_SEC = 0.05,
	-- Until when the boss is exposed (core open, extra damage), in
	-- GetServerTimeNow() time. Written by stage 11c.
	EXPOSED_UNTIL_ATTRIBUTE = "ExposedUntil",
	-- Until when the boss is stunned and still, in GetServerTimeNow() time.
	STUNNED_UNTIL_ATTRIBUTE = "StunnedUntil",
	-- The word ward is holding, and how many of its letters are left.
	WARD_UP_ATTRIBUTE = "WardUp",
	WARD_LETTERS_LEFT_ATTRIBUTE = "WardLettersLeft",
	-- Where the letter the boss is eating is (Vector3), while it pulls one.
	EATING_AT_ATTRIBUTE = "EatingAt",
	-- EatingAt is re-published only once the letter has moved this far
	-- (studs), so a pull does not replicate every frame.
	EATING_AT_MIN_MOVE = 1,
	-- When the yank of the letter in tow starts, and when it lands (number,
	-- workspace:GetServerTimeNow() seconds), so the body can whip and gulp.
	-- Cleared with EatingAt when the tow ends without the letter being eaten;
	-- left in place when it was eaten, so the client can still play the gulp
	-- that follows the landing (the next tow overwrites them).
	EAT_SNAP_AT_ATTRIBUTE = "EatSnapAt",
	EAT_LANDS_AT_ATTRIBUTE = "EatLandsAt",
}

return BossConstants

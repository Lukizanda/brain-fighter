--!strict

----------------------------------------------------------------------
-- StormConstants
----------------------------------------------------------------------
-- The vocabulary and look of a storm, Blizzard's delivery
-- (wiki/design/pvp-spells.md § Blizzard). The server module (Skills/Storm)
-- and the client drawing (client/Vfx/StormVfx) share it. What the spell
-- costs, hits for and how long it lasts is in SpellRegistry with every other
-- spell's numbers.
----------------------------------------------------------------------

return {
	-- On the marker part that stands for a storm in the world. It appears with
	-- the storm and is destroyed with it; that is all a client is told.
	TAG = "SkillStorm",
	MARKER_NAME = "SkillStorm",

	-- Set on the marker before it is parented, so they arrive with it.
	Attribute = {
		RADIUS    = "_stormRadius",
		-- GetServerTimeNow() stamps: when it lands, starts to act, and ends.
		LANDED_AT = "_stormLandedAt",
		ARMS_AT   = "_stormArmsAt",
		ENDS_AT   = "_stormEndsAt",
	},

	-- VfxConfig.EFFECTS keys.
	Vfx = {
		LAND    = "storm_land",
		ARM     = "storm_arm",
		-- Played by each client as it stops drawing the storm.
		END     = "storm_end",
		-- A shield that took a whole tick.
		BLOCKED = "shield_block",
	},

	----------------------------------------------------------------------
	-- Server
	----------------------------------------------------------------------
	-- The floor is looked for below the target, from their root down.
	GROUND_PROBE_STUDS = 60,
	-- A body counts as inside from this far below the floor point to this far
	-- above it, so a jump is no way out and a balcony is not in the storm.
	BELOW_STUDS = 12,
	ABOVE_STUDS = 24,
	-- A freeze lifts a frame or two after its time; it is still that storm's.
	THAW_SLACK_SEC = 0.25,
	-- A held tick sparks this far above the root, where the snow comes from.
	BLOCK_SPARK_STUDS = 4,

	----------------------------------------------------------------------
	-- Client
	----------------------------------------------------------------------
	-- The wind, from when it starts to act until just before it ends.
	LOOP_VOLUME = 0.35,
	LOOP_FADE_SEC = 0.35,

	RING_COLOR = Color3.fromRGB(18, 62, 178),
	RING_FILL_COLOR = Color3.fromRGB(140, 214, 255),
	RING_STROKE_STUDS = 0.7,
	RING_FILL_TRANSPARENCY = 0.6,

	-- Ice that stands on the edge once the storm acts. Low, so nobody can
	-- hide behind it or be hidden by it.
	SPIKE_COUNT = 16,
	SPIKE_HEIGHT = NumberRange.new(1.2, 2.2),
	SPIKE_WIDTH_SHARE = 0.4,
	SPIKE_TILT_DEG = 18,
	SPIKE_POP_SEC = 0.15,
	SPIKE_COLORS = {
		Color3.fromRGB(18, 62, 178),
		Color3.fromRGB(36, 124, 255),
		Color3.fromRGB(140, 214, 255),
	},
	-- The floor under a spike is looked for this far above and below the ring.
	SPIKE_PROBE_UP_STUDS = 3,
	SPIKE_PROBE_DOWN_STUDS = 8,

	-- Snow and ice carried round inside. Small and few: the players stay seen.
	FLAKE_COUNT = 34,
	FLAKE_REDUCED_COUNT = 14,
	FLAKE_SIZE = NumberRange.new(0.3, 0.75),
	FLAKE_COLORS = {
		Color3.fromRGB(36, 124, 255),
		Color3.fromRGB(140, 214, 255),
		Color3.fromRGB(232, 248, 255),
	},
	-- Share of the storm's radius they circle at.
	FLAKE_ORBIT = NumberRange.new(0.2, 0.92),
	FLAKE_TURNS_PER_SEC = NumberRange.new(0.25, 0.5),
	FLAKE_SPIN_PER_SEC = NumberRange.new(0.5, 1.5),
	-- They fall from here to the floor and start again.
	FLAKE_CEILING_STUDS = 9,
	FLAKE_FALL_STUDS_PER_SEC = NumberRange.new(4, 8),
	-- Grow in as the storm starts to act, shrink away before it ends.
	FLAKE_GROW_SEC = 0.25,
	FLAKE_FADE_SEC = 0.35,
}

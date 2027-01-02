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

	-- Anything this near the camera is hidden, and fades back in by CLEAR, so
	-- a player inside the storm keeps their view.
	CAMERA_HIDE_STUDS = 9,
	CAMERA_CLEAR_STUDS = 15,

	-- The cloud is overhead, out of the way of the fight, so it stays longer.
	CLOUD_CAMERA_HIDE_STUDS = 2,
	CLOUD_CAMERA_CLEAR_STUDS = 6,

	-- The end: in the last BREAK_SEC everything flies outward and shrinks.
	BREAK_SEC = 0.35,
	-- How much wider the cloud and the wind get as they break.
	BREAK_REACH = 0.7,

	-- The ice crown on the edge: clusters of crystal, unevenly spaced and
	-- sized. It erupts in a wave round the circle and leans out. Low and thin,
	-- so nobody can hide behind it or be hidden by it.
	CRYSTAL_COUNT = 17,
	CRYSTAL_REDUCED_COUNT = 10,
	CRYSTAL_TALL_HEIGHT = NumberRange.new(2.4, 3.3),
	CRYSTAL_SHORT_HEIGHT = NumberRange.new(1.2, 2),
	CRYSTAL_TALL_CHANCE = 0.45,
	-- How far one may stray from its even place, as a share of the gap.
	CRYSTAL_ANGLE_JITTER = 0.32,
	CRYSTAL_TILT_DEG = NumberRange.new(4, 20),
	-- Into the floor, as a share of height, so a leaning foot shows no gap.
	CRYSTAL_SINK_SHARE = 0.08,
	CRYSTAL_WAVE_SEC = 0.3,
	CRYSTAL_POP_SEC = 0.12,
	-- How far a crystal slides out as it breaks off.
	CRYSTAL_BREAK_STUDS = 2.5,
	CRYSTAL_COLORS = {
		Color3.fromRGB(18, 62, 178),
		Color3.fromRGB(36, 124, 255),
		Color3.fromRGB(140, 214, 255),
	},
	-- The floor under a crystal or an icicle is looked for this far above and
	-- below the ring, past any body standing there.
	FLOOR_PROBE_UP_STUDS = 3,
	FLOOR_PROBE_DOWN_STUDS = 8,
	FLOOR_PROBE_MAX_SKIPS = 6,

	-- The cloud: one modelled hurricane, drawn in layers that turn at their own
	-- speeds, dark on top and pale below so it reads against a dark roof. Widths
	-- are shares of the storm's diameter. It gathers during the warning.
	CLOUD_LAYERS = {
		{ color = Color3.fromRGB(22, 60, 160), heightStuds = 18, widthShare = 1.02, tallStuds = 5.6, turnsPerSec = 0.1, turnDeg = 0, delaySec = 0.12 },
		{ color = Color3.fromRGB(36, 124, 255), heightStuds = 16.6, widthShare = 0.88, tallStuds = 4.2, turnsPerSec = 0.17, turnDeg = 46, delaySec = 0.06 },
		{ color = Color3.fromRGB(140, 214, 255), heightStuds = 15.6, widthShare = 0.68, tallStuds = 3.2, turnsPerSec = 0.26, turnDeg = 97, delaySec = 0 },
	},
	CLOUD_GROW_SEC = 0.45,
	-- It swells and settles, by this share of its size.
	CLOUD_BREATH_SHARE = 0.03,
	CLOUD_BREATH_HZ = 0.6,

	-- The wind: ribbons winding up into the cloud, narrow below and wide above.
	-- It starts above head height. Turning is what makes it seem to climb.
	WIND_COUNT = 6,
	WIND_REDUCED_COUNT = 3,
	WIND_FOOT_STUDS = 6.8,
	-- From a ribbon's foot to its tip; `LIFT` moves the whole ribbon.
	WIND_TALL_STUDS = NumberRange.new(7.2, 8.8),
	WIND_LIFT_STUDS = NumberRange.new(-0.3, 1),
	-- Of the storm's radius, at the top.
	WIND_REACH_SHARE = NumberRange.new(0.62, 0.88),
	WIND_TURNS_PER_SEC = NumberRange.new(0.6, 0.85),
	WIND_ANGLE_JITTER_RAD = 0.3,
	WIND_GROW_SEC = 0.35,
	WIND_COLORS = {
		Color3.fromRGB(140, 214, 255),
		Color3.fromRGB(36, 124, 255),
		Color3.fromRGB(232, 248, 255),
	},

	-- Snowflakes carried up round the wind.
	FLURRY_COUNT = 14,
	FLURRY_REDUCED_COUNT = 5,
	FLURRY_BOTTOM_STUDS = 7,
	FLURRY_TOP_STUDS = 15.5,
	FLURRY_BOTTOM_RADIUS_STUDS = 4,
	FLURRY_TOP_RADIUS_SHARE = 1,
	FLURRY_REACH_JITTER = NumberRange.new(0.8, 1.15),
	FLURRY_TURNS_PER_SEC = 0.5,
	-- Heights climbed a second, as a share of the whole climb.
	FLURRY_CLIMB_PER_SEC = 0.22,
	-- The share at each end where a flake shrinks, hiding its wrap round.
	FLURRY_EDGE_SHARE = 0.12,
	FLURRY_SIZE = NumberRange.new(1, 1.8),
	SNOW_COLOR = Color3.fromRGB(232, 248, 255),

	-- The mist that gives the wind a body, in bands from its foot to the
	-- cloud. All of it is above head height.
	MIST_BANDS = {
		{ bottomStuds = 7, heightStuds = 3, radiusStuds = 3.2, sizeStuds = 5, rate = 16, color = Color3.fromRGB(120, 180, 255) },
		{ bottomStuds = 10, heightStuds = 3, radiusStuds = 5.5, sizeStuds = 6, rate = 20, color = Color3.fromRGB(90, 150, 245) },
		{ bottomStuds = 13, heightStuds = 3, radiusStuds = 7.5, sizeStuds = 7, rate = 24, color = Color3.fromRGB(60, 110, 220) },
	},
	MIST_TRANSPARENCY = 0.45,
	MIST_LIFETIME = NumberRange.new(0.8, 1.1),
	MIST_SPEED = NumberRange.new(0.3, 1),
	MIST_TURN_DEG_PER_SEC = NumberRange.new(60, 140),
	MIST_LIGHT_INFLUENCE = 0.4,
	MIST_REDUCED_RATE_SHARE = 0.4,
	-- It stops this long before the end, so the last of it fades in the air.
	MIST_STOP_SEC = 1,
	-- No mist while the camera is this near the storm's edge, or inside.
	MIST_CAMERA_CLEAR_STUDS = 5,

	-- A light scatter of snow down among the fighters.
	SCATTER_COUNT = 9,
	SCATTER_REDUCED_COUNT = 3,
	SCATTER_SIZE = NumberRange.new(0.6, 1.1),
	SCATTER_ORBIT_SHARE = NumberRange.new(0.25, 0.9),
	SCATTER_TURNS_PER_SEC = NumberRange.new(0.25, 0.5),
	SCATTER_CEILING_STUDS = 6.5,
	SCATTER_FALL_STUDS_PER_SEC = NumberRange.new(4, 8),

	-- Icicles dropping from the cloud at random spots: decoration, never aimed.
	-- The pool must cover FALL + SHATTER at one drop every INTERVAL.
	ICICLE_POOL = 3,
	ICICLE_REDUCED_POOL = 2,
	ICICLE_INTERVAL_SEC = 0.4,
	ICICLE_REDUCED_INTERVAL_SEC = 0.6,
	ICICLE_FRAGMENTS = 4,
	ICICLE_REDUCED_FRAGMENTS = 2,
	-- From inside the cloud's lowest layer.
	ICICLE_DROP_STUDS = 16,
	ICICLE_FALL_SEC = 0.45,
	ICICLE_SHATTER_SEC = 0.5,
	ICICLE_SPREAD_SHARE = 0.82,
	ICICLE_LENGTH = NumberRange.new(3.4, 4.6),
	ICICLE_COLORS = {
		Color3.fromRGB(36, 124, 255),
		Color3.fromRGB(140, 214, 255),
	},
	FRAGMENT_SIZE = NumberRange.new(0.6, 1.2),
	FRAGMENT_SPEED = NumberRange.new(5, 10),
	FRAGMENT_LIFT = NumberRange.new(8, 15),
	FRAGMENT_GRAVITY = 55,
}

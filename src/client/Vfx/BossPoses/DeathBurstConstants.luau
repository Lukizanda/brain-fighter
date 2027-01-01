--!strict

----------------------------------------------------------------------
-- DeathBurstConstants
----------------------------------------------------------------------
-- What flies out of the boss as it dies (DeathBurst): the letters it ate,
-- light through the cracks, lumps of brain, its cap. Studs and seconds.
----------------------------------------------------------------------

local DeathConstants = require(game:GetService("ReplicatedStorage").Shared.Boss.BossDeathConstants)
local MotionConstants = require(script.Parent.DeathMotionConstants)

local BURST = DeathConstants.BURST_AT_SEC
local HEAVES = MotionConstants.HEAVES

export type Cue = { at: number, effectId: string }

local DeathBurstConstants = {
	-- What is heard and seen at the boss, in order of time. The strain is
	-- 2.15 s long, rises with each heave and peaks at the burst. The cap's
	-- landing has its own sound (DeathBurst), and so has the card (BossDeathScene).
	CUES = {
		{ at = 0, effectId = "boss_death_hit" },
		{ at = 0.15, effectId = "boss_death_groan" },
		{ at = BURST - 2.15, effectId = "boss_death_strain" },
		{ at = HEAVES[1] - 0.2, effectId = "wall_rise_dust" },
		{ at = HEAVES[1] + 0.1, effectId = "boss_death_leak_red" },
		{ at = HEAVES[2] + 0.1, effectId = "boss_death_leak_green" },
		{ at = HEAVES[3] + 0.1, effectId = "boss_death_leak_blue" },
		{ at = BURST, effectId = "boss_death_burst" },
		{ at = BURST + 0.03, effectId = "boss_death_debris" },
		{ at = BURST + 1, effectId = "boss_death_glow" },
	} :: { Cue },
	-- A cue, leak or burst further in the past than this is skipped: a client
	-- that arrives late sees the rest, not everything at once.
	LATE_SEC = 0.4,

	-- ── Letters ────────────────────────────────────────────────
	-- He ate every word in the school: they come back out. A few at each
	-- heave, then all of them.
	LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ",
	LEAK_COUNTS = { 3, 4, 6 },
	-- This long after the heave begins, when it is open.
	LEAK_AFTER_SEC = 0.08,
	LEAK_SPEED = 20,
	BURST_LETTER_COUNT = 42,
	BURST_LETTER_SPEED = 74,
	-- The slowest starts at this share of the speed.
	LETTER_SPEED_SPREAD = 0.45,
	-- How far up they are thrown: 0 = level, 1 = as much up as out.
	LETTER_UP = 1,
	-- Air slows them, then they drift down, swaying.
	LETTER_DRAG = 2.3,
	LETTER_FALL_SPEED = 3.5,
	LETTER_SWAY_STUDS = 1.6,
	LETTER_SWAY_HZ = 0.5,
	LETTER_TILT_DEG = 22,
	LETTER_SPIN_DEG = 540,
	LETTER_SPIN_SEC = 0.7,
	LETTER_SIZE_MIN = 3.2,
	LETTER_SIZE_MAX = 5.6,
	LETTER_POP_SEC = 0.18,
	LETTER_LIFE_MIN = 2.3,
	LETTER_LIFE_MAX = 3.8,
	LETTER_SHRINK_SEC = 0.4,
	LETTER_FONT = Enum.Font.FredokaOne,
	LETTER_STROKE_COLOR = Color3.fromRGB(28, 16, 40),
	LETTER_STROKE_THICKNESS = 3,
	-- The letters hang from one part; past this from the camera they are not
	-- drawn.
	LETTER_MAX_DISTANCE = 300,

	-- ── Light through the cracks ───────────────────────────────
	-- Shafts from the core, a few more at each heave. Directions in the
	-- brain's own frame (-Z is the face).
	RAYS = {
		{ heave = 1, toward = Vector3.new(0.9, 0.5, -0.4) },
		{ heave = 1, toward = Vector3.new(-0.6, 0.9, -0.2) },
		{ heave = 2, toward = Vector3.new(-1, 0.15, -0.5) },
		{ heave = 2, toward = Vector3.new(0.3, 1, 0.1) },
		{ heave = 2, toward = Vector3.new(0.8, -0.35, -0.6) },
		{ heave = 3, toward = Vector3.new(-0.7, -0.4, -0.6) },
		{ heave = 3, toward = Vector3.new(1, 0.9, 0.2) },
		{ heave = 3, toward = Vector3.new(-1, 0.7, 0.3) },
		{ heave = 3, toward = Vector3.new(0.1, 0.5, -1) },
	},
	RAY_LENGTH = 26,
	RAY_WIDTH_START = 0.7,
	RAY_WIDTH_END = 5,
	RAY_TRANSPARENCY = 0.1,
	-- 1 would only add light, which a bright sky swallows.
	RAY_LIGHT_EMISSION = 0.35,
	RAY_GROW_SEC = 0.22,
	-- They turn slowly round the body.
	RAY_TURN_RADIANS_PER_SEC = math.rad(24),
	RAY_COLOR = Color3.fromRGB(255, 214, 84),

	-- ── The burst ──────────────────────────────────────────────
	FLASH_COLOR = Color3.fromRGB(255, 240, 190),
	FLASH_DIAMETER_START = 7,
	FLASH_DIAMETER_END = 28,
	FLASH_SEC = 0.32,
	LIGHT_BRIGHTNESS = 9,
	LIGHT_RANGE = 60,
	LIGHT_SEC = 1.1,
	-- A ring along the floor.
	RING_DIAMETER_START = 6,
	RING_DIAMETER_END = 130,
	RING_SEC = 0.75,
	RING_COLOR = Color3.fromRGB(255, 214, 110),
	RING_CANVAS_PX = 512,
	RING_STROKE_PX = 26,
	RING_CLEARANCE_STUDS = 0.3,
	SPARK_COUNT = 90,
	SPARK_SPEED = 75,
	SPARK_DRAG = 3,
	SPARK_LIFETIME = 1.1,
	SPARK_SIZE = 2.2,
	DUST_COUNT = 50,
	DUST_AREA = Vector3.new(9, 0.5, 9),
	DUST_TEXTURE = "rbxasset://textures/particles/smoke_main.dds",
	DUST_COLOR = Color3.fromRGB(190, 170, 145),
	DUST_SPEED = 55,
	DUST_DRAG = 3.5,
	DUST_LIFETIME = 1.5,
	DUST_SIZE_START = 3,
	DUST_SIZE_END = 11,
	DUST_TRANSPARENCY = 0.25,
	FX_LIFETIME_SEC = 2,

	-- Lumps of brain: thrown out, bounce, shrink away.
	LUMP_COUNT = 16,
	LUMP_SIZE_MIN = 1.1,
	LUMP_SIZE_MAX = 3,
	-- Its height and length as shares of its width.
	LUMP_FLATNESS = 0.8,
	LUMP_LENGTH = 1.3,
	-- Radians a second it tumbles at.
	LUMP_TURN_MIN = 4,
	LUMP_TURN_MAX = 10,
	LUMP_SPEED = 46,
	LUMP_LIFT = 26,
	LUMP_LIFE_SEC = 1.9,
	LUMP_SHRINK_SEC = 0.5,
	-- Every other lump is this much lighter, like the folds.
	LUMP_LIGHTEN = 0.18,

	-- ── The cap ────────────────────────────────────────────────
	-- Blown straight up, it tumbles and comes down last where he stood.
	CAP_PIECES = { "Skullcap", "Board", "Button", "Cord", "CordDrop", "Knot", "Tassel" },
	-- The piece the rest are placed from.
	CAP_BOARD = "Board",
	CAP_UP_SPEED = 62,
	CAP_DRIFT = Vector3.new(3, 0, -4),
	CAP_SPIN_TURNS = 2,
	CAP_SPIN_AXIS = Vector3.new(1, 0, 0.35),
	-- It rocks on its rim with each bounce.
	CAP_ROCK_RATE = 9,
	CAP_ROCK_RADIANS = 0.22,
	-- The cap's middle above the floor when it lies there.
	CAP_REST_HEIGHT = 1,
	CAP_LIFE_SEC = 4.5,
	CAP_SHRINK_SEC = 0.4,

	GRAVITY = 78,
	BOUNCE = 0.42,
	BOUNCE_GRIP = 0.6,
	-- Slower than this it stops bouncing.
	BOUNCE_MIN_SPEED = 7,
	-- Where the floor is taken to be when none is found.
	FLOOR_FALLBACK_STUDS = 9,
	FLOOR_PROBE_STUDS = 80,
}

return DeathBurstConstants

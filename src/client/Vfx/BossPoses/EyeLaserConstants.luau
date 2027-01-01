--!strict

----------------------------------------------------------------------
-- EyeLaserConstants
----------------------------------------------------------------------
-- Look and feel of the boss's eye laser (BossPoses/EyeLaser). Nothing here
-- changes what the beam hits: that is BossConfig's EyeLaser skill.
--
-- Diameters are studs. Axes are the boss's own frame: -Z forward, +Y up.
----------------------------------------------------------------------

local EyeLaserConstants = {
	FOLDER_NAME = "BossEyeLaserVfx",

	-- Used only if the config is missing the values.
	FALLBACK_PREP_SEC = 1.5,
	FALLBACK_LOCK_SEC = 0.35,
	FALLBACK_MAX_RANGE_STUDS = 220,

	-- ── Aim ────────────────────────────────────────────────────
	-- How fast the drawn aim closes on the published one, per second. Higher
	-- follows the server closer; lower hides the 20 Hz steps better.
	AIM_SMOOTHING_RATE = 30,
	-- Over this long after ignition the beam goes from the locked world point
	-- to being drawn at its published gap from the player it chases.
	GAP_BLEND_SEC = 0.3,
	-- More lag than this (studs) is not made up: a teleport, or a stall.
	GAP_MAX_SHIFT_STUDS = 10,
	-- A jump this long is a new aim, not a step: go there at once.
	AIM_SNAP_STUDS = 20,
	-- Where a beam leaves its eye, from the eye's centre toward the aim.
	EYE_SURFACE_STUDS = 1.45,
	-- The beam is spent at the aim (the player's feet): it is drawn on to meet
	-- the floor or a wall this far past it. A long, shallow beam does not
	-- reach the floor in that: it lands on the floor this far under the aim
	-- instead, and only ends in the air when there is none (a jump, a ledge).
	BEYOND_AIM_STUDS = 6,
	FLOOR_UNDER_AIM_STUDS = 3,
	-- Segments shorter than this are not drawn.
	MIN_SEGMENT_STUDS = 0.05,

	-- ── Charge: thin sight lines ───────────────────────────────
	SIGHT_COLOR = Color3.fromRGB(255, 35, 10),
	SIGHT_DIAMETER_START = 0.08,
	SIGHT_DIAMETER_END = 0.22,
	SIGHT_TRANSPARENCY = 0.15,
	DOT_DIAMETER = 0.9,
	DOT_TRANSPARENCY = 0.2,

	-- ── Lock: the "move now" cue ───────────────────────────────
	LOCK_CORE_COLOR = Color3.fromRGB(255, 255, 255),
	LOCK_DIAMETER = 0.45,
	-- The line snaps to this many times its width, then settles.
	LOCK_SNAP_SCALE = 2.2,
	LOCK_SNAP_SEC = 0.12,
	-- Width jitter only: brightness does not strobe.
	LOCK_FLICKER_HZ = 14,
	LOCK_FLICKER_FRACTION = 0.35,
	-- A dark red sleeve, so the white line still shows against a cream wall.
	LOCK_SHEATH_COLOR = Color3.fromRGB(200, 0, 0),
	LOCK_SHEATH_SCALE = 2.4,
	LOCK_SHEATH_TRANSPARENCY = 0.4,
	-- A shell that collapses onto the frozen aim.
	RETICLE_FROM_DIAMETER = 8,
	RETICLE_TO_DIAMETER = 1.6,
	RETICLE_TRANSPARENCY = 0.45,
	RETICLE_COLOR = Color3.fromRGB(255, 40, 20),

	-- ── Fire: core, sheath, rim ────────────────────────────────
	CORE_COLOR = Color3.fromRGB(255, 250, 215),
	CORE_DIAMETER = 0.85,
	CORE_TRANSPARENCY = 0,
	SHEATH_COLOR = Color3.fromRGB(255, 60, 0),
	SHEATH_DIAMETER = 1.7,
	SHEATH_TRANSPARENCY = 0.3,
	-- Not Neon: a solid deep red edge is what holds up in the bright gym.
	RIM_COLOR = Color3.fromRGB(170, 0, 10),
	RIM_DIAMETER = 2.4,
	RIM_TRANSPARENCY = 0.6,
	-- The single beam past the aim, as a multiple of one eye's beam.
	MERGED_SCALE = 1.35,
	IGNITE_RISE_SEC = 0.06,
	IGNITE_SETTLE_SEC = 0.3,
	IGNITE_OVERSHOOT = 0.9,
	FLICKER_HZ = 11,
	FLICKER_SECOND_HZ = 17,
	FLICKER_FRACTION = 0.08,
	END_FADE_SEC = 0.2,

	-- ── Eyes ───────────────────────────────────────────────────
	EYE_GLOW_TRANSPARENCY = 0.2,
	EYE_GLOW_CHARGE_DIAMETER = 2,
	EYE_GLOW_LOCK_DIAMETER = 2.8,
	EYE_GLOW_FIRE_DIAMETER = 2.3,
	EYE_GLOW_CHARGE_COLOR = Color3.fromRGB(255, 80, 20),
	EYE_GLOW_FIRE_COLOR = Color3.fromRGB(255, 225, 150),
	SMOULDER_COLOR = Color3.fromRGB(190, 50, 10),
	SMOULDER_DIAMETER = 1.7,
	SMOULDER_SEC = 0.8,

	-- ── Impact ─────────────────────────────────────────────────
	IMPACT_COLOR = Color3.fromRGB(255, 150, 40),
	IMPACT_DIAMETER = 4,
	IMPACT_TRANSPARENCY = 0.3,
	IMPACT_PULSE_HZ = 9,
	IMPACT_PULSE_FRACTION = 0.15,
	LIGHT_COLOR = Color3.fromRGB(255, 110, 30),
	LIGHT_BRIGHTNESS = 5,
	LIGHT_RANGE_STUDS = 18,
	SPARK_RATE = 60,
	SPARK_LIFETIME = NumberRange.new(0.2, 0.5),
	SPARK_SPEED = NumberRange.new(14, 30),
	SPARK_SPREAD_DEGREES = 60,
	SPARK_GRAVITY = Vector3.new(0, -60, 0),
	SPARK_SIZE = NumberSequence.new(0.8, 0),
	SPARK_COLOR = ColorSequence.new(Color3.fromRGB(255, 230, 120), Color3.fromRGB(255, 50, 0)),

	-- ── Scorch trail ───────────────────────────────────────────
	SCORCH_COUNT = 36,
	SCORCH_SPACING_STUDS = 1.2,
	SCORCH_DIAMETER = 2.6,
	SCORCH_THICKNESS = 0.08,
	SCORCH_LIFT_STUDS = 0.05,
	SCORCH_EMBER_SEC = 0.5,
	SCORCH_LIFE_SEC = 3,
	SCORCH_EMBER_COLOR = Color3.fromRGB(255, 100, 10),
	SCORCH_CHAR_COLOR = Color3.fromRGB(35, 20, 18),
	SCORCH_TRANSPARENCY = 0.25,

	-- ── Screen rumble (ScreenImpact) ───────────────────────────
	-- Distance from the local player to the beam: full strength inside
	-- FULL, none beyond RANGE.
	SHAKE_FULL_STUDS = 3,
	SHAKE_RANGE_STUDS = 16,
	SHAKE_INTERVAL_SEC = 0.12,
	SHAKE_PROFILE = {
		tintColor = Color3.new(1, 1, 1),
		brightness = 0,
		contrast = 0,
		blurSize = 0,
		shakeStuds = 0.35,
		shakeHz = 13,
		releaseSec = 0.25,
	},

	-- ── Body ───────────────────────────────────────────────────
	-- The draw builds over this long before ignition.
	DRAW_SEC = 1.5,
	DRAW_RISE_STUDS = 1.2,
	DRAW_BACK_STUDS = 2.8,
	DRAW_SQUEEZE_SCALE = Vector3.new(0.9, 0.93, 0.9),
	DRAW_IDLE_MOTION_LEFT = 0.15,
	DRAW_CORE_LIGHT_BOOST = 3,
	DRAW_NEURON_RADIUS_SCALE = 0.55,
	DRAW_NEURON_SPEED_BOOST = 4,
	DRAW_TINT = Color3.fromRGB(255, 50, 20),
	DRAW_TINT_ALPHA = 0.45,
	-- A kick on ignition, then a steady push back and a shudder.
	KICK_STUDS = 2,
	KICK_TILT_RADIANS = math.rad(9),
	KICK_SEC = 0.35,
	FIRE_BACK_STUDS = 1.4,
	SHUDDER_STUDS = 0.16,
	SHUDDER_HZ = 19,
	SHUDDER_SECOND_HZ = 23,
	FIRE_LOBE_SWELL = 0.06,
	-- How much of the angle to the aim the whole brain turns, and its limit.
	STARE_FRACTION = 0.6,
	STARE_MAX_RADIANS = math.rad(30),
	RELEASE_SEC = 0.45,

	-- ── Sound ──────────────────────────────────────────────────
	-- VfxConfig.EFFECTS ids.
	CHARGE_EFFECT_ID = "boss_laser_charge",
	FIRE_EFFECT_ID = "boss_laser_fire",
	END_EFFECT_ID = "boss_laser_end",
	-- Stands in for the ignition until its file exists.
	FIRE_FALLBACK_EFFECT_ID = "projectile_boss_fireball",
	-- The charge file's length: it is started to end on ignition.
	CHARGE_SOUND_SEC = 1.2,
	-- A client that first sees the beam later than this skips the ignition.
	IGNITE_SOUND_MAX_LATE_SEC = 0.3,
	-- The beam's hum, at the boss: heard all over the arena.
	LOOP_VOLUME = 0.47,
	LOOP_EMITTER_SIZE = 120,
	LOOP_ROLLOFF_MAX_DISTANCE = 400,
	-- The burning where it lands: loud only near, so it tells how close it is.
	BURN_VOLUME = 0.8,
	BURN_EMITTER_SIZE = 12,
	BURN_ROLLOFF_MAX_DISTANCE = 120,
	LOOP_FADE_SEC = 0.2,
}

return EyeLaserConstants

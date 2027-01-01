--!strict

----------------------------------------------------------------------
-- BossPuppetConstants
----------------------------------------------------------------------
-- Tuning for the client puppet that animates a boss's body
-- (client/Vfx/BossPuppet, wiki/design/boss-movement.md). Pure feel: none
-- of these change where the boss is or what it hits.
----------------------------------------------------------------------

local BossPuppetConstants = {
	-- Beyond this many studs from the camera the puppet stops animating a
	-- boss (it holds its last pose).
	MAX_ANIMATE_DISTANCE = 400,

	-- How fast a smoothed value chases its goal, per second (higher =
	-- snappier). Used for lean, hover and eye turns.
	SMOOTHING_RATE = 6,

	-- Studs a second a boss frozen or killed in mid-leap falls to where the
	-- server has it.
	FALL_SPEED = 120,

	-- ── Hover ──────────────────────────────────────────────────
	HOVER_LIFT = 0.8,            -- studs above the rest pose
	HOVER_BOB_AMPLITUDE = 0.45,  -- studs
	HOVER_BOB_HZ = 0.45,         -- bobs a second, standing still
	-- Extra bobs a second per stud a second of ground speed, so a boss
	-- on the move bounces faster.
	HOVER_BOB_HZ_PER_SPEED = 0.08,

	-- ── Breathing ──────────────────────────────────────────────
	BREATH_HZ = 0.3,
	BREATH_SCALE = 0.035,        -- fraction of the lobes' size

	-- The folds follow the lobes' scale in steps this big (a change smaller
	-- than this moves none by more than 0.02 studs), so breathing does not
	-- rewrite every one of them on every frame.
	FOLD_SCALE_STEP = 0.004,

	-- ── Face and cap ───────────────────────────────────────────
	-- Studs from the middle of the brain to the front of the lobes and to
	-- their top: how far a full doubling of the lobes would push each.
	FACE_DEPTH = 4.6,
	CAP_HEIGHT = 4,
	-- The cap sinks this far per radian the lobes open, and never more than
	-- CAP_MAX_SINK, where it rests on the core.
	CAP_SINK_PER_RADIAN = 1.15,
	CAP_MAX_SINK = 0.75,

	-- ── Lean into travel ───────────────────────────────────────
	LEAN_RADIANS_PER_SPEED = math.rad(1.6), -- per stud a second
	LEAN_MAX_RADIANS = math.rad(18),
	-- The stem trails the lean by this multiple, in the other direction.
	STEM_TRAIL = 1.4,
	STEM_SWAY_RADIANS = math.rad(6),
	STEM_SWAY_HZ = 0.6,

	-- ── Eyes ───────────────────────────────────────────────────
	EYE_LOOK_RANGE = 160,        -- studs; the boss's own detection range
	EYE_MAX_RADIANS = math.rad(40),

	-- ── Neurons ────────────────────────────────────────────────
	NEURON_ORBIT_RADIUS = 7.5,
	NEURON_ORBIT_HZ = 0.12,      -- turns a second
	NEURON_BOB_STUDS = 1.6,
	NEURON_BOB_HZ = 0.35,
	-- Studs above the core: over the cap, where a ball never crosses the
	-- face (at eye height one kept covering a white eye).
	NEURON_HEIGHT = 7.8,

	-- Synapse beams: transparency at rest (BrainBody's value), and how much
	-- wider they get at full glow (1 = double).
	SYNAPSE_REST_TRANSPARENCY = 0.6,
	SYNAPSE_GLOW_WIDTH = 1.5,

	-- A pose layer that throws is logged at most this often (seconds).
	LAYER_ERROR_LOG_SEC = 5,

	-- ── Hit reaction ───────────────────────────────────────────
	-- A damped spring kicked by each hit; the kick grows with the damage
	-- up to WOBBLE_FULL_DAMAGE.
	WOBBLE_STIFFNESS = 180,
	WOBBLE_DAMPING = 9,
	-- Peak wobble at a full kick (1 = the full squash, tilt and flinch below).
	WOBBLE_KICK = 1,
	WOBBLE_FULL_DAMAGE = 60,
	-- A smaller fall in health is rounding from a rescale, not a hit.
	MIN_HIT_DAMAGE = 0.5,
	WOBBLE_SQUASH = 0.12,        -- fraction of size at a full kick
	WOBBLE_LOBE_FLINCH_RADIANS = math.rad(10),
	WOBBLE_TILT_RADIANS = math.rad(6),
	HIT_FLASH_COLOR = Color3.fromRGB(255, 255, 255),
	HIT_FLASH_TRANSPARENCY = 0.35, -- fill transparency at the flash's peak
	HIT_FLASH_SEC = 0.18,

	-- ── Core glow ──────────────────────────────────────────────
	CORE_PULSE_HZ = 0.6,
	-- Dim at rest: the light passes through the closed lobes, and any more
	-- washes out the red and the white face. The tells multiply it.
	CORE_LIGHT_MIN = 0.08,
	CORE_LIGHT_MAX = 0.22,
}

return BossPuppetConstants

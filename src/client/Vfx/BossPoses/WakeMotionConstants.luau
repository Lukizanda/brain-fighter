--!strict

----------------------------------------------------------------------
-- WakeMotionConstants
----------------------------------------------------------------------
-- The keys of the boss's wake-up (WakeMotion). `at` is seconds since its eyes
-- first open. Pure feel; the slam has to land on the server's roar cue.
----------------------------------------------------------------------

local EntranceConstants = require(game:GetService("ReplicatedStorage").Shared.Boss.BossEntranceConstants)

-- When it hits the floor and roars.
local SLAM = EntranceConstants.AWAKE_BEFORE_END_SEC - EntranceConstants.ROAR_BEFORE_END_SEC

local rad = math.rad

local WakeMotionConstants = {
	SLAM_AT = SLAM,

	-- Sleep, a snort, a push up that sinks back, a deep crouch, the leap,
	-- the slam, a slow rise, rest. Its lobes lie on the floor at about -3.8,
	-- and 0.4 lower for every tenth they are squashed.
	LIFT = {
		{ at = -0.7, value = -3.8 },
		{ at = -0.4, value = -3.2 },
		{ at = -0.05, value = -4.05 },
		{ at = 0.2, value = -3.9 },
		{ at = SLAM - 0.9, value = -2.6 },
		{ at = SLAM - 0.78, value = -2.7 },
		{ at = SLAM - 0.52, value = -4.7 },
		{ at = SLAM - 0.43, value = -4.75 },
		{ at = SLAM - 0.18, value = 1.1 },
		{ at = SLAM - 0.14, value = 1.15 },
		{ at = SLAM, value = -3.6 },
		{ at = SLAM + 0.08, value = -5.3 },
		{ at = SLAM + 0.16, value = -5.2 },
		{ at = SLAM + 0.6, value = 0.4 },
		{ at = SLAM + 0.95, value = -0.2 },
		{ at = SLAM + 1.35, value = 0 },
	},
	SQUASH = {
		{ at = -0.7, value = 0 },
		{ at = -0.38, value = -0.12 },
		{ at = 0, value = 0.07 },
		{ at = 0.3, value = 0.03 },
		{ at = SLAM - 0.88, value = -0.09 },
		{ at = SLAM - 0.45, value = 0.24 },
		{ at = SLAM - 0.38, value = 0.24 },
		{ at = SLAM - 0.22, value = -0.2 },
		{ at = SLAM - 0.02, value = -0.1 },
		{ at = SLAM + 0.08, value = 0.4 },
		{ at = SLAM + 0.16, value = 0.36 },
		{ at = SLAM + 0.45, value = -0.12 },
		{ at = SLAM + 0.7, value = 0.06 },
		{ at = SLAM + 0.95, value = -0.025 },
		{ at = SLAM + 1.3, value = 0 },
	},
	-- Nods as it snorts, hauls its head up, drops it to gather, throws it
	-- back to leap, and leans in on the roar.
	PITCH = {
		{ at = -0.7, value = rad(-9) },
		{ at = -0.42, value = rad(-3) },
		{ at = 0, value = rad(-12) },
		{ at = 0.25, value = rad(-10) },
		{ at = SLAM - 0.8, value = rad(4) },
		{ at = SLAM - 0.42, value = rad(-15) },
		{ at = SLAM - 0.18, value = rad(11) },
		{ at = SLAM + 0.06, value = rad(-13) },
		{ at = SLAM + 0.35, value = rad(8) },
		{ at = SLAM + 0.75, value = rad(-6) },
		{ at = SLAM + 1.4, value = 0 },
	},
	-- Rolls over from the side it slept on, too far, and back.
	ROLL = {
		{ at = -0.6, value = rad(8) },
		{ at = -0.3, value = rad(4) },
		{ at = 0.05, value = rad(9) },
		{ at = SLAM - 0.85, value = rad(-6) },
		{ at = SLAM - 0.4, value = rad(3) },
		{ at = SLAM - 0.1, value = rad(-1) },
		{ at = SLAM + 0.15, value = rad(-3.5) },
		{ at = SLAM + 0.5, value = rad(2) },
		{ at = SLAM + 1, value = 0 },
	},
	-- The lobes are thrown open by the slam, after it, and fall shut slowly.
	LOBE_OPEN = {
		{ at = SLAM, value = 0 },
		{ at = SLAM + 0.3, value = rad(27) },
		{ at = SLAM + 0.7, value = rad(21) },
		{ at = SLAM + 1.25, value = rad(2) },
		{ at = SLAM + 1.45, value = 0 },
	},
	-- 1 = shut. Heavy lids: half open, they sink again, then snap wide.
	LIDS = {
		{ at = 0, value = 1 },
		{ at = 0.3, value = 0.5 },
		{ at = 0.45, value = 0.55 },
		{ at = SLAM - 0.72, value = 1 },
		{ at = SLAM - 0.6, value = 1 },
		{ at = SLAM - 0.3, value = 0.35 },
		{ at = SLAM - 0.05, value = 0 },
	},
	CORE_LIGHT = {
		{ at = -0.5, value = 0.3 },
		{ at = SLAM - 0.4, value = 0.7 },
		{ at = SLAM, value = 1 },
		{ at = SLAM + 0.25, value = 2.4 },
		{ at = SLAM + 1.3, value = 1 },
	},
	-- Radians of shiver while it strains to get up, and through the roar.
	STRAIN = {
		{ at = 0.2, value = 0 },
		{ at = SLAM - 0.85, value = rad(1.6) },
		{ at = SLAM - 0.6, value = 0 },
		{ at = SLAM + 0.15, value = 0 },
		{ at = SLAM + 0.4, value = rad(1.8) },
		{ at = SLAM + 1.1, value = 0 },
	},
	SHIVER_HZ = { 7.3, 11.9, 17.1 },
	STRAIN_ROLL_SHARE = 0.6,

	-- The stem is folded back under it while it lies down, and swings free as
	-- it leaves the floor.
	STEM_TUCK = {
		{ at = SLAM - 0.4, value = rad(-65) },
		{ at = SLAM - 0.15, value = 0 },
		{ at = SLAM - 0.02, value = rad(-10) },
		{ at = SLAM + 0.08, value = rad(-65) },
		{ at = SLAM + 0.16, value = rad(-65) },
		{ at = SLAM + 0.55, value = rad(12) },
		{ at = SLAM + 0.9, value = rad(-5) },
		{ at = SLAM + 1.3, value = 0 },
	},

	-- How late the loose parts follow, and how far.
	STEM_LAG_SEC = 0.12,
	STEM_GAIN = 1.3,
	NEURON_LAG_SEC = 0.1,
	CAP_LAG_SEC = 0.06,
	CAP_GAIN = 0.7,
	CAP_MAX_LIFT_STUDS = 1.3,
	-- Nothing moves after this.
	DONE_AT = SLAM + 1.6,
}

return WakeMotionConstants

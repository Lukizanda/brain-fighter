--!strict

----------------------------------------------------------------------
-- DeathMotionConstants
----------------------------------------------------------------------
-- The keys of the boss's death (DeathMotion). `at` is seconds since it died.
-- Pure feel; the squeeze has to end on the burst.
----------------------------------------------------------------------

local DeathConstants = require(game:GetService("ReplicatedStorage").Shared.Boss.BossDeathConstants)

local BURST = DeathConstants.BURST_AT_SEC
-- It swells in three heaves, each bigger than the last.
local HEAVE_1, HEAVE_2, HEAVE_3 = 1.85, 2.55, 3.1
-- Then everything is sucked in.
local SQUEEZE = BURST - 0.3

local rad = math.rad

local DeathMotionConstants = {
	HEAVES = { HEAVE_1, HEAVE_2, HEAVE_3 },
	SQUEEZE_AT = SQUEEZE,
	-- From the pose it was in when it died, into this one.
	CARRY_SEC = 0.18,

	-- Hangs for a beat, is knocked up, drops, sags lower with each sway, then
	-- is lifted by its own swelling.
	LIFT = {
		{ at = 0.12, value = 0 },
		{ at = 0.26, value = 1.4 },
		{ at = 0.64, value = -2.1 },
		{ at = 0.95, value = -1.2 },
		{ at = 1.35, value = -2.7 },
		{ at = 1.58, value = -2.3 },
		{ at = HEAVE_1, value = -2.8 },
		{ at = HEAVE_1 + 0.16, value = -0.9 },
		{ at = HEAVE_2 - 0.1, value = -1.5 },
		{ at = HEAVE_2 + 0.16, value = 0.4 },
		{ at = HEAVE_3 - 0.06, value = -0.1 },
		{ at = HEAVE_3 + 0.2, value = 2 },
		{ at = SQUEEZE, value = 2.2 },
		{ at = BURST, value = 1 },
	},
	-- Share bigger all round.
	SWELL = {
		{ at = 0.12, value = 0 },
		{ at = 0.66, value = 0.03 },
		{ at = HEAVE_1 - 0.1, value = -0.1 },
		{ at = HEAVE_1 + 0.14, value = 0.17 },
		{ at = HEAVE_2 - 0.08, value = 0.09 },
		{ at = HEAVE_2 + 0.15, value = 0.34 },
		{ at = HEAVE_3 - 0.05, value = 0.25 },
		{ at = HEAVE_3 + 0.18, value = 0.56 },
		{ at = SQUEEZE, value = 0.6 },
		{ at = BURST, value = -0.5 },
	},
	-- Fraction flatter (negative = stretched).
	SQUASH = {
		{ at = 0.12, value = 0 },
		{ at = 0.25, value = -0.2 },
		{ at = 0.66, value = 0.24 },
		{ at = 0.98, value = -0.07 },
		{ at = 1.39, value = 0.16 },
		{ at = HEAVE_1, value = 0.2 },
		{ at = HEAVE_1 + 0.16, value = -0.08 },
		{ at = HEAVE_2 - 0.05, value = 0.1 },
		{ at = HEAVE_2 + 0.16, value = -0.07 },
		{ at = HEAVE_3, value = 0.08 },
		{ at = HEAVE_3 + 0.2, value = -0.04 },
		{ at = SQUEEZE, value = 0 },
	},
	-- Thrown back by the hit, then rocking, slower and deeper.
	PITCH = {
		{ at = 0.12, value = 0 },
		{ at = 0.3, value = rad(24) },
		{ at = 0.77, value = rad(-15) },
		{ at = 1.25, value = rad(4) },
		{ at = HEAVE_1 - 0.05, value = rad(-17) },
		{ at = HEAVE_1 + 0.2, value = rad(6) },
		{ at = HEAVE_2, value = rad(-6) },
		{ at = HEAVE_2 + 0.2, value = rad(7) },
		{ at = HEAVE_3, value = rad(-3) },
		{ at = HEAVE_3 + 0.22, value = rad(10) },
		{ at = BURST, value = 0 },
	},
	-- Reels from side to side.
	ROLL = {
		{ at = 0.12, value = 0 },
		{ at = 0.35, value = rad(-7) },
		{ at = 0.87, value = rad(13) },
		{ at = 1.45, value = rad(-15) },
		{ at = HEAVE_1 + 0.12, value = rad(8) },
		{ at = HEAVE_2 + 0.1, value = rad(-6) },
		{ at = HEAVE_3 + 0.15, value = rad(4) },
		{ at = BURST, value = 0 },
	},
	YAW = {
		{ at = 0.12, value = 0 },
		{ at = 0.32, value = rad(14) },
		{ at = 0.95, value = rad(-20) },
		{ at = 1.58, value = rad(13) },
		{ at = HEAVE_2, value = rad(-4) },
		{ at = HEAVE_3, value = 0 },
	},
	LOBE_OPEN = {
		{ at = 0.13, value = 0 },
		{ at = 0.3, value = rad(13) },
		{ at = 0.73, value = rad(2) },
		{ at = HEAVE_1, value = rad(0) },
		{ at = HEAVE_1 + 0.16, value = rad(13) },
		{ at = HEAVE_2, value = rad(6) },
		{ at = HEAVE_2 + 0.16, value = rad(21) },
		{ at = HEAVE_3, value = rad(14) },
		{ at = HEAVE_3 + 0.2, value = rad(33) },
		{ at = SQUEEZE, value = rad(34) },
		{ at = BURST - 0.02, value = 0 },
	},
	-- 1 = shut. Heavy lids, wide open at the first heave, screwed shut last.
	LIDS = {
		{ at = 0.66, value = 0 },
		{ at = 1.12, value = 0.5 },
		{ at = 1.32, value = 0.3 },
		{ at = HEAVE_1 - 0.08, value = 0.75 },
		{ at = HEAVE_1 + 0.12, value = 0 },
		{ at = SQUEEZE, value = 0 },
		{ at = BURST - 0.06, value = 1 },
	},
	-- Flickers out, then blazes up through the cracks.
	CORE_LIGHT = {
		{ at = 0, value = 1 },
		{ at = 0.24, value = 3.5 },
		{ at = 0.66, value = 0.5 },
		{ at = 0.92, value = 0.9 },
		{ at = HEAVE_1, value = 0.2 },
		{ at = HEAVE_1 + 0.16, value = 3 },
		{ at = HEAVE_2, value = 1.5 },
		{ at = HEAVE_2 + 0.16, value = 5 },
		{ at = HEAVE_3, value = 3 },
		{ at = HEAVE_3 + 0.2, value = 8 },
		{ at = SQUEEZE, value = 8 },
		{ at = BURST, value = 2 },
	},
	-- How white-hot it is, 0 to 1.
	HEAT = {
		{ at = HEAVE_1, value = 0 },
		{ at = HEAVE_1 + 0.16, value = 0.14 },
		{ at = HEAVE_2, value = 0.06 },
		{ at = HEAVE_2 + 0.16, value = 0.28 },
		{ at = HEAVE_3, value = 0.18 },
		{ at = HEAVE_3 + 0.2, value = 0.45 },
		{ at = SQUEEZE, value = 0.5 },
		{ at = BURST, value = 0.95 },
	},
	-- Radians of shiver.
	STRAIN = {
		{ at = HEAVE_1, value = 0 },
		{ at = HEAVE_2, value = rad(1.5) },
		{ at = HEAVE_3, value = rad(2.5) },
		{ at = SQUEEZE, value = rad(4.5) },
		{ at = BURST, value = rad(2) },
	},
	SHIVER_HZ = { 7.3, 11.9, 17.1 },
	STRAIN_ROLL_SHARE = 0.6,

	NEURON_RADIUS = {
		{ at = 0.12, value = 1 },
		{ at = 0.36, value = 1.4 },
		{ at = HEAVE_1, value = 0.75 },
		{ at = HEAVE_3 + 0.2, value = 1.35 },
		{ at = SQUEEZE, value = 1.35 },
		{ at = BURST, value = 0.1 },
	},
	NEURON_SPEED = {
		{ at = 0, value = 1 },
		{ at = HEAVE_1, value = 0.15 },
		{ at = HEAVE_3, value = 5 },
		{ at = BURST, value = 12 },
	},

	-- The eyes roll round while it reels: how wide, how fast, and how far in
	-- front of it the point they follow is.
	DIZZY = {
		{ at = 0.24, value = 0 },
		{ at = 0.54, value = 1 },
		{ at = HEAVE_1 - 0.1, value = 1 },
		{ at = HEAVE_1 + 0.1, value = 0 },
	},
	DIZZY_HZ = 1.7,
	DIZZY_RADIUS_STUDS = 12,
	DIZZY_AHEAD_STUDS = 14,
	EYE_HEIGHT_STUDS = 5,

	-- How late the loose parts follow, and how far.
	STEM_LAG_SEC = 0.13,
	STEM_GAIN = 1.5,
	NEURON_LAG_SEC = 0.12,
	CAP_LAG_SEC = 0.07,
	CAP_GAIN = 0.8,
	CAP_MAX_LIFT_STUDS = 1.8,
}

return DeathMotionConstants

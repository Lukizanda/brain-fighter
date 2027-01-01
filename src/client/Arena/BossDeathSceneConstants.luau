--!strict

----------------------------------------------------------------------
-- BossDeathSceneConstants
----------------------------------------------------------------------
-- The camera work of the boss's death (BossDeathScene). Times are seconds
-- since the last hit, like BossDeathConstants.
----------------------------------------------------------------------

local DeathConstants = require(game:GetService("ReplicatedStorage").Shared.Boss.BossDeathConstants)

local BURST = DeathConstants.BURST_AT_SEC

export type Shot = {
	fromSec: number,
	-- Camera places in the boss's own frame (-Z is in front of its face),
	-- moved between over the shot, and what it looks at.
	from: Vector3,
	to: Vector3,
	lookFrom: Vector3,
	lookTo: Vector3,
	-- Thrown back: fast, then settling. Otherwise it eases in and out.
	isThrown: boolean?,
}

local BossDeathSceneConstants = {
	SHOTS = {
		-- Close as the last hit lands.
		{ fromSec = 0, from = Vector3.new(10, 3, -17), to = Vector3.new(9, 3, -16),
			lookFrom = Vector3.new(0, 3, 0), lookTo = Vector3.new(0, 1.5, 0) },
		-- From the other side, creeping in as it swells.
		{ fromSec = 0.5, from = Vector3.new(-13, 1, -23), to = Vector3.new(-5, 1, -24),
			lookFrom = Vector3.new(0, 1, 0), lookTo = Vector3.new(0, 5, 0) },
		-- Blown back by the burst, up to where the cap flies.
		{ fromSec = BURST, from = Vector3.new(0, -2, -33), to = Vector3.new(3, 2, -46),
			lookFrom = Vector3.new(0, 4, 0), lookTo = Vector3.new(0, 6, 0), isThrown = true },
	} :: { Shot },
	-- How fast a thrown camera settles.
	THROWN_POWER = 4,

	-- The shots are turned round the boss until nothing stands in the way:
	-- these are tried in order, in degrees.
	TURNS_DEG = { 0, 25, -25, 50, -50, 80, -80, 120, -120, 180 },

	-- The last hit and the burst jolt the camera: how far, how fast it swings
	-- and dies away.
	HIT_JOLT_STUDS = 0.5,
	BURST_JOLT_STUDS = 1.5,
	JOLT_HZ = 7,
	JOLT_DECAY = 5,
	-- The screen at the burst (ScreenImpact). The jolt is the shake.
	BURST_IMPACT = {
		tintColor = Color3.fromRGB(255, 240, 205),
		brightness = 0.35,
		contrast = 0.15,
		blurSize = 10,
		shakeStuds = 0,
		shakeHz = 0,
		releaseSec = 0.55,
	},

	CARD_AT_SEC = BURST + 0.5,
	-- The last stretch: from the shot to behind the player.
	RETURN_SEC = 0.6,
	-- A player farther than this from the last shot gets their view in one cut.
	RETURN_MAX_STUDS = 90,
	-- With less than this left there is nothing worth taking the view for.
	MIN_LEFT_SEC = 1.2,
}

return BossDeathSceneConstants

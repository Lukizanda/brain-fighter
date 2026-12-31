--!strict

----------------------------------------------------------------------
-- BossIntroConstants
----------------------------------------------------------------------
-- The camera work of the boss's opening (BossIntro). Times count back from
-- the end of the entrance, like BossEntranceConstants.
----------------------------------------------------------------------

export type Shot = {
	fromEndSec: number,
	-- Camera places in the boss's own frame (-Z is in front of its face),
	-- moved between over the shot, and the height it looks at.
	from: Vector3,
	to: Vector3,
	lookFrom: Vector3,
	lookTo: Vector3,
}

local BossIntroConstants = {
	SHOTS = {
		-- The sleeper, from a distance.
		{ fromEndSec = math.huge, from = Vector3.new(19, 9, -33), to = Vector3.new(12, 6, -27),
			lookFrom = Vector3.new(0, 1, 0), lookTo = Vector3.new(0, 1, 0) },
		-- Round to its other side.
		{ fromEndSec = 6.1, from = Vector3.new(-19, 3, -17), to = Vector3.new(-13, 2, -20),
			lookFrom = Vector3.new(0, 0, 0), lookTo = Vector3.new(0, 0, 0) },
		-- In on the shut eyes, which open.
		{ fromEndSec = 4.2, from = Vector3.new(4, 2, -22), to = Vector3.new(1.5, 1, -17),
			lookFrom = Vector3.new(0, 0, 0), lookTo = Vector3.new(0, 0, 0) },
		-- The leap, the slam and the roar, from below, falling back.
		{ fromEndSec = 2.3, from = Vector3.new(0, -1.5, -29), to = Vector3.new(0, -1.5, -32),
			lookFrom = Vector3.new(0, 2, 0), lookTo = Vector3.new(0, 0, 0) },
	} :: { Shot },

	-- The slam jolts the camera: how far, how fast it swings and dies away.
	JOLT_STUDS = 0.7,
	JOLT_HZ = 6,
	JOLT_DECAY = 7,

	-- The last stretch: from the shot to over the player's shoulder.
	RETURN_SEC = 0.6,
	-- How far behind the player it ends when their own zoom is not known.
	RETURN_DISTANCE_STUDS = 13,
	-- Kept this far off anything solid between the camera and the boss.
	WALL_MARGIN_STUDS = 1,
	RENDER_STEP_NAME = "BossIntroCamera",
}

return BossIntroConstants

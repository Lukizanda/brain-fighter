--!strict

----------------------------------------------------------------------
-- wake_is_one_motion — the boss gets up without a jump
----------------------------------------------------------------------
-- The first wake-up dropped the sleeping pose in one frame, which read as
-- mechanical. This walks the curves frame by frame: nothing may pop, it must
-- end at rest (the idle motion takes over from there), and it must hit the
-- floor on the server's cue.
--
-- NOT covered: whether it looks heavy.
----------------------------------------------------------------------

local Players = game:GetService("Players")

local FRAME_SEC = 1 / 60
-- The most one frame may move it: the fall of the slam is the fastest part.
local MAX_STEP = {
	lift = 1.4,
	squash = 0.15,
	pitch = math.rad(4.5),
	roll = math.rad(3),
	lobeOpen = math.rad(4),
	eyesShut = 0.15,
	coreLight = 0.2,
	stemPitch = math.rad(20),
	stemRoll = math.rad(5),
	capLift = 0.8,
	neuronLift = 2,
}
local AT_REST = { coreLight = 1 }
local REST_TOLERANCE = 1e-3
local START_SEC = -1.5

return {
	name = "wake_is_one_motion",

	run = function()
		local client = Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client")
		local poses = client:WaitForChild("Vfx"):WaitForChild("BossPoses")
		local WakeMotion = require(poses:WaitForChild("WakeMotion") :: ModuleScript) :: any
		local C = require(poses:WaitForChild("WakeMotionConstants") :: ModuleScript) :: any

		local previous = WakeMotion.sample(START_SEC)
		assert(previous.eyesShut == 1, "it sleeps with its eyes open")
		local lowestAt, lowest = 0, math.huge
		for t = START_SEC + FRAME_SEC, C.DONE_AT, FRAME_SEC do
			local now = WakeMotion.sample(t)
			for channel, most in MAX_STEP :: { [string]: number } do
				local moved = math.abs(now[channel] - previous[channel])
				assert(moved <= most, string.format("%s jumps %.3f in a frame at %.2f s", channel, moved, t))
			end
			if t > C.SLAM_AT - 0.1 and now.lift < lowest then
				lowestAt, lowest = t, now.lift
			end
			previous = now
		end
		assert(math.abs(lowestAt - C.SLAM_AT) <= 0.12, string.format("it hits the floor at %.2f s, the cue is %.2f s", lowestAt, C.SLAM_AT))

		local rest = WakeMotion.sample(C.DONE_AT)
		for channel in MAX_STEP :: { [string]: number } do
			local goal = (AT_REST :: { [string]: number })[channel] or 0
			assert(math.abs(rest[channel] - goal) <= REST_TOLERANCE, channel .. " is not at rest at the end")
		end
	end,
}

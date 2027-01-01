--!strict

----------------------------------------------------------------------
-- leap_is_one_motion — the boss crouches, jumps and lands without a jump cut
----------------------------------------------------------------------
-- Walks the body's shape and its path frame by frame through a whole leaping
-- slam, as the game times it: nothing may pop, it starts and ends at rest, and
-- it falls faster than it rises, straight down onto the spot.
--
-- NOT covered: whether it looks heavy.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FRAME_SEC = 1 / 60
-- The most one frame may change each.
local MAX_STEP = {
	sink = 0.5,
	pitch = math.rad(3),
	neuronRadius = 0.25,
	glow = 0.2,
	quiver = 0.2,
	idle = 0.2,
}
local MAX_SCALE_STEP = 0.25
-- Of the height: the last frame of the fall is the fastest.
local MAX_HEIGHT_STEP = 0.3
local REST_TOLERANCE = 1e-3

return {
	name = "leap_is_one_motion",

	run = function()
		local client = Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client")
		local poses = client:WaitForChild("Vfx"):WaitForChild("BossPoses")
		local LeapMotion = require(poses:WaitForChild("LeapMotion") :: ModuleScript) :: any
		local T = require(poses:WaitForChild("TelegraphConstants") :: ModuleScript) :: any
		local LeapPath = require(ReplicatedStorage.Shared.Boss.LeapPath) :: any
		local C = require(ReplicatedStorage.Shared.Boss.BossConstants).LEAP :: any
		local spec = require(ReplicatedStorage.Shared.Boss.BossConfig).BOSS_TYPES.Brain :: any
		local flight = spec.skills.LeapSlam.deliveryParams.windupSec
		local total = spec.attackPrepSec.LeapSlam + flight

		local function assertRest(motion: any, when: string)
			for _, channel in { "sink", "pitch", "glow", "quiver" } do
				assert(math.abs(motion[channel]) <= REST_TOLERANCE, channel .. " is not at rest " .. when)
			end
			assert((motion.scale - Vector3.one).Magnitude <= REST_TOLERANCE, "it is not its own size " .. when)
			assert(math.abs(motion.idle - 1) <= REST_TOLERANCE, "it does not idle " .. when)
		end

		local previous = LeapMotion.sample(total, total, flight)
		assertRest(previous, "before the leap")
		for r = total, -T.SLAM_LAND_RECOVER_SEC, -FRAME_SEC do
			local now = LeapMotion.sample(r, total, flight)
			for channel, most in MAX_STEP :: { [string]: number } do
				local moved = math.abs(now[channel] - previous[channel])
				assert(moved <= most, string.format("%s jumps %.3f in a frame, %.2f s before the landing", channel, moved, r))
			end
			local grown = (now.scale - previous.scale).Magnitude
			assert(grown <= MAX_SCALE_STEP, string.format("its size jumps %.3f in a frame, %.2f s before the landing", grown, r))
			previous = now
		end
		assertRest(LeapMotion.sample(-T.SLAM_LAND_RECOVER_SEC, total, flight), "after the leap")

		assert(LeapPath.height(0) <= REST_TOLERANCE and LeapPath.height(1) <= REST_TOLERANCE, "it does not leave and land on the floor")
		local height = 0
		for x = 0, 1, FRAME_SEC / flight do
			local now = LeapPath.height(x)
			assert(math.abs(now - height) <= MAX_HEIGHT_STEP, string.format("its height jumps %.3f at %.2f of the flight", now - height, x))
			height = now
		end
		local from, to = Vector3.zero, Vector3.new(60, 0, 0)
		local over = LeapPath.at(from, to, 1 - C.FALL_SHARE)
		assert(math.abs(over.X - to.X) <= REST_TOLERANCE, "it is not over the spot when it starts to fall")
		assert(LeapPath.travel(C.RISE_SHARE / 2) > C.RISE_SHARE / 2 / (1 - C.FALL_SHARE), "it does not launch fast")

		assert(C.FALL_SHARE < C.RISE_SHARE and C.FALL_SHARE + C.RISE_SHARE < 1, "it does not hang, or falls slower than it rose")
	end,
}

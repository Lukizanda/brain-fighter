--!strict

----------------------------------------------------------------------
-- death_is_one_motion — the boss dies without a jump, into its burst
----------------------------------------------------------------------
-- Walks the curves frame by frame up to the burst: nothing may pop, it starts
-- from rest (the puppet carries it in from whatever it was doing), it swells
-- well past its size, and the last squeeze ends on the burst.
--
-- NOT covered: whether it looks heavy.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FRAME_SEC = 1 / 60
-- The most one frame may move it: the last squeeze is the fastest part.
local MAX_STEP = {
	lift = 1,
	pitch = math.rad(9),
	roll = math.rad(6),
	yaw = math.rad(6),
	lobeOpen = math.rad(7),
	eyesShut = 0.2,
	coreLight = 1.5,
	heat = 0.15,
	stemPitch = math.rad(14),
	stemRoll = math.rad(9),
	capLift = 0.9,
	neuronLift = 2,
	neuronRadius = 0.2,
}
local MAX_SCALE_STEP = 0.2
local REST_TOLERANCE = 1e-3
-- How much bigger it must get, and how small the squeeze must leave it.
local MIN_SWELL = 1.4
local MAX_SQUEEZED = 0.7

return {
	name = "death_is_one_motion",

	run = function()
		local client = Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client")
		local poses = client:WaitForChild("Vfx"):WaitForChild("BossPoses")
		local DeathMotion = require(poses:WaitForChild("DeathMotion") :: ModuleScript) :: any
		local C = require(ReplicatedStorage.Shared.Boss.BossDeathConstants) :: any

		local previous = DeathMotion.sample(0)
		for _, channel in { "lift", "pitch", "roll", "yaw", "lobeOpen", "eyesShut", "heat" } do
			assert(math.abs(previous[channel]) <= REST_TOLERANCE, channel .. " does not start from rest")
		end
		assert((previous.scale - Vector3.one).Magnitude <= REST_TOLERANCE, "it does not start at its own size")

		local biggest = 0
		for t = FRAME_SEC, C.BURST_AT_SEC, FRAME_SEC do
			local now = DeathMotion.sample(t)
			for channel, most in MAX_STEP :: { [string]: number } do
				local moved = math.abs(now[channel] - previous[channel])
				assert(moved <= most, string.format("%s jumps %.3f in a frame at %.2f s", channel, moved, t))
			end
			local grown = (now.scale - previous.scale).Magnitude
			assert(grown <= MAX_SCALE_STEP, string.format("its size jumps %.3f in a frame at %.2f s", grown, t))
			biggest = math.max(biggest, now.scale.Y)
			previous = now
		end
		assert(biggest >= MIN_SWELL, string.format("it only swells to %.2f", biggest))
		local last = DeathMotion.sample(C.BURST_AT_SEC).scale.Y
		assert(last <= MAX_SQUEEZED, string.format("it is %.2f of its size at the burst: the squeeze is late", last))
	end,
}

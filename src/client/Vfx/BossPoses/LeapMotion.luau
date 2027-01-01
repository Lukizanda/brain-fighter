--!strict

----------------------------------------------------------------------
-- LeapMotion
----------------------------------------------------------------------
-- The shape of the boss's body through a leaping slam: it gathers itself, lets
-- go as it leaves the ground, stretches on the way up and down, and squashes
-- where it lands. One continuous motion: every channel carries on from where
-- the last part left it. Where the body is meanwhile is LeapPath's. Pure.
----------------------------------------------------------------------

local C = require(script.Parent.TelegraphConstants)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LEAP = require(ReplicatedStorage.Shared.Boss.BossConstants).LEAP
local LeapPath = require(ReplicatedStorage.Shared.Boss.LeapPath)

export type Motion = {
	-- Studs the body sinks toward the floor.
	sink: number,
	scale: Vector3,
	-- Nose down (negative) or up.
	pitch: number,
	neuronRadius: number,
	-- 0..1: how charged it is, how hard it trembles, and how much of its idle
	-- motion is left.
	glow: number,
	quiver: number,
	idle: number,
}

local LeapMotion = {}

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- `r` is the seconds left to the landing (negative after it), of a warning
-- `total` long whose last `flight` are the jump.
function LeapMotion.sample(r: number, total: number, flight: number): Motion
	if r > flight then
		local crouch = smooth((total - r) / (total - flight))
		return {
			sink = C.LEAP_CROUCH_SINK_STUDS * crouch,
			scale = Vector3.one:Lerp(C.LEAP_CROUCH_SCALE, crouch),
			pitch = 0,
			neuronRadius = mix(1, C.SLAM_NEURON_RADIUS_SCALE, crouch),
			glow = crouch,
			quiver = crouch,
			idle = 1 - crouch,
		}
	elseif r > 0 then
		local x = 1 - r / flight
		local letGo = smooth((flight - r) / C.LEAP_LET_GO_SEC)
		-- Its own shape again in the hang, where it is slowest.
		local stretch = mix(1, C.LEAP_HANG_STRETCH, smooth((LeapPath.height(x) - C.LEAP_HANG_FROM) / (1 - C.LEAP_HANG_FROM)))
		-- And long again as soon as it drops, not only near the floor.
		local fallen = (x - (1 - LEAP.FALL_SHARE)) / (LEAP.FALL_SHARE * C.LEAP_DROP_STRETCH_SHARE)
		if fallen > 0 then
			stretch = mix(C.LEAP_HANG_STRETCH, 1, smooth(fallen))
		end
		return {
			sink = C.LEAP_CROUCH_SINK_STUDS * (1 - letGo),
			scale = C.LEAP_CROUCH_SCALE:Lerp(Vector3.one:Lerp(C.LEAP_AIR_SCALE, stretch), letGo),
			pitch = -C.LEAP_TILT_RADIANS * math.sin(x * 2 * math.pi),
			neuronRadius = C.SLAM_NEURON_RADIUS_SCALE,
			glow = 1,
			quiver = 1 - letGo,
			idle = 0,
		}
	end
	local t = -r
	local hit = smooth(t / C.LEAP_SQUASH_SEC)
	local recovered = smooth((t - C.LEAP_SQUASH_SEC) / (C.SLAM_LAND_RECOVER_SEC - C.LEAP_SQUASH_SEC))
	local function through(from: number, peak: number, rest: number): number
		return mix(mix(from, peak, hit), rest, recovered)
	end
	return {
		sink = through(0, C.SLAM_LAND_SINK_STUDS, 0),
		scale = C.LEAP_AIR_SCALE:Lerp(C.SLAM_LAND_SCALE, hit):Lerp(Vector3.one, recovered),
		pitch = 0,
		neuronRadius = through(C.SLAM_NEURON_RADIUS_SCALE, C.SLAM_LAND_NEURON_RADIUS_SCALE, 1),
		glow = 1 - smooth(t / C.SLAM_LAND_RECOVER_SEC),
		quiver = 0,
		idle = recovered,
	}
end

-- The same motion with only `weight` of it left: a leap taken back.
function LeapMotion.fade(motion: Motion, weight: number): Motion
	return {
		sink = motion.sink * weight,
		scale = Vector3.one:Lerp(motion.scale, weight),
		pitch = motion.pitch * weight,
		neuronRadius = mix(1, motion.neuronRadius, weight),
		glow = motion.glow * weight,
		quiver = motion.quiver * weight,
		idle = mix(1, motion.idle, weight),
	}
end

return LeapMotion

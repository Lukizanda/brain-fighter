--!strict

----------------------------------------------------------------------
-- EyeLaserRules
----------------------------------------------------------------------
-- The maths of the boss's eye laser, with no state and no Instances: the
-- server runs the attack with it (Boss/Scripts/BossEyeLaser), the fight
-- simulator models it, and the tests check it.
--
-- The laser is a ray from between the eyes through an aim point. The aim
-- point chases its player with a top speed that rises over the burn and a
-- limited acceleration, so running straight gets you caught late, and
-- turning back makes the beam swing wide.
--
-- It aims low, so the beam lands at its player's feet and is spent there. At
-- chest height a shallow beam would run on for tens of studs and rake anyone
-- backing away from the boss.
----------------------------------------------------------------------

export type Params = {
	durationSec: number,     -- how long the beam burns
	tickSec: number,         -- one hit per this long
	lockSec: number,         -- the aim stops following this long before it fires
	hitRadius: number,       -- studs from the beam's line to a root part
	maxRangeStuds: number,
	trackSpeedStart: number, -- aim point's top speed as it fires, studs/s
	trackSpeedEnd: number,   -- and as it ends
	trackAccel: number,      -- how fast that velocity can change, studs/s^2
}

local EyeLaserRules = {}

-- How far under a root part the laser aims: a stud clear of the floor, so on
-- flat ground the floor is met just past the aim and never in front of it.
local AIM_BELOW_ROOT = Vector3.new(0, 2, 0)

-- Where to aim to hit a player whose root part is at `root`.
function EyeLaserRules.aimPointFor(root: Vector3): Vector3
	return root - AIM_BELOW_ROOT
end

-- How many hits one full burn deals to a player who never leaves it.
function EyeLaserRules.tickCount(params: Params): number
	return math.round(params.durationSec / params.tickSec)
end

-- The aim point's top speed `elapsed` seconds into the burn.
function EyeLaserRules.trackSpeed(params: Params, elapsed: number): number
	local progress = math.clamp(elapsed / params.durationSec, 0, 1)
	return params.trackSpeedStart + (params.trackSpeedEnd - params.trackSpeedStart) * progress
end

-- One step of the chase: the new aim point and its new velocity. It slows
-- down as it arrives, so it settles on a player who stands still.
function EyeLaserRules.stepAim(
	aim: Vector3,
	velocity: Vector3,
	target: Vector3,
	topSpeed: number,
	accel: number,
	dt: number
): (Vector3, Vector3)
	local offset = target - aim
	local distance = offset.Magnitude
	local wanted = Vector3.zero
	if distance > 0 then
		wanted = offset.Unit * math.min(topSpeed, math.sqrt(2 * accel * distance))
	end
	local change = wanted - velocity
	local maxChange = accel * dt
	if change.Magnitude > maxChange then
		change = change.Unit * maxChange
	end
	local nextVelocity = velocity + change
	return aim + nextVelocity * dt, nextVelocity
end

-- Distance from `point` to the segment `from`-`to`, and how far along the
-- segment (studs from `from`) the nearest point is.
function EyeLaserRules.distanceToBeam(from: Vector3, to: Vector3, point: Vector3): (number, number)
	local beam = to - from
	local length = beam.Magnitude
	if length <= 0 then
		return (point - from).Magnitude, 0
	end
	local direction = beam / length
	local along = math.clamp((point - from):Dot(direction), 0, length)
	return (from + direction * along - point).Magnitude, along
end

-- Whether a beam `from` the eyes through `aim` hits a player whose root part
-- is at `root`. `stopDistance` is how far along it was stopped by the world or
-- a shield (nil = by nothing): past that a player is behind cover, however
-- close. The beam is spent at the aim point.
function EyeLaserRules.hits(from: Vector3, aim: Vector3, stopDistance: number?, root: Vector3, hitRadius: number): boolean
	local offset = aim - from
	local reach = offset.Magnitude
	if reach <= 0 then
		return false
	end
	local direction = offset / reach
	local to = from + direction * math.min(reach, stopDistance or reach)
	for _, point in { root, EyeLaserRules.aimPointFor(root) } do
		local covered = stopDistance ~= nil and (point - from):Dot(direction) > stopDistance
		if not covered and EyeLaserRules.distanceToBeam(from, to, point) <= hitRadius then
			return true
		end
	end
	return false
end

return EyeLaserRules

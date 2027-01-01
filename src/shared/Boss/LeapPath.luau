--!strict

----------------------------------------------------------------------
-- LeapPath
----------------------------------------------------------------------
-- Where a leaping boss is on its way through the air. The server moves the
-- root along it (BossLeap) and each client draws the body on it (Telegraph),
-- from the same published ends and times. Pure.
--
-- A leap and a slam, not an arc: it launches fast and slows as it gets over the
-- spot, hangs there, then drops straight down, fastest at the floor.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Boss.BossConstants).LEAP

local LeapPath = {}

-- Share of the full height at `x` (0..1) through the flight.
function LeapPath.height(x: number): number
	local fallsAt = 1 - C.FALL_SHARE
	if x < C.RISE_SHARE then
		return 1 - (1 - math.max(x, 0) / C.RISE_SHARE) ^ 2
	elseif x > fallsAt then
		return 1 - (math.min(x - fallsAt, C.FALL_SHARE) / C.FALL_SHARE) ^ 3
	end
	return 1
end

-- Share of the way across at `x`: all of it before the fall begins.
function LeapPath.travel(x: number): number
	return 1 - (1 - math.clamp(x / (1 - C.FALL_SHARE), 0, 1)) ^ 2
end

function LeapPath.at(from: Vector3, to: Vector3, x: number): Vector3
	return from:Lerp(to, LeapPath.travel(x)) + Vector3.yAxis * C.ARC_STUDS * LeapPath.height(x)
end

return LeapPath

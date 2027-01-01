--!strict

----------------------------------------------------------------------
-- LeapPath
----------------------------------------------------------------------
-- Where a leaping boss is on its way through the air. The server moves the
-- root along it (BossLeap) and each client draws the body on it (Telegraph),
-- from the same published ends and times. Pure.
--
-- Up fast and slowing, a hang at the top, then a fall that is fastest at the
-- floor; level ground is covered evenly throughout.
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
		return 1 - (math.min(x - fallsAt, C.FALL_SHARE) / C.FALL_SHARE) ^ 2
	end
	return 1
end

function LeapPath.at(from: Vector3, to: Vector3, x: number): Vector3
	return from:Lerp(to, math.clamp(x, 0, 1)) + Vector3.yAxis * C.ARC_STUDS * LeapPath.height(x)
end

return LeapPath

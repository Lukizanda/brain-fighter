--!strict

----------------------------------------------------------------------
-- SlamPath
----------------------------------------------------------------------
-- The path of anything heavy that is thrown or jumps: the boss's leap
-- (LeapPath) and his word bomb (CosmeticLob). Pure.
--
-- Not an arc: it launches fast and slows as it gets over the spot, hangs there,
-- then drops straight down, fastest at the floor. Why, and how to tune one:
-- wiki/concepts/HeavyArcs.md.
----------------------------------------------------------------------

export type Shape = {
	-- Studs above the landing at the top.
	heightStuds: number,
	-- Shares of the flight spent going up and coming down. What is left between
	-- is the hang.
	riseShare: number,
	fallShare: number,
}

-- Ease-out on the way up and across; the fall is steeper than gravity's 2.
local RISE_POWER = 2
local TRAVEL_POWER = 2
local FALL_POWER = 3

local SlamPath = {}

-- Share of the full height at `x` (0..1) through the flight.
function SlamPath.height(shape: Shape, x: number): number
	local fallsAt = 1 - shape.fallShare
	if x < shape.riseShare then
		return 1 - (1 - math.max(x, 0) / shape.riseShare) ^ RISE_POWER
	elseif x > fallsAt then
		return 1 - (math.min(x - fallsAt, shape.fallShare) / shape.fallShare) ^ FALL_POWER
	end
	return 1
end

-- Share of the way across at `x`: all of it before the fall begins.
function SlamPath.travel(shape: Shape, x: number): number
	return 1 - (1 - math.clamp(x / (1 - shape.fallShare), 0, 1)) ^ TRAVEL_POWER
end

function SlamPath.at(shape: Shape, from: Vector3, to: Vector3, x: number): Vector3
	return from:Lerp(to, SlamPath.travel(shape, x)) + Vector3.yAxis * shape.heightStuds * SlamPath.height(shape, x)
end

return SlamPath

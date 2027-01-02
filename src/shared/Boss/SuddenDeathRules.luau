--!strict

----------------------------------------------------------------------
-- SuddenDeathRules
----------------------------------------------------------------------
-- How hard sudden death is at a given moment, and whom a meteor hits. Pure:
-- the server (MeteorShower) and the fight simulator both ask here.
----------------------------------------------------------------------

local C = require(script.Parent.SuddenDeathConstants)

export type Pace = {
	-- Between two meteors on the same player.
	intervalSec: number,
	radius: number,
	damage: number,
}

local SuddenDeathRules = {}

-- 0 until `from`, 1 from `to` on.
local function share(value: number, from: number, to: number): number
	return math.clamp((value - from) / (to - from), 0, 1)
end

-- `elapsedSec` since sudden death began.
function SuddenDeathRules.paceAt(elapsedSec: number): Pace
	local faster = share(elapsedSec, 0, C.FASTEST_AT_SEC)
	local bigger = share(elapsedSec, C.FASTEST_AT_SEC, C.BIGGEST_AT_SEC)
	return {
		intervalSec = math.lerp(C.START_INTERVAL_SEC, C.END_INTERVAL_SEC, faster),
		radius = math.lerp(C.START_RADIUS, C.END_RADIUS, bigger),
		damage = math.lerp(C.START_DAMAGE, C.END_DAMAGE, bigger),
	}
end

-- Whether a meteor landing at `ground` hits someone whose root is at `position`.
function SuddenDeathRules.hits(ground: Vector3, radius: number, position: Vector3): boolean
	local offset = position - ground
	return offset.Y <= C.HIT_ABOVE_STUDS
		and offset.Y >= -C.HIT_BELOW_STUDS
		and Vector2.new(offset.X, offset.Z).Magnitude <= radius
end

return SuddenDeathRules

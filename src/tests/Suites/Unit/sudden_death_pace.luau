--!strict

----------------------------------------------------------------------
-- sudden_death_pace — how hard sudden death is, and that it ends
----------------------------------------------------------------------
-- The pace by the clock alone: its start and end, and that it never eases off.
-- Then a whole sudden death played on a flat, endless floor by someone who
-- never stops running away in a straight line, which is the best anyone can do:
-- at no speed the game allows do they last past MAX_SURVIVAL_SEC. A walker can
-- still dodge everything until the circles start to grow.
--
-- NOT covered: real players, walls in the way, healing and shields (one hit is
-- a full health bar by then).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local C = require(ReplicatedStorage.Shared.Boss.SuddenDeathConstants)
local Rules = require(ReplicatedStorage.Shared.Boss.SuddenDeathRules)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local MeteorShower = require(ServerScriptService.Server.Boss.Scripts.MeteorShower)

local WALK_SPEED = 16
-- Walking, rolling whenever possible, and under Flame Cloak.
local SPEEDS = { WALK_SPEED, 29, 32 }
local MAX_SURVIVAL_SEC = 190
local GIVE_UP_SEC = 400
local STEP_SEC = 1 / 30
local STANDING_STILL_MAX_SEC = 20

-- How long someone lasts who runs at `speed` from the first moment.
local function survive(speed: number): number
	local root = { Position = Vector3.zero }
	local health = HealthConstants.DEFAULT_MAX_HEALTH
	local target: any = { userId = 1, root = root, humanoid = {} }
	local shower = MeteorShower.new({
		startedAt = 0,
		listTargets = function()
			return { target }
		end,
		groundUnder = function()
			return root.Position
		end,
		announce = function() end,
		hurt = function(_target: any, damage: number)
			health -= damage
		end,
	})
	local now = 0
	while health > 0 and now < GIVE_UP_SEC do
		now += STEP_SEC
		root.Position += Vector3.xAxis * speed * STEP_SEC
		shower:step(now)
	end
	return now
end

return {
	name = "sudden_death_pace",

	verify = function(): (boolean, string?)
		local problems: { string } = {}
		local function check(condition: any, message: string)
			if not condition then
				table.insert(problems, message)
			end
		end

		local first, fastest, last = Rules.paceAt(0), Rules.paceAt(C.FASTEST_AT_SEC), Rules.paceAt(C.BIGGEST_AT_SEC)
		check(first.intervalSec == C.START_INTERVAL_SEC and first.radius == C.START_RADIUS and first.damage == C.START_DAMAGE,
			"does not start at the start values")
		check(fastest.intervalSec == C.END_INTERVAL_SEC and fastest.radius == C.START_RADIUS, "faster first, then bigger")
		check(last.radius == C.END_RADIUS and last.damage == C.END_DAMAGE, "does not end at the end values")
		local before = first
		for elapsed = 1, GIVE_UP_SEC do
			local pace = Rules.paceAt(elapsed)
			check(pace.intervalSec <= before.intervalSec and pace.radius >= before.radius and pace.damage >= before.damage,
				`eases off at {elapsed} s`)
			check(pace.intervalSec > 0, `no interval at {elapsed} s`)
			before = pace
		end

		local ground = Vector3.new(5, 10, 5)
		check(Rules.hits(ground, 8, ground + Vector3.new(8, 3, 0)), "misses someone on the edge")
		check(not Rules.hits(ground, 8, ground + Vector3.new(8.1, 3, 0)), "hits someone outside")
		check(Rules.hits(ground, 8, ground + Vector3.yAxis * 10), "a jump escapes it")
		check(not Rules.hits(ground, 8, ground + Vector3.yAxis * 40), "hits someone high above")

		for _, speed in SPEEDS do
			local seconds = survive(speed)
			check(seconds <= MAX_SURVIVAL_SEC, string.format("at %d studs/s someone lasts %.0f s", speed, seconds))
			check(seconds > C.FASTEST_AT_SEC, string.format("at %d studs/s nobody can dodge: %.0f s", speed, seconds))
		end
		local still = survive(0)
		check(still <= STANDING_STILL_MAX_SEC, string.format("someone standing still lasts %.0f s", still))
		return #problems == 0, table.concat(problems, "; ")
	end,
}

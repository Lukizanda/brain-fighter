--!strict

----------------------------------------------------------------------
-- meteor_shower — where meteors fall, whom they hit and when they stop
----------------------------------------------------------------------
-- MeteorShower on a made-up clock with made-up players: a meteor stays where
-- its player was, lands after the warning and hurts everyone still inside;
-- each living player has a turn of their own; the cap holds and nobody is
-- passed over for it; no ground is tried again; nothing lands after a stop.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local C = require(ReplicatedStorage.Shared.Boss.SuddenDeathConstants)
local MeteorShower = require(ServerScriptService.Server.Boss.Scripts.MeteorShower)

local STEP_SEC = 0.05
local FAR = Vector3.new(500, 0, 0)
local CROWD = 16

type World = { shower: any, targets: { any }, fallen: { any }, hurts: { any }, hasGround: boolean, runTo: (number) -> (), now: number }

local function playerAt(userId: number, position: Vector3): any
	return { userId = userId, root = { Position = position }, humanoid = {} }
end

local function newWorld(targets: { any }): World
	local world: any = { targets = targets, fallen = {}, hurts = {}, hasGround = true, now = 0 }
	world.shower = MeteorShower.new({
		startedAt = 0,
		listTargets = function()
			return world.targets
		end,
		groundUnder = function(target: any)
			return if world.hasGround then target.root.Position else nil
		end,
		announce = function(meteor: any)
			table.insert(world.fallen, meteor)
		end,
		hurt = function(target: any, damage: number)
			table.insert(world.hurts, { userId = target.userId, damage = damage, at = world.now })
		end,
	})
	world.runTo = function(untilSec: number)
		while world.now < untilSec do
			world.now += STEP_SEC
			world.shower:step(world.now)
		end
	end
	return world
end

return {
	name = "meteor_shower",

	verify = function(): (boolean, string?)
		local problems: { string } = {}
		local function check(condition: any, message: string)
			if not condition then
				table.insert(problems, message)
			end
		end

		-- One falls where somebody stood; they walk out, somebody else walks in.
		local runner, friend = playerAt(1, Vector3.zero), playerAt(2, FAR)
		local one = newWorld({ runner })
		one.runTo(C.FIRST_METEOR_SEC - STEP_SEC * 2)
		check(#one.fallen == 0, "falls before the announcement is over")
		one.runTo(C.FIRST_METEOR_SEC + STEP_SEC * 2)
		check(#one.fallen == 1 and one.fallen[1].ground == Vector3.zero, "the first does not fall on the player")
		check(#one.fallen == 1 and math.abs(one.fallen[1].landsAt - one.fallen[1].lockedAt - C.WARNING_SEC) < 1e-6, "not the full warning")
		runner.root.Position = Vector3.xAxis * (C.START_RADIUS + 1)
		friend.root.Position = Vector3.xAxis
		table.insert(one.targets, friend)
		one.runTo(C.FIRST_METEOR_SEC + C.WARNING_SEC - STEP_SEC * 2)
		check(#one.hurts == 0, "hurts before it lands")
		one.runTo(C.FIRST_METEOR_SEC + C.WARNING_SEC + STEP_SEC * 2)
		check(#one.hurts == 1 and one.hurts[1].userId == 2 and one.hurts[1].damage == C.START_DAMAGE, "did not hit just the one inside")
		check(#one.fallen == 1, "the newcomer was not left alone at first")

		-- Nothing lands after the stop, and nothing new falls.
		local stopped = newWorld({ playerAt(1, Vector3.zero) })
		stopped.runTo(C.FIRST_METEOR_SEC + STEP_SEC * 2)
		check(stopped.shower:liveCount() == 1, "nothing in the air to stop")
		stopped.shower:stop()
		stopped.runTo(C.FIRST_METEOR_SEC + C.START_INTERVAL_SEC * 3)
		check(#stopped.hurts == 0 and #stopped.fallen == 1 and stopped.shower:liveCount() == 0, "goes on after the stop")

		-- No ground under them: soon tried again.
		local airborne = newWorld({ playerAt(1, Vector3.zero) })
		airborne.hasGround = false
		airborne.runTo(C.FIRST_METEOR_SEC + 1)
		check(#airborne.fallen == 0, "falls on nothing")
		airborne.hasGround = true
		airborne.runTo(C.FIRST_METEOR_SEC + 1 + C.NO_GROUND_RETRY_SEC + STEP_SEC * 2)
		check(#airborne.fallen == 1, "not tried again")

		-- A crowd, late: never more than the cap, and everybody gets theirs.
		local crowd: { any } = {}
		for index = 1, CROWD do
			table.insert(crowd, playerAt(index, FAR * index))
		end
		local busy = newWorld(crowd)
		local most = 0
		while busy.now < C.FASTEST_AT_SEC + 10 do
			busy.runTo(busy.now + STEP_SEC)
			most = math.max(most, busy.shower:liveCount())
		end
		check(most == C.MAX_LIVE, `{most} in the air at once, the cap is {C.MAX_LIVE}`)
		local fewest, mostFor = math.huge, 0
		for index = 1, CROWD do
			local count = 0
			for _, meteor in busy.fallen do
				if meteor.ground == FAR * index and meteor.lockedAt > C.FASTEST_AT_SEC then
					count += 1
				end
			end
			fewest, mostFor = math.min(fewest, count), math.max(mostFor, count)
		end
		check(fewest > 0 and mostFor - fewest <= 1, `at the cap one player got {fewest} and another {mostFor}`)

		return #problems == 0, table.concat(problems, "; ")
	end,
}

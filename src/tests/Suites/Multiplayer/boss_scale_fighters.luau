--!strict

----------------------------------------------------------------------
-- boss_scale_fighters — who counts, and what they are worth
----------------------------------------------------------------------
-- BossScaling on a bare Humanoid with stand-in players, clock and presence:
-- a team that acts one by one, somebody who never acts, leaving and coming
-- back, idling, a first action when the boss is nearly dead.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local BossScaling = require(ServerScriptService.Server.Boss.Scripts.BossScaling)

local BASE = 1500
local TOLERANCE = 0.01

type Fight = {
	humanoid: Humanoid,
	scaling: BossScaling.BossScaling,
	present: { [any]: boolean },
	clock: { now: number },
	reports: { BossScaling.Report },
}

type Ctx = { models: { Model }, failures: { string } }

local nextUserId = 0
local function fakePlayer(): Player
	nextUserId += 1
	return ({ UserId = -5000 - nextUserId, Name = "Fake" .. nextUserId } :: any) :: Player
end

local function newFight(ctx: Ctx): Fight
	local model = Instance.new("Model")
	model.Name = "Scale_Rig"
	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = BASE
	humanoid.Health = BASE
	humanoid.Parent = model
	model.Parent = workspace
	table.insert(ctx.models, model)

	local fight = { humanoid = humanoid, present = {}, clock = { now = 0 }, reports = {} } :: any
	fight.scaling = BossScaling.new({
		humanoid = humanoid,
		now = function()
			return fight.clock.now
		end,
		isPresent = function(player: Player)
			return fight.present[player] == true
		end,
		onScaled = function(report)
			table.insert(fight.reports, report)
		end,
	})
	return fight
end

local function arrive(fight: Fight, player: Player): Player
	fight.present[player] = true
	return player
end

return {
	name = "boss_scale_fighters",

	setup = function(ctx: Ctx)
		ctx.models = {}
		ctx.failures = {}
	end,

	run = function(ctx: Ctx)
		local function expect(label: string, actual: number, expected: number)
			if math.abs(actual - expected) > TOLERANCE then
				table.insert(ctx.failures, string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
			end
		end

		-- Three arrive together. Each counts from their own first action.
		local group = newFight(ctx)
		local team = { arrive(group, fakePlayer()), arrive(group, fakePlayer()), arrive(group, fakePlayer()) }
		expect("nobody has acted: max", group.humanoid.MaxHealth, BASE)
		group.scaling:recordFighterAction(team[1])
		expect("one acted: max", group.humanoid.MaxHealth, BASE)
		group.scaling:recordFighterAction(team[2])
		expect("two acted: max", group.humanoid.MaxHealth, BASE * 1.75)
		group.scaling:recordFighterAction(team[3])
		expect("three acted: max", group.humanoid.MaxHealth, BASE * 2.5)
		expect("three acted: health", group.humanoid.Health, BASE * 2.5)
		expect("three acted: reports", #group.reports, 2)

		-- Present but never acting: nothing, even when they cast.
		local fight = newFight(ctx)
		local host = arrive(fight, fakePlayer())
		local watcher = arrive(fight, fakePlayer())
		fight.scaling:recordActivity(watcher)
		fight.scaling:recordFighterAction(host)
		expect("somebody stands by: max", fight.humanoid.MaxHealth, BASE)

		-- A first action at half health keeps the boss at half.
		fight.humanoid.Health = BASE / 2
		local second = arrive(fight, fakePlayer())
		fight.scaling:recordFighterAction(second)
		expect("second: max", fight.humanoid.MaxHealth, 2625)
		expect("second: health", fight.humanoid.Health, 2625 / 2)
		fight.scaling:recordFighterAction(second)
		expect("second: reports", #fight.reports, 1)

		-- Leaving lowers nothing, and the peak counts only who is there.
		fight.present[second] = false
		fight.scaling:recordFighterAction(host)
		expect("leave: max", fight.humanoid.MaxHealth, 2625)
		local third = arrive(fight, fakePlayer())
		fight.scaling:recordFighterAction(third)
		expect("third for second: max", fight.humanoid.MaxHealth, 2625)
		expect("third for second: scale", fight.scaling:fighters(), 2)
		fight.present[second] = true
		fight.scaling:recordFighterAction(second)
		expect("all three: max", fight.humanoid.MaxHealth, 3750)

		-- Idle fighters do not count towards a new peak.
		local idle = newFight(ctx)
		local first = arrive(idle, fakePlayer())
		idle.scaling:recordFighterAction(first)
		idle.clock.now = 61
		idle.scaling:recordFighterAction(arrive(idle, fakePlayer()))
		expect("beside an idle fighter: max", idle.humanoid.MaxHealth, BASE)
		idle.scaling:recordActivity(first)
		expect("the idle one acts again: max", idle.humanoid.MaxHealth, 2625)

		-- First acting under 10% adds nothing, then or later.
		local late = newFight(ctx)
		late.scaling:recordFighterAction(arrive(late, fakePlayer()))
		late.humanoid.Health = BASE * 0.05
		local latecomer = arrive(late, fakePlayer())
		late.scaling:recordFighterAction(latecomer)
		late.humanoid.Health = BASE * 0.5
		late.scaling:recordFighterAction(latecomer)
		expect("late start: max", late.humanoid.MaxHealth, BASE)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		return #ctx.failures == 0, table.concat(ctx.failures, "; ")
	end,

	teardown = function(ctx: Ctx)
		for _, model in ctx.models or {} do
			model:Destroy()
		end
	end,
}

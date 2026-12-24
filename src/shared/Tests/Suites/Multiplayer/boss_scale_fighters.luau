--!strict

----------------------------------------------------------------------
-- boss_scale_fighters — who counts, and what they are worth
----------------------------------------------------------------------
-- BossScaling on a bare Humanoid with stand-in players, clock, presence and
-- round clock: scale at the start, a join mid-fight, a joiner who never
-- acts, leave then replacement, idling, a late join, the time cap.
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
	timeAdded: { number },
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

	local fight = { humanoid = humanoid, present = {}, clock = { now = 0 }, timeAdded = {}, reports = {} } :: any
	fight.scaling = BossScaling.new({
		humanoid = humanoid,
		now = function()
			return fight.clock.now
		end,
		isPresent = function(player: Player)
			return fight.present[player] == true
		end,
		extendTime = function(seconds: number)
			table.insert(fight.timeAdded, seconds)
			return seconds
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

local function totalTime(fight: Fight): number
	local total = 0
	for _, seconds in fight.timeAdded do
		total += seconds
	end
	return total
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

		-- Three on the roster when the boss appears: scaled at once, no time.
		local group = newFight(ctx)
		group.scaling:start({ arrive(group, fakePlayer()), arrive(group, fakePlayer()), arrive(group, fakePlayer()) })
		expect("start of 3: max", group.humanoid.MaxHealth, BASE * 2.5)
		expect("start of 3: health", group.humanoid.Health, BASE * 2.5)
		expect("start of 3: time", totalTime(group), 0)

		local fight = newFight(ctx)
		local host = arrive(fight, fakePlayer())
		fight.scaling:start({ host })
		expect("solo max", fight.humanoid.MaxHealth, BASE)

		-- Present but never acting: nothing, even when they cast.
		local watcher = arrive(fight, fakePlayer())
		fight.scaling:recordActivity(watcher)
		fight.scaling:recordFighterAction(host)
		expect("never-acting joiner: max", fight.humanoid.MaxHealth, BASE)
		expect("never-acting joiner: time", totalTime(fight), 0)

		-- A join at half health keeps the fraction and adds time.
		fight.humanoid.Health = BASE / 2
		local joiner = arrive(fight, fakePlayer())
		fight.scaling:recordFighterAction(joiner)
		expect("join: max", fight.humanoid.MaxHealth, 2625)
		expect("join: health", fight.humanoid.Health, 2625 / 2)
		expect("join: time", totalTime(fight), 22)
		expect("join: reports", #fight.reports, 1)
		fight.scaling:recordFighterAction(joiner)
		expect("second action: time", totalTime(fight), 22)

		-- Leaving lowers nothing; a replacement does not raise the peak.
		fight.present[joiner] = false
		fight.scaling:recordFighterAction(host)
		expect("leave: max", fight.humanoid.MaxHealth, 2625)
		local replacement = arrive(fight, fakePlayer())
		fight.scaling:recordFighterAction(replacement)
		expect("replacement: max", fight.humanoid.MaxHealth, 2625)
		expect("replacement: scale", fight.scaling:fighters(), 2)
		expect("replacement: time", totalTime(fight), 22 + 22)

		-- The leaver returns beside them: three present, so the peak rises,
		-- and they are not paid time twice.
		fight.present[joiner] = true
		fight.scaling:recordFighterAction(joiner)
		expect("return: max", fight.humanoid.MaxHealth, 3750)
		expect("return: time", totalTime(fight), 44)

		-- Idle fighters do not count towards a new peak.
		local idle = newFight(ctx)
		local first = arrive(idle, fakePlayer())
		idle.scaling:start({ first })
		idle.clock.now = 61
		idle.scaling:recordFighterAction(arrive(idle, fakePlayer()))
		expect("joiner beside an idle host: max", idle.humanoid.MaxHealth, BASE)
		idle.scaling:recordActivity(first)
		expect("host acts again: max", idle.humanoid.MaxHealth, 2625)

		-- Under 10% a join adds nothing, then or later.
		local late = newFight(ctx)
		local lateHost = arrive(late, fakePlayer())
		late.scaling:start({ lateHost })
		late.humanoid.Health = BASE * 0.05
		local latecomer = arrive(late, fakePlayer())
		late.scaling:recordFighterAction(latecomer)
		late.humanoid.Health = BASE * 0.5
		late.scaling:recordFighterAction(latecomer)
		expect("late join: max", late.humanoid.MaxHealth, BASE)
		expect("late join: time", totalTime(late), 0)

		-- At most 120 s a round.
		local crowd = newFight(ctx)
		crowd.scaling:start({ arrive(crowd, fakePlayer()) })
		for _ = 1, 5 do
			crowd.scaling:recordFighterAction(arrive(crowd, fakePlayer()))
		end
		expect("five joiners: time", totalTime(crowd), 120)
		expect("five joiners: max", crowd.humanoid.MaxHealth, BASE * 4.75)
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

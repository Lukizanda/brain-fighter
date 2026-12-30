--!strict

----------------------------------------------------------------------
-- bot_stops_when_frozen_and_after_round_end — a charge never survives either
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ENERGY = 30
local STEP_SEC = 0.5
local MAX_TICKS = 80
local END_TIMEOUT_SEC = 5
local ARENA = "BT_stops_when_frozen_and_af"

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_stops_when_frozen_and_after_round_end",

	setup = function(ctx: Ctx)
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		if not player then
			return
		end
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end

		local opened = brainFixture.open(ARENA, player)
		ctx.opened = opened
		local duel, brain, body = opened.duel, opened.brain, opened.body
		local id = duel.combatant.UserId
		local ledger = brainFixture.energy()

		brainFixture.waitUnprotected(player)
		local clock = os.clock()
		local function tick(seconds: number)
			clock += seconds
			brain:tick(body, clock)
		end
		-- Nothing to spell and energy banked: it goes straight to a cast.
		local function startCharge()
			ledger.devSetCeiling(id, "red", ENERGY)
			for _ = 1, MAX_TICKS do
				if brain.state == "charge" then
					return true
				end
				tick(STEP_SEC)
			end
			return false
		end
		local function charging(): boolean
			return (body.model:GetAttribute(SkillConstants.CHARGE_TIER_ATTR) or 0) > 0
				or body.model:GetAttribute(SkillConstants.CHARGE_COLOR_ATTR) ~= nil
		end

		if not startCharge() then
			check(false, "never started a charge")
			return
		end
		body.model:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, true)
		for _ = 1, MAX_TICKS do
			tick(STEP_SEC)
		end
		check(brain.state ~= "charge", "still charging while frozen")
		check(brain:mana().red == ENERGY, "cast while frozen")
		body.model:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, nil)

		if not startCharge() then
			check(false, "did not charge again after the freeze")
			return
		end
		duel.endRound = true
		check(fixture.waitUntil(function()
			return not duel.session:isActive()
		end, END_TIMEOUT_SEC), "the round did not end")
		ledger.devSetCeiling(id, "red", ENERGY)
		for _ = 1, MAX_TICKS do
			tick(STEP_SEC)
		end
		check(brain.state == "think", "still busy after the round ended")
		check(brain:mana().red == ENERGY, "cast after the round ended")
		check(not charging(), "a charge was left showing")
	end,

	teardown = function(ctx: Ctx)
		brainFixture.close(ctx.opened)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not ctx.player then
			return false, "no player on the server"
		end
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, nil
	end,
}

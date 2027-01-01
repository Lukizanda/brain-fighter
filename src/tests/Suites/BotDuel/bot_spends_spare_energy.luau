--!strict

----------------------------------------------------------------------
-- bot_spends_spare_energy — it shoots when the persona would save up
----------------------------------------------------------------------
-- The spare shot is cast as soon as it is paid for with the Shield taps' blue
-- to spare, never before, and never in place of the shot the persona wants.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)

local ARENA = "BT_spare"
-- What the Average persona casts first.
local WANTED = { color = "red", tier = 2 }

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_spends_spare_energy",

	setup = function(ctx: Ctx)
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		if not player then
			return
		end
		local C = require(ServerScriptService.Server.BotDuel.BotDuelConstants) :: any
		local opened = brainFixture.open(ARENA, player)
		ctx.opened = opened
		local id = opened.duel.combatant.UserId
		local ledger = brainFixture.energy()
		local spare = C.SPARE_SHOT
		local spareCost = (SpellRegistry.getSpell(spare.color, spare.tier) :: any).cost
		local shield = C.SHIELD_SPELL
		local kept = C.SHIELD_TAPS * (SpellRegistry.getSpell(shield.color, shield.tier) :: any).cost
		local wantedCost = (SpellRegistry.getSpell(WANTED.color :: any, WANTED.tier) :: any).cost

		local function expect(color: string?, tier: number?, message: string)
			-- `true`: what it would cast if only the price stood in the way.
			local choice = opened.brain:choose(opened.body, os.clock(), true)
			local got = if choice then choice.color .. choice.tier else "nothing"
			local want = if color then color .. tostring(tier) else "nothing"
			if got ~= want then
				table.insert(ctx.problems, string.format("%s: chose %s, not %s", message, got, want))
			end
		end

		ledger.devSetCeiling(id, spare.color, spareCost + kept - 1)
		expect(nil, nil, "one short of the spare shot and the Shield taps")
		ledger.devSetCeiling(id, spare.color, spareCost + kept)
		expect(spare.color, spare.tier, "the spare shot is paid for")
		ledger.devSetCeiling(id, WANTED.color, wantedCost)
		expect(WANTED.color, WANTED.tier, "the persona's own shot is paid for too")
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

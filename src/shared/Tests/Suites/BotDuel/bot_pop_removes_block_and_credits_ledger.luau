--!strict

----------------------------------------------------------------------
-- bot_pop_removes_block_and_credits_ledger — the bot pops like a player
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")


local brainFixture = require(ReplicatedStorage.Shared.Tests.Helpers.botBrainFixture)
local fixture = require(ReplicatedStorage.Shared.Tests.Helpers.botDuelFixture)

local ARENA = "BT_pop_removes_block_and_cr"

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_pop_removes_block_and_credits_ledger",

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

		local block = fixture.block(duel, "A", "red", Vector3.new(15, 8, 0))
		check(brain:pop(body, block), "pop refused")
		check(block.Parent == nil, "block still in the world")
		check(ledger.snapshot(id).heldCount == 1, "ledger did not credit the bot's id")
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

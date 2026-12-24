--!strict

----------------------------------------------------------------------
-- bot_memorize_banks_energy — a word banks, a spoiled one fizzles
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")


local brainFixture = require(ReplicatedStorage.Shared.Tests.Helpers.botBrainFixture)
local fixture = require(ReplicatedStorage.Shared.Tests.Helpers.botDuelFixture)

local REFILL_SEC = 1
local ARENA = "BT_memorize_banks_energy"

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_memorize_banks_energy",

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

		local function popWord()
			for index, letter in { "C", "A", "T" } do
				local block = fixture.block(duel, letter, "red", Vector3.new(15, 8, index * 4))
				check(brain:pop(body, block), "pop refused: " .. letter)
			end
		end

		popWord()
		check(brain:memorize(false), "memorize refused")
		local banked = brain:mana().red
		check(banked > 0, "no energy banked")
		check(ledger.snapshot(id).heldCount == 0, "tiles still held")

		-- The consume limiter allows a burst of three.
		task.wait(REFILL_SEC)
		popWord()
		check(not brain:memorize(true), "a spoiled word was accepted")
		check(brain:mana().red == banked, "a spoiled word changed the energy")
		check(ledger.snapshot(id).heldCount == 0, "spoiled tiles still held")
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

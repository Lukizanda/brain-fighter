--!strict

----------------------------------------------------------------------
-- bot_cast_prices_and_damages_player — a cast is paid for and lands
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ENERGY = 30
local FLIGHT_SEC = 3
local ARENA = "BT_cast_prices_and_damages_"

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_cast_prices_and_damages_player",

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
		local humanoid = (player.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
		local cost = (SpellRegistry.getSpell("red", 1) :: any).cost

		ledger.devSetCeiling(id, "red", 0)
		local healthBefore = humanoid.Health
		check(not brain:cast(body, "red", 1, os.clock()), "cast with no energy was accepted")
		task.wait(FLIGHT_SEC)
		check(humanoid.Health == healthBefore, "an unaffordable cast did damage")

		ledger.devSetCeiling(id, "red", ENERGY)
		check(brain:cast(body, "red", 1, os.clock()), "cast refused")
		check(brain:mana().red == ENERGY - cost, "the cast was not priced")
		check(fixture.waitUntil(function()
			return humanoid.Health < healthBefore
		end, FLIGHT_SEC), "the shot did no damage")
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

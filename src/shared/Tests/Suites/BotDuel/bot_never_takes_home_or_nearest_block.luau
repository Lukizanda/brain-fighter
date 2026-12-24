--!strict

----------------------------------------------------------------------
-- bot_never_takes_home_or_nearest_block — the human's letters are theirs
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ServerScriptService = game:GetService("ServerScriptService")
local brainFixture = require(ReplicatedStorage.Shared.Tests.Helpers.botBrainFixture)
local fixture = require(ReplicatedStorage.Shared.Tests.Helpers.botDuelFixture)

local ARENA = "BT_never_takes_home_or_near"

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_never_takes_home_or_nearest_block",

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

		local BotSenses = require(ServerScriptService.Server.BotDuel.BotSenses) :: any
		local frame = CFrame.new(fixture.ORIGIN)
		local eye = fixture.ORIGIN + Vector3.new(25, 10, 0)
		local human = fixture.ORIGIN + Vector3.new(-10, 4, 0)
		local north = fixture.block(duel, "A", "red", Vector3.new(-36, 12, 31))
		local south = fixture.block(duel, "B", "red", Vector3.new(-36, 12, -31))
		local nearest = fixture.block(duel, "C", "red", Vector3.new(-8, 6, 0))
		local free = fixture.block(duel, "D", "red", Vector3.new(10, 8, 0))

		local seen: { [Model]: boolean } = {}
		for _, entry in BotSenses.visibleBlocks(body.model, eye, ARENA, frame, human) do
			seen[entry.model] = true
		end
		check(seen[free], "a free block was missed")
		check(not seen[north] and not seen[south], "a home zone block was offered")
		check(not seen[nearest], "the block nearest the human was offered")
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

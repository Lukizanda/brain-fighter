--!strict

----------------------------------------------------------------------
-- bot_visibility_ignores_occluded_blocks — cover hides a letter from it
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ServerScriptService = game:GetService("ServerScriptService")
local brainFixture = require(ReplicatedStorage.Shared.Tests.Helpers.botBrainFixture)
local fixture = require(ReplicatedStorage.Shared.Tests.Helpers.botDuelFixture)

local ARENA = "BT_visibility_ignores_occlu"

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_visibility_ignores_occluded_blocks",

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
		local eye = fixture.ORIGIN + Vector3.new(25, 6, 0)
		local human = fixture.ORIGIN + Vector3.new(-25, 4, 12)
		-- The human's nearest block, which is excluded for another reason.
		fixture.block(duel, "E", "blue", Vector3.new(-22, 6, 12))
		local open = fixture.block(duel, "A", "red", Vector3.new(5, 6, -10))
		local hidden = fixture.block(duel, "B", "red", Vector3.new(5, 6, 15))
		fixture.wall(duel, Vector3.new(2, 14, 8), Vector3.new(15, 7, 9))

		local seen: { [Model]: boolean } = {}
		for _, entry in BotSenses.visibleBlocks(body.model, eye, ARENA, frame, human) do
			seen[entry.model] = true
		end
		check(seen[open], "a block in plain sight was missed")
		check(not seen[hidden], "a block behind cover was seen")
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

--!strict

----------------------------------------------------------------------
-- bot_clears_unusable_letters — no word in sight must not last for ever
----------------------------------------------------------------------
-- With only consonants in view every search fails. After a few it pops one
-- letter to have it replaced, keeps none of it, and still leaves the block
-- nearest the human alone. Driven with a clock of the test's own.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local brainFixture = require(ReplicatedStorage.Shared.Tests.Helpers.botBrainFixture)
local fixture = require(ReplicatedStorage.Shared.Tests.Helpers.botDuelFixture)

local ARENA = "BT_clears"
local THINK_SEC = 60 -- longer than any search
local STEP_MARGIN_SEC = 0.1
-- The first is the human's: they stand on the west side.
local OFFSETS = { Vector3.new(-15, 10, 0), Vector3.new(15, 10, -10), Vector3.new(15, 10, 0), Vector3.new(15, 10, 10) }

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_clears_unusable_letters",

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

		local C = require(ServerScriptService.Server.BotDuel.BotDuelConstants) :: any
		local opened = brainFixture.open(ARENA, player)
		ctx.opened = opened
		local brain, body = opened.brain, opened.body
		local blocks: { Model } = {}
		for _, offset in OFFSETS do
			table.insert(blocks, fixture.block(opened.duel, "Q", "red", offset))
		end
		local function left(): number
			local count = 0
			for _, block in blocks do
				if block:IsDescendantOf(workspace) then
					count += 1
				end
			end
			return count
		end

		local now = os.clock()
		brain:tick(body, now)
		now += THINK_SEC
		for miss = 1, C.CLEAR_AFTER_MISSES do
			check(left() == #blocks, string.format("popped a letter after only %d misses", miss - 1))
			brain:tick(body, now)
			now += C.REPLAN_SEC + STEP_MARGIN_SEC
		end
		check(left() == #blocks - 1, string.format("%d of %d letters left, wanted one fewer", left(), #blocks))
		check(blocks[1]:IsDescendantOf(workspace), "took the human's letter")
		check(brain.state == "think", "state is " .. tostring(brain.state))
		check(brain._buffer:size() == 0, "kept the letter it threw away")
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

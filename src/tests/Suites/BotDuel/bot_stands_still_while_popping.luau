--!strict

----------------------------------------------------------------------
-- bot_stands_still_while_popping — it keeps its letters in sight
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local BotDuelTags = require(ReplicatedStorage.Shared.BotDuel.BotDuelTags)
local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ARENA = "BT_stands"
local WALK_SEC = 0.6
local STEP_SEC = 0.1
local HOLD_TICKS = 12
-- How far it may drift after being told to stop.
local DRIFT_STUDS = 2

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_stands_still_while_popping",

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
		local brain, body = opened.brain, opened.body
		local character = player.Character :: Model
		local human = character:FindFirstChild("HumanoidRootPart") :: BasePart
		local block = fixture.block(opened.duel, "A", "red", Vector3.new(15, 8, 0))

		-- Walking, as it would be on its way from a cast.
		local start = body.root.Position
		brain._movement:update(body, human.Position, { body.model, character }, os.clock())
		task.wait(WALK_SEC)
		check((body.root.Position - start).Magnitude > DRIFT_STUDS, "the bot never set off")

		brain.state = "pop"
		brain._queue = { { model = block, letter = "A" } }
		brain._nextTapAt = math.huge
		brain:tick(body, os.clock())
		task.wait(STEP_SEC)
		local held = body.root.Position
		for _ = 1, HOLD_TICKS do
			brain:tick(body, os.clock())
			task.wait(STEP_SEC)
		end
		check((body.root.Position - held).Magnitude <= DRIFT_STUDS, "walked while popping")
		check(body.model:GetAttribute(BotDuelTags.STATE_ATTRIBUTE) == "pop", "BotState does not say pop")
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

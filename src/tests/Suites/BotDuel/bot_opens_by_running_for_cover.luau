--!strict

----------------------------------------------------------------------
-- bot_opens_by_running_for_cover — the first seconds of a round
----------------------------------------------------------------------
-- In the open with a wall nearby, the bot has to be out of the human's sight
-- before it has thought of its first word.
----------------------------------------------------------------------

local ServerStorage = game:GetService("ServerStorage")

local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ARENA = "BT_opening"
local STEP_SEC = 0.1
local TIMEOUT_SEC = 6
-- Off to one side: the pads still see each other.
local WALL_SIZE = Vector3.new(4, 14, 36)
local WALL_OFFSET = Vector3.new(25, 7, 26)

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	startedInSight: boolean,
	hidden: boolean,
	stateWhenHidden: string?,
}

return {
	name = "bot_opens_by_running_for_cover",
	timeoutSec = 40,

	setup = function(ctx: Ctx)
		ctx.startedInSight = false
		ctx.hidden = false
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		if not player then
			return
		end
		local opened = brainFixture.open(ARENA, player)
		ctx.opened = opened
		local brain, body = opened.brain, opened.body
		fixture.wall(opened.duel, WALL_SIZE, WALL_OFFSET)
		task.wait()
		ctx.startedInSight = brain:_seesHuman(body)

		local deadline = os.clock() + TIMEOUT_SEC
		while os.clock() < deadline and not ctx.hidden do
			brain:tick(body, os.clock())
			if not brain:_seesHuman(body) then
				ctx.hidden = true
				ctx.stateWhenHidden = brain.state
			end
			task.wait(STEP_SEC)
		end
	end,

	teardown = function(ctx: Ctx)
		brainFixture.close(ctx.opened)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not ctx.player then
			return false, "no player on the server"
		end
		if not ctx.startedInSight then
			return false, "the bot did not start in sight, so this proves nothing"
		end
		if not ctx.hidden then
			return false, "never got out of the human's sight"
		end
		if ctx.stateWhenHidden ~= "think" then
			return false, "hid in state " .. tostring(ctx.stateWhenHidden)
		end
		return true, nil
	end,
}

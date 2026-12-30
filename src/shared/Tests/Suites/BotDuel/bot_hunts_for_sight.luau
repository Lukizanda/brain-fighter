--!strict

----------------------------------------------------------------------
-- bot_hunts_for_sight — a paid-for shot and a wall in the way
----------------------------------------------------------------------
-- The bot holds energy with cover between it and the human: it has to walk
-- to where it can see them, and cast from there.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local brainFixture = require(ReplicatedStorage.Shared.Tests.Helpers.botBrainFixture)
local fixture = require(ReplicatedStorage.Shared.Tests.Helpers.botDuelFixture)

local ARENA = "BT_hunts"
local ENERGY = 30
local STEP_SEC = 0.1
-- One think, the walk and a windup, with room.
local TIMEOUT_SEC = 35
local WALL_SIZE = Vector3.new(2, 14, 36)
local WALL_OFFSET = Vector3.new(0, 7, 0)

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	hunted: boolean,
	cast: boolean,
}

return {
	name = "bot_hunts_for_sight",
	-- The hunt, plus the fixture's waits for a rig and for protection to end.
	timeoutSec = TIMEOUT_SEC + 30,

	setup = function(ctx: Ctx)
		ctx.hunted = false
		ctx.cast = false
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		if not player then
			return
		end
		local opened = brainFixture.open(ARENA, player)
		ctx.opened = opened
		local brain, body = opened.brain, opened.body
		local id = opened.duel.combatant.UserId
		local ledger = brainFixture.energy()

		fixture.wall(opened.duel, WALL_SIZE, WALL_OFFSET)
		brainFixture.waitUnprotected(player)
		ledger.devSetCeiling(id, "red", ENERGY)

		local deadline = os.clock() + TIMEOUT_SEC
		while os.clock() < deadline and not ctx.cast do
			brain:tick(body, os.clock())
			ctx.hunted = ctx.hunted or brain.state == "hunt"
			ctx.cast = brain:mana().red < ENERGY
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
		if not ctx.hunted then
			return false, "never went looking for sight"
		end
		if not ctx.cast then
			return false, "never cast from a vantage"
		end
		return true, nil
	end,
}

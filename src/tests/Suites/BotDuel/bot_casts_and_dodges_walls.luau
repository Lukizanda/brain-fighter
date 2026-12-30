--!strict

----------------------------------------------------------------------
-- bot_casts_and_dodges_walls — the bot and the Charging Wall
----------------------------------------------------------------------
-- It raises one only with a Mend's worth of green to spare and not twice
-- inside its gap. A real wall from the human hits a bot whose brain is not
-- running, and misses one that notices it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)

local ARENA = "BT_walls"
local START = 1000
local MARGIN_SEC = 0.5
local WALL_TIER = 2
-- Stand, shake and the longest travel, and slack.
local WALL_LIFE_SEC = 5
local TICK_SEC = 0.1

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_casts_and_dodges_walls",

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
		local CastPipeline = require(ServerScriptService.Server.SpellCast.CastPipeline) :: any
		local opened = brainFixture.open(ARENA, player)
		ctx.opened = opened
		local brain, body = opened.brain, opened.body
		local botId = opened.duel.combatant.UserId
		local energy = brainFixture.energy()

		-- Casting it.
		local realReaches, realCast = brain._reaches, brain._castThrough
		brain._reaches = function()
			return true
		end
		brain._castThrough = function()
			return true
		end
		energy.devSetCeiling(botId, "green", C.WALL_MIN_GREEN - 1)
		check(brain:choose(body, START) == nil, "raised a wall with nothing kept for a Mend")
		energy.devSetCeiling(botId, "green", C.WALL_MIN_GREEN)
		local choice = brain:choose(body, START)
		check(choice and choice.color == "green" and choice.tier == WALL_TIER, "did not choose its wall")
		check(brain:choose(body, START, true) == nil, "would wait or go hunting for a wall")
		check(brain:cast(body, "green", WALL_TIER, START), "its wall was refused")
		check(brain:choose(body, START + C.WALL_INTERVAL_SEC - MARGIN_SEC) == nil, "a second wall inside the gap")
		check(brain:choose(body, START + C.WALL_INTERVAL_SEC + MARGIN_SEC) ~= nil, "no wall after the gap")
		brain._reaches, brain._castThrough = realReaches, realCast
		-- Nothing to spend, so it only thinks and moves below.
		energy.devSetCeiling(botId, "green", 0)

		-- Facing one.
		brainFixture.waitUnprotected(player)
		local character = player.Character
		if not character then
			check(false, "no character")
			return
		end
		local cost = SpellRegistry.getSpell("green", WALL_TIER).cost
		local function humanCasts()
			energy.devSetCeiling(player.UserId, "green", cost)
			local ok, reason = CastPipeline.cast(player.UserId, character, "green", WALL_TIER, nil, nil)
			check(ok, "the human's wall was refused: " .. tostring(reason))
		end

		local before = body.humanoid.Health
		humanCasts()
		task.wait(WALL_LIFE_SEC)
		check(body.humanoid.Health < before, "a wall missed a bot that stood still")

		brain._persona = setmetatable({ reactChance = 1 }, { __index = brain._persona })
		before = body.humanoid.Health
		local stoodAt = body.root.Position
		humanCasts()
		local startedAt = os.clock()
		while os.clock() - startedAt < WALL_LIFE_SEC do
			brain:tick(body, os.clock())
			task.wait(TICK_SEC)
		end
		check(body.humanoid.Health == before, string.format("it noticed the wall and was hit all the same (moved %.1f)",
			(body.root.Position - stoodAt).Magnitude))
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

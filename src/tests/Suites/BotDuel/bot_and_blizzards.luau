--!strict

----------------------------------------------------------------------
-- bot_and_blizzards — the bot and the storm
----------------------------------------------------------------------
-- It casts one only when the human is out of sight and it is paid for. A real
-- one from the human runs its course on a bot whose brain is not running; a
-- running brain walks out.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local Storm = require(ReplicatedStorage.Shared.Skills.Storm)
local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)

local ARENA = "BT_blizzards"
local START = 1000
local TIER = 3
-- The storm and the slow after it, and slack.
local STORM_OVER_SEC = 6
local OUT_BY_SEC = 3.5
local TICK_SEC = 0.1
-- Of what standing still costs.
local MOST_TAKEN_SHARE = 0.7

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_and_blizzards",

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
		local CastPipeline = require(ServerScriptService.Server.SpellCast.CastPipeline) :: any
		local opened = brainFixture.open(ARENA, player)
		ctx.opened = opened
		local brain, body = opened.brain, opened.body
		local botId = opened.duel.combatant.UserId
		local energy = brainFixture.energy()
		local cost = SpellRegistry.getSpell("blue", TIER).cost

		-- Casting it. Nothing that needs a line reaches.
		local realReaches, realSees = brain._reaches, brain._seesHuman
		brain._reaches = function(_self: any, spec: any)
			return spec.skill.delivery == "storm"
		end
		brain._seesHuman = function()
			return false
		end
		energy.devSetCeiling(botId, "blue", cost - 1)
		check(brain:choose(body, START) == nil, "chose a storm it cannot pay for")
		energy.devSetCeiling(botId, "blue", cost)
		local choice = brain:choose(body, START)
		check(choice and choice.color == "blue" and choice.tier == TIER, "no storm at a human in hiding")
		brain._seesHuman = function()
			return true
		end
		check(brain:choose(body, START) == nil, "a storm at a human in plain sight")
		brain._reaches, brain._seesHuman = realReaches, realSees
		-- Nothing to spend, so it only thinks and moves below.
		energy.devSetCeiling(botId, "blue", 0)

		-- Standing in one.
		brainFixture.waitUnprotected(player)
		local character = player.Character
		if not character then
			check(false, "no character")
			return
		end
		local function humanCasts()
			energy.devSetCeiling(player.UserId, "blue", cost)
			local ok, reason = CastPipeline.cast(player.UserId, character, "blue", TIER, body.model, nil)
			check(ok, "the human's storm was refused: " .. tostring(reason))
			check(Storm.threatTo(body.model, body.root.Position) ~= nil, "the bot is not told of the storm it is in")
			check(Storm.threatTo(character, body.root.Position) == nil, "a storm threatens its own caster")
		end

		local before = body.humanoid.Health
		humanCasts()
		task.wait(STORM_OVER_SEC)
		local standing = before - body.humanoid.Health
		check(standing > 0, "a storm missed a bot that stood in it")

		before = body.humanoid.Health
		humanCasts()
		local startedAt = os.clock()
		while os.clock() - startedAt < OUT_BY_SEC do
			brain:tick(body, os.clock())
			task.wait(TICK_SEC)
		end
		check(Storm.threatTo(body.model, body.root.Position) == nil, "it is still in the storm")
		local taken = before - body.humanoid.Health
		check(taken < standing * MOST_TAKEN_SHARE, string.format("walking out cost %.1f, standing %.1f", taken, standing))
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

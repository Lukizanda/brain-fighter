--!strict

----------------------------------------------------------------------
-- bot_duel_ids_are_unique — each session's bot has its own id
----------------------------------------------------------------------
-- A bot's `UserId` keys server-wide state (pop rate limit, energy ledger,
-- collect stream), so two live bot-duel sessions must not share one, and a
-- session created after another is destroyed must not inherit its id.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local PvPBotDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPBotDuel)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local FIRST_ARENA = "BotDuelTestIdA"
local SECOND_ARENA = "BotDuelTestIdB"

type Ctx = {
	botIds: { number },
}

return {
	name = "bot_duel_ids_are_unique",

	run = function(ctx: Ctx)
		ctx.botIds = {}
		local function open(arenaId: string)
			local opponent = SessionRegistry.create(arenaId, PvPBotDuel):getOpponent()
			if opponent then
				table.insert(ctx.botIds, opponent.UserId)
			end
		end

		open(FIRST_ARENA)
		open(SECOND_ARENA)
		SessionRegistry.destroy(FIRST_ARENA)
		open(FIRST_ARENA)
	end,

	teardown = function(_ctx: Ctx)
		SessionRegistry.destroy(FIRST_ARENA)
		SessionRegistry.destroy(SECOND_ARENA)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.botIds ~= 3 then
			return false, string.format("expected 3 opponents, got %d", #ctx.botIds)
		end
		local seen: { [number]: boolean } = {}
		for _, userId in ctx.botIds do
			if userId >= 0 or seen[userId] then
				return false, string.format("bot ids are not distinct negatives: %d, %d, %d",
					ctx.botIds[1], ctx.botIds[2], ctx.botIds[3])
			end
			seen[userId] = true
		end
		return true, nil
	end,
}

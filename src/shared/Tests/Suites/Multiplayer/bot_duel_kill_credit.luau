--!strict

----------------------------------------------------------------------
-- bot_duel_kill_credit — GameModeService routes kills to and from the bot
----------------------------------------------------------------------
-- A stub rig stands in for the bot's body. `PlayerEliminated` is fired by
-- hand with the arguments `applyDamage` sends, so this pins down the
-- routing alone and nobody actually dies:
--
--   1. a lethal hit on the human carrying the rig as `sourceModel` → the
--      bot's kill;
--   2. a lethal hit on the rig by the human → the human's kill;
--   3. an environment death of each → a death, nobody's kill.
--
-- The harness player is transferred into the throwaway arena (kill routing
-- reads the registry) and sent back in teardown.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local DamageTypes = require(ReplicatedStorage.Shared.Health.DamageTypes)
local PvPBotDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPBotDuel)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local playerEliminatedEvent = ServerScriptService.Server.Health.Events.PlayerEliminated :: BindableEvent

local TEST_ARENA = "BotDuelTestCredit"
local TEST_CAUSE = "bot_duel_test"
-- BindableEvent delivery under deferred signal behaviour.
local SIGNAL_SETTLE_SEC = 0.1

type Row = { kills: number, deaths: number }
type Snapshot = { human: Row, bot: Row }

type Ctx = {
	player: Player?,
	creditSession: SessionRegistry.Session?,
	creditRig: Model?,
	creditSteps: { Snapshot },
}

local function copyRow(session: SessionRegistry.Session, key: any): Row
	local score = session:getScoreTracker():getScore(key)
	return { kills = score and score.kills or -1, deaths = score and score.deaths or -1 }
end

local function lethal(sourceModel: Model?)
	return {
		finalDamage = 1,
		absorbed = 0,
		wasLethal = true,
		modifiersApplied = {},
		cause = TEST_CAUSE,
		sourceModel = sourceModel,
	}
end

return {
	name = "bot_duel_kill_credit",

	setup = function(ctx: Ctx)
		ctx.creditSteps = {}

		local rig = Instance.new("Model")
		rig.Name = "BotDuelStubRig"
		local humanoid = Instance.new("Humanoid")
		humanoid.RequiresNeck = false
		humanoid.Parent = rig
		rig.Parent = workspace
		ctx.creditRig = rig

		ctx.creditSession = SessionRegistry.create(TEST_ARENA, PvPBotDuel)
	end,

	run = function(ctx: Ctx)
		local session = ctx.creditSession
		local player = ctx.player
		local rig = ctx.creditRig
		if not session or not player or not rig then
			return
		end
		local opponent = session:getOpponent()
		if not opponent then
			return
		end
		opponent.Character = rig

		SessionRegistry.transferPlayer(player, TEST_ARENA)
		local character = player.Character or player.CharacterAdded:Wait()
		local humanHumanoid = character:FindFirstChildOfClass("Humanoid")
		local rigHumanoid = rig:FindFirstChildOfClass("Humanoid")
		if not humanHumanoid or not rigHumanoid then
			return
		end

		local function eliminate(source: Player?, target: Humanoid, result: DamageTypes.DamageResult)
			playerEliminatedEvent:Fire(source, target, result)
			task.wait(SIGNAL_SETTLE_SEC)
			table.insert(ctx.creditSteps, {
				human = copyRow(session, player),
				bot = copyRow(session, opponent),
			})
		end

		eliminate(nil, humanHumanoid, lethal(rig))
		eliminate(player, rigHumanoid, lethal(nil))
		eliminate(nil, humanHumanoid, lethal(nil))
		eliminate(nil, rigHumanoid, lethal(nil))
	end,

	teardown = function(ctx: Ctx)
		if ctx.player then
			SessionRegistry.transferPlayer(ctx.player, Arena.LOBBY_ID)
		end
		SessionRegistry.destroy(TEST_ARENA)
		if ctx.creditRig then
			ctx.creditRig:Destroy()
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not ctx.player then
			return false, "no player on the server — nothing to credit"
		end
		if #ctx.creditSteps ~= 4 then
			return false, string.format("ran %d of 4 kill steps", #ctx.creditSteps)
		end

		-- { label, human kills, human deaths, bot kills, bot deaths }, cumulative.
		local expected = {
			{ "bot kills the human", 0, 1, 1, 0 },
			{ "human kills the bot", 1, 1, 1, 1 },
			{ "environment death of the human", 1, 2, 1, 1 },
			{ "environment death of the bot", 1, 2, 1, 2 },
		}
		for index, want in expected do
			local got = ctx.creditSteps[index]
			if got.human.kills ~= want[2] or got.human.deaths ~= want[3]
				or got.bot.kills ~= want[4] or got.bot.deaths ~= want[5]
			then
				return false, string.format("%s: human %d/%d, bot %d/%d (kills/deaths); expected %d/%d and %d/%d",
					want[1] :: string, got.human.kills, got.human.deaths, got.bot.kills, got.bot.deaths,
					want[2] :: number, want[3] :: number, want[4] :: number, want[5] :: number)
			end
		end
		return true, nil
	end,
}

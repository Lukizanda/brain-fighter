--!strict

----------------------------------------------------------------------
-- bot_destroy_leaves_nothing — every removal path cleans up
----------------------------------------------------------------------
-- For each way a duel can end: the rig is killed first, so a respawn is
-- pending, and left charging. After the removal there is no rig, no
-- `Character`, no charge attribute, and the pending respawn never fires.
-- `BindToClose` is not covered: a test cannot close the server.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BotDuelTags = require(ReplicatedStorage.Shared.BotDuel.BotDuelTags)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ARENA_PREFIX = "BotDuelTestGone"
local SIGNAL_SETTLE_SEC = 0.2
-- Past the respawn delay and a watchdog tick.
local AFTER_REMOVAL_SEC = fixture.RESPAWN_SEC + 1.5

type Ctx = {
	player: Player?,
	duel: fixture.Duel?,
	problems: { string },
}

local function rigsIn(arenaId: string): number
	local count = 0
	for _, rig in CollectionService:GetTagged(BotDuelTags.RIG_TAG) do
		if rig:IsDescendantOf(workspace) and Arena.idOf(rig) == arenaId then
			count += 1
		end
	end
	return count
end

local paths: { { name: string, remove: (duel: fixture.Duel) -> () } } = {
	{
		name = "RoundEnded",
		remove = function(duel)
			local event = ServerScriptService.Server.GameMode.Events.RoundEnded :: BindableEvent
			event:Fire(nil, nil, duel.arenaId, GameModeConstants.RoundOutcome.Abandoned)
		end,
	},
	{
		name = "arena closing",
		remove = function(duel)
			local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle) :: any
			ArenaLifecycle.closing(duel.arenaId)
		end,
	},
	{
		name = "session disabled",
		remove = function(duel)
			duel.session:disable()
		end,
	},
	{
		name = "human left",
		remove = function(duel)
			local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry) :: any
			SessionRegistry.transferPlayer(duel.human, Arena.LOBBY_ID)
		end,
	},
	{
		name = "session destroyed",
		remove = function(duel)
			local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry) :: any
			SessionRegistry.destroy(duel.arenaId)
		end,
	},
}

return {
	name = "bot_destroy_leaves_nothing",

	setup = function(ctx: Ctx)
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		if not player then
			return
		end
		for index, path in paths do
			local function check(condition: any, message: string)
				if not condition then
					table.insert(ctx.problems, path.name .. ": " .. message)
				end
			end

			local duel = fixture.open(ARENA_PREFIX .. index, player)
			ctx.duel = duel
			local combatant = duel.combatant
			local rig: Model = combatant.Character
			if not rig then
				check(false, "no rig to remove")
			else
				(rig:FindFirstChildOfClass("Humanoid") :: Humanoid).Health = 0
				task.wait(SIGNAL_SETTLE_SEC)
				rig:SetAttribute(SkillConstants.CHARGE_COLOR_ATTR, "red")
				rig:SetAttribute(SkillConstants.CHARGE_TIER_ATTR, 1)

				path.remove(duel)
				task.wait(AFTER_REMOVAL_SEC)

				check(rig.Parent == nil, "rig left behind")
				check(rigsIn(duel.arenaId) == 0, "a rig came back")
				check(combatant.Character == nil, "Character still set")
				check(rig:GetAttribute(SkillConstants.CHARGE_COLOR_ATTR) == nil
					and rig:GetAttribute(SkillConstants.CHARGE_TIER_ATTR) == nil, "charge attributes left")
			end
			fixture.close(duel)
			ctx.duel = nil
		end
	end,

	teardown = function(ctx: Ctx)
		fixture.close(ctx.duel)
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

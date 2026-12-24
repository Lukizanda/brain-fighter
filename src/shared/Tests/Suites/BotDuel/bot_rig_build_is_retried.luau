--!strict

----------------------------------------------------------------------
-- bot_rig_build_is_retried — one failed rig build does not lose the bot
----------------------------------------------------------------------
-- The template is dropped and its builder made to fail once; the round
-- starts without a rig and the service's watchdog builds it again.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local fixture = require(ReplicatedStorage.Shared.Tests.Helpers.botDuelFixture)

local ARENA = "BotDuelTestRetry"

type Ctx = {
	player: Player?,
	duel: fixture.Duel?,
	failures: number,
}

local function botRig(): any
	return require(ServerScriptService.Server.BotDuel.BotRig)
end

return {
	name = "bot_rig_build_is_retried",

	setup = function(ctx: Ctx)
		ctx.failures = 0
		local BotRig = botRig()
		BotRig.destroyTemplate()
		BotRig.setBuilder(function()
			ctx.failures += 1
			BotRig.setBuilder(nil)
			error("injected rig build failure")
		end)
	end,

	run = function(ctx: Ctx)
		if ctx.player then
			ctx.duel = fixture.open(ARENA, ctx.player)
		end
	end,

	teardown = function(ctx: Ctx)
		botRig().setBuilder(nil)
		fixture.close(ctx.duel)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not ctx.duel then
			return false, "no player on the server"
		end
		if ctx.failures ~= 1 then
			return false, "the injected builder did not run"
		end
		-- Held from before teardown: the duel is still open here.
		if not ctx.duel.combatant.Character then
			return false, "no rig after a failed first build"
		end
		return true, nil
	end,
}

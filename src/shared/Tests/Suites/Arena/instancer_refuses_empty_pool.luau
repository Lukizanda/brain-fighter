--!strict

----------------------------------------------------------------------
-- instancer_refuses_empty_pool — a pool that holds no blocks
----------------------------------------------------------------------
-- An arena whose pool exists but placed nothing does not open. The pool is
-- emptied by a second `opened` listener, which runs after the service's.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local arenaTemplateFixture = require(ReplicatedStorage.Shared.Tests.Helpers.arenaTemplateFixture)
local oneSeatMode = require(ReplicatedStorage.Shared.Tests.Helpers.oneSeatMode)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle)
local BlockPoolRegistry = require(ServerScriptService.Server.BlockSpawner.BlockPoolRegistry)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

return {
	name = "instancer_refuses_empty_pool",

	setup = function(ctx: any)
		ctx.template = arenaTemplateFixture.build()
		ctx.stop = ArenaLifecycle.onOpened(function(arenaId: string)
			ctx.seenId = arenaId
			local pool = BlockPoolRegistry.poolFor(arenaId)
			if pool then
				ctx.emptied = true
				pool:destroy()
			end
		end)
	end,

	run = function(ctx: any)
		if ctx.player then
			ctx.arenaId = ArenaInstancer.open(oneSeatMode, ctx.player, ctx.template)
		end
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.emptied then
			return false, "no player on the server, or there was no pool to empty"
		end
		if ctx.arenaId ~= nil then
			return false, "an arena with no letters opened as " .. ctx.arenaId
		end
		if SessionRegistry.forArena(ctx.seenId) or ArenaInstancer.arenaOf(ctx.player) then
			return false, "the refused arena was not torn down"
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		ctx.stop()
		if ctx.seenId then
			ArenaInstancer.close(ctx.seenId, "test teardown")
		end
		if ctx.template then
			ctx.template:Destroy()
		end
	end,
}

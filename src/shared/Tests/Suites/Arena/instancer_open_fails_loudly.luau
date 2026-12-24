--!strict

----------------------------------------------------------------------
-- instancer_open_fails_loudly — a listener that fails during open
----------------------------------------------------------------------
-- When an `opened` listener errors, `open` returns no id and a reason, and the
-- arena is torn down again: no session, no pool, no arena for the player.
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
	name = "instancer_open_fails_loudly",

	setup = function(ctx: any)
		ctx.template = arenaTemplateFixture.build()
		ctx.stop = ArenaLifecycle.onOpened(function(arenaId: string)
			ctx.seenId = arenaId
			error("deliberate failure from instancer_open_fails_loudly")
		end)
	end,

	run = function(ctx: any)
		if not ctx.player then
			return
		end
		ctx.ran = true
		ctx.arenaId, ctx.reason = ArenaInstancer.open(oneSeatMode, ctx.player, ctx.template)
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.ran or not ctx.seenId then
			return false, "no player on the server, or open never got to the listeners"
		end
		if ctx.arenaId ~= nil or ctx.reason == nil then
			return false, string.format("open returned %s, %s", tostring(ctx.arenaId), tostring(ctx.reason))
		end
		if SessionRegistry.forArena(ctx.seenId) or BlockPoolRegistry.poolFor(ctx.seenId) then
			return false, "the failed arena left a session or a pool"
		end
		if ArenaInstancer.arenaOf(ctx.player) then
			return false, "the player still holds an arena"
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

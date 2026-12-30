--!strict

----------------------------------------------------------------------
-- close_is_idempotent — ArenaInstancer.close
----------------------------------------------------------------------
-- A close from inside a closing listener (while the arena is still being torn
-- down), a second close and a close of an id that never existed all do
-- nothing; the closing listeners hear about the arena once.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local GameModes = require(ReplicatedStorage.Shared.GameMode.Modes)
local arenaTemplateFixture = require(ServerStorage.Tests.Helpers.arenaTemplateFixture)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle)

return {
	name = "close_is_idempotent",

	setup = function(ctx: any)
		ctx.template = arenaTemplateFixture.build()
		ctx.heard = {}
		ctx.stop = ArenaLifecycle.onClosing(function(arenaId: string)
			table.insert(ctx.heard, arenaId)
			-- Once only, so a missing guard fails the test instead of recursing.
			if #ctx.heard == 1 then
				ctx.reentrant = ArenaInstancer.close(arenaId, "test, during teardown")
			end
		end)
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		local mode = GameModes.find(arenaTemplateFixture.MODE_KEY)
		if not player or not mode then
			return
		end
		local arenaId = ArenaInstancer.open(mode, player, ctx.template)
		if not arenaId then
			return
		end
		ctx.arenaId = arenaId
		ctx.first = ArenaInstancer.close(arenaId, "test")
		ctx.second = ArenaInstancer.close(arenaId, "test again")
		ctx.unknown = ArenaInstancer.close("NeverOpened-1", "test")
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.arenaId then
			return false, "no player on the server, or open refused (see the log)"
		end
		if ctx.reentrant ~= false then
			return false, "a close during teardown closed the arena again"
		end
		if ctx.first ~= true or ctx.second ~= false or ctx.unknown ~= false then
			return false, string.format("close returned %s, %s and %s for an unknown id",
				tostring(ctx.first), tostring(ctx.second), tostring(ctx.unknown))
		end
		if #ctx.heard ~= 1 then
			return false, string.format("closing listeners ran %d times", #ctx.heard)
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		ctx.stop()
		if ctx.arenaId then
			ArenaInstancer.close(ctx.arenaId, "test teardown")
		end
		if ctx.template then
			ctx.template:Destroy()
		end
	end,
}

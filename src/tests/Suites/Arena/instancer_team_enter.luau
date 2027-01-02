--!strict

----------------------------------------------------------------------
-- instancer_team_enter — several players for one arena
----------------------------------------------------------------------
-- An arena prepared for nobody in particular takes a team: whoever can go is
-- moved in, whoever left meanwhile is reported, and afterwards the arena is no
-- longer held against anybody. The one that left is a stand-in with no Parent.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local arenaTemplateFixture = require(ServerStorage.Tests.Helpers.arenaTemplateFixture)
local oneSeatMode = require(ServerStorage.Tests.Helpers.oneSeatMode)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

return {
	name = "instancer_team_enter",

	setup = function(ctx: any)
		ctx.template = arenaTemplateFixture.build()
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		if not player then
			return
		end
		local gone = ({ Name = "Gone" } :: any) :: Player
		local arenaId = ArenaInstancer.prepare(oneSeatMode, nil, ctx.template)
		if not arenaId then
			return
		end
		ctx.arenaId = arenaId
		ctx.named = ArenaInstancer.setPlayers(arenaId, { gone, player })
		ctx.heldBefore = ArenaInstancer.arenaOf(player)
		ctx.entered, ctx.reason, ctx.leftBehind = ArenaInstancer.enter(arenaId, function() end)
		ctx.isGone = ctx.leftBehind[1] == gone and #ctx.leftBehind == 1
		ctx.at = player:GetAttribute(Arena.ID_ATTRIBUTE)
		ctx.heldAfter = ArenaInstancer.arenaOf(player)
		ctx.renamed = ArenaInstancer.setPlayers(arenaId, { player })
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.arenaId then
			return false, "no player on the server, or prepare refused (see the log)"
		end
		if not ctx.named or ctx.heldBefore ~= ctx.arenaId then
			return false, "the team was not given the arena"
		end
		if not ctx.entered or ctx.at ~= ctx.arenaId then
			return false, string.format("the player did not enter: %s, now in %s", tostring(ctx.reason), tostring(ctx.at))
		end
		if not ctx.isGone then
			return false, "the one who left was not reported alone"
		end
		if ctx.heldAfter ~= nil or ctx.renamed then
			return false, "a running team fight is still somebody's own arena"
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.player then
			SessionRegistry.transferPlayer(ctx.player, Arena.LOBBY_ID)
		end
		if ctx.arenaId then
			ArenaInstancer.close(ctx.arenaId, "test teardown")
		end
		if ctx.template then
			ctx.template:Destroy()
		end
	end,
}

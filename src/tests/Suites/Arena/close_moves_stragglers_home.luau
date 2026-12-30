--!strict

----------------------------------------------------------------------
-- close_moves_stragglers_home — closing an arena somebody is still in
----------------------------------------------------------------------
-- With the harness player mapped into the arena's session, `close` leaves
-- them in the Lobby session with their attributes set, not unmapped.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameModes = require(ReplicatedStorage.Shared.GameMode.Modes)
local arenaTemplateFixture = require(ServerStorage.Tests.Helpers.arenaTemplateFixture)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

return {
	name = "close_moves_stragglers_home",

	setup = function(ctx: any)
		ctx.template = arenaTemplateFixture.build()
		local session = ctx.player and SessionRegistry.forPlayer(ctx.player)
		ctx.homeId = session and session:getArenaId()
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
		ctx.entered = SessionRegistry.transferPlayer(player, arenaId)
		ArenaInstancer.close(arenaId, "test")
		local session = SessionRegistry.forPlayer(player)
		ctx.sessionId = session and session:getArenaId()
		ctx.arenaAttr = player:GetAttribute(Arena.ID_ATTRIBUTE)
		ctx.stateAttr = player:GetAttribute(Arena.STATE_ATTRIBUTE)
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.entered then
			return false, "no player on the server, open refused, or the transfer in failed"
		end
		if ctx.sessionId ~= Arena.LOBBY_ID or ctx.arenaAttr ~= Arena.LOBBY_ID then
			return false, string.format("after close: session %s, ArenaId %s",
				tostring(ctx.sessionId), tostring(ctx.arenaAttr))
		end
		if ctx.stateAttr ~= Arena.PlayerState.InLobby then
			return false, "PlayerState after close is " .. tostring(ctx.stateAttr)
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.arenaId then
			ArenaInstancer.close(ctx.arenaId, "test teardown")
		end
		local player: Player? = ctx.player
		if player and ctx.homeId then
			SessionRegistry.transferPlayer(player, ctx.homeId)
		end
		if ctx.template then
			ctx.template:Destroy()
		end
	end,
}

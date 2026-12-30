--!strict

----------------------------------------------------------------------
-- instancer_enter_then_sweep — the portal path after the portal
----------------------------------------------------------------------
-- `open` then `enter` puts the player in the arena (state Open); the sweep
-- leaves it alone while occupied; once they are home it waits out the grace
-- (the round is still Active) and then closes it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local arenaTemplateFixture = require(ServerStorage.Tests.Helpers.arenaTemplateFixture)
local oneSeatMode = require(ServerStorage.Tests.Helpers.oneSeatMode)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local ArenaInstancerConstants = require(ServerScriptService.Server.Arena.ArenaInstancerConstants)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local ROUND_TIMEOUT_SEC = 3

return {
	name = "instancer_enter_then_sweep",

	setup = function(ctx: any)
		ctx.template = arenaTemplateFixture.build()
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		if not player then
			return
		end
		local arenaId = ArenaInstancer.open(oneSeatMode, player, ctx.template)
		if not arenaId then
			return
		end
		ctx.arenaId = arenaId
		ctx.entered, ctx.reason = ArenaInstancer.enter(arenaId)
		ctx.state = ArenaInstancer.stateOf(arenaId)
		ctx.arenaAttr = player:GetAttribute(Arena.ID_ATTRIBUTE)

		local session = SessionRegistry.forArena(arenaId)
		local deadline = os.clock() + ROUND_TIMEOUT_SEC
		while session and not session:isActive() and os.clock() < deadline do
			task.wait()
		end
		ctx.active = session ~= nil and session:isActive()

		ArenaInstancer.sweep(os.clock())
		ctx.keptOccupied = ArenaInstancer.stateOf(arenaId) == "Open"

		SessionRegistry.transferPlayer(player, Arena.LOBBY_ID)
		local emptiedAt = os.clock()
		ArenaInstancer.sweep(emptiedAt)
		ctx.keptInGrace = ArenaInstancer.stateOf(arenaId) == "Open"
		ArenaInstancer.sweep(emptiedAt + ArenaInstancerConstants.CLOSE_GRACE_SEC)
		ctx.closed = ArenaInstancer.stateOf(arenaId) == nil
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.arenaId then
			return false, "no player on the server, or open refused (see the log)"
		end
		if not ctx.entered or ctx.state ~= "Open" or ctx.arenaAttr ~= ctx.arenaId then
			return false, string.format("entered=%s (%s) state=%s ArenaId=%s",
				tostring(ctx.entered), tostring(ctx.reason), tostring(ctx.state), tostring(ctx.arenaAttr))
		end
		if not ctx.active then
			return false, "the one-seat round never started"
		end
		if not ctx.keptOccupied or not ctx.keptInGrace or not ctx.closed then
			return false, string.format("occupied kept=%s, in grace kept=%s, closed after=%s",
				tostring(ctx.keptOccupied), tostring(ctx.keptInGrace), tostring(ctx.closed))
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.arenaId then
			ArenaInstancer.close(ctx.arenaId, "test teardown")
		end
		if ctx.template then
			ctx.template:Destroy()
		end
	end,
}

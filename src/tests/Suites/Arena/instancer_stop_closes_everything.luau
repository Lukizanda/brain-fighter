--!strict

----------------------------------------------------------------------
-- instancer_stop_closes_everything — ArenaInstancer.stop
----------------------------------------------------------------------
-- `stop` ends the sweep and closes the live arena through the same teardown
-- as `close`: no session, no pool, no model, the cell quarantined. A second
-- `stop` is harmless, and `start` brings the sweep back.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local GameModes = require(ReplicatedStorage.Shared.GameMode.Modes)
local arenaTemplateFixture = require(ServerStorage.Tests.Helpers.arenaTemplateFixture)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local BlockPoolRegistry = require(ServerScriptService.Server.BlockSpawner.BlockPoolRegistry)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

return {
	name = "instancer_stop_closes_everything",

	setup = function(ctx: any)
		ctx.template = arenaTemplateFixture.build()
		-- LobbyService's sweep, put back in teardown.
		ctx.wasSweeping = ArenaInstancer.isSweeping()
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		local mode = GameModes.find(arenaTemplateFixture.MODE_KEY)
		if not player or not mode then
			return
		end
		ArenaInstancer.start()
		local arenaId = ArenaInstancer.open(mode, player, ctx.template)
		if not arenaId then
			return
		end
		ctx.arenaId = arenaId
		local model = ArenaInstancer.modelOf(arenaId) :: Model
		local cell = ArenaInstancer.cellOf(arenaId) :: number
		ctx.sweepingBefore = ArenaInstancer.isSweeping()

		ArenaInstancer.stop()
		ctx.sweepingAfter = ArenaInstancer.isSweeping()
		ctx.forgotten = ArenaInstancer.stateOf(arenaId) == nil and ArenaInstancer.arenaOf(player) == nil
		ctx.sessionAfter = SessionRegistry.forArena(arenaId) ~= nil
		ctx.poolAfter = BlockPoolRegistry.poolFor(arenaId) ~= nil
		ctx.modelAfter = model.Parent ~= nil
		ctx.cellAfter = ArenaInstancer.cellState(cell)

		ctx.secondStop = pcall(ArenaInstancer.stop)
		ArenaInstancer.start()
		ctx.restarted = ArenaInstancer.isSweeping()
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.arenaId then
			return false, "no player on the server, or open refused (see the log)"
		end
		if not ctx.sweepingBefore or ctx.sweepingAfter then
			return false, string.format("sweeping before=%s after=%s",
				tostring(ctx.sweepingBefore), tostring(ctx.sweepingAfter))
		end
		if not ctx.forgotten or ctx.sessionAfter or ctx.poolAfter or ctx.modelAfter then
			return false, string.format("forgotten=%s session=%s pool=%s model=%s", tostring(ctx.forgotten),
				tostring(ctx.sessionAfter), tostring(ctx.poolAfter), tostring(ctx.modelAfter))
		end
		if ctx.cellAfter ~= "Quarantined" then
			return false, "cell state " .. tostring(ctx.cellAfter)
		end
		if not ctx.secondStop or not ctx.restarted then
			return false, string.format("second stop ok=%s, restarted=%s",
				tostring(ctx.secondStop), tostring(ctx.restarted))
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.arenaId then
			ArenaInstancer.close(ctx.arenaId, "test teardown")
		end
		if ctx.wasSweeping then
			ArenaInstancer.start()
		else
			ArenaInstancer.stop()
		end
		if ctx.template then
			ctx.template:Destroy()
		end
	end,
}

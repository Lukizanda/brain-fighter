--!strict

----------------------------------------------------------------------
-- close_survives_a_failing_step — a teardown step that throws
----------------------------------------------------------------------
-- With SessionRegistry.destroy made to throw, `close` still destroys the
-- model, releases the cell and forgets the arena.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local arenaTemplateFixture = require(ReplicatedStorage.Shared.Tests.Helpers.arenaTemplateFixture)
local oneSeatMode = require(ReplicatedStorage.Shared.Tests.Helpers.oneSeatMode)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local realDestroy = SessionRegistry.destroy

return {
	name = "close_survives_a_failing_step",

	setup = function(ctx: any)
		ctx.template = arenaTemplateFixture.build()
	end,

	run = function(ctx: any)
		if not ctx.player then
			return
		end
		local arenaId = ArenaInstancer.open(oneSeatMode, ctx.player, ctx.template)
		if not arenaId then
			return
		end
		ctx.arenaId = arenaId
		local model = ArenaInstancer.modelOf(arenaId) :: Model
		local cell = ArenaInstancer.cellOf(arenaId) :: number

		SessionRegistry.destroy = function()
			error("deliberate failure from close_survives_a_failing_step")
		end
		ctx.returned, ctx.closed = pcall(ArenaInstancer.close, arenaId, "test")
		SessionRegistry.destroy = realDestroy

		ctx.forgotten = ArenaInstancer.stateOf(arenaId) == nil and ArenaInstancer.arenaOf(ctx.player) == nil
		ctx.modelGone = model.Parent == nil
		ctx.cellState = ArenaInstancer.cellState(cell)
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.arenaId then
			return false, "no player on the server, or open refused (see the log)"
		end
		if not ctx.returned or ctx.closed ~= true then
			return false, "close threw or reported failure: " .. tostring(ctx.closed)
		end
		if not ctx.forgotten or not ctx.modelGone or ctx.cellState ~= "Quarantined" then
			return false, string.format("forgotten=%s model gone=%s cell=%s",
				tostring(ctx.forgotten), tostring(ctx.modelGone), tostring(ctx.cellState))
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		SessionRegistry.destroy = realDestroy
		if ctx.arenaId then
			-- The session the failing step left behind.
			SessionRegistry.destroy(ctx.arenaId)
		end
		if ctx.template then
			ctx.template:Destroy()
		end
	end,
}

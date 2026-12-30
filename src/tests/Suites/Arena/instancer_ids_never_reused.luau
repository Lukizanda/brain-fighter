--!strict

----------------------------------------------------------------------
-- instancer_ids_never_reused — ArenaInstancer ids
----------------------------------------------------------------------
-- A second arena opened after the first closed gets a new id, and a second
-- open by a player who already holds an arena is refused.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local GameModes = require(ReplicatedStorage.Shared.GameMode.Modes)
local arenaTemplateFixture = require(ServerStorage.Tests.Helpers.arenaTemplateFixture)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)

return {
	name = "instancer_ids_never_reused",

	setup = function(ctx: any)
		ctx.template = arenaTemplateFixture.build()
		ctx.opened = {}
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		local mode = GameModes.find(arenaTemplateFixture.MODE_KEY)
		if not player or not mode then
			return
		end
		local first = ArenaInstancer.open(mode, player, ctx.template)
		table.insert(ctx.opened, first)
		ctx.first = first
		ctx.extra = ArenaInstancer.open(mode, player, ctx.template)
		table.insert(ctx.opened, ctx.extra)
		if first then
			ArenaInstancer.close(first, "test")
		end
		ctx.second = ArenaInstancer.open(mode, player, ctx.template)
		table.insert(ctx.opened, ctx.second)
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.first or not ctx.second then
			return false, "no player on the server, or open refused (see the log)"
		end
		if ctx.extra then
			return false, "a player holding an arena was given a second one"
		end
		if ctx.first == ctx.second then
			return false, "the id " .. ctx.first .. " was reused"
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		for _, arenaId in ctx.opened do
			ArenaInstancer.close(arenaId, "test teardown")
		end
		if ctx.template then
			ctx.template:Destroy()
		end
	end,
}

--!strict

----------------------------------------------------------------------
-- pool_opens_and_closes_at_runtime — BlockSpawnerService over ArenaLifecycle
----------------------------------------------------------------------
-- `opened` gives the live service a pool holding the quota; after `closing`
-- the arena has no blocks, no registered pool, and nothing spawns when a
-- refill that was pending at close would have fired.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameConfig = require(ReplicatedStorage.Shared.Core.GameConfig)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local arenaTemplateFixture = require(ServerStorage.Tests.Helpers.arenaTemplateFixture)
local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle)
local ArenaTemplate = require(ServerScriptService.Server.Arena.ArenaTemplate)
local BlockPoolRegistry = require(ServerScriptService.Server.BlockSpawner.BlockPoolRegistry)

local ARENA_ID = "RuntimePoolTest"
local FAR_AWAY = CFrame.new(0, 700, 0)

local function blocksOf(arenaId: string): { Instance }
	local blocks = {}
	for _, block in CollectionService:GetTagged(LetterBlocks.TAG) do
		if Arena.idOf(block) == arenaId then
			table.insert(blocks, block)
		end
	end
	return blocks
end

return {
	name = "pool_opens_and_closes_at_runtime",

	setup = function(ctx: any)
		local model: Model = arenaTemplateFixture.build()
		ArenaTemplate.stamp(model, ARENA_ID)
		model:PivotTo(FAR_AWAY)
		model.Parent = workspace
		ctx.model = model
	end,

	run = function(ctx: any)
		ArenaLifecycle.opened(ARENA_ID, ctx.model)
		ctx.opened = true
		ctx.blocksAfterOpen = #blocksOf(ARENA_ID)
		ctx.registered = BlockPoolRegistry.poolFor(ARENA_ID) ~= nil

		-- Leave a refill pending across the close.
		local first = blocksOf(ARENA_ID)[1]
		if first then
			first:Destroy()
		end
		task.wait()

		ArenaLifecycle.closing(ARENA_ID)
		ctx.opened = false
		ctx.blocksAfterClose = #blocksOf(ARENA_ID)
		ctx.registeredAfterClose = BlockPoolRegistry.poolFor(ARENA_ID) ~= nil
		task.wait(GameConfig.BLOCK_RESPAWN_DELAY * 2)
		ctx.blocksLater = #blocksOf(ARENA_ID)
	end,

	verify = function(ctx: any): (boolean, string?)
		if ctx.blocksAfterOpen ~= arenaTemplateFixture.QUOTA then
			return false, string.format("opened spawned %s blocks, expected %d",
				tostring(ctx.blocksAfterOpen), arenaTemplateFixture.QUOTA)
		end
		if not ctx.registered then
			return false, "the pool was not registered"
		end
		if ctx.blocksAfterClose ~= 0 then
			return false, string.format("%d blocks left after closing", ctx.blocksAfterClose)
		end
		if ctx.registeredAfterClose then
			return false, "the registry still returns a pool after closing"
		end
		if ctx.blocksLater ~= 0 then
			return false, string.format("%d blocks spawned after closing", ctx.blocksLater)
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.opened then
			ArenaLifecycle.closing(ARENA_ID)
		end
		if ctx.model then
			ctx.model:Destroy()
		end
	end,
}

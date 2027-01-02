--!strict

----------------------------------------------------------------------
-- runtime_arena_kits_and_fossils — word kits and fossil walls in an arena opened at runtime
----------------------------------------------------------------------
-- Through the game's own BlockSpawnerService and BreakableWallService, driven by
-- ArenaLifecycle as ArenaInstancer does: the fossil wall holds a letter once the
-- arena is open and frees it when broken; popping the key letters opens the
-- gate; after closing, no block of the arena is left and nothing listens.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BlockSpawner = require(ReplicatedStorage.Shared.BlockSpawner)
local BreakableWallConstants = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)
local FossilConstants = require(ReplicatedStorage.Shared.BlockSpawner.FossilConstants)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local arenaTemplateFixture = require(ServerStorage.Tests.Helpers.arenaTemplateFixture)
local breakableWallFixture = require(ServerStorage.Tests.Helpers.breakableWallFixture)
local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle)
local ArenaTemplate = require(ServerScriptService.Server.Arena.ArenaTemplate)
local BlockPoolRegistry = require(ServerScriptService.Server.BlockSpawner.BlockPoolRegistry)

local ARENA_ID = "RuntimeKitTest"
local GATE = "RuntimeGate"
local KEY_LENGTH = 3
local WALL_HEALTH = 2
local FAR_AWAY = CFrame.new(0, 900, 0)
local KIT_SIZE = Vector3.new(60, 12, 12)
local KIT_OFFSET = Vector3.new(0, 40, 0)
local State = BreakableWallConstants.State

local function blocks(): { Instance }
	local found = {}
	for _, block in CollectionService:GetTagged(LetterBlocks.TAG) do
		if Arena.idOf(block) == ARENA_ID then
			table.insert(found, block)
		end
	end
	return found
end

return {
	name = "runtime_arena_kits_and_fossils",

	setup = function(ctx: any)
		local model: Model = arenaTemplateFixture.build()
		local kit = Instance.new("Part")
		kit.Name = "Keys"
		kit.Anchored = true
		kit.CanCollide = false
		kit.Size = KIT_SIZE
		kit.Position = KIT_OFFSET
		kit:SetAttribute(Arena.ID_ATTRIBUTE, arenaTemplateFixture.SENTINEL)
		kit:SetAttribute(BlockSpawner.WORD_KIT_ATTRIBUTE, KEY_LENGTH)
		kit:SetAttribute(BlockSpawner.KIT_GATE_ATTRIBUTE, GATE)
		kit:SetAttribute(BlockSpawner.KIT_OPENS_GATE_ATTRIBUTE, true)
		CollectionService:AddTag(kit, arenaTemplateFixture.VOLUME_TAG)
		kit.Parent = model
		ArenaTemplate.stamp(model, ARENA_ID)
		model:PivotTo(FAR_AWAY)
		model.Parent = workspace
		ctx.model = model
		ctx.walls = breakableWallFixture.new(ARENA_ID)
	end,

	run = function(ctx: any)
		local walls = ctx.walls
		-- Like a clone's: in the world before the arena has a pool.
		local fossil = walls:wall("FossilWall", { maxHealth = WALL_HEALTH })
		fossil:SetAttribute(FossilConstants.TABLE_ATTRIBUTE, "Standard")
		local gate = walls:wall("GateWall", { maxHealth = WALL_HEALTH, gateId = GATE })
		walls:settle()

		ctx.opened = true
		ctx.openedOk = ArenaLifecycle.opened(ARENA_ID, ctx.model)
		ctx.fossilLetter = fossil:GetAttribute(FossilConstants.LETTER_ATTRIBUTE)

		local before = #blocks()
		walls:fireballs(fossil, walls:boss(), WALL_HEALTH)
		walls:settle()
		ctx.freed = #blocks() - before

		local keys = {}
		local pool = BlockPoolRegistry.poolFor(ARENA_ID) :: any
		for _, block in pool:getActiveBlocks() do
			if math.abs(block:GetPivot().Position.Y - (FAR_AWAY.Position + KIT_OFFSET).Y) < KIT_SIZE.Y then
				table.insert(keys, block)
			end
		end
		ctx.keyCount = #keys
		for _, key in keys do
			key:Destroy()
		end
		walls:settle()
		ctx.gateState = walls:stateOf(gate)

		ArenaLifecycle.closing(ARENA_ID)
		ctx.opened = false
		ctx.left = #blocks()
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.openedOk then
			return false, "an opened listener failed"
		end
		if type(ctx.fossilLetter) ~= "string" then
			return false, "the fossil wall holds no letter after opening"
		end
		if ctx.freed ~= 1 then
			return false, string.format("breaking the fossil wall freed %s letters", tostring(ctx.freed))
		end
		if ctx.keyCount ~= KEY_LENGTH then
			return false, string.format("found %s key letters, expected %d", tostring(ctx.keyCount), KEY_LENGTH)
		end
		if ctx.gateState ~= State.Broken then
			return false, "popping the key letters did not open the gate"
		end
		if ctx.left ~= 0 then
			return false, string.format("%d blocks left after closing", ctx.left)
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.opened then
			ArenaLifecycle.closing(ARENA_ID)
		end
		if ctx.walls then
			ctx.walls:destroy()
		end
		if ctx.model then
			ctx.model:Destroy()
		end
	end,
}

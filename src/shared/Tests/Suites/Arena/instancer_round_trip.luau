--!strict

----------------------------------------------------------------------
-- instancer_round_trip — ArenaInstancer.open / close
----------------------------------------------------------------------
-- `open` on a fixture template: the session exists and is started, its pad
-- resolves inside the clone, the blocks spawn. `close`: no session, no pool,
-- nothing left carrying the id, the cell quarantined and later free.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameModes = require(ReplicatedStorage.Shared.GameMode.Modes)
local arenaTemplateFixture = require(ReplicatedStorage.Shared.Tests.Helpers.arenaTemplateFixture)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local ArenaInstancerConstants = require(ServerScriptService.Server.Arena.ArenaInstancerConstants)
local BlockPoolRegistry = require(ServerScriptService.Server.BlockSpawner.BlockPoolRegistry)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)
local SpawnManager = require(ServerScriptService.Server.GameMode.Scripts.GameModeService.SpawnManager)

local function instancesCarrying(arenaId: string): number
	local count = 0
	for _, root: Instance in { workspace :: Instance, ReplicatedStorage, ServerStorage, Players } do
		for _, instance in root:GetDescendants() do
			if instance:GetAttribute(Arena.ID_ATTRIBUTE) == arenaId then
				count += 1
			end
		end
	end
	return count
end

return {
	name = "instancer_round_trip",

	setup = function(ctx: any)
		ctx.template = arenaTemplateFixture.build()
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
		local model = ArenaInstancer.modelOf(arenaId) :: Model
		ctx.cell = ArenaInstancer.cellOf(arenaId)
		local session = SessionRegistry.forArena(arenaId)
		ctx.hasSession = session ~= nil
		ctx.started = session ~= nil and (session :: any)._running == true
		local pads = SpawnManager.getSpawnPoints(arenaId)
		ctx.padsInModel = #pads == 1 and pads[1]:IsDescendantOf(model)
		local pool = BlockPoolRegistry.poolFor(arenaId)
		ctx.blocks = pool and #pool:getActiveBlocks()
		ctx.parented = model.Parent ~= nil
			and model.Parent.Name == ArenaInstancerConstants.INSTANCE_FOLDER_NAME
			and model:IsDescendantOf(workspace)
		ctx.atomic = model.ModelStreamingMode == Enum.ModelStreamingMode.Atomic

		ctx.closed = ArenaInstancer.close(arenaId, "test")
		ctx.sessionAfter = SessionRegistry.forArena(arenaId) ~= nil
		ctx.poolAfter = BlockPoolRegistry.poolFor(arenaId) ~= nil
		ctx.leftovers = instancesCarrying(arenaId)
		ctx.cellAfter = ArenaInstancer.cellState(ctx.cell)
		ctx.cellLater = ArenaInstancer.cellState(ctx.cell, os.clock() + ArenaInstancerConstants.CELL_QUARANTINE_SEC + 1)
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.arenaId then
			return false, "no player on the server, or open refused (see the log)"
		end
		if not ctx.hasSession or not ctx.started then
			return false, string.format("session exists=%s started=%s", tostring(ctx.hasSession), tostring(ctx.started))
		end
		if not ctx.padsInModel then
			return false, "the pad did not resolve inside the clone"
		end
		if ctx.blocks ~= arenaTemplateFixture.QUOTA then
			return false, string.format("%s blocks, expected %d", tostring(ctx.blocks), arenaTemplateFixture.QUOTA)
		end
		if not ctx.parented or not ctx.atomic then
			return false, string.format("parented=%s atomic=%s", tostring(ctx.parented), tostring(ctx.atomic))
		end
		if not ctx.closed or ctx.sessionAfter or ctx.poolAfter then
			return false, string.format("closed=%s session=%s pool=%s",
				tostring(ctx.closed), tostring(ctx.sessionAfter), tostring(ctx.poolAfter))
		end
		if ctx.leftovers ~= 0 then
			return false, string.format("%d instances still carry %s", ctx.leftovers, ctx.arenaId)
		end
		if ctx.cellAfter ~= "Quarantined" or ctx.cellLater ~= "Free" then
			return false, string.format("cell state %s, later %s", tostring(ctx.cellAfter), tostring(ctx.cellLater))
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

--!strict

----------------------------------------------------------------------
-- boss_island_opens_over_frames — the big arena without the freeze
----------------------------------------------------------------------
-- `prepare` returns before the island is there, and it is then built with its
-- letters, session and mode while frames go by. Closing it takes all of that
-- away again; so does closing one that is half built.
-- How long the longest frame was is logged, not checked: it depends on the
-- machine. A place without the island is skipped.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local PvEBoss = require(ReplicatedStorage.Shared.GameMode.Modes.PvEBoss)
local TestConstants = require(ReplicatedStorage.TestHarness.TestConstants)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local ArenaInstancerConstants = require(ServerScriptService.Server.Arena.ArenaInstancerConstants)
local BlockPoolRegistry = require(ServerScriptService.Server.BlockSpawner.BlockPoolRegistry)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local TEMPLATE = "BossIsland"
local MODE_KEY = "PvEBoss"
local TIMEOUT_SEC = 20
local FRAMES_BEFORE_CLOSING = 3

local function waitFor(condition: () -> boolean): boolean
	local deadline = os.clock() + TIMEOUT_SEC
	while not condition() and os.clock() < deadline do
		task.wait()
	end
	return condition()
end

local function modelNamed(arenaId: string): Instance?
	local folder = workspace:FindFirstChild(ArenaInstancerConstants.INSTANCE_FOLDER_NAME)
	return folder and folder:FindFirstChild(arenaId)
end

local function leftovers(arenaId: string): string?
	if not waitFor(function()
		return modelNamed(arenaId) == nil
	end) then
		return "its model"
	end
	if SessionRegistry.forArena(arenaId) then
		return "its session"
	end
	return if BlockPoolRegistry.poolFor(arenaId) then "its letters" else nil
end

return {
	name = "boss_island_opens_over_frames",

	run = function(ctx: any)
		ctx.opened = {}
		local template = ArenaInstancer.findTemplate(TEMPLATE)
		if not template then
			ctx.skip = true
			return
		end
		local arenaId = ArenaInstancer.prepare(PvEBoss)
		if not arenaId then
			ctx.problem = "prepare was refused (see the log)"
			return
		end
		table.insert(ctx.opened, arenaId)
		if ArenaInstancer.isBuilt(arenaId) then
			ctx.problem = "it was built in one go"
			return
		end
		if not waitFor(function()
			return ArenaInstancer.isBuilt(arenaId)
		end) then
			ctx.problem = "it was not built in time"
			return
		end
		local model = ArenaInstancer.modelOf(arenaId)
		local pool = BlockPoolRegistry.poolFor(arenaId)
		if not model or model:GetAttribute(Arena.MODE_ATTRIBUTE) ~= MODE_KEY then
			ctx.problem = "clients would read the wrong mode off it"
		elseif not pool or #pool:getActiveBlocks() == 0 then
			ctx.problem = "it has no letters"
		elseif not SessionRegistry.forArena(arenaId) then
			ctx.problem = "it has no session"
		end
		ArenaInstancer.close(arenaId, "test")
		local left = leftovers(arenaId)
		if left then
			ctx.problem = "closing it left " .. left
		end

		local halfBuilt = ArenaInstancer.prepare(PvEBoss)
		if not halfBuilt then
			ctx.problem = "a second prepare was refused"
			return
		end
		table.insert(ctx.opened, halfBuilt)
		for _ = 1, FRAMES_BEFORE_CLOSING do
			task.wait()
		end
		if ArenaInstancer.isBuilt(halfBuilt) then
			ctx.problem = "fixture: it was already built when closed"
		end
		ArenaInstancer.close(halfBuilt, "test")
		-- Long enough for the builder to have carried on, if it were to.
		task.wait(1)
		left = leftovers(halfBuilt)
		if left then
			ctx.problem = "closing a half-built one left " .. left
		end
	end,

	verify = function(ctx: any): (boolean | "SKIP", string?)
		if ctx.skip then
			return TestConstants.SKIP, "no boss island in this place"
		end
		return ctx.problem == nil, ctx.problem
	end,

	teardown = function(ctx: any)
		for _, arenaId in ctx.opened or {} do
			ArenaInstancer.close(arenaId, "test teardown")
		end
	end,
}

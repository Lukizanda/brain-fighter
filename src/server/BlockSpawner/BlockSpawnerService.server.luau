--!strict

----------------------------------------------------------------------
-- BlockSpawnerService
----------------------------------------------------------------------
-- Reads the authored spawn volumes out of the workspace and starts one
-- BlockSpawner pool per arena. Arenas that open at runtime
-- (ArenaInstancer) get their pool from ArenaLifecycle and lose it when they
-- close; the boot scan reads only the Workspace. BlockVolumes does the
-- reading for both.
--
-- Tag any Part in Workspace with "BlockSpawnVolume" to define a spawn
-- region, and give it an "ArenaId" attribute to say which arena it belongs
-- to. Volumes sharing an id are one pool: blocks are distributed across
-- them weighted by volume, and the pool's target count is
-- GameConfig.BLOCK_SPAWN_DENSITY × that arena's volume / 1000. How long a
-- consumed block takes to come back is GameConfig.BLOCK_RESPAWN_DELAY.
--
-- A volume with no ArenaId belongs to Arena.DEFAULT_ID — the shipped
-- arena's eight volumes are all in that state, so the attribute is how you
-- opt a volume OUT of the default arena, never how you opt one in.
--
-- Three more optional attributes shape what a volume spawns (the pool
-- validates the values; this file only reads them off the part):
--   LetterTable (string)  Standard | Common | Premium | Wildcard
--   ColorOnly   (string)  red | green | blue
--   BlockQuota  (number)  hold exactly this many blocks, outside the
--                         density pool
-- A volume with none of them behaves as it always has.
--
-- Word kits (Phase 8 stage 7) add two more:
--   WordKit (number)  the volume holds one shuffled word of this length,
--                     laid out along the part's local X axis
--   KitOpensGate (boolean)  a key kit: a 3- or 4-letter key word; popping
--                     all of it opens the walls named by KitGate
--   PopReach (number) the volume's blocks can only be popped from within
--                     this many studs
--   KitGate (string)  re-roll the kit when a BreakableWall whose GateId is
--                     this string re-seals
-- WordKitWatcher (a sibling module) is what notices re-seals and new rounds
-- and asks the pools to re-roll. Arenas opened at runtime may hold kits and
-- fossil walls too.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameConfig = require(ReplicatedStorage.Shared.Core.GameConfig)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local BlockSpawner = require(ReplicatedStorage.Shared.BlockSpawner)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle)
local BlockPoolRegistry = require(script.Parent.BlockPoolRegistry)
local BlockVolumes = require(script.Parent.BlockVolumes)
local FossilWatcher = require(script.Parent.FossilWatcher)
local WordKitWatcher = require(script.Parent.WordKitWatcher)

local log = Logger.new("BlockSpawnerService")

-- Derived from the prefab's real geometry rather than configured in
-- studs, so it can never fall out of step with GameConfig.BLOCK_SCALE
-- the way the old BLOCK_MIN_SPACING literal did.
local function resolveMinSpacing(): number
	local minSpacing = LetterBlocks.tumbleDiameter() * GameConfig.BLOCK_SPACING_CLEARANCE
	log:info(string.format(
		"block spacing: %.2f studs (tumble diameter %.2f x clearance %.2f)",
		minSpacing, LetterBlocks.tumbleDiameter(), GameConfig.BLOCK_SPACING_CLEARANCE
	))
	return minSpacing
end

----------------------------------------------------------------------
-- Pools
----------------------------------------------------------------------

local minSpacing = resolveMinSpacing()

-- Pools by arena id. The watchers below hold this table by reference.
local pools: { [string]: BlockSpawner.BlockSpawner } = {}
local wordKitWatcher: WordKitWatcher.WordKitWatcher? = nil
local fossilWatcher: FossilWatcher.FossilWatcher? = nil
local unsubscribeOpened: (() -> ())? = nil
local unsubscribeClosing: (() -> ())? = nil
local destroyed = false

-- Builds, starts and registers one arena's pool. nil `boxes` is BlockSpawner's
-- own fallback box.
local function openPool(arenaId: string, boxes: { BlockSpawner.BoxDef }?, pace: (() -> ())?)
	local pool = BlockSpawner.new({
		arenaId = arenaId,
		boxes = boxes,
		density = GameConfig.BLOCK_SPAWN_DENSITY,
		minSpacing = minSpacing,
		respawnDelay = GameConfig.BLOCK_RESPAWN_DELAY,
	})
	-- Recorded before it starts: a start() that fails partway has already
	-- spawned blocks and connected, and closing the arena must still find it.
	pools[arenaId] = pool
	BlockPoolRegistry.register(arenaId, pool)
	pool:start(pace)
end

----------------------------------------------------------------------
-- Arenas opened at runtime
----------------------------------------------------------------------

local function onArenaOpened(arenaId: string, model: Model, pace: (() -> ())?)
	local volumes = BlockVolumes.within(model)
	BlockVolumes.hide(volumes)
	for volumeArenaId, boxes in BlockVolumes.byArena(volumes) do
		if volumeArenaId ~= arenaId then
			log:warn(string.format("[%s] %d volume(s) carry ArenaId %s - no pool for them",
				arenaId, #boxes, volumeArenaId))
		elseif pools[arenaId] then
			log:warn(string.format("[%s] already has a block pool", arenaId))
		else
			openPool(arenaId, boxes, pace)
			if not pools[arenaId] then
				return -- closed while it filled
			end
			if wordKitWatcher then
				wordKitWatcher:watchPool(arenaId)
			end
			if fossilWatcher then
				fossilWatcher:evaluateArena(arenaId)
			end
		end
	end
end

local function onArenaClosing(arenaId: string)
	local pool = pools[arenaId]
	if pool == nil then
		return
	end
	if wordKitWatcher then
		wordKitWatcher:unwatchPool(arenaId)
	end
	pools[arenaId] = nil
	BlockPoolRegistry.unregister(arenaId, pool)
	pool:destroy()
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local BlockSpawnerService = {}

-- Resumes what `disable` paused. At boot there is nothing to resume yet: the
-- pools and watchers start as they are built, below.
function BlockSpawnerService.enable()
	if destroyed or unsubscribeOpened then
		return
	end
	unsubscribeOpened = ArenaLifecycle.onOpened(onArenaOpened)
	if not unsubscribeClosing then
		unsubscribeClosing = ArenaLifecycle.onClosing(onArenaClosing)
	end
	for _, pool in pools do
		pool:start()
	end
	if wordKitWatcher then
		wordKitWatcher:start()
	end
	if fossilWatcher then
		fossilWatcher:start()
	end
end

-- Reversible: blocks stay standing but none come back, and an arena opened now
-- gets no pool. Closing arenas are still heard, or their pools would outlive them.
function BlockSpawnerService.disable()
	if unsubscribeOpened then
		unsubscribeOpened()
		unsubscribeOpened = nil
	end
	if wordKitWatcher then
		wordKitWatcher:disable()
	end
	if fossilWatcher then
		fossilWatcher:disable()
	end
	for _, pool in pools do
		pool:disable()
	end
end

-- Permanent teardown: every watcher, every pool and its blocks.
function BlockSpawnerService.destroy()
	-- Before `disable`: it forgets the fossil blocks this still has to remove.
	if fossilWatcher then
		fossilWatcher:destroy()
		fossilWatcher = nil
	end
	BlockSpawnerService.disable()
	destroyed = true
	if unsubscribeClosing then
		unsubscribeClosing()
		unsubscribeClosing = nil
	end
	if wordKitWatcher then
		wordKitWatcher:destroy()
		wordKitWatcher = nil
	end
	for arenaId, pool in pools do
		BlockPoolRegistry.unregister(arenaId, pool)
		pool:destroy()
	end
	table.clear(pools)
end

BlockSpawnerService.enable()

----------------------------------------------------------------------
-- Boot
----------------------------------------------------------------------

-- What the boot builds pools from. Registered so a test can run the very
-- function used here.
local function scanBootVolumes(): BlockVolumes.ArenaBoxes
	return BlockVolumes.byArena(BlockVolumes.inWorkspace())
end
BlockPoolRegistry.setBootScan(scanBootVolumes)

BlockVolumes.hide(BlockVolumes.inWorkspace())

for arenaId, boxes in scanBootVolumes() do
	openPool(arenaId, boxes)
end

if next(pools) == nil then
	-- No tagged volumes at all. One default pool on BlockSpawner's own
	-- fallback box keeps a bare test place populated rather than silently
	-- empty, which is what the singleton did too.
	log:warn(string.format("No parts tagged '%s' found — using default spawn box", BlockVolumes.TAG))
	openPool(Arena.DEFAULT_ID, nil)
end

-- Word kits are replaced whole when their gate re-seals or a round starts;
-- the watcher is what hears about either. Always on: an arena opened later may
-- be the first with a kit.
local kitWatcher = WordKitWatcher.new(pools)
wordKitWatcher = kitWatcher
kitWatcher:start()

-- Fossil letters (Phase 8 stage 8): a BreakableWall with a FossilTable hides a
-- letter that is freed when the wall breaks. FossilWatcher rolls, publishes
-- and frees it.
local wallFossils = FossilWatcher.new(pools)
fossilWatcher = wallFossils
wallFossils:start()

game:BindToClose(BlockSpawnerService.destroy)

local summary: { string } = {}
for arenaId, pool in pools do
	local entry = string.format("%s=%d", arenaId, pool:getTargetCount())
	if pool:getQuotaTotal() > 0 or pool:getKitTotal() > 0 then
		entry ..= string.format(
			" (%d density + %d quota + %d kit)",
			pool:getDensityTarget(), pool:getQuotaTotal(), pool:getKitTotal()
		)
	end
	table.insert(summary, entry)
end
table.sort(summary)
log:info(string.format("BlockSpawnerService ready — %d arena(s): %s",
	#summary, table.concat(summary, ", ")))

--!strict

----------------------------------------------------------------------
-- ArenaInstancerConstants
----------------------------------------------------------------------
-- Tunables of the instanced arenas (wiki/design/arena-instancing.md § Bot
-- duel). Grid values come from the stage I0 Studio spike: Players.MaxPlayers
-- is 60 (so 64 cells, 8 x 8), everything built in the place lies at Z > -270,
-- the fixed bot arena is centred on (-600, 203, -600), and the streaming
-- target radius is 1024 (PauseOutsideLoadedArea).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BreakableWallConstants = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)
local BlockSpawner = require(ReplicatedStorage.Shared.BlockSpawner)
local FossilConstants = require(ReplicatedStorage.Shared.BlockSpawner.FossilConstants)
local Lobby = require(ReplicatedStorage.Shared.Lobby)

local ArenaInstancerConstants = {}

----------------------------------------------------------------------
-- Grid
----------------------------------------------------------------------
-- Where cell 0 puts a template's pivot. A template's pivot is therefore its
-- arena centre. The first row is 1000 studs from the fixed bot arena.
ArenaInstancerConstants.GRID_ORIGIN = Vector3.new(-600, 203, -1600)
-- Distance between neighbouring cells, on both axes.
ArenaInstancerConstants.CELL_STRIDE_STUDS = 500
-- Rows grow toward -Z; columns alternate around GRID_ORIGIN.X.
ArenaInstancerConstants.GRID_COLUMNS = 8
-- Cells above Players.MaxPlayers, for cells still in quarantine.
ArenaInstancerConstants.SPARE_CELLS = 4
-- How long a freed cell stays unused, so what outlives an arena (a cast Stone
-- Wall) is gone before the next one lands there.
ArenaInstancerConstants.CELL_QUARANTINE_SEC = 15

----------------------------------------------------------------------
-- Timeouts
----------------------------------------------------------------------
-- How long a player is held in the hub while their arena streams in.
-- Provisional: not yet measured against a real client.
ArenaInstancerConstants.STREAM_TIMEOUT_SEC = 3
-- How often arenas are checked for having emptied.
ArenaInstancerConstants.SWEEP_INTERVAL_SEC = 1
-- How long an emptied arena with its round still Active is left standing, so
-- the round loop can end the round and tell its listeners.
ArenaInstancerConstants.CLOSE_GRACE_SEC = 3

----------------------------------------------------------------------
-- Names
----------------------------------------------------------------------
-- ServerStorage folder of the authored templates.
ArenaInstancerConstants.TEMPLATE_FOLDER_NAME = "ArenaTemplates"
-- Workspace folder the clones are parented to.
ArenaInstancerConstants.INSTANCE_FOLDER_NAME = "InstancedArenas"

-- The block volume tag. A template needs at least one, or the arena has no
-- letters.
ArenaInstancerConstants.VOLUME_TAG = "BlockSpawnVolume"

-- Tags whose instances belong to an arena: a template part carrying one must
-- also carry an ArenaId, or its clone would silently join the Default arena.
ArenaInstancerConstants.ARENA_TAGS = {
	Arena.SLOT_TAG,
	Arena.SpawnTags.Default,
	Arena.SpawnTags.Lobby,
	Arena.SpawnTags.PvEArena,
	Arena.SpawnTags.PvPArena,
	Arena.SpawnTags.BotDuel,
	Arena.SpawnTags.Tutorial,
	ArenaInstancerConstants.VOLUME_TAG,
	"DeathZone",
	Lobby.PORTAL_TAG,
	BreakableWallConstants.TAG,
	BreakableWallConstants.ZONE_TAG,
}

-- Attributes an instanced arena cannot serve, and what each asks for. The
-- watchers behind them (WordKitWatcher, FossilWatcher) start with the server,
-- only when a scene arena needs them, and see only the pools of that moment:
-- a cloned key gate would never open. Listed so a template says so when it is
-- validated instead of failing silently in play.
ArenaInstancerConstants.UNSUPPORTED_ATTRIBUTES = {
	{ attribute = BlockSpawner.WORD_KIT_ATTRIBUTE, feature = "a word kit" },
	{ attribute = FossilConstants.TABLE_ATTRIBUTE, feature = "a fossil letter" },
}

-- A template must hold at least one instance carrying one of these.
ArenaInstancerConstants.PAD_TAGS = {
	Arena.SpawnTags.Default,
	Arena.SpawnTags.Lobby,
	Arena.SpawnTags.PvEArena,
	Arena.SpawnTags.PvPArena,
	Arena.SpawnTags.BotDuel,
	Arena.SpawnTags.Tutorial,
}

return ArenaInstancerConstants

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

export type GridLayout = { origin: Vector3, stride: number, columns: number }

-- Templates too big for the grid above, by template name. The boss island is
-- 560 studs wide, and the nearest edge of a neighbour has to stay beyond the
-- 1024 stud streaming radius of a player standing on its rim. Y is the scene
-- island's own pivot height; X keeps clear of the scene island and the grid above.
ArenaInstancerConstants.TEMPLATE_GRIDS = {
	BossIsland = { origin = Vector3.new(6000, 174.75, -1600), stride = 1700, columns = 5 },
} :: { [string]: GridLayout }

-- Cells above Players.MaxPlayers, for cells still in quarantine.
ArenaInstancerConstants.SPARE_CELLS = 4
-- How long a freed cell stays unused, so what outlives an arena (a cast Stone
-- Wall) is gone before the next one lands there.
ArenaInstancerConstants.CELL_QUARANTINE_SEC = 15

-- A template with more instances than this is copied, and its copies removed,
-- over several frames (ArenaCopy). The duel arena has about 480, the boss
-- island about 4,000.
ArenaInstancerConstants.SPLIT_ABOVE_INSTANCES = 1000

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

-- Templates copied from an arena in the scene when first asked for, so the two
-- cannot drift apart. `arenaId` is the slot's; `art` names Workspace folders
-- that belong to it; `modeKey` is the mode its copies run unless ArenaInstancer
-- is asked for another.
ArenaInstancerConstants.SCENE_TEMPLATES = {
	BossIsland = { arenaId = "IslandReview", art = { "IslandReviewArt" }, modeKey = "PvEBossSolo" },
} :: { [string]: { arenaId: string, art: { string }, modeKey: string } }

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
	Arena.SpawnTags.BossOpening,
	ArenaInstancerConstants.VOLUME_TAG,
	"DeathZone",
	Lobby.PORTAL_TAG,
	BreakableWallConstants.TAG,
	BreakableWallConstants.ZONE_TAG,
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

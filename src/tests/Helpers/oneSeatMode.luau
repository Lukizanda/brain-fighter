--!strict

----------------------------------------------------------------------
-- oneSeatMode
----------------------------------------------------------------------
-- A test-only mode for the instanced-arena tests: one seat, no countdown (the
-- round goes Active as soon as the player is in), and a round that never ends
-- by itself. Not in the mode registry.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local NoOpMode = require(ReplicatedStorage.Shared.GameMode.Modes.NoOpMode)

local oneSeatMode = table.clone(NoOpMode) :: any

oneSeatMode.name = "Test One Seat"

function oneSeatMode.getConfig()
	return {
		scoreLimit = math.huge,
		respawnTime = GameModeConstants.RESPAWN_TIME,
		spawnTag = Arena.SpawnTags.PvPArena,
		runsRounds = true,
		allowsPvP = false,
		minPlayers = 1,
		maxPlayers = 1,
	}
end

return oneSeatMode

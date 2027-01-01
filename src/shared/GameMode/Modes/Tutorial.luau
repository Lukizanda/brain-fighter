--!strict

----------------------------------------------------------------------
-- Tutorial
----------------------------------------------------------------------
-- One player alone in a practice room of their own. Like LobbyMode it is a
-- session with no round: `runsRounds = false`, so nothing counts down, the
-- player's state stays `InLobby` and the arena HUD stays hidden. What the
-- room teaches is client work (TutorialGui); who is sent there is
-- TutorialService's. See wiki/design/tutorial.md.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local GameModeDefinition = require(ReplicatedStorage.Shared.GameMode.GameModeDefinition)
local TutorialConstants = require(ReplicatedStorage.Shared.Tutorial.TutorialConstants)

-- Nothing reads it while `runsRounds` is false.
local NO_ROUND = 0
local ONE_PLAYER = 1

local Tutorial = {}

Tutorial.name = "Tutorial"

function Tutorial.getConfig(): GameModeDefinition.ModeConfig
	return {
		scoreLimit = NO_ROUND,
		respawnTime = GameModeConstants.RESPAWN_TIME,
		spawnTag = Arena.SpawnTags.Tutorial,
		runsRounds = false,
		allowsPvP = false,
		minPlayers = ONE_PLAYER,
		maxPlayers = ONE_PLAYER,
		countsForLeaderstats = false,
		arenaTemplate = TutorialConstants.ARENA_TEMPLATE,
	}
end

function Tutorial.onPlayerJoin(player: Player)
	player.Neutral = true
end

function Tutorial.onPlayerKill(_killer: Player?, _victim: Player, _cause: string): number
	return 0
end

function Tutorial.checkWinCondition(_scores: any, _arenaId: string): (boolean, number?, string?)
	return false, nil, nil
end

function Tutorial.getRoundLeader(_scores: any, _arenaId: string): (number?, string?)
	return nil, nil
end

function Tutorial.onRoundStart(_arenaId: string)
end

function Tutorial.onRoundEnd(_arenaId: string)
end

return Tutorial

--!strict

----------------------------------------------------------------------
-- PvEBoss
----------------------------------------------------------------------
-- Co-op boss fight for one team, on a copy of the island that is theirs alone.
-- The team gathers at the Boss Fight door (`teamStart`) and arrives together;
-- the round ends when the boss dies or nobody survives sudden death, and the
-- roster goes back to the hub. See `wiki/design/team-gathering.md`, and
-- `wiki/design/lobby.md` § Stage 5 detail for the rest.
--
-- Behaviour:
--   - Nobody joins a fight that has started. `minPlayers` is still the global
--     MIN_PLAYERS (1): the door already saw to the team's size, and a team
--     that shrinks to one player on the way in plays on.
--   - No round countdown: the boss waking up is the wait. Players are held on
--     marks facing the boss (BossService ends the hold).
--   - Players keep respawning until the finite `timeLimit` runs out. Then
--     `suddenDeath`: nobody comes back, meteors fall (Boss/SuddenDeathService),
--     and the round ends with no winner once nobody is left standing.
--   - The objective is not a player kill and is not modelled as one. The
--     Boss domain fires `BossDefeated(arenaId)` from its Died handler;
--     this module remembers which arenas' bosses fell and answers the win
--     check from that. One mode table serves every session running it,
--     which is why the callbacks carry the arena id.
--   - An empty score table — the roster left mid-round — also ends the
--     round, closing the stage-4a trap ("a session left empty stays
--     Active") in the one place stage 4a said it belonged.
--   - `getRoundLeader` returns nil: co-op has no leader. The outcome ids
--     (`BossDefeated` / `BossSurvived` / `Abandoned`) ride the PostRound
--     payload so the round-over card can say what happened. `onPlayerKill`
--     returns 0: PvP is off, so a player death here is the boss's or the
--     environment's, and neither scores.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)

local RoundOutcome = GameModeConstants.RoundOutcome

-- Server-fired BindableEvent beside the Boss RemoteEvents. Inaudible to
-- clients, which is fine — they already get the phase-0 sentinel.
local bossDefeatedEvent = ReplicatedStorage.Shared.Boss.BossEvents.BossDefeated :: BindableEvent

-- Kills never end a co-op round; only the objective or sudden death does.
local NO_SCORE_LIMIT = math.huge

-- Key of the same fight for one player alone; the Boss Fight door offers it.
local SOLO_MODE = "PvEBossSolo"

-- ArenaInstancerConstants.SCENE_TEMPLATES says where it is copied from.
local ARENA_TEMPLATE = "BossIsland"

local PvEBoss = {}

PvEBoss.name = "PvE Boss"

-- Arenas whose boss has died since their round started. Cleared on round
-- start so a defeat recorded outside a round (there should be none — the
-- boss is torn down on RoundEnded) cannot end the next one on its first
-- tick.
local defeated: { [string]: true } = {}

bossDefeatedEvent.Event:Connect(function(arenaId: string)
	defeated[arenaId] = true
end)

local function timeLimitSec(): number
	if RunService:IsStudio() then
		local override = workspace:GetAttribute(GameModeConstants.PVE_TIME_LIMIT_ATTRIBUTE)
		if type(override) == "number" and override > 0 then
			return override
		end
	end
	return GameModeConstants.PVE_ROUND_TIME_LIMIT_SEC
end

local function teamMinReady(): number
	if RunService:IsStudio() then
		local override = workspace:GetAttribute(GameModeConstants.PVE_TEAM_MIN_ATTRIBUTE)
		if type(override) == "number" and override >= 1 then
			return override
		end
	end
	return GameModeConstants.PVE_TEAM_MIN_READY
end

function PvEBoss.getConfig()
	return {
		scoreLimit = NO_SCORE_LIMIT,
		timeLimit = timeLimitSec(),
		suddenDeath = true,
		countdownSec = GameModeConstants.PVE_COUNTDOWN_SEC,
		respawnTime = GameModeConstants.RESPAWN_TIME,
		-- The shipped arena's pad tag: the PvE arena *is* the Default slot
		-- (stage 5 decision 1). `SpawnTags.PvEArena` is for a second slot.
		spawnTag = Arena.SpawnTags.Default,
		-- Teammates are not a threat here; the boss is.
		spawnsHideFromBoss = true,
		-- Except for the opening, where the boss is what they came to see.
		holdsThroughOpening = true,
		openingSpawnTag = Arena.SpawnTags.BossOpening,
		runsRounds = true,
		arenaTemplate = ARENA_TEMPLATE,
		soloMode = SOLO_MODE,
		teamStart = { minReady = teamMinReady(), countdownSec = GameModeConstants.PVE_TEAM_COUNTDOWN_SEC },
		allowsPvP = false,
		intermissionSecByOutcome = {
			[RoundOutcome.BossDefeated] = GameModeConstants.PVE_VICTORY_INTERMISSION_SEC,
		},
	}
end

function PvEBoss.onPlayerJoin(player: Player)
	player.Neutral = true
end

function PvEBoss.onPlayerKill(_killer: Player?, _victim: Player, _cause: string): number
	return 0
end

function PvEBoss.checkWinCondition(scores: { [Player]: any }, arenaId: string): (boolean, number?, string?)
	if defeated[arenaId] then
		return true, nil, RoundOutcome.BossDefeated
	end
	-- Nobody left to fight: the tracker's membership follows the roster
	-- exactly, so an empty table means an empty arena.
	if next(scores) == nil then
		return true, nil, RoundOutcome.Abandoned
	end
	return false, nil, nil
end

-- Nobody survived sudden death: co-op has no leader. The boss may have fallen in
-- the same moment, which the win check never got to see.
function PvEBoss.getRoundLeader(_scores: { [Player]: any }, arenaId: string): (number?, string?)
	if defeated[arenaId] then
		return nil, RoundOutcome.BossDefeated
	end
	return nil, RoundOutcome.BossSurvived
end

function PvEBoss.onRoundStart(arenaId: string)
	defeated[arenaId] = nil
end

function PvEBoss.onRoundEnd(arenaId: string)
	defeated[arenaId] = nil
end

return PvEBoss

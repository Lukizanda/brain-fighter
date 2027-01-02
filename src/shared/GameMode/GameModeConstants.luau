--!strict

local GameModeConstants = {
	----------------------------------------------------------------------
	-- Round Management
	----------------------------------------------------------------------
	MIN_PLAYERS = 1, -- minimum players to start (1 for solo testing, raise for production)
	-- Seconds the result card stays up before the roster goes home. Cut
	-- short when the roster is empty (RoundManager).
	INTERMISSION_DURATION = 5,
	-- How long a session whose round loop threw waits before starting the
	-- loop again. Long enough that a fault on every pass cannot flood the log.
	ROUND_LOOP_RESTART_DELAY_SEC = 5,
	-- How often a waiting round looks for players.
	ROSTER_POLL_SEC = 0.1,

	----------------------------------------------------------------------
	-- PvE boss round (Modes/PvEBoss, Phase 6 stage 5)
	----------------------------------------------------------------------
	-- Sudden death begins when this runs out (Boss/SuddenDeathConstants).
	-- Players keep respawning until then.
	PVE_ROUND_TIME_LIMIT_SEC = 330,
	-- Studio only: a Workspace attribute with the seconds to use instead, so
	-- sudden death can be played without the wait.
	PVE_TIME_LIMIT_ATTRIBUTE = "BossTimeLimitSec",
	-- How many have to be ready before a boss team's countdown starts, and how
	-- long it runs (wiki/design/team-gathering.md).
	PVE_TEAM_MIN_READY = 2,
	PVE_TEAM_COUNTDOWN_SEC = 10,
	-- Studio only: a Workspace attribute with the number of players to ask for
	-- instead, so one person can test the team door. Set it before pressing Play.
	PVE_TEAM_MIN_ATTRIBUTE = "BossTeamMin",
	-- Once nobody is left standing, how long the round waits for the news that
	-- the boss fell in the same moment.
	LAST_STAND_SETTLE_SEC = 0.25,
	-- None: the boss waking up (BossTypes `entranceDelaySec`) is the wait, and
	-- anyone can still join during it. Two countdowns in a row is dead time.
	PVE_COUNTDOWN_SEC = 0,
	-- INTERMISSION_DURATION after a boss defeat: its death cutscene has the
	-- screen first (Boss/BossDeathConstants END_SEC), then the result card.
	-- The finished Brain score is then up for about 4 s.
	PVE_VICTORY_INTERMISSION_SEC = 13,

	----------------------------------------------------------------------
	-- Duel (Modes/PvPDuel, Phase 6 stage 6)
	----------------------------------------------------------------------
	-- A duel is exactly this many: the session waits for them and takes no
	-- more, and a roster that drops below it mid-round is a forfeit.
	DUEL_PLAYERS = 2,
	-- Designer tunables. PvPDuel reads these Workspace attributes on every
	-- round start and falls back to the constants when they are absent or
	-- not a positive number — same mechanism as "ActiveGameMode".
	DUEL_KILL_LIMIT_ATTRIBUTE = "DuelKillLimit",
	-- The first defeat ends it.
	DUEL_KILL_LIMIT = 1,
	DUEL_TIME_LIMIT_ATTRIBUTE = "DuelTimeLimitMin",
	DUEL_TIME_LIMIT_MIN = 3,
	DUEL_COUNTDOWN_SEC = 5,
	SECONDS_PER_MINUTE = 60,

	----------------------------------------------------------------------
	-- Bot duel (Modes/PvPBotDuel)
	----------------------------------------------------------------------
	-- One human seat; the other side is the session's bot opponent.
	BOT_DUEL_PLAYERS = 1,
	-- The first defeat ends it. Its own number: the duel's Workspace
	-- attribute does not touch it.
	BOT_DUEL_KILL_LIMIT = 1,
	-- The first bot's UserId; each later `Combatant` counts down from it.
	-- Large and negative so it cannot collide with a real UserId or with
	-- Studio's test players (-1, -2, ...).
	BOT_OPPONENT_FIRST_USER_ID = -1000001,
	BOT_OPPONENT_NAME = "Scribble [BOT]",

	-- An opening (`holdsThroughOpening`) nobody has ended this long into the
	-- round is ended for them: players must never be left held.
	OPENING_MAX_SEC = 15,
	-- An opening pad with a teammate this near is taken.
	OPENING_PAD_TAKEN_STUDS = 4,

	----------------------------------------------------------------------
	-- Start hold (`holdsUntilStart`: StartHold, client StartFacing)
	----------------------------------------------------------------------
	-- How far below a placed player to look for the ground to stand on.
	START_HOLD_GROUND_PROBE_STUDS = 12,
	-- The camera looks this far down at the opponent.
	START_FACING_PITCH_DEG = 8,

	----------------------------------------------------------------------
	-- Scoring (ScoreTracker)
	----------------------------------------------------------------------
	-- Damage dealt within this many seconds of the kill earns an assist.
	ASSIST_WINDOW_SEC = 10,
	-- How long a dead victim's history is kept for the kill to claim. `Died`
	-- and `PlayerEliminated` are deferred signals raised by the same hit, and
	-- either can be delivered first.
	DEATH_HISTORY_GRACE_SEC = 1,

	----------------------------------------------------------------------
	-- Respawn
	----------------------------------------------------------------------
	-- Player auto-respawn delay (Step 5 tuning: was 5; 3-4s is arena-feel, 5
	-- felt Halo-slow on this map). Every mode config's `respawnTime` reads
	-- this, and RoundManager broadcasts that value in GameStateChanged —
	-- DeathScreenGui reads it from there rather than this constant directly,
	-- so client and server agree on one number. See
	-- HealthConstants.NPC_RESPAWN_TIME for the unrelated non-player-rig
	-- respawn default.
	RESPAWN_TIME = 4,
	-- The longest a transfer or respawn waits for a player's new character.
	CHARACTER_LOAD_TIMEOUT_SEC = 10,

	----------------------------------------------------------------------
	-- Spawn placement (SpawnManager)
	----------------------------------------------------------------------
	-- Lift above the chosen pad so the rig drops onto it instead of
	-- spawning half-inside it.
	SPAWN_VERTICAL_OFFSET = 3,
	-- Boss fights (`spawnsHideFromBoss`): a pad counts as taken while a
	-- teammate stands this close to it, about one pad's width.
	SPAWN_CROWD_RADIUS_STUDS = 10,
	-- ... or was sent to it this recently. Covers a group landing together
	-- and two respawns in one moment, when nobody stands there yet.
	SPAWN_PICK_HOLD_SEC = 2,
	-- Where a player goes when their arena has no usable pad at all. High
	-- enough over the world origin that they fall to the ground rather than
	-- into whatever is built there.
	SPAWN_FALLBACK_CFRAME = CFrame.new(0, 10, 0),

	----------------------------------------------------------------------
	-- Round States
	----------------------------------------------------------------------
	RoundState = {
		WaitingForPlayers = "WaitingForPlayers",
		Countdown = "Countdown",
		Active = "Active",
		PostRound = "PostRound",
	},

	----------------------------------------------------------------------
	-- Round outcomes
	----------------------------------------------------------------------
	-- Why a round ended, as the mode reports it from `checkWinCondition` /
	-- `getRoundLeader`. Rides on `RoundEnded` and the PostRound payload so
	-- the round-over card can say "BOSS DEFEATED" instead of "No winner".
	-- Ids, not copy: the words live in `Hud/RoundOutcomeCopy`.
	RoundOutcome = {
		BossDefeated = "BossDefeated", -- PvE objective met
		BossSurvived = "BossSurvived", -- PvE: nobody survived sudden death
		ScoreLimit = "ScoreLimit", -- a duellist hit the kill limit
		Forfeit = "Forfeit", -- the other duellist left mid-round
		TimeUp = "TimeUp", -- clock ran out, kill leader credited
		Draw = "Draw", -- clock ran out, kills level
		Abandoned = "Abandoned", -- the roster emptied; nobody is left to read it
	},

}

return GameModeConstants

--!strict

----------------------------------------------------------------------
-- GameModeDefinition
----------------------------------------------------------------------
-- Interface that all game modes must implement.
-- RoundManager and GameModeService call these methods to drive
-- mode-specific behavior while keeping the core loop generic.
--
-- To create a new game mode:
--   1. Create a new module in src/shared/GameMode/Modes/
--   2. Return a table that satisfies this interface
--   3. Register it in Modes/init.luau
--
-- Everything that used to be a global flag in GameConfig — PvP, the round
-- timer, the pre-round countdown — is a field of `getConfig()` (refactor
-- chunk 8, Q7). Two sessions can run different rules on one server, so a
-- server-wide boolean could only ever be right for one of them.
--
-- The round callbacks carry the session's arena id (Phase 6 stage 5). One
-- mode table serves every session running that mode, so a mode with any
-- per-round state — PvEBoss remembers whose boss has fallen — needs the
-- id to key it. Modes without such state may ignore the argument.
----------------------------------------------------------------------

export type PlayerScore = { kills: number, deaths: number, assists: number }
-- Keyed by Player. In a mode with `botOpponent`, one key is the session's
-- `Combatant` instead: guard anything that needs an Instance with
-- `typeof(key) == "Instance"`, and ask `Combatant.isBot(key)` for which it is.
export type Scores = { [Player]: PlayerScore }

export type ModeConfig = {
	-- Kills that end the round. `math.huge` for a round nobody wins.
	scoreLimit: number,

	-- Seconds of Active play before the round ends on time and the mode is
	-- asked for its leader. Absent means unlimited: the round runs until
	-- the score limit is hit or the session is disabled.
	timeLimit: number?,

	-- Whether the round goes on when `timeLimit` runs out, as sudden death: no
	-- respawns and no newcomers, until `checkWinCondition` ends it or nobody is
	-- left standing and `getRoundLeader` is asked. Optional; absent means the
	-- round ends on time.
	suddenDeath: boolean?,

	-- Seconds of pre-round countdown. Absent or 0 skips the Countdown
	-- state; the round goes live the moment MIN_PLAYERS is met.
	countdownSec: number?,

	-- Whether a player stays on the spot they were placed on, facing the
	-- pad's way, until the round is Active. They can still look around.
	-- Optional; absent means false.
	holdsUntilStart: boolean?,

	-- As `holdsUntilStart`, and the hold goes on into the round until
	-- whoever runs its opening calls the session's `endOpening` (the boss
	-- waking up). Optional; absent means false.
	holdsThroughOpening: boolean?,

	-- Pads for players placed before or during that opening, one of
	-- `Arena.SpawnTags`. An arena with none uses `spawnTag`.
	openingSpawnTag: string?,

	-- Seconds of PostRound for an outcome (`GameModeConstants.RoundOutcome`)
	-- whose ending is worth watching. An outcome not listed, and a mode
	-- without the table, get `INTERMISSION_DURATION`.
	intermissionSecByOutcome: { [string]: number }?,

	-- Seconds a dead player waits before GameModeService respawns them.
	respawnTime: number,

	-- CollectionService tag identifying this mode's spawn points, one of
	-- `Arena.SpawnTags`. SpawnManager resolves the pads carrying it that
	-- also belong to the session's arena.
	spawnTag: string,

	-- How a pad is picked. True: out of the arena boss's sight, then away
	-- from teammates, then far from the boss. Absent means false: as far as
	-- possible from everyone else on the roster.
	spawnsHideFromBoss: boolean?,

	-- Whether GameModeService should call `start()` on this mode's
	-- session. False for LobbyMode: the hub is a real session with a
	-- roster and spawn pads, it just has no round to run. Expressed
	-- here rather than as an arena-id check because "does this run
	-- rounds" is a property of the mode.
	--
	-- Optional; absent means true.
	runsRounds: boolean?,

	-- Whether players in this mode may damage each other. HealthService
	-- asks through the *victim's* session, so a duellist is damageable
	-- by their opponent while a lobby player on the same server is not.
	-- Optional; absent means false.
	allowsPvP: boolean?,

	-- Whether a round here is a duel, against a player or the bot. Casts
	-- made in a duel use each spell's duel version (`SpellRegistry.forCaster`).
	-- Not the same as `allowsPvP`, which is false in the bot duel.
	-- Optional; absent means false.
	isDuel: boolean?,

	-- Roster size the round waits for before its countdown. Absent means
	-- `GameModeConstants.MIN_PLAYERS`. A duel says 2.
	minPlayers: number?,

	-- Roster cap. Absent means unbounded — a co-op round that anyone may
	-- drop into. A capped round **fills before it starts**: RoundManager
	-- reports free seats only while WaitingForPlayers, so nobody lands in
	-- a duel in progress (Phase 6 stage 6).
	maxPlayers: number?,

	-- Whether each session running this mode has a scored bot opponent
	-- (`Combatant`). The bot has a score row but is never on the roster, so
	-- it does not count towards `minPlayers` / `maxPlayers`. Absent means
	-- false.
	botOpponent: boolean?,

	-- Whether this mode's kills, deaths and assists reach the leaderstats
	-- mirror. Absent means true.
	countsForLeaderstats: boolean?,

	-- Name of a template under ServerStorage.ArenaTemplates; when set,
	-- sessions of this mode are created on demand by ArenaInstancer instead
	-- of from a scene slot.
	arenaTemplate: string?,

	-- Key of an instanced mode that plays this one alone. A portal to this mode
	-- then offers Solo beside joining it.
	soloMode: string?,

	-- The door to this mode gathers a team: once `minReady` players are ready a
	-- countdown runs, then they enter a new arena together and nobody joins
	-- after that. Needs `arenaTemplate`.
	teamStart: { minReady: number, countdownSec: number }?,
}

export type GameModeDefinition = {
	-- Display name for UI
	name: string,

	-- Returns the mode-specific configuration
	getConfig: () -> ModeConfig,

	-- Called when a player joins the game.
	onPlayerJoin: (player: Player) -> (),

	-- Called when a player is killed. `killer` is nil for an environment
	-- kill; `cause` is the id the kill feed credits (a skill name, a
	-- DamageTypes.Cause). Returns the score change for the killer
	-- (usually 1). Game modes like Gun Game can use this to switch weapons.
	onPlayerKill: (killer: Player?, victim: Player, cause: string) -> number,

	-- Called each tick to check if the round should end.
	-- Receives the session's current scores, keyed by Player, and the
	-- session's arena id. Returns (shouldEnd, winnerUserId, outcome); a nil
	-- winner with shouldEnd = true is a round that ended with nobody
	-- credited (a co-op objective, an emptied roster). `outcome` is one of
	-- `GameModeConstants.RoundOutcome` and names *why* for the round-over
	-- card; nil is allowed and reads as a plain "round over".
	checkWinCondition: (scores: Scores, arenaId: string) -> (boolean, number?, string?),

	-- Determines the round leader on time-out, or once nobody is left standing
	-- in a `suddenDeath` mode. Returns the leading user
	-- id (nil for a tie / no kills) and the outcome id. RoundManager calls
	-- this when the timer expires before the win condition fires, and
	-- substitutes `RoundOutcome.TimeUp` for a nil outcome.
	getRoundLeader: (scores: Scores, arenaId: string) -> (number?, string?),

	-- Called when a new round starts in the named arena. Mode-specific
	-- setup (e.g., place flags for CTF).
	onRoundStart: (arenaId: string) -> (),

	-- Called when a round ends in the named arena. Mode-specific cleanup.
	onRoundEnd: (arenaId: string) -> (),
}

return nil

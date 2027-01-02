--!strict

----------------------------------------------------------------------
-- RoundManager
----------------------------------------------------------------------
-- One round state machine per **session**: WaitingForPlayers → Countdown →
-- Active → PostRound → loop.
--
-- A session is one game mode definition bound to one arena slot, running its
-- own round lifecycle over its own roster of players — see
-- `wiki/design/lobby.md` § Session model. `SessionRegistry` owns the table of
-- sessions; this file owns one session's round, roster and scores.
--
-- Scores are per session (refactor chunk 8, F12): each instance constructs
-- its own `ScoreTracker` and forwards roster changes to it, so a round start
-- here resets these players' scores and nobody else's. The timer and the
-- countdown come from the mode config (`timeLimit`, `countdownSec`) rather
-- than from global flags, so two live sessions can run different rules.
--
-- Mode-agnostic: the game mode definition provides win conditions and
-- callbacks. A callback that throws is logged and skipped, and a loop that
-- throws anyway is started again, so a fault never ends an arena's rounds.
--
-- A mode with `suddenDeath` does not stop when its clock does: the round stays
-- Active, closed to newcomers and without respawns, until the mode's win check
-- ends it or nobody is left standing (then `getRoundLeader` names the result).
-- This file decides who is out; what makes sudden death deadly belongs to
-- whoever listens to `SuddenDeathStarted`.
--
-- A mode with `botOpponent` also gets one `Combatant` per session: it has a
-- score row and can win, but is not on the roster, so it neither fills a
-- seat nor receives remotes.
--
-- Usage:
--   local session = RoundManager.new({ arenaId = "Default", ... })
--   session:addPlayer(player)  -- roster drives broadcasts, scores + the min-player gate
--   session:start()            -- begins the loop
--   session:disable()          -- halts the loop (reversible)
--   session:destroy()          -- disable + drop all state (permanent)
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combatant = require(ReplicatedStorage.Shared.GameMode.Combatant)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)

local ScoreTracker = require(script.Parent.ScoreTracker)
local StartHold = require(script.Parent.Parent.StartHold)

local log = Logger.new("RoundManager")

local RoundState = GameModeConstants.RoundState
local RoundOutcome = GameModeConstants.RoundOutcome

export type Dependencies = {
	-- Identifies the arena slot this session runs in.
	arenaId: string,
	gameStateChangedRemote: RemoteEvent,
	roundStartedEvent: BindableEvent,
	roundEndedEvent: BindableEvent,
	-- (arenaId, startedAt) as a round's sudden death begins. Only a mode with
	-- `suddenDeath` needs it.
	suddenDeathStartedEvent: BindableEvent?,
	modeDefinition: any, -- GameModeDefinition table
	-- Fired once the PostRound wait is over (run out, or cut short by an
	-- empty roster) while the session is still live, with the roster as it stands. SessionRegistry uses it
	-- to send a finished round's players home (Phase 6 stage 5); this
	-- file stays ignorant of what "home" is.
	onIntermissionEnd: ((roster: { Player }) -> ())?,
}

local RoundManager = {}
RoundManager.__index = RoundManager

export type RoundManager = typeof(setmetatable(
	{} :: {
		arenaId: string,
		_refs: Dependencies,
		_roster: { [Player]: true },
		_scoreTracker: ScoreTracker.ScoreTracker,
		_opponent: Combatant.Combatant?,
		_currentState: string,
		_timeRemaining: number,
		-- The round is Active and its opening has not been ended yet.
		_opening: boolean,
		-- The latest `holdFor`; only it lets its players go.
		_holds: number,
		-- When that is (os.clock).
		_heldUntil: number,
		-- This round's `shortenIntermission`, if any.
		_intermissionMaxSec: number?,
		-- When this round's sudden death began (workspace:GetServerTimeNow()).
		-- Kept through PostRound: nobody comes back then either.
		_suddenDeathAt: number?,
		-- Who was down as it began and has their one way back still to come,
		-- and until when (os.clock) that is waited for.
		_returning: { [Player]: true },
		_returnBy: number,
		_running: boolean,
		_destroyed: boolean,
		-- Bumped on every `start()`. The round loop captures its value and
		-- checks it at every await point, so a `disable()` immediately
		-- followed by a `start()` cannot leave the old loop running
		-- alongside the new one.
		_generation: number,
		_thread: thread?,
		-- Callbacks that have thrown this round, so one that throws every
		-- tick is logged once a round.
		_failedCallbacks: { [string]: true },
	},
	RoundManager
))

function RoundManager.new(dependencies: Dependencies): RoundManager
	local config = dependencies.modeDefinition.getConfig()
	local self = setmetatable({
		arenaId = dependencies.arenaId,
		_refs = dependencies,
		_roster = {},
		_scoreTracker = ScoreTracker.new({}, dependencies.arenaId, config.countsForLeaderstats),
		_opponent = if config.botOpponent then Combatant.new() else nil,
		_currentState = RoundState.WaitingForPlayers,
		_timeRemaining = 0,
		_opening = false,
		_holds = 0,
		_heldUntil = 0,
		_intermissionMaxSec = nil,
		_suddenDeathAt = nil,
		_returning = {},
		_returnBy = 0,
		_running = false,
		_destroyed = false,
		_generation = 0,
		_thread = nil,
		_failedCallbacks = {},
	}, RoundManager)

	if self._opponent then
		self._scoreTracker:addPlayer(self._opponent)
	end

	log:info(string.format("[%s] Session created with mode: %s",
		self.arenaId, tostring(dependencies.modeDefinition.name)))

	return self
end

----------------------------------------------------------------------
-- Roster
----------------------------------------------------------------------
-- The set of players this session owns. Everything that used to reach for
-- `Players:GetPlayers()` reads this instead, so a second session's round
-- state never reaches players who aren't in it. The score tracker's
-- membership follows the roster exactly.

function RoundManager.addPlayer(self: RoundManager, player: Player)
	if self._destroyed then
		log:warn(string.format("[%s] addPlayer on a destroyed session: %s", self.arenaId, player.Name))
		return
	end
	self._roster[player] = true
	self._scoreTracker:addPlayer(player)
end

function RoundManager.removePlayer(self: RoundManager, player: Player)
	if self._roster[player] and player.Character then
		StartHold.release(player.Character)
	end
	self._roster[player] = nil
	self._returning[player] = nil
	self._scoreTracker:removePlayer(player)
end

-- A roster member's character now stands in the arena. In a mode that
-- `holdsUntilStart` it stays on that spot until the round is Active, and in one
-- that `holdsThroughOpening` until the opening ends. Someone who respawns during
-- a `holdFor` joins it: they are watching too.
function RoundManager.onPlaced(self: RoundManager, player: Player)
	local character = player.Character
	if not character or not self._roster[player] then
		return
	end
	self._returning[player] = nil
	if self:isOpening() or os.clock() < self._heldUntil or (self:_isBeforeStart() and self._refs.modeDefinition.getConfig().holdsUntilStart) then
		StartHold.hold(character)
	end
end

function RoundManager._isBeforeStart(self: RoundManager): boolean
	return self._currentState == RoundState.WaitingForPlayers or self._currentState == RoundState.Countdown
end

-- Is a player placed now here for the round's opening? Always false in a mode
-- without one (`holdsThroughOpening`).
function RoundManager.isOpening(self: RoundManager): boolean
	return self._refs.modeDefinition.getConfig().holdsThroughOpening == true
		and (self._opening or self:_isBeforeStart())
end

-- The opening is over: everyone may move. Called by whoever runs it, and safe
-- to call when there is none.
function RoundManager.endOpening(self: RoundManager)
	if self._opening then
		self._opening = false
		self:_releaseRoster()
	end
end

-- Keeps everyone alive in the arena where they stand for `seconds`, to watch
-- something. Does nothing once the round is over and gone: an opening has its
-- own hold, and its own end.
function RoundManager.holdFor(self: RoundManager, seconds: number)
	if self._destroyed or self:isOpening() then
		return
	end
	self._heldUntil = os.clock() + seconds
	self._holds += 1
	local hold = self._holds
	for player in self._roster do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character and humanoid and humanoid.Health > 0 then
			StartHold.hold(character)
		end
	end
	task.delay(seconds, function()
		if self._holds == hold and not self:isOpening() then
			self:_releaseRoster()
		end
	end)
end

-- Ends a `holdFor` early. Safe to call when there is none.
function RoundManager.endHold(self: RoundManager)
	if os.clock() >= self._heldUntil then
		return
	end
	self._heldUntil = 0
	self._holds += 1
	if not self:isOpening() then
		self:_releaseRoster()
	end
end

-- This round's PostRound wait has at most `seconds` left to run, from now or
-- from its start if the round has not ended yet: a boss's death can be skipped
-- before the loop has noticed it.
function RoundManager.shortenIntermission(self: RoundManager, seconds: number)
	self._intermissionMaxSec = seconds
	if self._currentState == RoundState.PostRound then
		self._timeRemaining = math.min(self._timeRemaining, seconds)
	end
end

----------------------------------------------------------------------
-- Sudden death
----------------------------------------------------------------------

function RoundManager.isSuddenDeath(self: RoundManager): boolean
	return self._suddenDeathAt ~= nil
end

-- May a roster member who is down be given a new body? Asked by GameModeService
-- as they die, so a respawn already on its way is not taken back.
function RoundManager.allowsRespawn(self: RoundManager, player: Player): boolean
	return self._suddenDeathAt == nil or self:_isReturning(player)
end

function RoundManager._isReturning(self: RoundManager, player: Player): boolean
	return self._returning[player] == true and os.clock() < self._returnBy
end

-- Still in the fight: alive, or with their last way back to come.
function RoundManager._isStanding(self: RoundManager, player: Player): boolean
	return CharacterRefs.isAlive(player.Character) or self:_isReturning(player)
end

-- How many of the roster are still in the fight.
function RoundManager.standingCount(self: RoundManager): number
	local count = 0
	for player in self._roster do
		if self:_isStanding(player) then
			count += 1
		end
	end
	return count
end

function RoundManager._beginSuddenDeath(self: RoundManager)
	local startedAt = workspace:GetServerTimeNow()
	self._suddenDeathAt = startedAt
	self._timeRemaining = 0
	table.clear(self._returning)
	for player in self._roster do
		if not CharacterRefs.isAlive(player.Character) then
			self._returning[player] = true
		end
	end
	-- A character that never loads must not keep the round open.
	self._returnBy = os.clock() + self._refs.modeDefinition.getConfig().respawnTime
		+ GameModeConstants.CHARACTER_LOAD_TIMEOUT_SEC
	log:info(string.format("[%s] Sudden death: %d of %d still in", self.arenaId, self:standingCount(), self:getPlayerCount()))
	local started = self._refs.suddenDeathStartedEvent
	if started then
		started:Fire(self.arenaId, startedAt)
	end
end

function RoundManager._clearSuddenDeath(self: RoundManager)
	self._suddenDeathAt = nil
	table.clear(self._returning)
end

function RoundManager._releaseRoster(self: RoundManager)
	for player in self._roster do
		if player.Character then
			StartHold.release(player.Character)
		end
	end
end

function RoundManager.hasPlayer(self: RoundManager, player: Player): boolean
	return self._roster[player] == true
end

function RoundManager.getPlayers(self: RoundManager): { Player }
	local players: { Player } = {}
	for player in self._roster do
		table.insert(players, player)
	end
	return players
end

function RoundManager.getPlayerCount(self: RoundManager): number
	local count = 0
	for _ in self._roster do
		count += 1
	end
	return count
end

-- The session's bot opponent; nil unless the mode config says `botOpponent`.
function RoundManager.getOpponent(self: RoundManager): Combatant.Combatant?
	return self._opponent
end

-- Everyone who can fight in this session: the roster plus the opponent.
function RoundManager.getCombatants(self: RoundManager): { ScoreTracker.ScoreKey }
	local combatants: { ScoreTracker.ScoreKey } = self:getPlayers() :: any
	if self._opponent then
		table.insert(combatants, self._opponent)
	end
	return combatants
end

----------------------------------------------------------------------
-- Scores
----------------------------------------------------------------------

function RoundManager.getScoreTracker(self: RoundManager): ScoreTracker.ScoreTracker
	return self._scoreTracker
end

-- A kill whose victim is on this roster, or is this session's opponent.
-- Returns the assistants credited.
function RoundManager.recordKill(self: RoundManager, killer: ScoreTracker.ScoreKey?, victim: ScoreTracker.ScoreKey, cause: string): { Player }
	return self._scoreTracker:recordKill(killer, victim, cause)
end

----------------------------------------------------------------------
-- Loop liveness
----------------------------------------------------------------------
-- Single predicate for "should the loop that started at `generation` keep
-- going". Every await point in the state machine is a `task.wait` guarded by
-- this, which is what makes the flag-based `disable()` sufficient on its own.

function RoundManager._isLive(self: RoundManager, generation: number): boolean
	return self._running and not self._destroyed and self._generation == generation
end

----------------------------------------------------------------------
-- Callback supervision
----------------------------------------------------------------------
-- Runs a callback this file does not own and returns its results, or
-- nothing if it threw.
function RoundManager._guarded(self: RoundManager, name: string, callback: (...any) -> ...any, ...: any): ...any
	local results = table.pack(pcall(callback, ...))
	if results[1] then
		return table.unpack(results, 2, results.n)
	end
	if not self._failedCallbacks[name] then
		self._failedCallbacks[name] = true
		log:error(string.format("[%s] %s failed: %s", self.arenaId, name, tostring(results[2])))
	end
	return
end

----------------------------------------------------------------------
-- State broadcast
----------------------------------------------------------------------

function RoundManager._broadcastState(self: RoundManager, winnerId: number?, winnerName: string?, outcome: string?, timeAdded: number?)
	if self._destroyed then
		return
	end

	local remote = self._refs.gameStateChangedRemote
	if not remote then
		return
	end

	local config = self._refs.modeDefinition.getConfig()
	local payload = {
		roundState = self._currentState,
		timeRemaining = self._timeRemaining,
		-- Absent when the mode runs no timer. RoundTimerGui hides itself on
		-- that, instead of reading a global flag that could only ever be
		-- right for one session at a time.
		timeLimit = config.timeLimit,
		winnerId = winnerId,
		winnerName = winnerName,
		-- Why the round ended (GameModeConstants.RoundOutcome), PostRound
		-- only. The round-over card turns it into copy.
		outcome = outcome,
		-- DeathScreenGui reads this instead of keeping its own copy of the
		-- mode's respawn delay (see chunk 2 — one RESPAWN_TIME).
		respawnTime = config.respawnTime,
		-- Whether this roster leaves the arena when the intermission ends.
		-- The result card says "Back to the hub" or "Next round" off it.
		returnsToHub = self._refs.onIntermissionEnd ~= nil,
		-- Seconds just put on the clock (`extendTime`), on that broadcast only.
		timeAdded = timeAdded,
		-- The round is in sudden death: since when (GetServerTimeNow), how many
		-- of how many are still in it, and, per player, whether they are out.
		suddenDeathAt = self._suddenDeathAt,
		standing = if self._suddenDeathAt then self:standingCount() else nil,
		teamSize = if self._suddenDeathAt then self:getPlayerCount() else nil,
		isOut = nil :: boolean?,
	}

	-- Per-roster `FireClient`, not `FireAllClients`: with more than one
	-- session live, a duellist would otherwise receive the boss arena's
	-- round state. GameStateGui, RoundTimerGui and DeathScreenGui consume
	-- this payload.
	for player in self._roster do
		if player.Parent then
			if self._suddenDeathAt then
				payload.isOut = not self:_isStanding(player)
			end
			remote:FireClient(player, payload)
		end
	end
end

----------------------------------------------------------------------
-- State handlers
----------------------------------------------------------------------

function RoundManager._waitForPlayers(self: RoundManager, generation: number)
	self._currentState = RoundState.WaitingForPlayers
	log:info(string.format("[%s] Waiting for players... (need %d)",
		self.arenaId, self:minPlayers()))
	self:_broadcastState()

	while self:_isLive(generation) do
		-- Roster count, not the server population: another session's players
		-- must not be able to start this one's round.
		if self:getPlayerCount() >= self:minPlayers() then
			return
		end
		self:_broadcastState()
		-- A second, or as soon as somebody arrives: they are looking at an
		-- arena where nothing has begun.
		local waitedSec = 0
		while waitedSec < 1 and self:_isLive(generation) and self:getPlayerCount() < self:minPlayers() do
			waitedSec += task.wait(GameModeConstants.ROSTER_POLL_SEC)
		end
	end
end

function RoundManager._countdown(self: RoundManager, generation: number)
	local countdownSec: number? = self._refs.modeDefinition.getConfig().countdownSec
	if not countdownSec or countdownSec <= 0 then
		log:info(string.format("[%s] Mode has no countdown — skipping", self.arenaId))
		return
	end

	self._currentState = RoundState.Countdown
	self._timeRemaining = countdownSec
	log:info(string.format("[%s] Countdown: %d seconds", self.arenaId, self._timeRemaining))

	-- Abandoned as soon as the roster can no longer start the round: the
	-- loop goes back to waiting and the seats reopen at once.
	while self:_isLive(generation) and self._timeRemaining > 0 and self:getPlayerCount() >= self:minPlayers() do
		self:_broadcastState()
		task.wait(1)
		self._timeRemaining -= 1
	end

	if not self:_isLive(generation) then
		return
	end

	self:_broadcastState()
end

-- Returns the winning user id (nil for none) and the outcome id.
function RoundManager._activeRound(self: RoundManager, generation: number): (number?, string?)
	self._currentState = RoundState.Active
	local config = self._refs.modeDefinition.getConfig()
	-- Absent means unlimited: the round runs until the score limit is hit
	-- or the session is disabled.
	local timeLimit: number? = config.timeLimit
	self._timeRemaining = timeLimit or 0

	-- Reset this session's scores and notify. Only this roster's scores
	-- are in the tracker, so another arena's round is untouched.
	self._scoreTracker:reset()
	table.clear(self._failedCallbacks)
	self:_guarded("onRoundStart", self._refs.modeDefinition.onRoundStart, self.arenaId)
	-- The roster rides along for the same reason the score reset is per
	-- session: a round belongs to this arena, not to the server.
	-- EconomyService zeroes each member's energy ledger off this, mirroring
	-- the client's own reset on the transition into Active. The arena id
	-- rides along too (chunk 9): the boss and NPC services build their
	-- per-arena sets off it, and an empty roster — the Default round
	-- starts at boot with nobody in it — cannot name the arena on its own.
	self._opening = config.holdsThroughOpening == true
	self._intermissionMaxSec = nil
	self:_clearSuddenDeath()
	self._refs.roundStartedEvent:Fire(self:getPlayers(), self.arenaId)
	if not self._opening then
		self:_releaseRoster()
	end
	local openingSec = 0

	log:info(string.format("[%s] Round started! Timer: %s Score limit: %s",
		self.arenaId,
		timeLimit and (timeLimit .. "s") or "none",
		tostring(config.scoreLimit)))
	self:_broadcastState()

	while self:_isLive(generation) do
		task.wait(1)
		if not self:_isLive(generation) then
			break
		end

		if self._opening then
			openingSec += 1
			if openingSec >= GameModeConstants.OPENING_MAX_SEC then
				log:warn(string.format("[%s] Nobody ended the opening in %ds — releasing the roster", self.arenaId, openingSec))
				self:endOpening()
			end
		end

		local isOutOfTime = false
		if timeLimit and not self._suddenDeathAt then
			self._timeRemaining -= 1
			isOutOfTime = self._timeRemaining <= 0
			if isOutOfTime and not config.suddenDeath then
				break
			end
		end

		-- Check win condition each tick, against this session's scores only.
		local scores = self._scoreTracker:getAllScores()
		local shouldEnd, winnerId, outcome =
			self:_guarded("checkWinCondition", self._refs.modeDefinition.checkWinCondition, scores, self.arenaId)
		if shouldEnd then
			log:info(string.format("[%s] Win condition met! Winner: %s (%s)",
				self.arenaId,
				winnerId and ("UserId=" .. winnerId) or "none",
				tostring(outcome)))
			return winnerId, outcome
		end

		-- After the win check: an objective met in the clock's last second is
		-- a win, not a sudden death.
		if isOutOfTime then
			self:_beginSuddenDeath()
		end
		if self._suddenDeathAt and self:standingCount() == 0 then
			-- The last blow of each side can land in one frame, and the mode
			-- hears of the objective a moment after it happens.
			task.wait(GameModeConstants.LAST_STAND_SETTLE_SEC)
			break
		end

		-- Broadcast time update every second
		self:_broadcastState()
	end

	-- Halted mid-round rather than reaching the time limit — there is no
	-- winner to resolve, and the caller is about to break out anyway.
	if not self:_isLive(generation) then
		return nil, nil
	end

	-- Time ran out, or nobody survived sudden death — ask the mode who's
	-- leading, and what to call it.
	local scores = self._scoreTracker:getAllScores()
	local leaderId, outcome =
		self:_guarded("getRoundLeader", self._refs.modeDefinition.getRoundLeader, scores, self.arenaId)
	return leaderId, outcome or RoundOutcome.TimeUp
end

function RoundManager._postRound(self: RoundManager, generation: number, winnerId: number?, winnerName: string?, outcome: string?)
	self._currentState = RoundState.PostRound
	-- A mode may give an outcome longer, for an ending that is worth watching.
	local byOutcome: { [string]: number } = self._refs.modeDefinition.getConfig().intermissionSecByOutcome or {}
	self._timeRemaining = math.min(
		(outcome and byOutcome[outcome]) or GameModeConstants.INTERMISSION_DURATION,
		self._intermissionMaxSec or math.huge
	)
	self:endOpening()

	self:_guarded("mode onRoundEnd", self._refs.modeDefinition.onRoundEnd, self.arenaId)
	self._refs.roundEndedEvent:Fire(winnerId, winnerName, self.arenaId, outcome)

	log:info(string.format("[%s] Round over! Winner: %s (%s). Intermission: %ds",
		self.arenaId, winnerName or "none", tostring(outcome), self._timeRemaining))

	self:_broadcastState(winnerId, winnerName, outcome)

	-- Nobody left to read the result card means nothing to wait for: the
	-- next player must not queue behind an empty room.
	while self:_isLive(generation) and self._timeRemaining > 0 and self:getPlayerCount() > 0 do
		task.wait(1)
		self._timeRemaining -= 1
		self:_broadcastState(winnerId, winnerName, outcome)
	end
end

----------------------------------------------------------------------
-- Main loop
----------------------------------------------------------------------

function RoundManager._roundLoop(self: RoundManager, generation: number)
	while self:_isLive(generation) do
		self:_waitForPlayers(generation)
		if not self:_isLive(generation) then break end

		self:_countdown(generation)
		if not self:_isLive(generation) then break end

		-- Somebody left during the countdown (a duellist stepping back onto
		-- the return pad, a disconnect). Going Active short-handed would end
		-- the round on its first tick with a winner who never fought; wait
		-- for the roster to fill again instead.
		if self:getPlayerCount() < self:minPlayers() then
			log:info(string.format("[%s] Roster fell to %d during the countdown — back to waiting",
				self.arenaId, self:getPlayerCount()))
			continue
		end

		local winnerId, outcome = self:_activeRound(generation)
		if not self:_isLive(generation) then break end

		-- Resolve the winner's display name. Scans the roster and the
		-- opponent: a winner of this round is by definition one of them.
		local winnerName: string? = nil
		if winnerId then
			for _, combatant in self:getCombatants() do
				if combatant.UserId == winnerId then
					winnerName = combatant.Name
					break
				end
			end
		end

		self:_postRound(generation, winnerId, winnerName, outcome)
		if not self:_isLive(generation) then break end

		-- The intermission is over rather than halted. Whoever owns
		-- the session decides where these players go before the loop
		-- returns to WaitingForPlayers.
		if self._refs.onIntermissionEnd then
			self:_guarded("onIntermissionEnd", self._refs.onIntermissionEnd, self:getPlayers())
		end
		-- Only now: nobody who is out respawns before they are sent home. Left
		-- standing it would keep the arena closed to the next players.
		self:_clearSuddenDeath()
	end

	log:info(string.format("[%s] Round loop stopped", self.arenaId))
end

-- Runs the loop until it is halted, starting it again after a throw the
-- callback guard did not cover.
function RoundManager._superviseLoop(self: RoundManager, generation: number)
	while self:_isLive(generation) do
		local ok, trace = xpcall(function()
			self:_roundLoop(generation)
		end, function(err: any): string
			return debug.traceback(tostring(err))
		end)
		if ok or not self:_isLive(generation) then
			return
		end

		log:error(string.format("[%s] Round loop failed, restarting in %ds: %s",
			self.arenaId, GameModeConstants.ROUND_LOOP_RESTART_DELAY_SEC, tostring(trace)))
		local wasActive = self:isActive()
		local wasSuddenDeath = self._suddenDeathAt ~= nil
		self._currentState = RoundState.WaitingForPlayers
		self._timeRemaining = 0
		self:endOpening()
		-- Whoever built something for the round has to hear it is over, or
		-- the next RoundStarted finds it still standing.
		if wasActive then
			self._refs.roundEndedEvent:Fire(nil, nil, self.arenaId, nil)
		end
		-- Whoever is out has no respawn coming; going home gives them a body.
		if wasSuddenDeath and self._refs.onIntermissionEnd then
			self:_guarded("onIntermissionEnd", self._refs.onIntermissionEnd, self:getPlayers())
		end
		self:_clearSuddenDeath()
		task.wait(GameModeConstants.ROUND_LOOP_RESTART_DELAY_SEC)
	end
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

function RoundManager.getArenaId(self: RoundManager): string
	return self.arenaId
end

-- The mode definition this session runs. With two sessions live, "the
-- active mode" stops being a single answer: a player's respawn time and
-- kill credit come from *their* session's mode, not from whichever one the
-- server booted with.
function RoundManager.getMode(self: RoundManager): any
	return self._refs.modeDefinition
end

function RoundManager.getState(self: RoundManager): string
	return self._currentState
end

function RoundManager.getTimeRemaining(self: RoundManager): number
	return self._timeRemaining
end

-- Put time on a running, timed round, never leaving more than
-- `maxRemainingSec` on the clock, and tell the roster at once. Returns the
-- seconds added.
function RoundManager.extendTime(self: RoundManager, seconds: number, maxRemainingSec: number): number
	if not self:isActive() or self._suddenDeathAt or not self._refs.modeDefinition.getConfig().timeLimit then
		return 0
	end
	local added = math.floor(math.min(seconds, maxRemainingSec - self._timeRemaining))
	if added <= 0 then
		return 0
	end
	self._timeRemaining += added
	log:info(string.format("[%s] +%ds on the clock (%ds left)", self.arenaId, added, self._timeRemaining))
	self:_broadcastState(nil, nil, nil, added)
	return added
end

function RoundManager.isActive(self: RoundManager): boolean
	return self._currentState == RoundState.Active
end

-- Roster size the round waits for. From the mode config; absent means
-- the global MIN_PLAYERS (1 — a lone player never waits).
function RoundManager.minPlayers(self: RoundManager): number
	local configured: number? = self._refs.modeDefinition.getConfig().minPlayers
	return configured or GameModeConstants.MIN_PLAYERS
end

-- How many more players this session will take right now. What
-- LobbyService asks before moving anyone out of a portal queue.
--
--   PostRound            → 0. The intermission is about to send everyone
--                          home; a transfer now would land and bounce.
--   sudden death         → 0. Nobody new joins the end of a fight.
--   no maxPlayers        → unbounded. Drop-in co-op: join the fight in
--                          progress (Phase 6 stage 5, decision 5).
--   maxPlayers, Waiting  → the empty seats.
--   maxPlayers, running  → 0. A capped round fills before it starts, so
--                          nobody lands in a duel already under way.
function RoundManager.freeSeats(self: RoundManager): number
	if self._destroyed or self._currentState == RoundState.PostRound or self._suddenDeathAt then
		return 0
	end
	local maxPlayers: number? = self._refs.modeDefinition.getConfig().maxPlayers
	if not maxPlayers then
		return math.huge
	end
	if self._currentState ~= RoundState.WaitingForPlayers then
		return 0
	end
	return math.max(0, maxPlayers - self:getPlayerCount())
end

function RoundManager.start(self: RoundManager)
	if self._destroyed then
		log:warn(string.format("[%s] Cannot start a destroyed session", self.arenaId))
		return
	end
	if self._running then
		log:warn(string.format("[%s] Already running", self.arenaId))
		return
	end

	self._running = true
	self._generation += 1

	local generation = self._generation
	self._thread = task.spawn(function()
		self:_superviseLoop(generation)
	end)

	log:info(string.format("[%s] Started", self.arenaId))
end

-- Reversible halt (the old singleton's `stop()`). Clearing `_running` is the
-- only stop signal the loop needs: every await point is a `task.wait` inside
-- an `_isLive` check, so the loop unwinds itself within a second.
--
-- Deliberately NOT `task.cancel(self._thread)`, which the singleton also did.
-- Cancelling a thread parked in `task.wait` is redundant with the flag and
-- adds failure modes the flag does not have: `task.cancel` errors on a thread
-- that has already finished (the old `stop()` never cleared `roundThread` on
-- natural exit, so a second `stop()` would have thrown), it errors if a mode
-- callback such as `onRoundEnd` ever calls back into the session from the
-- round thread itself, and it tears the machine down between statements
-- rather than at a checkpoint. The one thing cancel bought — no overlap
-- between an old loop and a `start()` issued in the same second — is covered
-- by `_generation`.
--
-- A round stopped while Active still gets the mode's `onRoundEnd`: a mode keeps
-- per-arena state from `onRoundStart` on, and the halted loop never reaches
-- `_postRound` to drop it. No RoundEnded is fired; see ArenaInstancer.close.
function RoundManager.disable(self: RoundManager)
	if self._currentState == RoundState.Active then
		self:_guarded("mode onRoundEnd", self._refs.modeDefinition.onRoundEnd, self.arenaId)
	end
	self._opening = false
	self:_clearSuddenDeath()
	self:_releaseRoster()
	self._running = false
	self._thread = nil
	self._currentState = RoundState.WaitingForPlayers
	self._timeRemaining = 0
	log:info(string.format("[%s] Disabled", self.arenaId))
end

-- Permanent teardown. `_refs` is deliberately left in place: a loop halted by
-- `disable()` above is still parked in a `task.wait` and will touch it once
-- more on its way out. The instance is dropped by its owner, so the
-- dependency table goes with it; the roster and the tracker are what hold
-- references worth clearing eagerly.
function RoundManager.destroy(self: RoundManager)
	if self._destroyed then
		return
	end

	self:disable()
	self._destroyed = true
	table.clear(self._roster)
	self._opponent = nil
	self._scoreTracker:destroy()

	log:info(string.format("[%s] Destroyed", self.arenaId))
end

return RoundManager

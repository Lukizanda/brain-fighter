--!strict

----------------------------------------------------------------------
-- BossService
----------------------------------------------------------------------
-- Top-level boss lifecycle: spawn → tick → death → respawn, one cycle
-- per arena session.
--
-- Responsibilities:
--   - Find the arena's BossPoint in Workspace (a BasePart named BossPoint
--     whose ArenaId attribute names the arena)
--   - Resolve boss type via BossPoint:GetAttribute("BossType"), fallback to DEFAULT_TYPE
--   - Build the Boss Model via BossSpawner and stamp it with the ArenaId
--   - Create a BossController and run it on Heartbeat
--   - Forward boss HP changes to the arena's roster via BossHealthChanged
--   - Forward phase changes via BossPhaseChanged
--   - Handle boss death: destroy controller, pause, respawn
--   - Start the cycle on the arena's RoundStarted, stop it on RoundEnded
--   - Entrance: for a boss type with `entranceDelaySec`, the FIRST boss of a
--     cycle is asleep when the round starts and wakes over that many seconds
--     while its story is told (Scripts/BossEntrance). The round holds its
--     players on marks facing it until `endOpening`. A type with no delay,
--     and every respawn, is up and fighting at once.
--
-- Death handling: Boss is NOT tagged "Damageable" — BossService owns
-- the full lifecycle so DeathHandler won't respawn or create templates.
-- humanoid.Died fires naturally when health reaches 0 (from SpellExecutor
-- direct writes or applyDamage.process firearm hits).
--
-- Per-arena (refactor chunk 9). The boss used to be found once at boot as
-- `workspace.BossPoint` and lived for the server's lifetime, hunting
-- whoever was closest on the server. It is now created for an arena when
-- that arena's round starts — or at boot for a session already Active,
-- since the Default round starts during GameModeService's boot — and
-- torn down when the round ends. The Model carries the arena's ArenaId,
-- which is what scopes it: Perception (shared with the NPC system) scans
-- only that arena's roster, and the Hittables filter every skill reads
-- keeps its fire inside the arena. A hub player is never a boss target
-- because no boss carries `Lobby`.
--
-- Audience (Phase 6 stage 3): BossHealthChanged and BossPhaseChanged draw
-- the BossHudGui, so they are screen-space — a duellist receiving them gets
-- a boss health bar over a fight that has no boss in it. The audience is
-- the roster of the BossPoint's arena, resolved per fire because a roster
-- changes under a long-lived boss. Stage 5's `Modes/PvEBoss.luau` takes
-- ownership of the boss arena and sets the attribute rather than
-- inheriting the default; nothing below has to change for it. See
-- `wiki/design/lobby.md` § Broadcast audience.
----------------------------------------------------------------------

local Players             = game:GetService("Players")
local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local RunService          = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local BossConfig        = require(ReplicatedStorage.Shared.Boss.BossConfig)
local BossLocator       = require(ReplicatedStorage.Shared.Boss.BossLocator)
local EntranceConstants = require(ReplicatedStorage.Shared.Boss.BossEntranceConstants)
local BossTypes         = require(ReplicatedStorage.Shared.Boss.BossTypes)
local Arena             = require(ReplicatedStorage.Shared.GameMode.Arena)
local BroadcastAudience = require(ReplicatedStorage.Shared.GameMode.BroadcastAudience)
local Logger            = require(ReplicatedStorage.Shared.Core.Logger)
local VfxBroadcast      = require(ReplicatedStorage.Shared.Vfx.VfxBroadcast)

local BossDeath      = require(script.Parent.Scripts.BossDeath)
local BossEntrance   = require(script.Parent.Scripts.BossEntrance)
local SkipBallot     = require(script.Parent.Scripts.SkipBallot)
local BossFights     = require(script.Parent.Scripts.BossFights)
local BossHudSync    = require(script.Parent.Scripts.BossHudSync)
local BossSpawner    = require(script.Parent.Scripts.BossSpawner)
local BossController = require(script.Parent.Scripts.BossController)

-- Which sessions exist and whether their round is running, for the boot
-- reconcile. Called, never written to.
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local bossEvents        = ReplicatedStorage.Shared.Boss.BossEvents
local BossHealthChanged = bossEvents.BossHealthChanged :: RemoteEvent
local BossPhaseChanged  = bossEvents.BossPhaseChanged  :: RemoteEvent
-- The fight just grew: (fighters, addedHealth). Draws the bar's pulse.
local BossGrew          = bossEvents.BossGrew          :: RemoteEvent
-- Server-side fact for the game mode: this arena's boss died. PvEBoss
-- ends its round on it (Phase 6 stage 5). Fired after the client
-- sentinels so the HUD and the mode see the same event order.
local BossDefeated      = bossEvents.BossDefeated      :: BindableEvent

local gameModeEvents    = ServerScriptService.Server.GameMode.Events
local roundStartedEvent = gameModeEvents.RoundStarted :: BindableEvent
local roundEndedEvent   = gameModeEvents.RoundEnded :: BindableEvent

local log = Logger.new("BossService")

-- phaseIndex = 0 is the client sentinel meaning "boss defeated / no boss"
local PHASE_DEFEATED      = 0
local HEALTH_THROTTLE_SEC = 0.1  -- max frequency of BossHealthChanged fires
-- Seconds before retrying a spawn that was refused or came out broken.
local SPAWN_RETRY_SEC     = 5

type BossControllerInstance = BossController.BossControllerInstance
type BossTypeSpec = BossTypes.BossTypeSpec

-- One arena's boss lifecycle: everything a stop has to undo.
type Cycle = {
	arenaId: string,
	bossPoint: BasePart,
	boss: Model?,
	controller: BossControllerInstance?,
	heartbeatConn: RBXScriptConnection?,
	-- The pending retry, respawn or entrance timer, so a round ending
	-- mid-wait doesn't spawn a boss into an arena with no round.
	pendingThread: thread?,
	-- What `pendingThread` will run and when (os.clock), kept while the
	-- service is disabled so `enable` can schedule the rest of the wait.
	pendingRun: (() -> ())?,
	pendingDueAt: number,
	-- The last spawn was aborted, so the next abort gives up.
	retriedAbort: boolean,
	-- Open while the entrance can be skipped.
	skipBallot: SkipBallot.Ballot?,
	stopped: boolean,
}

local cycles: { [string]: Cycle } = {}
local eventConns: { RBXScriptConnection } = {}

-- The boss type a BossPoint names, with the registry entry behind it.
-- Read per cycle, so retagging the point takes effect on the next one.
local function resolveBossType(bossPoint: BasePart): (string, BossTypeSpec)
	local typeName = tostring(bossPoint:GetAttribute("BossType") or BossConfig.DEFAULT_TYPE)
	local typeSpec = BossConfig.BOSS_TYPES[typeName]
	assert(typeSpec, "Unknown boss type: " .. typeName)
	return typeName, typeSpec
end

-- The arena's fight scale for the bar's "×N"; 1 with no fight.
local function scaleOf(arenaId: string): number
	local fight = BossFights.get(arenaId)
	return if fight then fight.fighters else 1
end

-- ---------------------------------------------------------------
-- Pending spawns
-- ---------------------------------------------------------------

-- Every wait that ends in a spawn (retry, respawn, entrance) goes through
-- here. A cycle has at most one.
local function schedule(cycle: Cycle, delaySec: number, run: () -> ())
	cycle.pendingRun = run
	cycle.pendingDueAt = os.clock() + delaySec
	cycle.pendingThread = task.delay(delaySec, function()
		cycle.pendingThread = nil
		cycle.pendingRun = nil
		run()
	end)
end

-- Stop the wait but remember what it was for.
local function pausePending(cycle: Cycle)
	local pending = cycle.pendingThread
	if pending then
		cycle.pendingThread = nil
		pcall(task.cancel, pending)
	end
end

local function cancelPending(cycle: Cycle)
	pausePending(cycle)
	cycle.pendingRun = nil
end

local function closeSkip(cycle: Cycle)
	local ballot = cycle.skipBallot
	if ballot then
		cycle.skipBallot = nil
		SkipBallot.close(ballot)
	end
end

local startBossCycle: (cycle: Cycle) -> ()

-- Takes the corpse away once its death has been seen: a round ends within a
-- tick of it, and destroying it then would cut the clients' death sequence
-- short (seen 2026-11-18: gone 0.8 s after death).
local corpses: { [string]: Model } = {}

local function clearCorpse(arenaId: string)
	local corpse = corpses[arenaId]
	corpses[arenaId] = nil
	if corpse then
		corpse:Destroy()
	end
end

local function clearCorpseLater(arenaId: string, boss: Model)
	corpses[arenaId] = boss
	task.delay(BossDeath.corpseSec(boss), function()
		if corpses[arenaId] == boss then
			clearCorpse(arenaId)
		end
	end)
end

-- Lets the players go. On every path out of an entrance, and on every start
-- without one: the round holds them until it is told (RoundManager).
local function endOpening(arenaId: string)
	local session = SessionRegistry.forArena(arenaId)
	if session then
		session:endOpening()
	end
end

-- A boss that spawned broken: take it and its fight away and try once more.
-- A second failure in a row leaves the arena without a boss.
local function abortSpawn(cycle: Cycle, boss: Model, reason: string)
	BossFights.stop(cycle.arenaId)
	boss:Destroy()
	cycle.boss = nil
	if cycle.retriedAbort then
		log:error(string.format("[%s] %s again — no boss until the next round", cycle.arenaId, reason))
		return
	end
	cycle.retriedAbort = true
	log:warn(string.format("[%s] %s — retrying once in %d s", cycle.arenaId, reason, SPAWN_RETRY_SEC))
	schedule(cycle, SPAWN_RETRY_SEC, function()
		startBossCycle(cycle)
	end)
end

-- Puts a boss in the arena. It does nothing until `startFight`. Nil when the
-- spawner refused, with a retry scheduled.
local function placeBoss(cycle: Cycle): Model?
	local arenaId = cycle.arenaId
	local _typeName, typeSpec = resolveBossType(cycle.bossPoint)
	local boss = BossSpawner.spawn(cycle.bossPoint, typeSpec)
	if not boss then
		log:warn(string.format("BossSpawner returned nil — retrying in %d s", SPAWN_RETRY_SEC))
		schedule(cycle, SPAWN_RETRY_SEC, function()
			startBossCycle(cycle)
		end)
		return nil
	end

	-- Which arena this boss fights for: Perception's target scope and the
	-- Hittables filter its own skills read.
	boss:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
	cycle.boss = boss
	return boss
end

-- ---------------------------------------------------------------
-- startFight
-- Wires up the lifetime of a boss that is standing in the arena, and
-- starts it acting `headStartSec` later. Called again for each respawn
-- — each call is fully self-contained with its own Heartbeat
-- connection and Died listener, all recorded on the cycle so a stop
-- can undo them.
-- ---------------------------------------------------------------
local function startFight(cycle: Cycle, boss: Model, headStartSec: number)
	local arenaId = cycle.arenaId
	local bossPoint = cycle.bossPoint
	-- The roster behind the id is read at each fire — players join and
	-- leave a session while a boss is alive.
	local function bossAudience(): { Player }
		return BroadcastAudience.forArena(arenaId)
	end

	log:info(string.format("Starting boss cycle in arena %s", arenaId))

	local _typeName, typeSpec = resolveBossType(bossPoint)

	local humanoid = boss:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		abortSpawn(cycle, boss, "Spawned boss has no Humanoid")
		return
	end

	-- The roster's share of health goes on before the controller reads max
	-- health (the ward's line). Later joiners arrive through the callback.
	local controller: BossControllerInstance? = nil
	BossFights.start(arenaId, humanoid, function(report)
		local live = controller
		if not live then
			return
		end
		live:onMaxHealthChanged()
		-- Sent here, not left to HealthChanged: its throttle can drop this one.
		BroadcastAudience.fire(BossHealthChanged, bossAudience(),
			humanoid.Health, humanoid.MaxHealth, live:getPhaseIndex(), report.fighters)
		if report.addedHealth > 0 then
			BroadcastAudience.fire(BossGrew, bossAudience(), report.fighters, report.addedHealth)
		end
	end)

	-- Controller: phase-change callback fires the RemoteEvent
	controller = BossController.new(boss, typeSpec, function(phaseIndex: number, _phaseSpec: any)
		BroadcastAudience.fire(BossPhaseChanged, bossAudience(), phaseIndex)
		log:info("Boss entered phase", phaseIndex)
	end)

	if not controller then
		abortSpawn(cycle, boss, "BossController failed to create")
		return
	end
	cycle.retriedAbort = false
	cycle.controller = controller
	local live = controller :: BossControllerInstance

	-- Announce spawn to the arena
	local spawnAudience = bossAudience()
	BroadcastAudience.fire(BossPhaseChanged, spawnAudience, 1)
	BroadcastAudience.fire(BossHealthChanged, spawnAudience, humanoid.MaxHealth, humanoid.MaxHealth, 1, scaleOf(arenaId))

	-- Throttled HP forwarding
	local lastHealthSendTime = 0

	-- Health is read off the Humanoid, not the event: a rescale raises max
	-- health first, which fires this with the old value, and the throttle
	-- would then drop the right one.
	humanoid.HealthChanged:Connect(function()
		local now = os.clock()
		if now - lastHealthSendTime < HEALTH_THROTTLE_SEC then return end
		lastHealthSendTime = now
		BroadcastAudience.fire(BossHealthChanged, bossAudience(),
			humanoid.Health, humanoid.MaxHealth, live:getPhaseIndex(), scaleOf(arenaId))
	end)

	-- Main tick loop. Until it runs the boss stands and looks about: only
	-- clients move its body, and only the tick attacks, eats or walks.
	local function beginTicking()
		if cycle.controller == live and not cycle.heartbeatConn then
			BossEntrance.letGo(boss)
			BossFights.markActing(arenaId)
			cycle.heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
				live:tick(dt)
			end)
		end
	end
	if headStartSec > 0 then
		schedule(cycle, headStartSec, beginTicking)
	else
		beginTicking()
	end

	-- Death handling
	humanoid.Died:Connect(function()
		if cycle.stopped then
			return
		end
		-- Killed in its head start: the tick must not begin on a dead boss.
		cancelPending(cycle)
		BossFights.markDead(arenaId)
		if cycle.heartbeatConn then
			cycle.heartbeatConn:Disconnect()
			cycle.heartbeatConn = nil
		end
		live:destroy()
		cycle.controller = nil
		BossDeath.begin(boss, arenaId)

		-- Signal defeat (phaseIndex 0 = no boss)
		local deathAudience = bossAudience()
		BroadcastAudience.fire(BossHealthChanged, deathAudience, 0, humanoid.MaxHealth, PHASE_DEFEATED)
		BroadcastAudience.fire(BossPhaseChanged, deathAudience, PHASE_DEFEATED)
		BossDefeated:Fire(arenaId)

		-- The respawn below is what an idle (NoOp) arena wants. A PvEBoss
		-- arena's round ends on the Fire above within one RoundManager tick,
		-- and its RoundEnded reaches stopArena, which cancels this timer.
		local respawnSec = BossDeath.respawnDelaySec(boss, typeSpec.respawnDelaySec)
		log:info(string.format("[%s] Boss defeated — respawning in %.1f s", arenaId, respawnSec))
		clearCorpseLater(arenaId, boss)

		-- Respawn cycle
		schedule(cycle, respawnSec, function()
			startBossCycle(cycle)
		end)
	end)

	log:info(string.format("[%s] Boss cycle running", arenaId))
end

-- A boss that is up and fighting at once: a respawn, a retry, or a type
-- without an entrance.
function startBossCycle(cycle: Cycle)
	if cycle.stopped then
		return
	end
	local boss = placeBoss(cycle)
	if boss then
		startFight(cycle, boss, 0)
	end
end

-- ---------------------------------------------------------------
-- Entrance
-- The first boss of a cycle: asleep in the arena, its story told, awake.
-- ---------------------------------------------------------------

-- Runs `steps` one after another, each `after` seconds behind the last. They
-- are the cycle's one pending wait, so a stop or a pause catches them all.
type Step = { after: number, run: () -> () }

local function runSteps(cycle: Cycle, steps: { Step }, index: number)
	local current = steps[index]
	if not current then
		return
	end
	schedule(cycle, math.max(0, current.after), function()
		-- A cycle stopped in the frame the timer fires must not go on.
		if cycle.stopped then
			return
		end
		-- Next first: a step may schedule something of its own.
		runSteps(cycle, steps, index + 1)
		current.run()
	end)
end

local function beginEntrance(cycle: Cycle, typeSpec: BossTypeSpec)
	local arenaId = cycle.arenaId
	local bossPoint = cycle.bossPoint
	local boss = placeBoss(cycle)
	if not boss then
		endOpening(arenaId)
		return
	end

	local lengthSec, isRepeat = BossEntrance.lengthFor(typeSpec, BroadcastAudience.forArena(arenaId))
	local endsAt = workspace:GetServerTimeNow() + lengthSec
	BossEntrance.layDown(boss, bossPoint, endsAt)
	BossEntrance.showTell(bossPoint, endsAt, isRepeat)
	log:info(string.format("[%s] Entrance — the boss is asleep, the fight starts in %.1f s%s",
		arenaId, lengthSec, if isRepeat then " (seen before)" else ""))

	local function finish()
		closeSkip(cycle)
		BossEntrance.clearTell(bossPoint)
		BossEntrance.markSeen(typeSpec, BroadcastAudience.forArena(arenaId))
		if boss.Parent then
			BossEntrance.getUp(boss)
			startFight(cycle, boss, typeSpec.entranceHeadStartSec or 0)
		else
			log:warn(string.format("[%s] The sleeping boss is gone — spawning another", arenaId))
			startBossCycle(cycle)
		end
		endOpening(arenaId)
	end

	-- Every path that stops or pauses the entrance closes this with it.
	cycle.skipBallot = SkipBallot.open(arenaId, bossPoint, lengthSec, function()
		cancelPending(cycle)
		BossEntrance.wakeNow(boss)
		finish()
	end)

	local stirAfter = math.max(0, lengthSec - EntranceConstants.STIR_BEFORE_END_SEC)
	local roarAfter = math.max(stirAfter, lengthSec - EntranceConstants.ROAR_BEFORE_END_SEC)
	runSteps(cycle, {
		{ after = stirAfter, run = function()
			VfxBroadcast.playAt(EntranceConstants.STIR_VFX, BossEntrance.groundPoint(bossPoint))
		end },
		{ after = roarAfter - stirAfter, run = function()
			VfxBroadcast.playAt(EntranceConstants.ROAR_VFX, BossEntrance.groundPoint(bossPoint))
		end },
		{ after = lengthSec - roarAfter, run = finish },
	}, 1)
end

-- ---------------------------------------------------------------
-- Per-arena start / stop
-- ---------------------------------------------------------------
local function startArena(arenaId: string)
	if cycles[arenaId] then
		log:info(string.format("[%s] Boss cycle already running — leaving it", arenaId))
		return
	end

	local bossPoint = BossLocator.pointFor(arenaId)
	if not bossPoint then
		log:info(string.format("[%s] No %s for this arena — no boss", arenaId, BossLocator.POINT_NAME))
		endOpening(arenaId)
		return
	end

	-- A round can start within seconds of the last one's boss dying.
	clearCorpse(arenaId)
	local _typeName, typeSpec = resolveBossType(bossPoint)

	local cycle: Cycle = {
		arenaId = arenaId,
		bossPoint = bossPoint,
		boss = nil,
		controller = nil,
		heartbeatConn = nil,
		pendingThread = nil,
		pendingRun = nil,
		pendingDueAt = 0,
		retriedAbort = false,
		skipBallot = nil,
		stopped = false,
	}
	cycles[arenaId] = cycle

	if (typeSpec.entranceDelaySec or 0) > 0 then
		beginEntrance(cycle, typeSpec)
	else
		startBossCycle(cycle)
		endOpening(arenaId)
	end
end

-- Undo everything startBossCycle wired: the timer that would spawn the
-- next boss, the tick, the controller, and the Model — announcing the
-- defeat sentinel so the arena's BossHudGui clears rather than freezing
-- on the last health it saw.
local function stopArena(arenaId: string)
	local cycle = cycles[arenaId]
	if not cycle then
		return
	end
	cycles[arenaId] = nil
	BossFights.stop(arenaId)
	cycle.stopped = true
	-- A tell still up (round ended mid-entrance) comes off with it.
	BossEntrance.clearTell(cycle.bossPoint)
	closeSkip(cycle)

	cancelPending(cycle)
	if cycle.heartbeatConn then
		cycle.heartbeatConn:Disconnect()
		cycle.heartbeatConn = nil
	end
	if cycle.controller then
		cycle.controller:destroy()
		cycle.controller = nil
	end

	local boss = cycle.boss
	if boss and boss.Parent then
		local humanoid = boss:FindFirstChildOfClass("Humanoid")
		local maxHealth = if humanoid then humanoid.MaxHealth else 0
		local audience = BroadcastAudience.forArena(arenaId)
		BroadcastAudience.fire(BossHealthChanged, audience, 0, maxHealth, PHASE_DEFEATED)
		BroadcastAudience.fire(BossPhaseChanged, audience, PHASE_DEFEATED)
		if not humanoid or humanoid.Health > 0 then
			boss:Destroy()
		elseif corpses[arenaId] ~= boss then
			-- Killed in this very frame: its Died handler finds the cycle
			-- stopped and leaves it to us.
			clearCorpseLater(arenaId, boss)
		end
	end
	cycle.boss = nil

	log:info(string.format("[%s] Boss cycle stopped", arenaId))
end

-- ---------------------------------------------------------------
-- Round events
-- ---------------------------------------------------------------
local function onRoundStarted(_roster: { Player }, arenaId: any)
	if type(arenaId) ~= "string" then
		log:warn("RoundStarted fired without an arena id — no boss cycle started")
		return
	end
	startArena(arenaId)
end

local function onRoundEnded(_winnerId: any, _winnerName: any, arenaId: any)
	if type(arenaId) ~= "string" then
		return
	end
	stopArena(arenaId)
end

-- Sessions whose round was already running before this Script connected.
local function reconcile()
	for arenaId, session in SessionRegistry.all() do
		if session:isActive() and not cycles[arenaId] then
			startArena(arenaId)
		end
	end
end

-- ---------------------------------------------------------------
-- Late joiners
-- ---------------------------------------------------------------
-- The fight's broadcasts reach whoever was on the roster when they fired,
-- so a player who joins mid-fight is sent the current state once.
local function liveBossState(arenaId: string): BossHudSync.State?
	local cycle = cycles[arenaId]
	local boss = cycle and cycle.boss
	local controller = cycle and cycle.controller
	local humanoid = boss and boss:FindFirstChildOfClass("Humanoid")
	if not controller or not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return {
		health = humanoid.Health,
		maxHealth = humanoid.MaxHealth,
		phaseIndex = controller:getPhaseIndex(),
		fighters = scaleOf(arenaId),
	}
end

local function sendBossState(player: Player, state: BossHudSync.State)
	BroadcastAudience.fire(BossPhaseChanged, { player }, state.phaseIndex)
	BroadcastAudience.fire(BossHealthChanged, { player }, state.health, state.maxHealth, state.phaseIndex,
		state.fighters)
end

local hudSync: BossHudSync.Watcher? = nil

-- ---------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------
local BossService = {}

-- Pause: every live boss stops ticking but stays standing, and no pending
-- spawn runs. Reversible via enable(), which waits out what was left; an
-- entrance's tell comes off and does not come back, and its players may move.
function BossService.disable()
	for _, cycle in cycles do
		pausePending(cycle)
		closeSkip(cycle)
		BossEntrance.clearTell(cycle.bossPoint)
		endOpening(cycle.arenaId)
		if cycle.heartbeatConn then
			cycle.heartbeatConn:Disconnect()
			cycle.heartbeatConn = nil
		end
	end
	log:info("Disabled — boss ticks and pending spawns stopped")
end

function BossService.enable()
	for _, cycle in cycles do
		local controller = cycle.controller
		if controller and not cycle.heartbeatConn then
			cycle.heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
				controller:tick(dt)
			end)
		end
		local run = cycle.pendingRun
		if run and not cycle.pendingThread then
			schedule(cycle, math.max(0, cycle.pendingDueAt - os.clock()), run)
		end
	end
	log:info("Enabled — boss ticks running")
end

-- Permanent teardown: every cycle, every boss, every listener.
function BossService.destroy()
	BossService.disable()
	for _, conn in eventConns do
		conn:Disconnect()
	end
	table.clear(eventConns)
	if hudSync then
		hudSync:destroy()
		hudSync = nil
	end

	local arenaIds: { string } = {}
	for arenaId in cycles do
		table.insert(arenaIds, arenaId)
	end
	for _, arenaId in arenaIds do
		stopArena(arenaId)
	end
	log:info("Destroyed")
end

-- ---------------------------------------------------------------
-- Initialization
-- ---------------------------------------------------------------
-- Listen first, then reconcile: a round that starts after this line is
-- caught by the event, one that started before it by the reconcile.
table.insert(eventConns, roundStartedEvent.Event:Connect(onRoundStarted))
table.insert(eventConns, roundEndedEvent.Event:Connect(onRoundEnded))
reconcile()
local watcher = BossHudSync.new(liveBossState, sendBossState)
hudSync = watcher
for _, player in Players:GetPlayers() do
	watcher:watch(player)
end
table.insert(eventConns, Players.PlayerAdded:Connect(function(player: Player)
	if hudSync then
		hudSync:watch(player)
	end
end))
table.insert(eventConns, Players.PlayerRemoving:Connect(function(player: Player)
	if hudSync then
		hudSync:forget(player)
	end
end))
game:BindToClose(BossService.destroy)

log:info("BossService ready")

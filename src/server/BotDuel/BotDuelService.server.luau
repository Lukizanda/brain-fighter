--!strict

----------------------------------------------------------------------
-- BotDuelService
----------------------------------------------------------------------
-- Gives a session's bot opponent a body and a brain for one duel: the rig
-- stands on its pad, untouchable, from the moment the arena opens, so the
-- human arrives to somebody waiting; on `RoundStarted` it comes alive; it is
-- replaced `respawnTime` after it dies; and both go when the duel is over.
-- An authored arena never "opens", so there the rig comes with the round.
-- The sole writer of the opponent's `Combatant.Character`.
--
-- The brain needs the arena's Model (its positions are offsets from the
-- pivot); in a session with none the rig stands still.
--
-- A dead rig stays in place (and stays `Character`) until its replacement
-- exists: GameModeService matches the kill on it, and may hear of the kill
-- after `Humanoid.Died` does.
--
-- A duel ends on `RoundEnded`, on `ArenaLifecycle.onClosing`, at server
-- close, and, for the ways that fire nothing (a session disabled or
-- destroyed, a human leaving), on the watchdog tick.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local DamageTypes = require(ReplicatedStorage.Shared.Health.DamageTypes)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local PvPDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPDuel)
local BotVocabulary = require(ReplicatedStorage.Shared.Playtest.BotVocabulary)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Combatant = require(ReplicatedStorage.Shared.GameMode.Combatant)
local PlaytestPersonas = require(ReplicatedStorage.Shared.Playtest.PlaytestPersonas)
local Protection = require(ReplicatedStorage.Shared.Health.Protection)
local Vulnerability = require(ReplicatedStorage.Shared.Health.Vulnerability)

local server = ServerScriptService.Server
local ArenaInstancer = require(server.Arena.ArenaInstancer)
local ArenaLifecycle = require(server.Arena.ArenaLifecycle)
local BlockConsume = require(server.BlockShoot.BlockConsume)
local CastPipeline = require(server.SpellCast.CastPipeline)
local ChargeState = require(server.SpellCast.ChargeState)
local EnergyLedger = require(server.Economy.EnergyLedger)
local SessionRegistry = require(server.GameMode.Scripts.SessionRegistry)

local BotDuelAnalytics = require(script.Parent.BotDuelAnalytics)
local BotDuelConstants = require(script.Parent.BotDuelConstants)
local BotDuelLossTip = require(script.Parent.BotDuelLossTip)
local BotRig = require(script.Parent.BotRig)
local DuelBot = require(script.Parent.DuelBot)

local roundStartedEvent = server.GameMode.Events.RoundStarted :: BindableEvent
local roundEndedEvent = server.GameMode.Events.RoundEnded :: BindableEvent
local playerEliminatedEvent = server.Health.Events.PlayerEliminated :: BindableEvent

local log = Logger.new("BotDuelService")

-- One arena's duel. Its identity is the cancellation token: anything that
-- waited checks `duels[arenaId] == duel` before acting.
type Duel = {
	arenaId: string,
	session: SessionRegistry.Session,
	combatant: Combatant.Combatant,
	body: BotRig.Body?,
	brain: DuelBot.DuelBot?,
	respawnPending: boolean,
	-- False while the bot waits for the round.
	started: boolean,
	-- For analytics and the loss tip.
	human: Player?,
	tier: string,
	startedAt: number,
	outcome: string?,
	killingCause: string?,
}

local duels: { [string]: Duel } = {}
local connections: { RBXScriptConnection } = {}
local unsubscribeOpened: (() -> ())? = nil
local unsubscribeClosing: (() -> ())? = nil
local watchdog: thread? = nil
local destroyed = false
-- Arenas already reported as having no bot pad.
local padReported: { [string]: true } = {}
-- Who has practised against the bot here; true once their first human duel
-- has been reported.
local practised: { [Player]: boolean } = {}
local sinceTick = 0

local function isCurrent(duel: Duel): boolean
	return duels[duel.arenaId] == duel
end

----------------------------------------------------------------------
-- The brain
----------------------------------------------------------------------

local function persona(): PlaytestPersonas.Persona
	if RunService:IsStudio() then
		local name = workspace:GetAttribute(BotDuelConstants.PERSONA_ATTRIBUTE)
		local chosen = if type(name) == "string" then PlaytestPersonas.byName(name) else nil
		if chosen then
			return chosen
		end
	end
	return PlaytestPersonas.byName(BotDuelConstants.PERSONA_NAME) :: PlaytestPersonas.Persona
end

-- The session's arena Model: a cloned one, or the authored slot.
local function arenaModel(arenaId: string): Model?
	local cloned = ArenaInstancer.modelOf(arenaId)
	if cloned then
		return cloned
	end
	for _, slot in CollectionService:GetTagged(Arena.SLOT_TAG) do
		if slot:IsA("Model") and slot:IsDescendantOf(workspace) and Arena.idOf(slot) == arenaId then
			return slot
		end
	end
	return nil
end

local function tickBrains(dt: number)
	sinceTick += dt
	if sinceTick < BotDuelConstants.BRAIN_TICK_SEC then
		return
	end
	sinceTick = 0
	local now = os.clock()
	for arenaId, duel in duels do
		local brain = duel.brain
		if not brain or not duel.started then
			continue
		end
		local ok, err = pcall(brain.tick, brain, duel.body, now)
		if not ok then
			log:warnThrottled("tick_" .. arenaId, BotDuelConstants.DETOUR_MAX_SEC,
				string.format("[%s] brain tick failed: %s", arenaId, tostring(err)))
		end
	end
end

----------------------------------------------------------------------
-- The body
----------------------------------------------------------------------

local function humanPosition(session: SessionRegistry.Session): Vector3?
	local human = session:getPlayers()[1]
	local character = human and human.Character
	return character and character:GetPivot().Position
end

local onBodyLost: (duel: Duel, body: BotRig.Body) -> ()

-- Puts a rig on the arena's pad, replacing whatever the duel had. May yield
-- the first time, while the rig template is built. A bot still waiting for
-- its round is protected until `beginDuel` lifts that.
local function spawnBody(duel: Duel, respawned: boolean)
	local source = BotRig.loadTemplate()
	if not source or not isCurrent(duel) then
		return
	end

	local pad, isFallback = BotRig.findSpawnPad(duel.arenaId, humanPosition(duel.session))
	if isFallback and not padReported[duel.arenaId] then
		padReported[duel.arenaId] = true
		log:warn(string.format("[%s] No bot spawn pad — %s", duel.arenaId,
			if pad then "using the duel pad farthest from the human" else "and no duel pad either"))
	end
	if not pad then
		return
	end

	local body = BotRig.spawn(source, duel.combatant, duel.arenaId, pad, function(model)
		if not duel.started then
			Protection.grant(model, BotDuelConstants.WAITING_PROTECTION_SEC)
		elseif respawned then
			Protection.grant(model, BotDuelConstants.RESPAWN_PROTECTION_SEC)
		end
		-- The declared handicap, through Health's own multiplier.
		Vulnerability.grant(model, BotDuelConstants.HANDICAP_WINDOW_SEC, BotDuelConstants.DAMAGE_TAKEN_MULTIPLIER)
	end)
	if not body then
		return
	end

	local previous = duel.body
	duel.body = body
	duel.combatant.Character = body.model
	if previous then
		BotRig.destroy(previous)
	end

	table.insert(body.connections, body.humanoid.Died:Connect(function()
		onBodyLost(duel, body)
	end))
	log:info(string.format("[%s] %s spawned%s", duel.arenaId, duel.combatant.Name,
		if not duel.started then " (waiting for the round)" elseif respawned then " (protected)" else ""))
end

-- A duel's first body. `respawnPending` keeps the watchdog from starting a
-- second attempt while this one yields.
local function spawnFirstBody(duel: Duel)
	duel.respawnPending = true
	spawnBody(duel, false)
	duel.respawnPending = false
end

-- The rig died or left the workspace: replace it after the mode's delay.
function onBodyLost(duel: Duel, body: BotRig.Body)
	if not isCurrent(duel) or duel.body ~= body or duel.respawnPending then
		return
	end
	duel.respawnPending = true
	ChargeState.finish(body.model)
	BotRig.powerDown(body)

	local respawnTime: number = duel.session:getMode().getConfig().respawnTime
	log:info(string.format("[%s] %s destroyed — back in %ds", duel.arenaId, duel.combatant.Name, respawnTime))
	task.delay(respawnTime, function()
		if not isCurrent(duel) then
			return
		end
		duel.respawnPending = false
		spawnBody(duel, true)
	end)
end

----------------------------------------------------------------------
-- Duels
----------------------------------------------------------------------

-- Must not yield: ArenaLifecycle calls it synchronously.
local function endDuel(arenaId: string, reason: string)
	local duel = duels[arenaId]
	if not duel then
		return
	end
	duels[arenaId] = nil

	if duel.human and duel.started then
		BotDuelAnalytics.ended(duel.human, duel.tier, duel.outcome or BotDuelAnalytics.Outcome.Abandoned,
			math.floor(os.clock() - duel.startedAt))
	end

	-- A bot's server-side rows are keyed by an id that is never reused.
	local id = duel.combatant.UserId
	if duel.brain then
		duel.brain:destroy()
		duel.brain = nil
	end
	BlockConsume.forget(id)
	CastPipeline.forget(id)
	EnergyLedger.forget(id)

	local body = duel.body
	if body then
		duel.body = nil
		ChargeState.finish(body.model)
		if duel.combatant.Character == body.model then
			duel.combatant.Character = nil
		end
		BotRig.destroy(body)
	end
	log:info(string.format("[%s] Bot removed (%s)", arenaId, reason))
end

-- The duel's bot takes its place, waiting. Nil in a session with no bot.
local function createDuel(arenaId: string, started: boolean): Duel?
	local session = SessionRegistry.forArena(arenaId)
	local combatant = session and session:getOpponent()
	if not session or not combatant then
		return nil
	end

	endDuel(arenaId, "new round")
	-- The round-start energy reset covers players only.
	EnergyLedger.forget(combatant.UserId)
	local model = arenaModel(arenaId)
	if not model then
		log:warn(string.format("[%s] No arena Model — the bot will stand still", arenaId))
	end
	local skill = persona()
	local duel: Duel = {
		arenaId = arenaId,
		session = session,
		combatant = combatant,
		body = nil,
		brain = model and DuelBot.new({
			arenaId = arenaId,
			session = session,
			combatant = combatant,
			persona = skill,
			frame = model:GetPivot(),
		}),
		respawnPending = false,
		started = started,
		human = nil,
		tier = skill.name,
		startedAt = os.clock(),
	}
	duels[arenaId] = duel
	return duel
end

-- The arena is up and the human on their way.
local function awaitRound(arenaId: string)
	local duel = createDuel(arenaId, false)
	if duel then
		-- Building the rig may yield, and an opened listener must not.
		task.spawn(spawnFirstBody, duel)
	end
end

local function startDuel(arenaId: string)
	local waiting = duels[arenaId]
	local duel: Duel? = if waiting and not waiting.started and waiting.session == SessionRegistry.forArena(arenaId)
		then waiting
		else createDuel(arenaId, true)
	if not duel then
		return
	end
	duel.started = true
	duel.startedAt = os.clock()
	local human = duel.session:getPlayers()[1]
	duel.human = human
	if human then
		if practised[human] == nil then
			practised[human] = false
		end
		BotDuelAnalytics.started(human, duel.tier, BotDuelConstants.ANALYTICS_SOURCE)
	end
	if duel.body then
		Protection.clear(duel.body.model)
	elseif not duel.respawnPending then
		spawnFirstBody(duel)
	end
end

-- A human duel starting for someone who has practised against the bot.
local function noteHumanDuel(arenaId: string)
	local session = SessionRegistry.forArena(arenaId)
	if not session or session:getOpponent() or session:getMode().name ~= PvPDuel.name then
		return
	end
	for _, player in session:getPlayers() do
		if practised[player] == false then
			practised[player] = true
			BotDuelAnalytics.pvpAfterBot(player)
		end
	end
end

-- The bot's blow that killed the human: the tip is about the last one.
local function noteElimination(_source: Player?, target: Humanoid, result: DamageTypes.DamageResult?)
	if not result then
		return
	end
	for _, duel in duels do
		local character = duel.human and duel.human.Character
		local body = duel.body
		if character and body and target:IsDescendantOf(character) and result.sourceModel == body.model then
			duel.killingCause = tostring(result.cause)
		end
	end
end

local function finishRound(arenaId: string, winnerId: any, outcome: any)
	local duel = duels[arenaId]
	if not duel then
		return
	end
	local human = duel.human
	if winnerId == duel.combatant.UserId then
		duel.outcome = BotDuelAnalytics.Outcome.Loss
		if human then
			BotDuelLossTip.send(human, duel.killingCause or tostring(DamageTypes.Cause.Unknown))
		end
	elseif human and winnerId == human.UserId then
		duel.outcome = BotDuelAnalytics.Outcome.Win
	elseif outcome ~= GameModeConstants.RoundOutcome.Abandoned then
		duel.outcome = BotDuelAnalytics.Outcome.Draw
	end
	endDuel(arenaId, "round over")
end

local function staleReason(duel: Duel): string?
	if SessionRegistry.forArena(duel.arenaId) ~= duel.session then
		return "session gone"
	end
	if not duel.started then
		return nil
	end
	if duel.session:getPlayerCount() == 0 then
		return "no human left"
	end
	if not duel.session:isActive() then
		return "round halted"
	end
	return nil
end

local function checkDuels()
	-- Cloned because ending a duel removes its key.
	for arenaId, duel in table.clone(duels) do
		local reason = staleReason(duel)
		if reason then
			endDuel(arenaId, reason)
			continue
		end
		local body = duel.body
		if not body then
			-- The first build failed: try again.
			if not duel.respawnPending then
				task.spawn(spawnFirstBody, duel)
			end
		elseif body.humanoid.Health <= 0 or not body.model:IsDescendantOf(workspace) then
			onBodyLost(duel, body)
		end
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local BotDuelService = {}

-- Reversible: listeners off and every bot removed.
function BotDuelService.disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if unsubscribeOpened then
		unsubscribeOpened()
		unsubscribeOpened = nil
	end
	if unsubscribeClosing then
		unsubscribeClosing()
		unsubscribeClosing = nil
	end
	if watchdog then
		task.cancel(watchdog)
		watchdog = nil
	end
	for arenaId in table.clone(duels) do
		endDuel(arenaId, "service disabled")
	end
end

function BotDuelService.enable()
	if destroyed or watchdog then
		return
	end

	table.insert(connections, roundStartedEvent.Event:Connect(function(_roster: { Player }, arenaId: any)
		if type(arenaId) == "string" then
			noteHumanDuel(arenaId)
			startDuel(arenaId)
		end
	end))
	table.insert(connections, roundEndedEvent.Event:Connect(function(
		winnerId: any, _winnerName: any, arenaId: any, outcome: any
	)
		if type(arenaId) == "string" then
			finishRound(arenaId, winnerId, outcome)
		end
	end))
	table.insert(connections, playerEliminatedEvent.Event:Connect(noteElimination))
	table.insert(connections, Players.PlayerRemoving:Connect(function(player: Player)
		practised[player] = nil
	end))
	unsubscribeOpened = ArenaLifecycle.onOpened(function(arenaId: string)
		awaitRound(arenaId)
	end)
	unsubscribeClosing = ArenaLifecycle.onClosing(function(arenaId: string)
		endDuel(arenaId, "arena closing")
		padReported[arenaId] = nil
	end)

	table.insert(connections, RunService.Heartbeat:Connect(tickBrains))

	watchdog = task.spawn(function()
		while true do
			task.wait(BotDuelConstants.WATCHDOG_INTERVAL_SEC)
			checkDuels()
		end
	end)

	-- Rounds already running before this Script connected.
	for arenaId, session in SessionRegistry.all() do
		if session:isActive() and session:getOpponent() and not duels[arenaId] then
			task.spawn(startDuel, arenaId)
		end
	end
end

function BotDuelService.destroy()
	BotDuelService.disable()
	destroyed = true
	table.clear(padReported)
	BotRig.destroyTemplate()
end

BotDuelService.enable()
-- Build the rig now rather than as the first round starts.
task.spawn(BotRig.loadTemplate)
-- Loading the dictionary takes a while; not in the middle of a round.
task.spawn(BotVocabulary.preload, persona())
game:BindToClose(BotDuelService.destroy)
log:info("Initialized")

--!strict

----------------------------------------------------------------------
-- LobbyService
----------------------------------------------------------------------
-- Owns the portals: who may use one, what happens when they do, and the
-- occupancy/queue numbers the signs read.
--
-- Phase 6 stage 4c — see `wiki/design/lobby.md` § Mode selection UX.
-- Stage 6 made the queue real — § Stage 6 detail.
--
-- **The client decides nothing.** The panel sends "this player pressed
-- Join on that portal" and this file re-derives everything else: that the
-- part really is a portal, that the player is standing at it, and that
-- their current state permits the move. A client-trusted portal would let
-- anyone teleport into a duel pad from the far side of the hub.
--
-- Two portal shapes exist and the difference is one attribute:
--   - `TargetArenaId` names one session   -> the boss island, the lobby.
--   - `TargetMode` names a mode key       -> every session running it:
--                                            the pool of duel pads.
--
-- A `TargetArenaId` session whose mode gathers a team (`teamStart`) lends the
-- door its mode and nothing else: everybody waiting there enters a new arena
-- of that mode together when TeamGathering's countdown ends, and nobody joins
-- a team's fight later. The session itself stays empty.
--
-- A `TargetMode` whose mode config names an `arenaTemplate` is instanced:
-- there is no queue and no scene pad. Join asks ArenaInstancer for an arena
-- of the player's own, and the portal publishes `Instanced` for the button.
--
-- Everybody else waits in the portal's queue, in one queue at a time. It is
-- flushed at once and then once a second: a session takes players when it has
-- free seats (`RoundManager.freeSeats`) and the queue can bring it up to its
-- minimum. So a duel pad takes two at a time — one player waiting for a duel
-- stays in the hub with the practice blocks rather than standing alone on an
-- empty pad.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local QueueRules = require(ServerScriptService.Server.Lobby.QueueRules)
local TeamGathering = require(ServerScriptService.Server.Lobby.TeamGathering)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameModes = require(ReplicatedStorage.Shared.GameMode.Modes)
local Lobby = require(ReplicatedStorage.Shared.Lobby)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local log = Logger.new("LobbyService")

local portalRequestRemote = ReplicatedStorage.Shared.Lobby.Remotes.PortalRequest :: RemoteEvent
-- client -> server, no payload: take me back to the lobby.
local leaveRequestRemote = ReplicatedStorage.Shared.Lobby.Remotes.LeaveRequest :: RemoteEvent

-- The session tables. A module rather than the BindableFunctions this file
-- used to invoke (refactor chunk 8): typed calls, and no yield-forever trap
-- when a handler is unbound.
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

type Session = SessionRegistry.Session

local ATTR = Lobby.Attributes

----------------------------------------------------------------------
-- Queues
----------------------------------------------------------------------
-- Keyed by the portal part, not by an arena id: a pool portal has no
-- single arena to key on.

local queues: { [BasePart]: { Player } } = {}
-- One per team door that has been used.
local gatherings: { [BasePart]: TeamGathering.TeamGathering } = {}
-- Out of the queue and on their way into their team's arena.
local departing: { [Player]: true } = {}
local lastRequestAt: { [Player]: number } = {}
local connections: { RBXScriptConnection } = {}
local queueHeartbeat: thread? = nil
local gatheringLoop: thread? = nil
local destroyed = false

local function queueFor(portal: BasePart): { Player }
	local queue = queues[portal]
	if not queue then
		queue = {}
		queues[portal] = queue
	end
	return queue
end

local function positionInQueue(portal: BasePart, player: Player): number?
	return table.find(queueFor(portal), player)
end

local function removeFromQueue(portal: BasePart, player: Player): boolean
	local queue = queueFor(portal)
	local index = table.find(queue, player)
	if not index then
		return false
	end
	table.remove(queue, index)
	return true
end

local function stringAttribute(portal: BasePart, name: string): string
	local value = portal:GetAttribute(name)
	return if type(value) == "string" then value else ""
end

-- The `Queued` half of PlayerState follows queue membership; the registry
-- cannot derive it from a roster, so this file tells it. WAITING_AT_ATTRIBUTE
-- tells the client which door it is.
local function syncQueuedFlag(player: Player)
	if not player.Parent then
		return
	end
	local waitingAt: string? = if departing[player] then Lobby.DEPARTING else nil
	for portal, queue in queues do
		if table.find(queue, player) then
			waitingAt = stringAttribute(portal, ATTR.ModeLabel)
		end
	end
	player:SetAttribute(Lobby.WAITING_AT_ATTRIBUTE, waitingAt)
	SessionRegistry.setQueued(player, waitingAt ~= nil)
end

-- A player waits in one place at most. Returns whether they were waiting.
local function leaveQueues(player: Player): boolean
	local left = false
	for portal in queues do
		left = removeFromQueue(portal, player) or left
	end
	return left
end

-- Drop players who left, or who are no longer in the lobby to wait in it.
-- A return pad's user is in a round and stays (QueueRules).
local function pruneQueue(portal: BasePart)
	local queue = queueFor(portal)
	local before = table.clone(queue)
	QueueRules.prune(queue, portal, function(player: Player): boolean?
		local home = SessionRegistry.forPlayer(player)
		if player.Parent == nil or home == nil then
			return nil
		end
		return SessionRegistry.runsRounds(home:getMode())
	end)
	for _, player in before do
		if not table.find(queue, player) then
			syncQueuedFlag(player)
		end
	end
end

----------------------------------------------------------------------
-- Destinations
----------------------------------------------------------------------

-- The mode behind an instanced portal, or nil.
local function instancedModeOf(portal: BasePart): any?
	return QueueRules.instancedMode(portal, function(key: string): any
		return (GameModes.find(key))
	end)
end

-- The mode of the one session a portal names, or nil.
local function targetModeOf(portal: BasePart): any?
	local session = SessionRegistry.forArena(stringAttribute(portal, ATTR.TargetArenaId))
	return session and session:getMode()
end

-- The mode behind a single-arena portal's Solo button, or nil.
local function soloModeOf(portal: BasePart): any?
	return QueueRules.soloMode(targetModeOf(portal), function(key: string): any
		return (GameModes.find(key))
	end)
end

-- The mode a team door gathers for, or nil.
local function teamModeOf(portal: BasePart): any?
	local mode = targetModeOf(portal)
	return if QueueRules.teamStart(mode) then mode else nil
end

local function playersInMode(mode: any): number
	local count = 0
	for _, session in SessionRegistry.all() do
		if session:getMode() == mode then
			count += session:getPlayerCount()
		end
	end
	return count
end

-- The sessions a portal can send you to. Sorted fullest-first so a pad
-- already holding one player (somebody left during its countdown) is
-- topped up before a fresh pad is opened, then by arena id so the order
-- is stable.
local function candidateSessions(portal: BasePart): { Session }
	local targetArenaId = stringAttribute(portal, ATTR.TargetArenaId)
	if targetArenaId ~= "" then
		local session = SessionRegistry.forArena(targetArenaId)
		return if session then { session } else {}
	end

	local mode = GameModes.find(stringAttribute(portal, ATTR.TargetMode))
	if not mode then
		return {}
	end

	local candidates: { Session } = {}
	for _, session in SessionRegistry.all() do
		if session:getMode() == mode then
			table.insert(candidates, session)
		end
	end
	table.sort(candidates, function(a: Session, b: Session): boolean
		local countA, countB = a:getPlayerCount(), b:getPlayerCount()
		if countA ~= countB then
			return countA > countB
		end
		return a:getArenaId() < b:getArenaId()
	end)
	return candidates
end

-- How many of `waiting` queued players a session takes this instant: its
-- free seats, but only when the queue can bring it up to its minimum.
-- Two seats and one player waiting is zero — the wait is better spent
-- in the hub than alone on the pad.
local function intake(session: Session, waiting: number): number
	local seats = session:freeSeats()
	if seats <= 0 or waiting <= 0 then
		return 0
	end
	local needed = math.max(0, session:minPlayers() - session:getPlayerCount())
	if waiting < needed then
		return 0
	end
	return math.min(seats, waiting)
end

-- Move everyone the portal's sessions will take right now, in queue
-- order. Does not wait for anyone to arrive: a transfer yields while a dead
-- player's character loads, and the other queues must not wait on that.
local function flushPortal(portal: BasePart)
	if teamModeOf(portal) then
		return -- goes in together, or not at all: `updateGathering`
	end
	pruneQueue(portal)
	local queue = queueFor(portal)

	for _, session in candidateSessions(portal) do
		local take = intake(session, #queue)
		for _ = 1, take do
			local player = table.remove(queue, 1)
			if not player then
				break
			end
			local arenaId = session:getArenaId()
			SessionRegistry.transferDetached(player, arenaId, function(moved: boolean)
				if moved then
					log:info(string.format("%s took %s -> %s", player.Name,
						stringAttribute(portal, ATTR.ModeLabel), arenaId))
				else
					-- The registry already said why. They are out of the
					-- queue; make PlayerState agree.
					syncQueuedFlag(player)
				end
			end)
		end
		if #queue == 0 then
			break
		end
	end
end

----------------------------------------------------------------------
-- Team doors
----------------------------------------------------------------------

local function tellUnavailable(player: Player, portal: BasePart)
	if player.Parent then
		portalRequestRemote:FireClient(player, portal, Lobby.Refusal.Unavailable)
	end
end

local function gatheringFor(portal: BasePart, mode: any): TeamGathering.TeamGathering
	local existing = gatherings[portal]
	if existing then
		return existing
	end
	local rules = QueueRules.teamStart(mode)
	assert(rules, "gatheringFor needs a team mode")
	local created = TeamGathering.new({
		minReady = rules.minReady,
		countdownSec = rules.countdownSec,
		prepare = function(): string?
			return (ArenaInstancer.prepare(mode))
		end,
		isStanding = function(arenaId: string): boolean
			return ArenaInstancer.stateOf(arenaId) == "Opening"
		end,
		isBuilt = ArenaInstancer.isBuilt,
		preload = ArenaInstancer.preload,
		giveUp = function(arenaId: string)
			ArenaInstancer.close(arenaId, "nobody is waiting for it any more")
		end,
	})
	gatherings[portal] = created
	return created
end

-- Sends a team in. Yields until they are there.
local function depart(portal: BasePart, departure: TeamGathering.Departure)
	local team, arenaId = departure.team, departure.arenaId
	local leftBehind = team
	if arenaId and ArenaInstancer.setPlayers(arenaId, team) then
		local _, _, behind = ArenaInstancer.enter(arenaId)
		leftBehind = behind
	end
	for _, player in team do
		departing[player] = nil
		if player.Parent then
			player:SetAttribute(Lobby.WAITING_AT_ATTRIBUTE, nil)
		end
	end
	for _, player in leftBehind do
		syncQueuedFlag(player)
		tellUnavailable(player, portal)
	end
	log:info(string.format("%s: %d of %d entered %s", stringAttribute(portal, ATTR.ModeLabel),
		#team - #leftBehind, #team, tostring(arenaId)))
end

local function publishTeam(portal: BasePart)
	local rules = QueueRules.teamStart(teamModeOf(portal))
	local gathering = gatherings[portal]
	local queue = queueFor(portal)
	QueueRules.publishTeam(
		portal,
		rules and rules.minReady,
		gathering and gathering:startsAt(),
		if rules and queue[1] and #queue < rules.minReady then queue[1].DisplayName else nil
	)
end

local function updateGathering(portal: BasePart)
	local mode = teamModeOf(portal)
	if not mode then
		return
	end
	pruneQueue(portal)
	local queue = queueFor(portal)
	local departure = gatheringFor(portal, mode):update(queue, workspace:GetServerTimeNow())
	if departure then
		table.clear(queue)
		for _, player in departure.team do
			departing[player] = true
			syncQueuedFlag(player)
		end
		-- Written now, or the door would promise a countdown that has ended.
		portal:SetAttribute(ATTR.Waiting, 0)
		task.spawn(depart, portal, departure)
	end
	publishTeam(portal)
end

----------------------------------------------------------------------
-- Published counts
----------------------------------------------------------------------
-- Written as attributes on the portal part rather than pushed over a
-- remote: attributes replicate on their own, so the sign has no
-- subscription to manage and a late-joining client reads current numbers
-- the moment it asks.
--
-- Occupancy is the roster count across the portal's sessions; Capacity
-- is their combined `maxPlayers` when every one of them is capped (two
-- duel pads read `0/4 in`) and 0 — uncapped — otherwise.

local function publishCounts(portal: BasePart)
	pruneQueue(portal)

	local teamMode = teamModeOf(portal)
	if teamMode then
		-- Everybody fighting this boss, in teams and alone.
		local solo = soloModeOf(portal)
		local occupancy = playersInMode(teamMode) + (if solo then playersInMode(solo) else 0)
		QueueRules.publish(portal, false, occupancy, nil, #queueFor(portal))
		portal:SetAttribute(ATTR.OffersSolo, if solo then true else nil)
		publishTeam(portal)
		return
	end

	local candidates = candidateSessions(portal)
	local occupancy = 0
	local capacity = 0
	local allCapped = #candidates > 0
	for _, session in candidates do
		occupancy += session:getPlayerCount()
		local maxPlayers: number? = session:getMode().getConfig().maxPlayers
		if maxPlayers then
			capacity += maxPlayers
		else
			allCapped = false
		end
	end

	QueueRules.publish(
		portal,
		instancedModeOf(portal) ~= nil,
		occupancy,
		if allCapped then capacity else nil,
		#queueFor(portal)
	)
	portal:SetAttribute(ATTR.OffersSolo, if soloModeOf(portal) then true else nil)
end

local function livePortals(): { BasePart }
	local portals: { BasePart } = {}
	for _, portal in CollectionService:GetTagged(Lobby.PORTAL_TAG) do
		if portal:IsA("BasePart") and portal:IsDescendantOf(workspace) then
			table.insert(portals, portal)
		end
	end
	return portals
end

local function publishAll()
	for _, portal in livePortals() do
		publishCounts(portal)
	end
end

----------------------------------------------------------------------
-- Validation
----------------------------------------------------------------------

local function refuse(player: Player, portal: Instance?, reason: string)
	log:info(string.format("Portal refused for %s (%s): %s",
		player.Name, portal and portal.Name or "<nil>", reason))
end

-- Returns the portal part if this player may act on it right now.
local function validate(player: Player, portal: any): BasePart?
	if typeof(portal) ~= "Instance" or not portal:IsA("BasePart") then
		refuse(player, nil, "not a BasePart")
		return nil
	end
	if not CollectionService:HasTag(portal, Lobby.PORTAL_TAG) then
		refuse(player, portal, "not tagged " .. Lobby.PORTAL_TAG)
		return nil
	end
	if not portal:IsDescendantOf(workspace) then
		refuse(player, portal, "not in workspace")
		return nil
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		refuse(player, portal, "no character")
		return nil
	end

	local distance = (root.Position - portal.Position).Magnitude
	if distance > Lobby.SERVER_RANGE_STUDS then
		refuse(player, portal, string.format("out of range (%.0f studs)", distance))
		return nil
	end

	-- The portal has to be in the arena the player is standing in. This is
	-- what stops a lobby player reaching an arena's return pad and a
	-- player in an arena reaching the hub's portals.
	if Arena.idOf(portal) ~= player:GetAttribute(Arena.ID_ATTRIBUTE) then
		refuse(player, portal, "portal belongs to another arena")
		return nil
	end

	return portal
end

----------------------------------------------------------------------
-- Requests
----------------------------------------------------------------------

local function refuseAloud(player: Player, portal: BasePart, refusal: string)
	refuse(player, portal, refusal)
	portalRequestRemote:FireClient(player, portal, refusal)
end

-- The state of the arena a player already holds, or nil.
local function heldStateOf(player: Player): string?
	local held = ArenaInstancer.arenaOf(player)
	return if held then ArenaInstancer.stateOf(held) else nil
end

local function joinInstanced(player: Player, portal: BasePart, mode: any)
	local refusal = QueueRules.requestArena({
		heldState = function(): string?
			return heldStateOf(player)
		end,
		open = function(): string?
			return (ArenaInstancer.prepare(mode, player))
		end,
		-- Asking for an arena ends any wait elsewhere.
		leaveQueues = function()
			leaveQueues(player)
			syncQueuedFlag(player)
		end,
		enter = function(arenaId: string)
			task.spawn(function()
				if not ArenaInstancer.enter(arenaId) then
					tellUnavailable(player, portal)
				end
			end)
		end,
	})
	if refusal then
		refuseAloud(player, portal, refusal)
	end
end

local function onJoin(player: Player, portal: BasePart)
	if departing[player] then
		refuseAloud(player, portal, Lobby.Refusal.Preparing)
		return
	end
	local instancedMode = instancedModeOf(portal)
	if instancedMode then
		joinInstanced(player, portal, instancedMode)
		return
	end
	if positionInQueue(portal, player) then
		return -- already waiting; pressing Join again is not a second place
	end
	if #candidateSessions(portal) == 0 then
		refuse(player, portal, string.format("no session for TargetArenaId=%q / TargetMode=%q",
			stringAttribute(portal, ATTR.TargetArenaId), stringAttribute(portal, ATTR.TargetMode)))
		return
	end

	local held = heldStateOf(player)
	-- An arena on its way would pull them out of any queue; a team's arena
	-- cannot be entered while the last one is still theirs.
	if held == "Opening" or (held and teamModeOf(portal)) then
		refuseAloud(player, portal, QueueRules.heldRefusal(held) :: string)
		return
	end

	leaveQueues(player)
	table.insert(queueFor(portal), player)
	syncQueuedFlag(player)

	-- A second duellist completes a pad at once, and a second teammate starts
	-- the countdown. Otherwise the loops below keep trying.
	flushPortal(portal)
	updateGathering(portal)

	local position = positionInQueue(portal, player)
	if position then
		log:info(string.format("%s queued for %s (position %d)", player.Name,
			stringAttribute(portal, ATTR.ModeLabel), position))
	end
end

-- From anywhere: a player who is waiting may be across the hub by now.
local function onCancel(player: Player)
	if not leaveQueues(player) then
		return
	end
	syncQueuedFlag(player)
	log:info(player.Name .. " stopped waiting")
	for portal in queues do
		updateGathering(portal)
	end
	publishAll()
end

local function onPortalRequest(player: Player, portal: any, action: any)
	-- Free of the cooldown: it can only end a wait, and every wait cost one.
	if action == "cancel" then
		onCancel(player)
		return
	end
	if not QueueRules.takeRequest(lastRequestAt, player, os.clock(), Lobby.REQUEST_COOLDOWN_SEC) then
		return
	end

	local validated = validate(player, portal)
	if not validated then
		return
	end

	if action == "join" then
		onJoin(player, validated)
	elseif action == "solo" then
		local soloMode = soloModeOf(validated)
		if departing[player] then
			refuseAloud(player, validated, Lobby.Refusal.Preparing)
			return
		end
		if not soloMode then
			refuse(player, validated, "no solo mode behind this portal")
			return
		end
		joinInstanced(player, validated, soloMode)
	else
		refuse(player, validated, "unknown action " .. tostring(action))
		return
	end

	publishAll()
end

-- The HUD's Leave button. Works anywhere in an arena, alive or dead; a
-- player who is already home is ignored.
local function onLeaveRequest(player: Player)
	local now = os.clock()
	local last = lastRequestAt[player]
	if last and now - last < Lobby.REQUEST_COOLDOWN_SEC then
		return
	end
	local session = SessionRegistry.forPlayer(player)
	if not session or session:getArenaId() == Arena.LOBBY_ID then
		return
	end
	lastRequestAt[player] = now

	log:info(string.format("%s left %s", player.Name, session:getArenaId()))
	SessionRegistry.transferPlayer(player, Arena.LOBBY_ID)
	publishAll()
end

----------------------------------------------------------------------
-- Heartbeat
----------------------------------------------------------------------
-- Sessions open up on their own clock — a duel pad's intermission ends —
-- and nothing in RoundManager announces
-- it server-side. Retrying the queues once a second is the honest answer
-- for a queue a few players long, and it keeps the signs' occupancy
-- current as rounds send people home.

-- One step of a pass. This loop is the only thing that retries a queue, so a
-- step that throws is logged and the loop goes on.
local function heartbeatStep(name: string, step: () -> ...any)
	local ok, err = pcall(step)
	if not ok then
		log:error(string.format("Queue heartbeat: %s failed: %s", name, tostring(err)))
	end
end

local function runQueueHeartbeat()
	while true do
		task.wait(Lobby.QUEUE_FLUSH_SEC)
		heartbeatStep("dropping dead portals", function()
			QueueRules.dropDeadPortals(queues, syncQueuedFlag)
			for portal, gathering in gatherings do
				if not portal:IsDescendantOf(workspace) then
					gatherings[portal] = nil
					gathering:reset()
				end
			end
		end)
		for portal in queues do
			heartbeatStep("flushing " .. portal.Name, function()
				flushPortal(portal)
			end)
		end
		heartbeatStep("publishing counts", publishAll)
	end
end

-- Countdowns end between two heartbeats, so they have a quicker loop.
local function runGatherings()
	while true do
		task.wait(Lobby.TEAM_STEP_SEC)
		for portal in gatherings do
			heartbeatStep("gathering at " .. portal.Name, function()
				updateGathering(portal)
			end)
		end
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local function onPlayerRemoving(player: Player)
	lastRequestAt[player] = nil
	departing[player] = nil
	leaveQueues(player)
	publishAll()
end

local LobbyService = {}

function LobbyService.enable()
	if destroyed or queueHeartbeat then
		return
	end
	table.insert(connections, portalRequestRemote.OnServerEvent:Connect(onPortalRequest))
	table.insert(connections, leaveRequestRemote.OnServerEvent:Connect(onLeaveRequest))
	table.insert(connections, Players.PlayerRemoving:Connect(onPlayerRemoving))
	queueHeartbeat = task.spawn(runQueueHeartbeat)
	gatheringLoop = task.spawn(runGatherings)
	ArenaInstancer.start()
	publishAll()
end

-- Reversible: portals and the Leave button do nothing and the instanced arenas
-- close, sending their players to the hub. Queues keep their order, with any
-- countdown starting over; whoever leaves meanwhile is pruned when a queue is
-- next read.
function LobbyService.disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if queueHeartbeat then
		task.cancel(queueHeartbeat)
		queueHeartbeat = nil
	end
	if gatheringLoop then
		task.cancel(gatheringLoop)
		gatheringLoop = nil
	end
	for _, gathering in gatherings do
		gathering:reset()
	end
	ArenaInstancer.stop()
	-- Cooldowns only, and nothing drops a leaver's while this is off.
	table.clear(lastRequestAt)
end

function LobbyService.destroy()
	LobbyService.disable()
	destroyed = true
	local waiting = table.clone(queues)
	table.clear(queues)
	table.clear(gatherings)
	for _, queue in waiting do
		for _, player in queue do
			syncQueuedFlag(player)
		end
	end
end

-- A bad template is reported now rather than at the first request, and one
-- copied from the scene is copied before a round can change the scene. Asked of
-- the modes, not the portals: the arenas' sessions may not exist yet.
for _, key in GameModes.list() do
	local mode = GameModes.find(key)
	if mode and mode.getConfig().arenaTemplate then
		ArenaInstancer.checkTemplate(mode)
	end
end

LobbyService.enable()
game:BindToClose(LobbyService.destroy)

log:info(string.format("ready — %d portal(s), range %d studs, queue flush every %ds",
	#livePortals(), Lobby.SERVER_RANGE_STUDS, Lobby.QUEUE_FLUSH_SEC))

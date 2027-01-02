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
--   - `TargetArenaId` names one session   -> the boss arena.
--   - `TargetMode` names a mode key       -> every session running it:
--                                            the pool of duel pads.
--
-- A `TargetMode` whose mode config names an `arenaTemplate` is instanced:
-- there is no queue and no scene pad. Join asks ArenaInstancer for an arena
-- of the player's own, and the portal publishes `Instanced` for the button.
--
-- Both queued shapes go through the same queue. Pressing Join puts you in
-- the portal's queue and the queue is flushed at once and then once a second: a
-- session takes players when it has free seats (`RoundManager.freeSeats`)
-- and the queue can bring it up to its minimum. So the boss arena takes
-- anyone the moment it is not between rounds, and a duel pad takes two
-- at a time — one player waiting for a duel stays in the hub with the
-- practice blocks rather than standing alone on an empty pad.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local QueueRules = require(ServerScriptService.Server.Lobby.QueueRules)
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
-- single arena to key on, and the boss portal's queue only exists while
-- its arena is between rounds.

local queues: { [BasePart]: { Player } } = {}
local lastRequestAt: { [Player]: number } = {}
local connections: { RBXScriptConnection } = {}
local queueHeartbeat: thread? = nil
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

local function isQueuedAnywhere(player: Player): boolean
	for _, queue in queues do
		if table.find(queue, player) then
			return true
		end
	end
	return false
end

-- The `Queued` half of PlayerState follows queue membership; the registry
-- cannot derive it from a roster, so this file tells it.
local function syncQueuedFlag(player: Player)
	if player.Parent then
		SessionRegistry.setQueued(player, isQueuedAnywhere(player))
	end
end

local function stringAttribute(portal: BasePart, name: string): string
	local value = portal:GetAttribute(name)
	return if type(value) == "string" then value else ""
end

-- Drop players who left, or who are no longer in the lobby to wait in it.
-- A return pad's user is in a round and stays (QueueRules).
local function pruneQueue(portal: BasePart)
	QueueRules.prune(queueFor(portal), portal, function(player: Player): boolean?
		local home = SessionRegistry.forPlayer(player)
		if player.Parent == nil or home == nil then
			return nil
		end
		return SessionRegistry.runsRounds(home:getMode())
	end)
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

-- The mode behind a single-arena portal's Solo button, or nil.
local function soloModeOf(portal: BasePart): any?
	local session = SessionRegistry.forArena(stringAttribute(portal, ATTR.TargetArenaId))
	return QueueRules.soloMode(session and session:getMode(), function(key: string): any
		return (GameModes.find(key))
	end)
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

local function joinInstanced(player: Player, portal: BasePart, mode: any)
	local refusal = QueueRules.requestArena({
		heldState = function(): string?
			local held = ArenaInstancer.arenaOf(player)
			return if held then ArenaInstancer.stateOf(held) else nil
		end,
		open = function(): string?
			return (ArenaInstancer.open(mode, player))
		end,
		-- Asking for an arena ends any wait elsewhere.
		leaveQueues = function()
			for queuedAt in queues do
				removeFromQueue(queuedAt, player)
			end
			syncQueuedFlag(player)
		end,
		enter = function(arenaId: string)
			task.spawn(ArenaInstancer.enter, arenaId)
		end,
	})
	if refusal then
		refuse(player, portal, refusal)
		portalRequestRemote:FireClient(player, portal, refusal)
	end
end

local function onJoin(player: Player, portal: BasePart)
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

	table.insert(queueFor(portal), player)
	SessionRegistry.setQueued(player, true)

	-- Usually this is the whole story: the boss arena takes you now, or a
	-- second duellist completes a pad. Otherwise the heartbeat keeps trying.
	flushPortal(portal)

	local position = positionInQueue(portal, player)
	if position then
		log:info(string.format("%s queued for %s (position %d)", player.Name,
			stringAttribute(portal, ATTR.ModeLabel), position))
	end
end

local function onCancel(player: Player, portal: BasePart)
	if not removeFromQueue(portal, player) then
		return
	end
	syncQueuedFlag(player)
	log:info(string.format("%s left the queue for %s", player.Name,
		stringAttribute(portal, ATTR.ModeLabel)))
end

local function onPortalRequest(player: Player, portal: any, action: any)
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
		if not soloMode then
			refuse(player, validated, "no solo mode behind this portal")
			return
		end
		joinInstanced(player, validated, soloMode)
	elseif action == "cancel" then
		onCancel(player, validated)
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
-- Sessions open up on their own clock — a duel pad's intermission ends,
-- the boss arena leaves PostRound — and nothing in RoundManager announces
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
		end)
		for portal in queues do
			heartbeatStep("flushing " .. portal.Name, function()
				flushPortal(portal)
			end)
		end
		heartbeatStep("publishing counts", publishAll)
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local function onPlayerRemoving(player: Player)
	lastRequestAt[player] = nil
	for portal in queues do
		removeFromQueue(portal, player)
	end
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
	ArenaInstancer.start()
	publishAll()
end

-- Reversible: portals and the Leave button do nothing and the instanced arenas
-- close, sending their players to the hub. Queues keep their order; whoever
-- leaves meanwhile is pruned when a queue is next read.
function LobbyService.disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if queueHeartbeat then
		task.cancel(queueHeartbeat)
		queueHeartbeat = nil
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

--!strict

----------------------------------------------------------------------
-- TutorialService
----------------------------------------------------------------------
-- Sends a first-time player into a tutorial room when they join, and records
-- that a player has had the lesson. ArenaInstancer owns the rooms, the hub
-- door goes through LobbyService, and the lesson itself is client-side.
--
-- "Had it" means a red spell cast in the room, or leaving it for the hub by
-- any route (the exit, Skip). Disconnecting half-way does not count.
-- See wiki/design/tutorial.md § Rules.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local TutorialConstants = require(ReplicatedStorage.Shared.Tutorial.TutorialConstants)
local TutorialMode = require(ReplicatedStorage.Shared.GameMode.Modes.Tutorial)

local server = ServerScriptService.Server
local AnalyticsConstants = require(server.Analytics.AnalyticsConstants)
local AnalyticsSink = require(server.Analytics.AnalyticsSink)
local ArenaInstancer = require(server.Arena.ArenaInstancer)
local PlayerData = require(server.PlayerData.PlayerData)
local SessionRegistry = require(server.GameMode.Scripts.SessionRegistry)
local TutorialEntry = require(script.Parent.TutorialEntry)
local C = require(script.Parent.TutorialServiceConstants)

local spellCastEvent = server.SpellCast.Events.SpellCast :: BindableEvent

local log = Logger.new("TutorialService")

local COUNT_VALUE = 1

type Visit = { startedAt: number, finished: boolean }

-- Who is in a tutorial room.
local visits: { [Player]: Visit } = {}
-- Who this service sent in, until they arrive.
local sent: { [Player]: true } = {}
local connections: { RBXScriptConnection } = {}
local playerConnections: { [Player]: RBXScriptConnection } = {}
local enabled = false

local function report(player: Player, event: string, value: number, field: string)
	AnalyticsSink.shared():custom(player, event, value, { [AnalyticsConstants.Field.One] = field })
end

----------------------------------------------------------------------
-- Having had the lesson
----------------------------------------------------------------------

local function rememberSeen(player: Player)
	if PlayerData.markTutorialSeen(player) then
		return
	end
	-- Somebody who came through the door before their data arrived.
	task.spawn(function()
		if PlayerData.waitForLoaded(player, C.DATA_TIMEOUT_SEC) then
			PlayerData.markTutorialSeen(player)
		end
	end)
end

local function onSpellCast(player: Player, _spellName: string, color: string)
	local visit = visits[player]
	if visit and not visit.finished and color == TutorialConstants.COLOR then
		visit.finished = true
		rememberSeen(player)
	end
end

local function endVisit(player: Player, visit: Visit, abandoned: boolean)
	visits[player] = nil
	local result = if visit.finished then C.Result.Finished
		elseif abandoned then C.Result.Disconnected
		else C.Result.Skipped
	report(player, C.Event.End, os.clock() - visit.startedAt, result)
	log:info(string.format("%s: tutorial %s", player.Name, result))
end

local function onArenaChanged(player: Player)
	local arenaId = player:GetAttribute(Arena.ID_ATTRIBUTE)
	local visit = visits[player]
	if visit then
		if TutorialEntry.leftByChoice(arenaId) then
			rememberSeen(player)
			endVisit(player, visit, false)
		end
		return
	end
	local session = SessionRegistry.forPlayer(player)
	if session and session:getMode() == TutorialMode :: any then
		visits[player] = { startedAt = os.clock(), finished = false }
		report(player, C.Event.Start, COUNT_VALUE, if sent[player] then C.Source.FirstVisit else C.Source.Door)
		sent[player] = nil
	end
end

----------------------------------------------------------------------
-- The first visit
----------------------------------------------------------------------

-- Their device has loaded the game and any advert before it has ended.
local function awaitPresence(player: Player)
	local connected = Enum.PlayerPresence.Connected
	while player.Parent and player.Presence ~= connected do
		task.wait(C.POLL_SEC)
	end
end

local function awaitLivingCharacter(player: Player): boolean
	local deadline = os.clock() + C.CHARACTER_TIMEOUT_SEC
	while player.Parent and os.clock() < deadline do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character and humanoid and humanoid.Health > 0 and character:IsDescendantOf(workspace) then
			return true
		end
		task.wait(C.POLL_SEC)
	end
	return false
end

local function autoStarts(): boolean
	return not RunService:IsStudio() or workspace:GetAttribute(TutorialConstants.STUDIO_AUTO_START_ATTRIBUTE) == true
end

local function sendIfNew(player: Player)
	if not autoStarts() then
		return
	end
	if not PlayerData.waitForLoaded(player, C.DATA_TIMEOUT_SEC) then
		log:info(player.Name .. ": no saved data, so no tutorial on joining")
		return
	end
	if PlayerData.hasSeenTutorial(player) ~= false then
		return
	end
	awaitPresence(player)
	if not awaitLivingCharacter(player) or not enabled then
		return
	end
	local playerState = player:GetAttribute(Arena.STATE_ATTRIBUTE)
	if not TutorialEntry.shouldSend({
		seen = PlayerData.hasSeenTutorial(player),
		playerState = if type(playerState) == "string" then playerState else nil,
		arenaId = Arena.idOf(player),
		holdsArena = ArenaInstancer.arenaOf(player) ~= nil,
	}) then
		return
	end

	local arenaId = ArenaInstancer.open(TutorialMode, player)
	if not arenaId then
		return -- the instancer said why; the hub door is still there
	end
	sent[player] = true
	if not ArenaInstancer.enter(arenaId) then
		sent[player] = nil
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local function watchPlayer(player: Player)
	if playerConnections[player] then
		return
	end
	playerConnections[player] = player:GetAttributeChangedSignal(Arena.ID_ATTRIBUTE):Connect(function()
		onArenaChanged(player)
	end)
	task.spawn(sendIfNew, player)
end

local function onPlayerRemoving(player: Player)
	local connection = playerConnections[player]
	if connection then
		connection:Disconnect()
		playerConnections[player] = nil
	end
	sent[player] = nil
	local visit = visits[player]
	if visit then
		endVisit(player, visit, true)
	end
end

local TutorialService = {}

function TutorialService.enable()
	if enabled then
		return
	end
	enabled = true
	table.insert(connections, spellCastEvent.Event:Connect(onSpellCast))
	table.insert(connections, Players.PlayerRemoving:Connect(onPlayerRemoving))
	table.insert(connections, Players.PlayerAdded:Connect(watchPlayer))
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

-- Reversible. Rooms already open stay open; they are ArenaInstancer's.
function TutorialService.disable()
	enabled = false
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for _, connection in playerConnections do
		connection:Disconnect()
	end
	table.clear(playerConnections)
	table.clear(visits)
	table.clear(sent)
end

TutorialService.enable()
game:BindToClose(TutorialService.disable)
log:info("ready")

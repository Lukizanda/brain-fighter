--!strict

----------------------------------------------------------------------
-- LeaderboardsService
----------------------------------------------------------------------
-- Gives Leaderboards its stores, clock, names and remotes, follows players in
-- and out, and runs the refresh and write loops. In Studio the stores are in
-- memory, so a playtest never touches the real boards.
--
-- Clients may send one thing: RequestState, with no arguments, to say they are
-- ready. They are then sent the current state and every change.
----------------------------------------------------------------------

local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local UserService = game:GetService("UserService")

local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local server = ServerScriptService.Server
local PlayerData = require(server.PlayerData.PlayerData)
local PlayerStatsConstants = require(server.PlayerStats.PlayerStatsConstants)
local RateLimiter = require(server.Utility.RateLimiter)
local StatFields = require(server.PlayerData.StatFields)
local StatsCalendar = require(server.PlayerStats.StatsCalendar)

local Leaderboards = require(script.Parent.Leaderboards)
local MemoryHashMap = require(script.Parent.MemoryHashMap)
local MemoryOrderedStore = require(script.Parent.MemoryOrderedStore)
local StoreConstants = require(script.Parent.LeaderboardStoreConstants)
local TeamMates = require(script.Parent.TeamMates)

local log = Logger.new("LeaderboardsService")

local remotes = ReplicatedStorage.Shared.Leaderboards.Remotes
local boardsChanged = remotes.BoardsChanged :: RemoteEvent
local ownLinesChanged = remotes.OwnLinesChanged :: RemoteEvent
local requestState = remotes.RequestState :: RemoteEvent
-- Reads all the boards again at once. Studio's stand-in rows fire it.
local refreshRequestedEvent = script.Parent.Events.RefreshRequested :: BindableEvent
local statsChangedEvent = server.PlayerStats.Events.StatsChanged :: BindableEvent
local teamScoredEvent = server.PlayerStats.Events.TeamScored :: BindableEvent

local isStudio = RunService:IsStudio()

local function storeNamed(name: string): any
	return if isStudio then MemoryOrderedStore.named(name) else DataStoreService:GetOrderedDataStore(name)
end

local function mapNamed(name: string): any
	return if isStudio then MemoryHashMap.named(name) else MemoryStoreService:GetHashMap(name)
end

local function budgetOf(requestType: Enum.DataStoreRequestType): number
	local ok, budget = pcall(function(): number
		return DataStoreService:GetRequestBudgetForRequestType(requestType)
	end)
	return if ok then budget :: number else 0
end

-- UpdateAsync spends one of each.
local function hasWriteBudget(): boolean
	return isStudio
		or (budgetOf(Enum.DataStoreRequestType.OrderedRead) > 0 and budgetOf(Enum.DataStoreRequestType.OrderedWrite) > 0)
end

-- Roblox's docs say OrderedList always answers 0 here; in Studio it does not.
-- The older name for the same budget is the fallback, or the boards might never load.
local function hasReadBudget(): boolean
	return isStudio
		or budgetOf(Enum.DataStoreRequestType.OrderedList) > 0
		or budgetOf(Enum.DataStoreRequestType.GetSortedAsync) > 0
end

local boards = Leaderboards.new({
	now = os.time,
	clock = os.clock,
	wait = function(seconds: number)
		task.wait(seconds)
	end,
	update = function(storeName: string, key: string, transform: (old: number?) -> number?)
		storeNamed(storeName):UpdateAsync(key, transform)
	end,
	readTop = function(storeName: string, minScore: number, maxScore: number, count: number): { Leaderboards.Item }
		local isAscending = false
		return storeNamed(storeName):GetSortedAsync(isAscending, count, minScore, maxScore):GetCurrentPage()
	end,
	getMates = function(mapName: string, key: string): TeamMates.Entry?
		return mapNamed(mapName):GetAsync(key)
	end,
	updateMates = function(mapName: string, key: string, transform: any, expirySec: number)
		mapNamed(mapName):UpdateAsync(key, transform, expirySec)
	end,
	hasWriteBudget = hasWriteBudget,
	hasReadBudget = hasReadBudget,
	fetchNames = function(userIds: { number }): any
		return UserService:GetUserInfosByUserIdsAsync(userIds)
	end,
	sendBoards = function(player: Player, payload: LeaderboardTypes.Boards)
		boardsChanged:FireClient(player, payload)
	end,
	sendOwnLines = function(player: Player, payload: LeaderboardTypes.OwnLines)
		ownLinesChanged:FireClient(player, payload)
	end,
})

local limiter = RateLimiter.new(StoreConstants.REQUEST_BURST, StoreConstants.REQUEST_REFILL_PER_SEC)
local connections: { RBXScriptConnection } = {}
local destroyed = false
-- Loops stop when this moves on. They are not cancelled: that could cut a write in half.
local run = 0

local function onPlayerAdded(player: Player)
	boards:addPlayer(player)
	task.spawn(function()
		if PlayerData.waitForLoaded(player, StoreConstants.DATA_WAIT_SEC) then
			local stats = PlayerData.getStats(player, StatsCalendar.weekNumber(os.time()))
			if stats then
				boards:onStatsLoaded(player, stats)
			end
		end
	end)
end

local function onPlayerRemoving(player: Player)
	limiter:forget(player)
	boards:removePlayer(player)
end

local function repeatWhileRunning(intervalSec: number, action: () -> ...any)
	local mine = run
	task.spawn(function()
		while run == mine do
			local ok, problem = pcall(action)
			if not ok then
				log:error(problem)
			end
			task.wait(intervalSec)
		end
	end)
end

local LeaderboardsService = {}

function LeaderboardsService.enable()
	if destroyed or #connections > 0 then
		return
	end
	table.insert(connections, statsChangedEvent.Event:Connect(
		function(player: Player, _kind: PlayerStatsConstants.Kind, stats: StatFields.Summary?)
			if stats then
				boards:onStatsChanged(player, stats)
			end
		end))
	table.insert(connections, teamScoredEvent.Event:Connect(
		function(player: Player, total: number, week: number, mates: { number })
			boards:onTeamScored(player, total, week, mates)
		end))
	table.insert(connections, requestState.OnServerEvent:Connect(function(player: Player)
		if limiter:consume(player) then
			boards:subscribe(player)
		end
	end))
	table.insert(connections, refreshRequestedEvent.Event:Connect(function()
		boards:refreshSoon()
	end))
	table.insert(connections, Players.PlayerAdded:Connect(onPlayerAdded))
	table.insert(connections, Players.PlayerRemoving:Connect(onPlayerRemoving))
	boards:removeAbsent()
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	run += 1
	repeatWhileRunning(StoreConstants.STEP_SEC, function()
		boards:step()
	end)
	repeatWhileRunning(StoreConstants.WRITE_SEC, function()
		boards:flush()
	end)
end

-- Reversible. Yields until the waiting scores are written or time is up.
function LeaderboardsService.disable()
	run += 1
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	local lost = boards:drain()
	if lost > 0 then
		log:warn(`{lost} scores not written in time; each is written when its player next joins`)
	end
end

function LeaderboardsService.destroy()
	destroyed = true
	LeaderboardsService.disable()
	limiter:destroy()
end

LeaderboardsService.enable()
game:BindToClose(LeaderboardsService.destroy)

log:info(`ready — {#StoreConstants.STORES} stores{if isStudio then " (in memory: nothing is saved)" else ""}`)

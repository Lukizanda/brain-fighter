--!strict

----------------------------------------------------------------------
-- leaderboard_boards — reading, writing and telling clients
----------------------------------------------------------------------
-- The real Leaderboards over in-memory stores, with a fake clock, budget, name
-- service and players. A second "server" is a second instance on the same stores.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local LeaderboardConstants = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardConstants)

local server = ServerScriptService.Server
local Leaderboards = require(server.Leaderboards.Leaderboards)
local MemoryHashMap = require(server.Leaderboards.MemoryHashMap)
local MemoryOrderedStore = require(server.Leaderboards.MemoryOrderedStore)
local ScoreCodec = require(server.Leaderboards.ScoreCodec)
local StatsCalendar = require(server.PlayerStats.StatsCalendar)
local StoreConstants = require(server.Leaderboards.LeaderboardStoreConstants)
local TeamMates = require(server.Leaderboards.TeamMates)

local MONDAY = 1799020800 -- 2027-01-04 00:00:00 UTC
local WEEK_SEC = 7 * 86400
local WEEK = StatsCalendar.weekNumber(MONDAY)
local UNKNOWN = LeaderboardConstants.UNKNOWN_NAME
-- Long enough for every store to have been read once more.
local ROUND_SEC = StoreConstants.REFRESH_SEC + 5
-- Roblox's default for OrderedWrite with 20 players.
local PLAYERS = 20
local WRITES_PER_MIN = 30 + PLAYERS * 5
local LISTS_PER_MIN_ALONE = 5 + 2

local function same(label: string, got: any, want: any)
	if got ~= want then
		error(`{label}: {got}, expected {want}`, 0)
	end
end

local function storeName(ranking: string, scope: string): string
	for _, spec in StoreConstants.STORES do
		if spec.ranking == ranking and spec.scope == scope then
			return spec.name
		end
	end
	error(`no store for {ranking} {scope}`)
end

local WEEKLY_SOLO = storeName("soloScore", "weekly")
local EVER_SOLO = storeName("soloScore", "allTime")
local WEEKLY_TEAM = storeName("teamScore", "weekly")
local EVER_TEAM = storeName("teamScore", "allTime")

local function fakePlayer(userId: number): any
	return { UserId = userId, Name = `user{userId}`, DisplayName = `Player {userId}`, Parent = game }
end

-- Weekly values; the all-time ones are the same unless given.
local function statsOf(solo: number, team: number?, duels: number?, soloEver: number?, week: number?): any
	return {
		bestSoloScore = soloEver or solo,
		bestTeamScore = team,
		bossKills = 0,
		duelsWon = duels or 0,
		wordCount = 0,
		week = { number = week or WEEK, bestSoloScore = solo, bestTeamScore = team, duelsWon = duels or 0, wordCount = 0 },
	}
end

local function newWorld(stores: { [string]: any }?, maps: { [string]: any }?): any
	local world: any = {
		time = MONDAY,
		clock = 0,
		stores = stores or {},
		maps = maps or {},
		matesFail = false,
		mateReads = 0,
		goneIds = {} :: { [number]: boolean },
		readsFail = false,
		readBudget = math.huge,
		writesFail = false,
		namesFail = false,
		writeBudget = math.huge,
		refillPerSec = 0,
		readAt = {} :: { { clock: number, name: string } },
		writes = 0,
		overBudget = 0,
		nameRequests = {} :: { { number } },
		boardsSent = {} :: { [any]: { any } },
		ownSent = {} :: { [any]: { any } },
	}
	if not stores then
		for _, spec in StoreConstants.STORES do
			world.stores[spec.name] = MemoryOrderedStore.new()
		end
	end
	local function advance(seconds: number)
		world.clock += seconds
		world.time += seconds
		world.writeBudget = math.min(world.writeBudget + seconds * world.refillPerSec, WRITES_PER_MIN)
	end
	local function addTo(list: { [any]: { any } }, player: any, payload: any)
		list[player] = list[player] or {}
		table.insert(list[player], payload)
	end

	local function mapNamed(name: string): any
		if world.matesFail then
			error("teammates failed on purpose", 0)
		end
		world.maps[name] = world.maps[name] or MemoryHashMap.new()
		return world.maps[name]
	end

	local boards = Leaderboards.new({
		now = function(): number
			return math.floor(world.time)
		end,
		clock = function(): number
			return world.clock
		end,
		-- Never really waits; a wait of 0 still has to pass some time.
		wait = function(seconds: number)
			advance(math.max(seconds, 0.05))
		end,
		update = function(name: string, key: string, transform: any)
			world.writes += 1
			if world.writeBudget < 1 then
				world.overBudget += 1
			end
			world.writeBudget -= 1
			if world.writesFail then
				error("write failed on purpose", 0)
			end
			world.stores[name]:UpdateAsync(key, transform)
		end,
		readTop = function(name: string, low: number, high: number, count: number): any
			table.insert(world.readAt, { clock = world.clock, name = name })
			world.readBudget -= 1
			if world.readsFail then
				error("read failed on purpose", 0)
			end
			return world.stores[name]:GetSortedAsync(false, count, low, high):GetCurrentPage()
		end,
		getMates = function(name: string, key: string): any
			world.mateReads += 1
			return mapNamed(name):GetAsync(key)
		end,
		updateMates = function(name: string, key: string, transform: any, expirySec: number)
			mapNamed(name):UpdateAsync(key, transform, expirySec)
		end,
		hasWriteBudget = function(): boolean
			return world.writeBudget >= 1
		end,
		hasReadBudget = function(): boolean
			return world.readBudget >= 1
		end,
		fetchNames = function(userIds: { number }): any
			table.insert(world.nameRequests, table.clone(userIds))
			if world.namesFail then
				error("names failed on purpose", 0)
			end
			local infos = {}
			for _, userId in userIds do
				if userId < 1000 and not world.goneIds[userId] then -- the others have no account
					table.insert(infos, { Id = userId, DisplayName = `Fetched {userId}` })
				end
			end
			return infos
		end,
		sendBoards = function(player: Player, payload: any)
			addTo(world.boardsSent, player, payload)
		end,
		sendOwnLines = function(player: Player, payload: any)
			addTo(world.ownSent, player, payload)
		end,
	})
	world.boards = boards

	function world.run(seconds: number)
		for _ = 1, seconds do
			advance(1)
			boards:step()
		end
	end
	function world.join(userId: number, stats: any?): any
		local player = fakePlayer(userId)
		boards:addPlayer(player)
		if stats then
			boards:onStatsLoaded(player, stats)
		end
		return player
	end
	-- Puts a row in the store, as another server would.
	function world.seed(ranking: any, userId: number, value: number, week: number?)
		for _, scope in { "weekly", "allTime" } :: { any } do
			local score = ScoreCodec.encode(scope, value, week or WEEK)
			world.stores[storeName(ranking, scope)]:UpdateAsync(ScoreCodec.keyOf(userId), function(): any
				return score
			end)
		end
	end
	function world.stored(name: string, userId: number): number?
		return world.stores[name].values[ScoreCodec.keyOf(userId)]
	end
	-- A win in a team, as PlayerStats reports it.
	function world.teamWin(player: any, total: number, mates: { number })
		boards:onStatsChanged(player, statsOf(0, total))
		boards:onTeamScored(player, total, WEEK, mates)
	end
	function world.storedMates(name: string, userId: number): any
		local map = world.maps[TeamMates.mapNameOf(name)]
		return if map then map.values[ScoreCodec.keyOf(userId)] else nil
	end
	-- What a client is holding.
	function world.seenBy(player: any): any
		local sent = world.boardsSent[player]
		return sent[#sent]
	end
	function world.ownOf(player: any): any
		local sent = world.ownSent[player]
		return sent[#sent]
	end
	function world.watch(): any
		local watcher = world.join(999)
		boards:subscribe(watcher)
		return watcher
	end
	return world
end

local function listed(rows: { any }): string
	local parts: { string } = {}
	for _, row in rows do
		table.insert(parts, `{row.rank}:{row.userId}={row.value}`)
	end
	return table.concat(parts, " ")
end

-- "Ben, Cho", or "none".
local function matesIn(row: any): string
	return if row.teammates then table.concat(row.teammates.names, ", ") else "none"
end

type Case = { name: string, run: () -> ...any }

local cases: { Case } = {
	{ name = "teammates of a best team score", run = function()
		local world = newWorld()
		local watcher = world.watch()
		local ava = world.join(1)
		world.join(2)
		world.run(ROUND_SEC)
		world.teamWin(ava, 2000, { 2, 3 })
		world.run(2)
		local team = world.seenBy(watcher).teamScore
		same("this week", matesIn(team.weekly[1]), "Player 2, Fetched 3")
		same("ever", matesIn(team.allTime[1]), "Player 2, Fetched 3")
		world.teamWin(ava, 1500, { 4 })
		world.run(2)
		same("a worse win later", matesIn(world.seenBy(watcher).teamScore.weekly[1]), "Player 2, Fetched 3")
		world.teamWin(ava, 2500, {})
		world.run(2)
		same("a better one with nobody", matesIn(world.seenBy(watcher).teamScore.weekly[1]), "none")
		world.teamWin(ava, 3000, { 1001, 5 })
		world.run(2)
		same("an account that is gone", matesIn(world.seenBy(watcher).teamScore.weekly[1]), "Fetched 5")
		world.teamWin(ava, 3100, { 11, 12, 13, 14, 15, 16, 17 })
		world.run(2)
		local crowd = world.seenBy(watcher).teamScore.weekly[1].teammates
		same("a crowd, named", #crowd.names, StoreConstants.MAX_MATES)
		same("a crowd, counted", crowd.more, 7 - StoreConstants.MAX_MATES)
	end },
	{ name = "teammates on another server", run = function()
		local world = newWorld()
		world.run(ROUND_SEC)
		world.teamWin(world.join(1), 2000, { 2 })
		world.run(ROUND_SEC)
		world.boards:flush()
		same("weekly entry goes by itself", world.maps[TeamMates.mapNameOf(WEEKLY_TEAM)].expiries[ScoreCodec.keyOf(1)],
			StoreConstants.MATES_EXPIRY_SEC["weekly" :: any])
		local other = newWorld(world.stores, world.maps)
		local watcher = other.watch()
		other.run(ROUND_SEC)
		same("seen there", matesIn(other.seenBy(watcher).teamScore.weekly[1]), "Fetched 2")
		local reads = other.mateReads
		other.run(ROUND_SEC)
		same("known ones are not read again", other.mateReads, reads)
		-- A better score whose teammates have not arrived: the old ones are not its.
		other.seed("teamScore", 1, 2600)
		other.run(ROUND_SEC)
		same("another score's teammates", matesIn(other.seenBy(watcher).teamScore.weekly[1]), "none")
	end },
	{ name = "teammates are saved for the board only", run = function()
		local world = newWorld()
		for userId = 11, 20 do
			world.seed("teamScore", userId, 3000 + userId)
		end
		world.run(ROUND_SEC)
		world.teamWin(world.join(1), 2000, { 2 })
		world.run(ROUND_SEC)
		same("off the board", world.storedMates(WEEKLY_TEAM, 1), nil)
		local reads = world.mateReads
		world.run(StoreConstants.MATES_LOOK_AGAIN_SEC - ROUND_SEC)
		assert(world.mateReads - reads <= 20, `{world.mateReads - reads} reads for rows without teammates`)
	end },
	{ name = "teammates survive a failing store", run = function()
		local world = newWorld()
		local watcher = world.watch()
		world.run(ROUND_SEC)
		world.matesFail = true
		world.teamWin(world.join(1), 2000, { 2 })
		world.run(ROUND_SEC)
		same("shown here anyway", matesIn(world.seenBy(watcher).teamScore.weekly[1]), "Fetched 2")
		world.matesFail = false
		world.run(StoreConstants.MATES_RETRY_SEC + 1)
		same("saved later", world.storedMates(WEEKLY_TEAM, 1).mates[1], 2)
	end },
	{ name = "all-time teammates are renewed without gone accounts", run = function()
		local world = newWorld()
		world.run(ROUND_SEC)
		world.teamWin(world.join(1), 2000, { 2, 3 })
		world.run(2)
		local before = world.storedMates(EVER_TEAM, 1)
		local later = newWorld(world.stores, world.maps)
		world.boards:flush()
		later.time = world.time + StoreConstants.MATES_RENEW_SEC
		later.goneIds[3] = true
		later.namesFail = true
		later.run(ROUND_SEC)
		same("not while names are missing", later.storedMates(EVER_TEAM, 1).savedAt, before.savedAt)
		later.namesFail = false
		later.run(ROUND_SEC)
		local renewed = later.storedMates(EVER_TEAM, 1)
		assert(renewed.savedAt > before.savedAt, "not renewed")
		same("who is left", table.concat(renewed.mates, ","), "2")
	end },
	{ name = "ordering and champions", run = function()
		local world = newWorld()
		world.seed("teamScore", 1, 2000)
		world.seed("teamScore", 2, 3050)
		world.seed("teamScore", 3, 2000)
		world.seed("soloScore", 1, 12)
		world.seed("soloScore", 2, 40)
		world.seed("duelsWon", 4, 3, WEEK - 1)
		local watcher = world.watch()
		same("before the first read", world.seenBy(watcher).duelsWon.isLoaded, false)
		world.run(ROUND_SEC)
		local seen = world.seenBy(watcher)
		same("best team first, a tie shared", listed(seen.teamScore.weekly), "1:2=3050 2:1=2000 2:3=2000")
		same("best solo first", listed(seen.soloScore.weekly), "1:2=40 2:1=12")
		same("team champion", listed({ seen.teamScore.champion }), "1:2=3050")
		same("last week's duel win", #seen.duelsWon.weekly, 0)
		same("loaded and empty", seen.duelsWon.isLoaded, true)
		same("but still the champion", listed({ seen.duelsWon.champion }), "1:4=3")
		same("all-time, a tie shared", listed(seen.teamScore.allTime), "1:2=3050 2:1=2000 2:3=2000")
		same("all-time keeps last week", listed(seen.duelsWon.allTime), "1:4=3")
	end },
	{ name = "all-time rows wait for the store", run = function()
		local world = newWorld()
		world.readsFail = true
		world.seed("soloScore", 5, 30)
		local player = world.join(1, statsOf(8))
		world.boards:subscribe(player)
		world.run(ROUND_SEC)
		local board = world.seenBy(player).soloScore
		same("loaded", board.isAllTimeLoaded, false)
		same("rows", #board.allTime, 0)
		same("champion", board.champion, nil)

		world.readsFail = false
		world.run(StoreConstants.READ_RETRY_SEC + ROUND_SEC)
		board = world.seenBy(player).soloScore
		same("loaded once read", board.isAllTimeLoaded, true)
		same("rows once read", listed(board.allTime), "1:5=30 2:1=8")
	end },
	{ name = "ten rows at most", run = function()
		local world = newWorld()
		for userId = 1, 14 do
			world.seed("soloScore", userId, 100 - userId)
		end
		local watcher = world.watch()
		world.run(ROUND_SEC)
		for _, scope in { "weekly", "allTime" } do
			local rows = world.seenBy(watcher).soloScore[scope]
			same(`{scope} rows`, #rows, LeaderboardConstants.ROW_COUNT)
			same(`{scope} last row`, rows[10].userId, 10)
		end
	end },
	{ name = "the week changes", run = function()
		for _, readsFail in { false, true } do
			local world = newWorld()
			world.time = MONDAY + WEEK_SEC - 2 * ROUND_SEC
			world.seed("soloScore", 5, 30)
			local player = world.join(1, statsOf(8))
			world.boards:subscribe(player)
			world.boards:flush()
			world.run(ROUND_SEC)
			same("on Sunday", listed(world.seenBy(player).soloScore.weekly), "1:5=30 2:1=8")

			world.readsFail = readsFail
			world.run(2 * ROUND_SEC)
			local seen = world.seenBy(player)
			same(`Monday, reads failing {readsFail}`, #seen.soloScore.weekly, 0)
			same("the champion stays", listed({ seen.soloScore.champion }), "1:5=30")
			same("own score", world.ownOf(player).lines.soloScore.value, 0)
			same("own rank", world.ownOf(player).lines.soloScore.rank, nil)

			-- A lower score than last week's still replaces last week's row.
			world.boards:onStatsChanged(player, statsOf(1, nil, 0, 9, WEEK + 1))
			world.boards:flush()
			same("the new week's row", listed(world.seenBy(player).soloScore.weekly), "1:1=1")
			same("stored", world.stored(WEEKLY_SOLO, 1), ScoreCodec.encode("weekly", 1, WEEK + 1))
		end
	end },
	{ name = "a worse score never replaces a better one", run = function()
		local world = newWorld()
		world.seed("teamScore", 1, 3000)
		world.seed("soloScore", 1, 90)
		local better = world.stored(WEEKLY_TEAM, 1)
		local player = world.join(1, statsOf(10, 2000))
		world.boards:subscribe(player)
		world.boards:flush()
		same("stored team score", world.stored(WEEKLY_TEAM, 1), better)
		same("stored solo ever", world.stored(EVER_SOLO, 1), 90)
		world.run(ROUND_SEC)
		same("shown", listed(world.seenBy(player).teamScore.weekly), "1:1=3000")
	end },
	{ name = "a new best shows at once", run = function()
		local world = newWorld()
		world.seed("soloScore", 5, 30)
		local player = world.join(1, statsOf(8))
		world.boards:subscribe(player)
		world.run(ROUND_SEC)
		local reads, writes = #world.readAt, world.writes
		world.boards:onStatsChanged(player, statsOf(31))
		local seen = world.seenBy(player)
		same("weekly", listed(seen.soloScore.weekly), "1:1=31 2:5=30")
		same("champion", listed({ seen.soloScore.champion }), "1:1=31")
		same("store calls for it", #world.readAt + world.writes, reads + writes)
		-- A read before the write must not take it back.
		world.run(ROUND_SEC)
		same("after a read", listed(world.seenBy(player).soloScore.weekly), "1:1=31 2:5=30")
	end },
	{ name = "a missed write is repaired on join", run = function()
		local first = newWorld()
		first.writesFail = true
		local player = first.join(1, statsOf(8, 70_000, 2))
		first.boards:flush()
		first.boards:removePlayer(player)
		same("nothing stored", first.stored(WEEKLY_SOLO, 1), nil)

		local second = newWorld(first.stores)
		second.join(1, statsOf(8, 70_000, 2))
		second.boards:flush()
		same("writes", second.writes, 6)
		for _, spec in StoreConstants.STORES do
			same(`{spec.name} stored`, second.stored(spec.name, 1) ~= nil, true)
		end
	end },
	{ name = "a player leaves", run = function()
		local world = newWorld()
		local player = world.join(1, statsOf(8))
		local watcher = world.watch()
		world.boards:flush()
		world.boards:onStatsChanged(player, statsOf(9))
		-- No stats are asked for from here on.
		world.boards:removePlayer(player)
		same("written on leaving", world.stored(WEEKLY_SOLO, 1), ScoreCodec.encode("weekly", 9, WEEK))
		world.run(2 * ROUND_SEC)
		same("still on the board", listed(world.seenBy(watcher).soloScore.weekly), "1:1=9")
		-- Events run late here: a last score can be announced after they left.
		world.boards:onStatsChanged(player, statsOf(10))
		world.boards:flush()
		same("a late score", world.stored(WEEKLY_SOLO, 1), ScoreCodec.encode("weekly", 10, WEEK))
		-- Removed from the store (an erasure request): this server lets go too.
		world.run(1)
		world.stores[WEEKLY_SOLO]:RemoveAsync(ScoreCodec.keyOf(1))
		world.run(2 * ROUND_SEC)
		same("after an erasure", #world.seenBy(watcher).soloScore.weekly, 0)
	end },
	{ name = "a write fails as the player leaves", run = function()
		local world = newWorld()
		local player = world.join(1, statsOf(9))
		local watcher = world.watch()
		world.writesFail = true
		world.boards:removePlayer(player)
		world.run(2 * ROUND_SEC)
		same("still shown", listed(world.seenBy(watcher).soloScore.weekly), "1:1=9")
		world.writesFail = false
		world.boards:flush()
		same("written later", world.stored(EVER_SOLO, 1), 9)
	end },
	{ name = "a quick rejoin", run = function()
		local world = newWorld()
		local old = world.join(1, statsOf(9))
		local new = world.join(1)
		world.boards:removePlayer(old)
		world.boards:subscribe(new)
		same("own line before the data", world.ownOf(new).isLoaded, false)
		world.boards:onStatsLoaded(new, statsOf(9))
		same("own line after it", world.ownOf(new).isLoaded, true)
		same("own score", world.ownOf(new).lines.soloScore.value, 9)
	end },
	{ name = "a failed read keeps the last rows", run = function()
		local world = newWorld()
		world.seed("soloScore", 5, 30)
		local watcher = world.watch()
		world.run(ROUND_SEC)
		world.readsFail = true
		local before = #world.readAt
		world.run(StoreConstants.READ_RETRY_SEC * 5)
		same("rows", listed(world.seenBy(watcher).soloScore.weekly), "1:5=30")
		local tries = #world.readAt - before
		same(`reads while failing ({tries}) stay few`, tries > 0 and tries <= 6 * #StoreConstants.STORES, true)
		world.readsFail = false
		world.seed("soloScore", 6, 40)
		world.run(ROUND_SEC)
		same("rows once reads work", listed(world.seenBy(watcher).soloScore.weekly), "1:6=40 2:5=30")
	end },
	{ name = "every board loads at once", run = function()
		local world = newWorld()
		local watcher = world.watch()
		world.run(1)
		for _, ranking in LeaderboardConstants.RANKINGS do
			local board = world.seenBy(watcher)[ranking]
			same(`{ranking} loaded after a second`, board.isLoaded and board.isAllTimeLoaded, true)
		end
		same("one read each", #world.readAt, #StoreConstants.STORES)
		same("sent once, not once a store", #world.boardsSent[watcher], 2)

		-- A new server with almost no budget waits for it and loses nothing.
		local poor = newWorld()
		poor.readBudget = 2
		poor.run(5)
		same("reads within the budget", #poor.readAt, 2)
		poor.readBudget = 2
		poor.run(1)
		poor.readBudget = 2
		poor.run(1)
		same("the rest once there is budget", #poor.readAt, #StoreConstants.STORES)
	end },
	{ name = "reads stay in the budget", run = function()
		-- Failing from the start, all six are tried again together.
		for _, readsFail in { false, true } do
			local world = newWorld()
			world.readsFail = readsFail
			world.run(600)
			local perStore: { [string]: number } = {}
			for index, read in world.readAt do
				perStore[read.name] = (perStore[read.name] or 0) + 1
				local inMinute = 0
				for later = index, #world.readAt do
					if world.readAt[later].clock < read.clock + 60 then
						inMinute += 1
					end
				end
				same(`a minute with {inMinute} reads fits one player`, inMinute <= LISTS_PER_MIN_ALONE, true)
			end
			for _, spec in StoreConstants.STORES do
				same(`{spec.name} reads in ten minutes`, perStore[spec.name], if readsFail then 10 else 5)
			end
		end
	end },
	{ name = "the write budget with 20 players", run = function()
		local world = newWorld()
		world.writeBudget = WRITES_PER_MIN
		world.refillPerSec = WRITES_PER_MIN / 60
		local players: { any } = {}
		for userId = 1, PLAYERS do
			players[userId] = world.join(userId, statsOf(userId, 60_000 + userId, userId))
		end
		world.boards:flush()
		same("everyone's six scores", world.writes, PLAYERS * 6)
		world.boards:flush()
		same("nothing changed, nothing written", world.writes, PLAYERS * 6)
		for userId, player in players do
			world.boards:onStatsChanged(player, statsOf(userId + 1, 60_000 + userId, userId))
			world.boards:onStatsChanged(player, statsOf(userId + 2, 60_000 + userId, userId))
		end
		world.boards:flush()
		same("two new bests each, one score a store", world.writes, PLAYERS * 6 + PLAYERS * 2)

		-- Almost no budget left: it waits rather than going over.
		world.writeBudget = 3
		world.refillPerSec = 1
		for userId, player in players do
			world.boards:onStatsChanged(player, statsOf(userId + 30, 70_000 + userId, userId + 30))
		end
		local startedAt = world.clock
		world.boards:flush()
		same("all written", world.writes, PLAYERS * 6 + PLAYERS * 2 + PLAYERS * 6)
		same("it waited", world.clock - startedAt >= PLAYERS * 6 - 3, true)
		same("calls over budget", world.overBudget, 0)
	end },
	{ name = "shutdown", run = function()
		local world = newWorld()
		for userId = 1, PLAYERS do
			world.join(userId, statsOf(userId, 60_000, userId))
		end
		same("left over", world.boards:drain(), 0)
		same("writes", world.writes, PLAYERS * 6)

		local broken = newWorld()
		broken.writesFail = true
		broken.join(1, statsOf(5))
		same("left over when writes fail", broken.boards:drain(), 2)
		same(`one try a second each ({broken.writes})`, broken.writes <= 2 * (StoreConstants.SHUTDOWN_LIMIT_SEC + 1), true)

		local stuck = newWorld()
		stuck.writeBudget = 0
		stuck.join(1, statsOf(5))
		same("left over without budget", stuck.boards:drain(), 2)
		same("writes without budget", stuck.writes, 0)
		same(`gave up in time ({stuck.clock} s)`, stuck.clock <= StoreConstants.SHUTDOWN_LIMIT_SEC + 2, true)
	end },
	{ name = "names", run = function()
		local world = newWorld()
		world.seed("soloScore", 5, 30)
		world.seed("teamScore", 6, 70_000)
		world.seed("duelsWon", 2000, 4)
		world.namesFail = true
		local watcher = world.watch()
		world.join(1, statsOf(40))
		world.run(30)
		local seen = world.seenBy(watcher)
		same("the row without a name", listed(seen.soloScore.weekly), "1:1=40 2:5=30")
		same("its name", seen.soloScore.weekly[2].displayName, UNKNOWN)
		same("a player here", seen.soloScore.weekly[1].displayName, "Player 1")
		same("requests while failing", #world.nameRequests, 1)

		world.namesFail = false
		world.run(StoreConstants.NAME_RETRY_SEC)
		seen = world.seenBy(watcher)
		same("the name once it works", seen.soloScore.weekly[2].displayName, "Fetched 5")
		same("requests", #world.nameRequests, 2)
		same("all missing names in one", #world.nameRequests[2], 3)
		same("no such account", seen.duelsWon.weekly[1].displayName, UNKNOWN)
		world.run(2 * ROUND_SEC)
		same("requests for known names", #world.nameRequests, 2)
	end },
	{ name = "the player's own line", run = function()
		local world = newWorld()
		for userId = 11, 20 do
			world.seed("soloScore", userId, userId) -- tenth place has 11
			world.seed("teamScore", userId, userId * 1000) -- tenth place has 11,000
		end
		local player = world.join(50)
		world.boards:subscribe(player)
		world.run(ROUND_SEC)
		same("data loading", world.ownOf(player).isLoaded, false)
		world.boards:onStatsLoaded(player, statsOf(0))
		local lines = world.ownOf(player).lines
		same("no solo score", lines.soloScore.value, 0)
		same("solo points to go from none", lines.soloScore.gap, 12)
		same("no team score", lines.teamScore.value, 0)
		same("team points to go from none", lines.teamScore.gap, 11_001)
		same("no gap to an open row", lines.duelsWon.gap, nil)

		world.boards:onStatsChanged(player, statsOf(11, 10_500))
		lines = world.ownOf(player).lines
		same("a tie with a lower id", lines.soloScore.gap, 1)
		same("team points to go", lines.teamScore.gap, 501)
		same("not on the board", lines.soloScore.rank, nil)

		world.boards:onStatsChanged(player, statsOf(12, 11_001, 1))
		lines = world.ownOf(player).lines
		same("solo rank", lines.soloScore.rank, 9)
		same("no gap on the board", lines.soloScore.gap, nil)
		same("team rank", lines.teamScore.rank, 10)
		same("duel rank", lines.duelsWon.rank, 1)
	end },
	{ name = "the player's own all-time line", run = function()
		local world = newWorld()
		for userId = 11, 20 do
			world.seed("soloScore", userId, userId * 10, WEEK - 1) -- tenth place has 110
		end
		local player = world.join(50)
		world.boards:subscribe(player)
		world.run(ROUND_SEC)
		world.boards:onStatsLoaded(player, statsOf(0))
		local own = world.ownOf(player)
		same("solo ever, none", own.allTimeLines.soloScore.value, 0)
		same("to go from none", own.allTimeLines.soloScore.gap, 111)
		same("this week is open", own.lines.soloScore.gap, nil)
		same("no team score", own.allTimeLines.teamScore.value, 0)

		world.boards:onStatsChanged(player, statsOf(3, nil, 0, 100))
		own = world.ownOf(player)
		same("solo ever", own.allTimeLines.soloScore.value, 100)
		same("points to go", own.allTimeLines.soloScore.gap, 11)
		same("solo this week", own.lines.soloScore.value, 3)
		same("rank this week", own.lines.soloScore.rank, 1)

		world.boards:onStatsChanged(player, statsOf(4, nil, 0, 125))
		own = world.ownOf(player)
		same("rank ever", own.allTimeLines.soloScore.rank, 9)
		same("no gap on the board", own.allTimeLines.soloScore.gap, nil)
	end },
	{ name = "who is told what", run = function()
		local world = newWorld()
		world.seed("soloScore", 5, 30)
		local quiet = world.join(1, statsOf(8))
		world.run(ROUND_SEC)
		same("sent before asking", world.boardsSent[quiet], nil)
		world.boards:subscribe(quiet)
		same("a late joiner's rows", listed(world.seenBy(quiet).soloScore.weekly), "1:5=30 2:1=8")
		world.run(2 * ROUND_SEC)
		same("sends with nothing new", #world.boardsSent[quiet] + #world.ownSent[quiet], 2)
		world.boards:removePlayer(quiet)
		world.boards:subscribe(quiet)
		same("sends to someone who left", #world.boardsSent[quiet], 1)
	end },
}

return {
	name = "leaderboard_boards",

	verify = function(): (boolean, string?)
		local problems: { string } = {}
		for _, case in cases do
			local ok, err = pcall(case.run)
			if not ok then
				table.insert(problems, `{case.name}: {err}`)
			end
		end
		if #problems > 0 then
			return false, table.concat(problems, "; ")
		end
		return true, `{#cases} cases`
	end,
}

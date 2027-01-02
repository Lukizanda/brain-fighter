--!strict

----------------------------------------------------------------------
-- Leaderboards — the six boards as this server knows them
----------------------------------------------------------------------
-- A ranked copy of PlayerData (wiki/design/leaderboards.md). What a client is
-- shown is the last good read of each store plus the scores of this server's
-- own players, so a new best shows at once and a failed read changes nothing.
--
-- Stores, clocks, names and remotes are injected: LeaderboardsService hands in
-- the real ones, tests hand in fakes.
--
-- A player's scores are copied out of their stats as they change. Leaving
-- needs nothing from PlayerData, which may have let go of them by then.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local LeaderboardConstants = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardConstants)
local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local server = ServerScriptService.Server
local StatFields = require(server.PlayerData.StatFields)
local StatsCalendar = require(server.PlayerStats.StatsCalendar)

local BoardRows = require(script.Parent.BoardRows)
local NameCache = require(script.Parent.NameCache)
local ScoreCodec = require(script.Parent.ScoreCodec)
local ScoreWriter = require(script.Parent.ScoreWriter)
local StoreConstants = require(script.Parent.LeaderboardStoreConstants)
local TeamMates = require(script.Parent.TeamMates)

type RankingId = LeaderboardTypes.RankingId
type Scope = StoreConstants.Scope
type StoreSpec = StoreConstants.StoreSpec

local log = Logger.new("Leaderboards")

local ROW_COUNT = LeaderboardConstants.ROW_COUNT

export type Item = { key: string, value: number }

export type Dependencies = {
	-- Unix seconds, for the week.
	now: () -> number,
	-- Seconds, for intervals.
	clock: () -> number,
	wait: (seconds: number) -> (),
	-- The store calls make one attempt each: they may yield and may error.
	update: (storeName: string, key: string, transform: (old: number?) -> number?) -> (),
	readTop: (storeName: string, minScore: number, maxScore: number, count: number) -> { Item },
	-- Teammates: a memory store's hash map, one attempt each.
	getMates: (mapName: string, key: string) -> TeamMates.Entry?,
	updateMates: (
		mapName: string,
		key: string,
		transform: (old: TeamMates.Entry?) -> TeamMates.Entry?,
		expirySec: number
	) -> (),
	hasWriteBudget: () -> boolean,
	hasReadBudget: () -> boolean,
	fetchNames: (userIds: { number }) -> { NameCache.UserInfo },
	sendBoards: (player: Player, boards: LeaderboardTypes.Boards) -> (),
	sendOwnLines: (player: Player, ownLines: LeaderboardTypes.OwnLines) -> (),
}

type StoreState = {
	spec: StoreSpec,
	entries: { BoardRows.Entry },
	isLoaded: boolean,
	isFailing: boolean,
	nextReadAt: number,
}

type LocalScore = {
	score: number,
	-- When the store confirmed it; nil while it is still to be written.
	writtenAt: number?,
}

local Leaderboards = {}
Leaderboards.__index = Leaderboards

export type Leaderboards = typeof(setmetatable(
	{} :: {
		_deps: Dependencies,
		_writer: ScoreWriter.ScoreWriter,
		_names: NameCache.NameCache,
		_mates: TeamMates.TeamMates,
		_stores: { StoreState },
		-- By store name, then user id. Kept after a player leaves until a read
		-- that began after their last write has brought the score back.
		_local: { [string]: { [number]: LocalScore } },
		_present: { [number]: Player },
		_isStatsLoaded: { [Player]: boolean },
		-- Players whose client has asked for the boards: nothing is sent before.
		_subscribed: { [Player]: boolean },
		_sentOwnLines: { [Player]: LeaderboardTypes.OwnLines },
		_boards: LeaderboardTypes.Boards,
		_shownWeek: number,
		_isStale: boolean,
	},
	Leaderboards
))

local function isSame(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not isSame(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

local function valueOf(stats: StatFields.Summary, ranking: RankingId, scope: Scope): number?
	local from = if scope == "weekly" then stats.week else stats
	return if ranking == "soloScore" then from.bestSoloScore
		elseif ranking == "teamScore" then from.bestTeamScore
		else from.duelsWon
end

function Leaderboards.new(dependencies: Dependencies): Leaderboards
	local stores: { StoreState } = {}
	local localScores: { [string]: { [number]: LocalScore } } = {}
	local startedAt = dependencies.clock()
	for index, spec in StoreConstants.STORES do
		stores[index] = {
			spec = spec,
			entries = {},
			isLoaded = false,
			isFailing = false,
			nextReadAt = startedAt,
		}
		localScores[spec.name] = {}
	end

	local self: Leaderboards
	local writer = ScoreWriter.new({
		update = dependencies.update,
		hasBudget = dependencies.hasWriteBudget,
		clock = dependencies.clock,
		wait = dependencies.wait,
		onWritten = function(storeName: string, userId: number, score: number)
			local own = localScores[storeName][userId]
			if own and own.score == score then
				own.writtenAt = dependencies.clock()
			end
		end,
	})
	local names = NameCache.new({ fetch = dependencies.fetchNames, clock = dependencies.clock })
	self = setmetatable({
		_deps = dependencies,
		_writer = writer,
		_names = names,
		_mates = TeamMates.new({
			now = dependencies.now,
			clock = dependencies.clock,
			get = dependencies.getMates,
			update = dependencies.updateMates,
			hasAccount = function(userId: number): boolean
				return names:has(userId)
			end,
		}),
		_stores = stores,
		_local = localScores,
		_present = {},
		_isStatsLoaded = {},
		_subscribed = {},
		_sentOwnLines = {},
		_boards = {},
		_shownWeek = StatsCalendar.weekNumber(dependencies.now()),
		_isStale = false,
	}, Leaderboards)
	self._boards = self:_buildBoards()
	return self
end

----------------------------------------------------------------------
-- What is shown
----------------------------------------------------------------------

function Leaderboards._rowsOf(self: Leaderboards, store: StoreState): { BoardRows.RankedEntry }
	local scores: { [number]: number } = {}
	for userId, own in self._local[store.spec.name] do
		scores[userId] = own.score
	end
	local minScore, maxScore = ScoreCodec.rangeOf(store.spec.scope, self._shownWeek)
	return BoardRows.build(store.entries, scores, minScore, maxScore, ROW_COUNT)
end

-- Nil with nobody to name. A teammate whose account is gone is left out.
function Leaderboards._teammatesOf(
	self: Leaderboards,
	spec: StoreSpec,
	row: BoardRows.RankedEntry
): LeaderboardTypes.Teammates?
	local entry = if spec.ranking == "teamScore" then self._mates:get(spec.name, row.userId, row.score) else nil
	if not entry then
		return nil
	end
	local names: { string } = {}
	for _, userId in entry.mates do
		if self._names:has(userId) then
			table.insert(names, self._names:get(userId))
		end
	end
	return if #names > 0 then { names = names, more = entry.more } else nil
end

function Leaderboards._buildBoards(self: Leaderboards): LeaderboardTypes.Boards
	local boards: LeaderboardTypes.Boards = {}
	for _, ranking: RankingId in LeaderboardConstants.RANKINGS do
		boards[ranking] = { isLoaded = false, weekly = {}, isAllTimeLoaded = false, allTime = {}, champion = nil }
	end
	for _, store in self._stores do
		local spec = store.spec
		local board = boards[spec.ranking]
		local rows: { LeaderboardTypes.Row } = {}
		for index, entry in self:_rowsOf(store) do
			rows[index] = {
				rank = entry.rank,
				userId = entry.userId,
				displayName = self._names:get(entry.userId),
				value = ScoreCodec.decode(spec.scope, entry.score),
				teammates = self:_teammatesOf(spec, entry),
			}
		end
		if spec.scope == "weekly" then
			board.isLoaded = store.isLoaded
			board.weekly = rows
		elseif store.isLoaded then
			-- Not before: the best player here is no champion just because the
			-- real one has not been read yet.
			board.isAllTimeLoaded = true
			board.allTime = rows
			board.champion = rows[1]
		end
	end
	return boards
end

function Leaderboards._buildOwnLines(self: Leaderboards, player: Player): LeaderboardTypes.OwnLines
	local userId = player.UserId
	local weeklyLines: { [RankingId]: LeaderboardTypes.OwnLine } = {}
	local allTimeLines: { [RankingId]: LeaderboardTypes.OwnLine } = {}
	for _, store in self._stores do
		local spec = store.spec
		local minScore, maxScore = ScoreCodec.rangeOf(spec.scope, self._shownWeek)
		local own = self._local[spec.name][userId]
		local score = if own and own.score >= minScore and own.score <= maxScore then own.score else nil
		local value = if score then ScoreCodec.decode(spec.scope, score) else 0

		local rows = self:_rowsOf(store)
		local rank: number? = nil
		for _, row in rows do
			if row.userId == userId then
				rank = row.rank
			end
		end
		local gap: number? = nil
		if not rank then
			-- A value of 0 sits just below the range.
			gap = BoardRows.gapTo(rows, ROW_COUNT, userId, score or minScore - 1)
		end
		local lines = if spec.scope == "weekly" then weeklyLines else allTimeLines
		lines[spec.ranking] = { value = value, rank = rank, gap = gap }
	end
	return {
		isLoaded = self._isStatsLoaded[player] == true,
		lines = weeklyLines,
		allTimeLines = allTimeLines,
	}
end

-- Sends what changed to everyone who asked. Never yields.
function Leaderboards._publish(self: Leaderboards)
	self._isStale = false
	self._shownWeek = StatsCalendar.weekNumber(self._deps.now())

	local boards = self:_buildBoards()
	local isChanged = not isSame(boards, self._boards)
	self._boards = boards
	for player in self._subscribed do
		if isChanged then
			self._deps.sendBoards(player, boards)
		end
		local ownLines = self:_buildOwnLines(player)
		if not isSame(ownLines, self._sentOwnLines[player]) then
			self._sentOwnLines[player] = ownLines
			self._deps.sendOwnLines(player, ownLines)
		end
	end
end

----------------------------------------------------------------------
-- Players
----------------------------------------------------------------------

function Leaderboards.addPlayer(self: Leaderboards, player: Player)
	self._present[player.UserId] = player
	self._names:set(player.UserId, player.DisplayName)
end

function Leaderboards._take(self: Leaderboards, player: Player, stats: StatFields.Summary, isRepair: boolean)
	local userId = player.UserId
	for _, store in self._stores do
		local spec = store.spec
		local score = ScoreCodec.encode(spec.scope, valueOf(stats, spec.ranking, spec.scope), stats.week.number)
		if not score then
			continue
		end
		local own = self._local[spec.name][userId]
		local isBetter = not own or score > own.score
		if isBetter then
			self._local[spec.name][userId] = { score = score, writtenAt = nil }
		end
		if isBetter or isRepair then
			self._writer:add(spec.name, userId, score)
		end
	end
	self._isStatsLoaded[player] = true
	self:_publish()
end

-- Once, when the player's saved data has loaded. Every score is written again,
-- in case an earlier server could not.
function Leaderboards.onStatsLoaded(self: Leaderboards, player: Player, stats: StatFields.Summary)
	if self._present[player.UserId] == player then
		self:_take(player, stats, true)
	end
end

-- Also for a player who has just left: their last score still counts, and is
-- written by the next flush.
function Leaderboards.onStatsChanged(self: Leaderboards, player: Player, stats: StatFields.Summary)
	self:_take(player, stats, false)
	if self._present[player.UserId] ~= player then
		self._isStatsLoaded[player] = nil
	end
end

-- A win in a team, with the others who helped. Comes after onStatsChanged, and
-- counts only when it is the player's best.
function Leaderboards.onTeamScored(self: Leaderboards, player: Player, total: number, week: number, mates: { number })
	for _, store in self._stores do
		local spec = store.spec
		if spec.ranking ~= "teamScore" then
			continue
		end
		local own = self._local[spec.name][player.UserId]
		if own and own.score == ScoreCodec.encode(spec.scope, total, week) then
			self._mates:set(spec.name, player.UserId, own.score, mates)
			self._isStale = true
		end
	end
end

-- Yields until the player's waiting scores have been tried.
function Leaderboards.removePlayer(self: Leaderboards, player: Player)
	local userId = player.UserId
	-- A quick rejoin is a new Player with the same id.
	if self._present[userId] == player then
		self._present[userId] = nil
	end
	self._isStatsLoaded[player] = nil
	self._subscribed[player] = nil
	self._sentOwnLines[player] = nil
	self._writer:flush(userId)
end

-- Lets go of players who left while nobody was listening.
function Leaderboards.removeAbsent(self: Leaderboards)
	for _, player in table.clone(self._present) do
		if player.Parent == nil then
			task.spawn(self.removePlayer, self, player)
		end
	end
end

-- The player's client is ready: sends the current state, and every change from now on.
function Leaderboards.subscribe(self: Leaderboards, player: Player)
	if self._present[player.UserId] ~= player then
		return
	end
	self._subscribed[player] = true
	self._deps.sendBoards(player, self._boards)
	local ownLines = self:_buildOwnLines(player)
	self._sentOwnLines[player] = ownLines
	self._deps.sendOwnLines(player, ownLines)
end

----------------------------------------------------------------------
-- Reading and writing
----------------------------------------------------------------------

function Leaderboards._read(self: Leaderboards, store: StoreState)
	local spec = store.spec
	local startedAt = self._deps.clock()
	local minScore, maxScore = ScoreCodec.rangeOf(spec.scope, StatsCalendar.weekNumber(self._deps.now()))
	local ok, result = pcall(self._deps.readTop, spec.name, minScore, maxScore, StoreConstants.READ_ROWS)
	if not ok then
		store.nextReadAt = startedAt + StoreConstants.READ_RETRY_SEC
		-- Once per outage, not once a minute.
		if not store.isFailing then
			store.isFailing = true
			log:warn(`{spec.name} not read, keeping its last rows: {result}`)
		end
		return
	end

	local entries: { BoardRows.Entry } = {}
	for _, item in result :: { Item } do
		local userId = ScoreCodec.userIdOf(item.key)
		if userId then
			table.insert(entries, { userId = userId, score = item.value })
		end
	end
	store.entries = entries
	store.isLoaded = true
	store.isFailing = false
	store.nextReadAt = startedAt + StoreConstants.REFRESH_SEC

	local scores = self._local[spec.name]
	for userId, own in scores do
		if not self._present[userId] and own.writtenAt and own.writtenAt < startedAt then
			scores[userId] = nil
		end
	end
	self._isStale = true
end

function Leaderboards._fetchNames(self: Leaderboards)
	local userIds: { number } = {}
	for _, store in self._stores do
		for _, row in self:_rowsOf(store) do
			table.insert(userIds, row.userId)
			local entry = self._mates:get(store.spec.name, row.userId, row.score)
			if entry then
				table.move(entry.mates, 1, #entry.mates, #userIds + 1, userIds)
			end
		end
	end
	if self._names:fetchMissing(userIds) then
		self._isStale = true
	end
end

function Leaderboards._syncMates(self: Leaderboards)
	for _, store in self._stores do
		if store.isLoaded and store.spec.ranking == "teamScore" then
			local canRenew = not self._isStale and not self._names.isIncomplete
			if self._mates:sync(store.spec, self:_rowsOf(store), canRenew) then
				self._isStale = true
			end
		end
	end
end

-- Once a second: every read that is due, as far as the budget goes, then the
-- teammates and names, then whatever changed is sent. What the budget refuses is tried next time.
-- Also empties the weekly boards when Monday comes. Yields.
function Leaderboards.step(self: Leaderboards)
	for _, store in self._stores do
		if self._deps.clock() >= store.nextReadAt then
			if not self._deps.hasReadBudget() then
				break
			end
			self:_read(store)
		end
	end
	self:_syncMates()
	if self._isStale or self._names.isIncomplete then
		self:_fetchNames()
	end
	if self._isStale or StatsCalendar.weekNumber(self._deps.now()) ~= self._shownWeek then
		self:_publish()
	end
end

-- Yields until every waiting score has been tried once.
function Leaderboards.flush(self: Leaderboards)
	self._writer:flush()
end

-- For shutdown. Returns how many scores could not be written in time.
function Leaderboards.drain(self: Leaderboards): number
	return self._writer:drain(StoreConstants.SHUTDOWN_LIMIT_SEC)
end

-- Reads every store again in the next step. For stand-in rows in Studio.
function Leaderboards.refreshSoon(self: Leaderboards)
	for _, store in self._stores do
		store.nextReadAt = self._deps.clock()
	end
end

return Leaderboards

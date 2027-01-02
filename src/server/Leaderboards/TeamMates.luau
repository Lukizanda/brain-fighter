--!strict

----------------------------------------------------------------------
-- TeamMates — who a team score was made with
----------------------------------------------------------------------
-- The ids behind "with Ben, Cho" on the team papers. They are other people's
-- ids under one player's key, where Roblox's automatic erasure cannot find
-- them, so they never go in a data store: they are in a memory store that lets
-- go of every entry by itself (wiki/design/leaderboards.md § Teammates).
--
-- An all-time entry is renewed while its row is on the board, without the
-- accounts that no longer exist. Only rows on a board are ever written, which
-- keeps the whole store to a few dozen entries.
--
-- An entry carries the score it belongs to. Teammates of any other score are
-- not shown.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local BoardRows = require(script.Parent.BoardRows)
local ScoreCodec = require(script.Parent.ScoreCodec)
local StoreConstants = require(script.Parent.LeaderboardStoreConstants)

local log = Logger.new("Leaderboards")

-- As stored. `score` is ScoreCodec's, so a later week's beats an earlier one's.
-- `more`: how many teammates beyond those in `mates`.
export type Entry = { score: number, mates: { number }, more: number, savedAt: number }

export type Dependencies = {
	-- Unix seconds.
	now: () -> number,
	-- Seconds, for intervals.
	clock: () -> number,
	-- One attempt each: they may yield and may error.
	get: (mapName: string, key: string) -> Entry?,
	update: (mapName: string, key: string, transform: (old: Entry?) -> Entry?, expirySec: number) -> (),
	-- False for an account that is gone.
	hasAccount: (userId: number) -> boolean,
}

type Known = {
	entry: Entry?,
	isSaved: boolean,
	-- Nothing was stored for this row: when to look again.
	lookAgainAt: number,
}


local TeamMates = {}
TeamMates.__index = TeamMates

export type TeamMates = typeof(setmetatable(
	{} :: {
		_deps: Dependencies,
		-- By store name, then user id.
		_known: { [string]: { [number]: Known } },
		_nextTryAt: number,
	},
	TeamMates
))

function TeamMates.new(dependencies: Dependencies): TeamMates
	return setmetatable({ _deps = dependencies, _known = {}, _nextTryAt = -math.huge }, TeamMates)
end

function TeamMates.mapNameOf(storeName: string): string
	return storeName .. StoreConstants.MATES_SUFFIX
end

function TeamMates._of(self: TeamMates, storeName: string): { [number]: Known }
	local known = self._known[storeName]
	if not known then
		known = {}
		self._known[storeName] = known
	end
	return known
end

-- A player on this server has just made this score. Saved by the next sync, if
-- it is on the board.
function TeamMates.set(self: TeamMates, storeName: string, userId: number, score: number, mates: { number })
	local named = math.min(#mates, StoreConstants.MAX_MATES)
	self:_of(storeName)[userId] = {
		entry = {
			score = score,
			mates = table.move(mates, 1, named, 1, {}),
			more = #mates - named,
			savedAt = self._deps.now(),
		},
		isSaved = false,
		lookAgainAt = 0,
	}
end

-- Nil when they are not known.
function TeamMates.get(self: TeamMates, storeName: string, userId: number, score: number): Entry?
	local known = self:_of(storeName)[userId]
	local entry = if known then known.entry else nil
	return if entry and entry.score == score then entry else nil
end

function TeamMates._save(self: TeamMates, spec: StoreConstants.StoreSpec, userId: number, known: Known)
	local entry = known.entry :: Entry
	self._deps.update(TeamMates.mapNameOf(spec.name), ScoreCodec.keyOf(userId), function(old: Entry?): Entry?
		if old and (old.score > entry.score or (old.score == entry.score and old.savedAt > entry.savedAt)) then
			return nil
		end
		return entry
	end, StoreConstants.MATES_EXPIRY_SEC[spec.scope])
	known.isSaved = true
end

-- Brings one row up to date. True when what it shows may have changed.
function TeamMates._syncRow(self: TeamMates, spec: StoreConstants.StoreSpec, row: BoardRows.RankedEntry, canRenew: boolean): boolean
	local ofStore = self:_of(spec.name)
	local known = ofStore[row.userId]
	local entry = if known then known.entry else nil

	if not entry or entry.score ~= row.score then
		if known and self._deps.clock() < known.lookAgainAt then
			return false
		end
		local found = self._deps.get(TeamMates.mapNameOf(spec.name), ScoreCodec.keyOf(row.userId))
		-- A new best may have come in while this waited.
		if ofStore[row.userId] ~= known then
			return false
		end
		ofStore[row.userId] = {
			entry = found,
			isSaved = true,
			lookAgainAt = self._deps.clock() + StoreConstants.MATES_LOOK_AGAIN_SEC,
		}
		return found ~= nil
	end

	local isOld = self._deps.now() - entry.savedAt >= StoreConstants.MATES_RENEW_SEC
	if known.isSaved and isOld and canRenew and spec.scope == "allTime" then
		local mates: { number } = {}
		for _, userId in entry.mates do
			if self._deps.hasAccount(userId) then
				table.insert(mates, userId)
			end
		end
		known.entry = { score = entry.score, mates = mates, more = entry.more, savedAt = self._deps.now() }
		known.isSaved = false
	end
	if not known.isSaved then
		self:_save(spec, row.userId, known)
	end
	return false
end

-- Saves, reads and renews what the shown rows need. Call once the board has
-- been read. `canRenew`: every name has been asked for, so an account without
-- one is gone. True when something was learned. Yields.
function TeamMates.sync(
	self: TeamMates,
	spec: StoreConstants.StoreSpec,
	rows: { BoardRows.RankedEntry },
	canRenew: boolean
): boolean
	if self._deps.clock() < self._nextTryAt then
		return false
	end
	local isChanged = false
	local isShown: { [number]: boolean } = {}
	for _, row in rows do
		isShown[row.userId] = true
		local ok, result = pcall(self._syncRow, self, spec, row, canRenew)
		if not ok then
			self._nextTryAt = self._deps.clock() + StoreConstants.MATES_RETRY_SEC
			log:warn(`teammates not read or saved, will retry: {result}`)
			return isChanged
		end
		isChanged = isChanged or result :: boolean
	end
	-- Off the board. An unsaved one is kept: it may have been set while this waited,
	-- so that its row is not in `rows` yet.
	local ofStore = self:_of(spec.name)
	for userId, known in ofStore do
		if not isShown[userId] and known.isSaved then
			ofStore[userId] = nil
		end
	end
	return isChanged
end

return TeamMates

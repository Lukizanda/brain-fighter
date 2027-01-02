--!strict

----------------------------------------------------------------------
-- NameCache — display names for the rows
----------------------------------------------------------------------
-- One request for all the missing names, and none for a name already known or
-- for a player on this server.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardConstants = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local StoreConstants = require(script.Parent.LeaderboardStoreConstants)

local log = Logger.new("Leaderboards")

export type UserInfo = { Id: number, DisplayName: string }

export type Dependencies = {
	-- UserService:GetUserInfosByUserIdsAsync: may yield, may error, may leave ids out.
	fetch: (userIds: { number }) -> { UserInfo },
	clock: () -> number,
}

local NameCache = {}
NameCache.__index = NameCache

export type NameCache = typeof(setmetatable(
	{} :: {
		_deps: Dependencies,
		_names: { [number]: string },
		_nextTryAt: number,
		-- True while a name asked for is still missing.
		isIncomplete: boolean,
	},
	NameCache
))

function NameCache.new(dependencies: Dependencies): NameCache
	return setmetatable({ _deps = dependencies, _names = {}, _nextTryAt = -math.huge, isIncomplete = false }, NameCache)
end

function NameCache.set(self: NameCache, userId: number, displayName: string)
	self._names[userId] = displayName
end

function NameCache.get(self: NameCache, userId: number): string
	return self._names[userId] or LeaderboardConstants.UNKNOWN_NAME
end

-- False while the name is not known, and for an account that is gone.
function NameCache.has(self: NameCache, userId: number): boolean
	return self:get(userId) ~= LeaderboardConstants.UNKNOWN_NAME
end

-- Yields when a name is missing. After a failure nothing is asked for a while.
-- True when names were learned.
function NameCache.fetchMissing(self: NameCache, userIds: { number }): boolean
	local missing: { number } = {}
	for _, userId in userIds do
		if not self._names[userId] and not table.find(missing, userId) then
			table.insert(missing, userId)
		end
	end
	self.isIncomplete = #missing > 0
	local now = self._deps.clock()
	if #missing == 0 or now < self._nextTryAt then
		return false
	end

	local ok, result = pcall(self._deps.fetch, missing)
	if not ok then
		self._nextTryAt = now + StoreConstants.NAME_RETRY_SEC
		log:warn(`{#missing} names not fetched: {result}`)
		return false
	end
	for _, info in result :: { UserInfo } do
		self._names[info.Id] = info.DisplayName
	end
	-- Left out of a good answer: no such account, so do not ask again.
	for _, userId in missing do
		self._names[userId] = self._names[userId] or LeaderboardConstants.UNKNOWN_NAME
	end
	self.isIncomplete = false
	return true
end

return NameCache

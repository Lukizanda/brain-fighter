--!strict

----------------------------------------------------------------------
-- PlayerData — what the game remembers about a player
----------------------------------------------------------------------
-- The only code that touches saved data (wiki/design/tutorial.md,
-- persistence-progression.md § 3). Gameplay calls the functions at the
-- bottom and never sees a profile.
--
-- A load that fails costs the player nothing but the memory: nobody is
-- kicked, the reads answer "unknown" and the write answers false.
--
-- The store is injected (PlayerDataService hands in ProfileStore), so
-- tests run against a fake one with no DataStore and no real Player.
--
-- ProfileStore.luau beside this file is vendored, unmodified:
-- github.com/MadStudioRoblox/ProfileStore, commit
-- 45c9847cbcf1fc260369c50eb335aba7c35aecdd, Apache-2.0
-- (ProfileStore.LICENSE.md).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(script.Parent.PlayerDataConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local StatFields = require(script.Parent.StatFields)

local log = Logger.new("PlayerData")

-- The part of a ProfileStore profile this module uses.
export type Profile = {
	Data: Constants.Data,
	IsActive: (self: any) -> boolean,
	Reconcile: (self: any) -> (),
	AddUserId: (self: any, userId: number) -> (),
	EndSession: (self: any) -> (),
	OnSessionEnd: { Connect: (self: any, listener: () -> ()) -> any },
}

export type Store = {
	StartSessionAsync: (self: any, key: string, params: { Cancel: () -> boolean }) -> Profile?,
}

type Record = {
	-- nil while loading, and for good when the load failed.
	profile: Profile?,
	failed: boolean,
}

local Cache = {}
Cache.__index = Cache

export type Cache = typeof(setmetatable(
	{} :: {
		store: Store?,
		loadTimeoutSec: number,
		records: { [Player]: Record },
		released: { [Player]: boolean },
	},
	Cache
))

local function newCache(store: Store?, loadTimeoutSec: number?): Cache
	return setmetatable({
		store = store,
		loadTimeoutSec = loadTimeoutSec or Constants.LOAD_TIMEOUT_SEC,
		records = {},
		-- Weak: only waiters still holding the player need the answer.
		released = setmetatable({}, { __mode = "k" }) :: any,
	}, Cache)
end

-- Yields until the session starts or is given up on.
function Cache.load(self: Cache, player: Player)
	if self.records[player] or player.Parent == nil then
		return -- already handled, or gone before we got to them
	end
	self.released[player] = nil

	local record: Record = { profile = nil, failed = false }
	self.records[player] = record

	local function abandoned(): boolean
		return self.records[player] ~= record or not player.Parent
	end

	local userId = player.UserId
	local deadline = os.clock() + self.loadTimeoutSec
	local ok, result = pcall(function(): Profile?
		local store = assert(self.store, "no store")
		return store:StartSessionAsync(Constants.KEY_PREFIX .. userId, {
			Cancel = function(): boolean
				return abandoned() or os.clock() >= deadline
			end,
		})
	end)
	local profile: Profile? = if ok then result :: Profile? else nil

	-- ProfileStore's mock ignores Cancel, and a real load can finish just as they
	-- leave: a session nobody will use has to be ended here or it stays locked.
	if abandoned() then
		if profile then
			profile:EndSession()
		end
		return
	end

	if not profile then
		record.failed = true
		log:warn(`No saved data for {userId}, playing without it: {if ok then "session not started" else result}`)
		return
	end

	local prepared, problem = pcall(function()
		profile:AddUserId(userId)
		profile:Reconcile()
		profile.OnSessionEnd:Connect(function()
			if self.records[player] == record then
				record.profile = nil
				record.failed = true
				log:warn(`Saved data for {userId} was taken over by another server`)
			end
		end)
	end)
	if not prepared or not profile:IsActive() then
		record.failed = true
		profile:EndSession()
		log:warn(`Saved data for {userId} is unusable: {if prepared then "session already ended" else problem}`)
		return
	end

	record.profile = profile
end

-- Saves and unlocks. Safe to call for a player who is still loading.
function Cache.release(self: Cache, player: Player)
	local record = self.records[player]
	self.released[player] = true
	if not record then
		return
	end
	self.records[player] = nil
	if record.profile then
		record.profile:EndSession()
	end
end

function Cache.releaseAll(self: Cache)
	for player in table.clone(self.records) do
		self:release(player)
	end
end

local function activeData(self: Cache, player: Player): Constants.Data?
	local record = self.records[player]
	local profile = record and record.profile
	-- IsActive, because a change to an ended session is never saved.
	if profile and profile:IsActive() then
		return profile.Data
	end
	return nil
end

function Cache.isLoaded(self: Cache, player: Player): boolean
	return activeData(self, player) ~= nil
end

function Cache.waitForLoaded(self: Cache, player: Player, timeoutSec: number): boolean
	local deadline = os.clock() + timeoutSec
	while true do
		if self.released[player] or player.Parent == nil then
			return false
		end
		if self:isLoaded(player) then
			return true
		end
		-- No record yet means the join has not reached us: keep waiting.
		local record = self.records[player]
		if (record and record.failed) or os.clock() >= deadline then
			return false
		end
		task.wait(Constants.WAIT_POLL_SEC)
	end
end

function Cache.hasSeenTutorial(self: Cache, player: Player): boolean?
	local data = activeData(self, player)
	if not data then
		return nil
	end
	return data.tutorialSeen
end

function Cache.markTutorialSeen(self: Cache, player: Player): boolean
	local data = activeData(self, player)
	if not data then
		return false
	end
	data.tutorialSeen = true
	return true
end

function Cache.getStats(self: Cache, player: Player, week: number): StatFields.Summary?
	local data = activeData(self, player)
	return if data then StatFields.summarize(data.stats, week) else nil
end

function Cache.recordWord(self: Cache, player: Player, word: string, energy: number, week: number): boolean
	local data = activeData(self, player)
	return data ~= nil and StatFields.addWord(data.stats, word, energy, week)
end

function Cache.recordBossKill(self: Cache, player: Player, kill: StatFields.BossKill, week: number): (boolean, boolean)
	local data = activeData(self, player)
	if not data then
		return false, false
	end
	return true, StatFields.addBossKill(data.stats, kill, week)
end

function Cache.recordDuelWin(self: Cache, player: Player, week: number): boolean
	local data = activeData(self, player)
	if not data then
		return false
	end
	StatFields.addDuelWin(data.stats, week)
	return true
end

----------------------------------------------------------------------
-- The game's instance
----------------------------------------------------------------------

local live = newCache(nil)

local PlayerData = {}

-- A private instance over another store, for tests.
PlayerData.new = newCache

-- PlayerDataService only.
function PlayerData.start(store: Store)
	live.store = store
end

function PlayerData.load(player: Player)
	live:load(player)
end

function PlayerData.release(player: Player)
	live:release(player)
end

function PlayerData.releaseAll()
	live:releaseAll()
end

function PlayerData.waitForLoaded(player: Player, timeoutSec: number): boolean
	return live:waitForLoaded(player, timeoutSec)
end

function PlayerData.isLoaded(player: Player): boolean
	return live:isLoaded(player)
end

-- nil when the data is not loaded.
function PlayerData.hasSeenTutorial(player: Player): boolean?
	return live:hasSeenTutorial(player)
end

-- False when the data is not loaded.
function PlayerData.markTutorialSeen(player: Player): boolean
	return live:markTutorialSeen(player)
end

-- A copy of the player's stats with `week` as the current week: its weekly part
-- is empty when the saved one is older. Nil when the data is not loaded.
function PlayerData.getStats(player: Player, week: number): StatFields.Summary?
	return live:getStats(player, week)
end

-- The three below are for PlayerStats, which decides what counts. True when the
-- saved stats changed; false when nothing did or the data is not loaded.
function PlayerData.recordWord(player: Player, word: string, energy: number, week: number): boolean
	return live:recordWord(player, word, energy, week)
end

-- Also answers whether the kill's score is the player's best ever of its kind.
function PlayerData.recordBossKill(player: Player, kill: StatFields.BossKill, week: number): (boolean, boolean)
	return live:recordBossKill(player, kill, week)
end

function PlayerData.recordDuelWin(player: Player, week: number): boolean
	return live:recordDuelWin(player, week)
end

return PlayerData

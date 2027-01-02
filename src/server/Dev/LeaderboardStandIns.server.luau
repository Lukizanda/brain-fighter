--!strict

----------------------------------------------------------------------
-- LeaderboardStandIns
----------------------------------------------------------------------
-- Studio only. Fills the in-memory leaderboards, so the banner, the cabinet
-- and the ribbon can be looked at with any number of rows.
--
-- In a playtest, from the SERVER:
--   workspace:SetAttribute("LeaderboardStandIns", 10)   -- 0 to 12 rows a board
--   workspace:SetAttribute("LeaderboardStandIns", nil)  -- take them away
--
-- Each change replaces the last stand-ins and shows within about a second.
-- The accounts are real, so names and avatar pictures load. Rows 9 to 12 have
-- no account behind them and show the unknown name. Places 2 and 3 tie in every ranking.
-- Team rows name up to three teammates, and one counts two more; the fifth row names nobody.
-- The playing user's own scores are never touched.
----------------------------------------------------------------------

local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

if not RunService:IsStudio() then
	return
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local server = ServerScriptService.Server
local MemoryHashMap = require(server.Leaderboards.MemoryHashMap)
local MemoryOrderedStore = require(server.Leaderboards.MemoryOrderedStore)
local ScoreCodec = require(server.Leaderboards.ScoreCodec)
local StatsCalendar = require(server.PlayerStats.StatsCalendar)
local StoreConstants = require(server.Leaderboards.LeaderboardStoreConstants)
local TeamMates = require(server.Leaderboards.TeamMates)

local log = Logger.new("LeaderboardStandIns")
local refreshRequestedEvent = server.Leaderboards.Events.RefreshRequested :: BindableEvent

local ATTRIBUTE = "LeaderboardStandIns"
local USER_IDS = { 156, 261, 1, 16, 2, 3, 8, 735878936, 4, 5, 6, 7 }
local NAMED_ACCOUNTS = 8
-- Best first, one for each user id.
local VALUES = {
	soloScore = { 3640, 3380, 3380, 3150, 2880, 2710, 2460, 2240, 1980, 1620, 1240, 760 },
	teamScore = { 4020, 3710, 3710, 3490, 3260, 2950, 2580, 2310, 2060, 1740, 1130, 540 },
	duelsWon = { 31, 24, 24, 19, 15, 12, 9, 6, 4, 2, 1, 1 },
}

-- How many teammates each team row names, taken from the same accounts.
local MATE_COUNTS = { 1, 3, 2, 1, 0, 3, 3, 1, 2, 3, 1, 1 }
local CROWDED_ROW, CROWD = 7, 2

local function matesOf(index: number): { number }
	local mates: { number } = {}
	for step = 1, MATE_COUNTS[index] do
		-- The accounts with a name come first.
		table.insert(mates, USER_IDS[(index + step - 1) % NAMED_ACCOUNTS + 1])
	end
	return mates
end

local function show()
	local wanted = workspace:GetAttribute(ATTRIBUTE)
	local count = if type(wanted) == "number" then math.clamp(math.floor(wanted), 0, #USER_IDS) else 0
	local week = StatsCalendar.weekNumber(os.time())
	for _, spec in StoreConstants.STORES do
		local store = MemoryOrderedStore.named(spec.name)
		for index, userId in USER_IDS do
			local key = ScoreCodec.keyOf(userId)
			store:RemoveAsync(key)
			local score = ScoreCodec.encode(spec.scope, VALUES[spec.ranking][index], week)
			if index <= count and score then
				store:UpdateAsync(key, function(): number
					return score
				end)
				if spec.ranking == "teamScore" then
					MemoryHashMap.named(TeamMates.mapNameOf(spec.name)):UpdateAsync(key, function(): TeamMates.Entry
						return { score = score, mates = matesOf(index), more = if index == CROWDED_ROW then CROWD else 0, savedAt = os.time() }
					end, StoreConstants.MATES_EXPIRY_SEC[spec.scope])
				end
			end
		end
	end
	refreshRequestedEvent:Fire()
	log:info(`{count} stand-in rows on each board`)
end

workspace:GetAttributeChangedSignal(ATTRIBUTE):Connect(show)
if workspace:GetAttribute(ATTRIBUTE) ~= nil then
	show()
end

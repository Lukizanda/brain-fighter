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
-- Each change replaces the last stand-ins and shows within about 6 seconds.
-- The accounts are real, so names and avatar pictures load. Rows 9 to 12 have
-- no account behind them and show the unknown name. Places 2 and 3 tie in every ranking.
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
local MemoryOrderedStore = require(server.Leaderboards.MemoryOrderedStore)
local ScoreCodec = require(server.Leaderboards.ScoreCodec)
local StatsCalendar = require(server.PlayerStats.StatsCalendar)
local StoreConstants = require(server.Leaderboards.LeaderboardStoreConstants)

local log = Logger.new("LeaderboardStandIns")
local refreshRequestedEvent = server.Leaderboards.Events.RefreshRequested :: BindableEvent

local ATTRIBUTE = "LeaderboardStandIns"
local USER_IDS = { 156, 261, 1, 16, 2, 3, 8, 735878936, 4, 5, 6, 7 }
-- Best first, one for each user id.
local VALUES = {
	fastestSolo = { 61250, 74800, 74800, 80415, 88020, 93777, 101300, 118045, 133900, 152600, 170010, 200500 },
	differentWords = { 128, 96, 96, 81, 64, 52, 40, 33, 21, 12, 7, 2 },
	duelsWon = { 31, 24, 24, 19, 15, 12, 9, 6, 4, 2, 1, 1 },
}

local function show()
	local wanted = workspace:GetAttribute(ATTRIBUTE)
	local count = if type(wanted) == "number" then math.clamp(math.floor(wanted), 0, #USER_IDS) else 0
	local week = StatsCalendar.weekNumber(os.time())
	for _, spec in StoreConstants.STORES do
		local store = MemoryOrderedStore.named(spec.name)
		for index, userId in USER_IDS do
			local key = ScoreCodec.keyOf(userId)
			store:RemoveAsync(key)
			local score = ScoreCodec.encode(spec.ranking, spec.scope, VALUES[spec.ranking][index], week)
			if index <= count and score then
				store:UpdateAsync(key, function(): number
					return score
				end)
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

--!strict

----------------------------------------------------------------------
-- LeaderboardStoreConstants — the six stores and how often they are used
----------------------------------------------------------------------
-- wiki/design/leaderboards.md § How it is stored.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BrainScoreConstants = require(ServerScriptService.Server.PlayerStats.BrainScoreConstants)
local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)

export type Scope = "weekly" | "allTime"

export type StoreSpec = {
	name: string,
	ranking: LeaderboardTypes.RankingId,
	scope: Scope,
}

-- A new scoring starts new boards.
local SCORE_VERSION = BrainScoreConstants.VERSION

local DAY_SEC = 86400

local STORES: { StoreSpec } = {
	{ name = `Leaderboard_Weekly_SoloScore_v{SCORE_VERSION}`, ranking = "soloScore", scope = "weekly" },
	{ name = `Leaderboard_Weekly_TeamScore_v{SCORE_VERSION}`, ranking = "teamScore", scope = "weekly" },
	{ name = "Leaderboard_Weekly_DuelsWon", ranking = "duelsWon", scope = "weekly" },
	{ name = `Leaderboard_AllTime_SoloScore_v{SCORE_VERSION}`, ranking = "soloScore", scope = "allTime" },
	{ name = `Leaderboard_AllTime_TeamScore_v{SCORE_VERSION}`, ranking = "teamScore", scope = "allTime" },
	{ name = "Leaderboard_AllTime_DuelsWon", ranking = "duelsWon", scope = "allTime" },
}

return table.freeze({
	STORES = STORES,

	REFRESH_SEC = 120,
	-- After a failed read. Each store is read at most once in this time, so the six
	-- stay under the 7 reads a minute of a lone player however they bunch up.
	READ_RETRY_SEC = 60,
	-- More than the ten shown, for the same one request: the store's order among
	-- equal scores is not documented, so ties at tenth place are settled here.
	READ_ROWS = 100,
	STEP_SEC = 1,

	WRITE_SEC = 120,
	BUDGET_POLL_SEC = 1,
	-- Inside Roblox's 30 seconds for BindToClose.
	SHUTDOWN_LIMIT_SEC = 25,
	SHUTDOWN_WORKERS = 8,

	NAME_RETRY_SEC = 60,

	-- Teammates, in a memory store named after the board's store. Each entry goes
	-- by itself: a weekly one outlives its week, an all-time one is renewed while
	-- its row is on the board. Roblox allows 45 days at most.
	MATES_SUFFIX = "_Mates",
	MATES_EXPIRY_SEC = { weekly = 8 * DAY_SEC, allTime = 30 * DAY_SEC } :: { [Scope]: number },
	-- Named per row; any others are only counted.
	MAX_MATES = 3,
	MATES_RENEW_SEC = 7 * DAY_SEC,
	-- A row without teammates: another server may still be saving them.
	MATES_LOOK_AGAIN_SEC = 600,
	MATES_RETRY_SEC = 60,

	-- Longer than PlayerData's own limit, which answers first.
	DATA_WAIT_SEC = 180,

	REQUEST_BURST = 3,
	REQUEST_REFILL_PER_SEC = 0.5,
})

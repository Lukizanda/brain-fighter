--!strict

----------------------------------------------------------------------
-- LeaderboardStoreConstants — the six stores and how often they are used
----------------------------------------------------------------------
-- wiki/design/leaderboards.md § How it is stored.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)

export type Scope = "weekly" | "allTime"

export type StoreSpec = {
	name: string,
	ranking: LeaderboardTypes.RankingId,
	scope: Scope,
}

-- Raise after a boss balance change that makes old times unfair: it starts a new board.
-- A new store name also needs its own erasure template in Creator Hub.
local FASTEST_SOLO_VERSION = 1

local STORES: { StoreSpec } = {
	{ name = `Leaderboard_Weekly_FastestSolo_v{FASTEST_SOLO_VERSION}`, ranking = "fastestSolo", scope = "weekly" },
	{ name = "Leaderboard_Weekly_DifferentWords", ranking = "differentWords", scope = "weekly" },
	{ name = "Leaderboard_Weekly_DuelsWon", ranking = "duelsWon", scope = "weekly" },
	{ name = `Leaderboard_AllTime_FastestSolo_v{FASTEST_SOLO_VERSION}`, ranking = "fastestSolo", scope = "allTime" },
	{ name = "Leaderboard_AllTime_DifferentWords", ranking = "differentWords", scope = "allTime" },
	{ name = "Leaderboard_AllTime_DuelsWon", ranking = "duelsWon", scope = "allTime" },
}

return table.freeze({
	STORES = STORES,

	REFRESH_SEC = 120,
	-- Between the first reads of two stores, which keeps them apart from then on.
	REFRESH_STAGGER_SEC = 5,
	-- After a failed read. Six stores failing stay under the 7 reads a minute of a lone player.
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
	-- Longer than PlayerData's own limit, which answers first.
	DATA_WAIT_SEC = 180,

	REQUEST_BURST = 3,
	REQUEST_REFILL_PER_SEC = 0.5,
})

--!strict

----------------------------------------------------------------------
-- ScoreCodec — between a player's stats and the integers in the stores
----------------------------------------------------------------------
-- A bigger score is always better. Times are stored as UNIT - milliseconds,
-- and a weekly score is week * UNIT + value, so one range of scores is one
-- week and any later week beats an earlier one.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)
local StoreConstants = require(script.Parent.LeaderboardStoreConstants)

type RankingId = LeaderboardTypes.RankingId
type Scope = StoreConstants.Scope

local UNIT = 10_000_000
local MAX_VALUE = UNIT - 1
-- Roblox's automatic erasure finds keys by this pattern.
local KEY_PREFIX = "User_"
local KEY_PATTERN = "^User_(%-?%d+)$"

local TIMED: { [RankingId]: boolean } = { fastestSolo = true }

local ScoreCodec = {}

function ScoreCodec.keyOf(userId: number): string
	return string.format("%s%d", KEY_PREFIX, userId)
end

-- Nil for a key this game did not write.
function ScoreCodec.userIdOf(key: string): number?
	local digits = string.match(key, KEY_PATTERN)
	return if digits then tonumber(digits) else nil
end

-- Nil when there is nothing to rank: no time, a count of 0, or a time too long
-- to fit (over 2.7 hours).
function ScoreCodec.encode(ranking: RankingId, scope: Scope, value: number?, week: number): number?
	if not value then
		return nil
	end
	local part: number
	if TIMED[ranking] then
		-- At least 1 ms: a zero would spill into the next week.
		part = UNIT - math.max(math.round(value), 1)
	else
		part = math.min(math.floor(value), MAX_VALUE)
	end
	if part < 1 then
		return nil
	end
	return if scope == "weekly" then week * UNIT + part else part
end

function ScoreCodec.decode(ranking: RankingId, scope: Scope, score: number): number
	local part = if scope == "weekly" then score % UNIT else score
	return if TIMED[ranking] then UNIT - part else part
end

-- The scores that belong on a board: this week's, or any.
function ScoreCodec.rangeOf(scope: Scope, week: number): (number, number)
	local base = if scope == "weekly" then week * UNIT else 0
	return base + 1, base + MAX_VALUE
end

-- What a player without a score counts as: nil for a time, otherwise zero.
function ScoreCodec.emptyValue(ranking: RankingId): number?
	return if TIMED[ranking] then nil else 0
end

return ScoreCodec

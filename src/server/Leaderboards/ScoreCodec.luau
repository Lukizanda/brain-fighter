--!strict

----------------------------------------------------------------------
-- ScoreCodec — between a player's stats and the integers in the stores
----------------------------------------------------------------------
-- A bigger score is always better. A weekly score is week * UNIT + value, so one
-- range of scores is one week and any later week beats an earlier one.
----------------------------------------------------------------------

local StoreConstants = require(script.Parent.LeaderboardStoreConstants)

type Scope = StoreConstants.Scope

local UNIT = 10_000_000
local MAX_VALUE = UNIT - 1
-- Roblox's automatic erasure finds keys by this pattern.
local KEY_PREFIX = "User_"
local KEY_PATTERN = "^User_(%-?%d+)$"

local ScoreCodec = {}

function ScoreCodec.keyOf(userId: number): string
	return string.format("%s%d", KEY_PREFIX, userId)
end

-- Nil for a key this game did not write.
function ScoreCodec.userIdOf(key: string): number?
	local digits = string.match(key, KEY_PATTERN)
	return if digits then tonumber(digits) else nil
end

-- Nil when there is nothing to rank: no value, or 0.
function ScoreCodec.encode(scope: Scope, value: number?, week: number): number?
	if not value then
		return nil
	end
	local part = math.min(math.floor(value), MAX_VALUE)
	if part < 1 then
		return nil
	end
	return if scope == "weekly" then week * UNIT + part else part
end

function ScoreCodec.decode(scope: Scope, score: number): number
	return if scope == "weekly" then score % UNIT else score
end

-- The scores that belong on a board: this week's, or any.
function ScoreCodec.rangeOf(scope: Scope, week: number): (number, number)
	local base = if scope == "weekly" then week * UNIT else 0
	return base + 1, base + MAX_VALUE
end

return ScoreCodec

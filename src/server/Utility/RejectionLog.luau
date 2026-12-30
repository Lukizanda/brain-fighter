--!strict

----------------------------------------------------------------------
-- RejectionLog
----------------------------------------------------------------------
-- Decides whether a refused client request gets a log line. Each
-- (actor, reason) pair is reported at once and then at most once per
-- THROTTLE_SEC: a single probe always leaves a trace, and a client looping a
-- remote cannot bury everyone else's warnings.
--
-- Deliberately not Logger:warnThrottled: its interval is a call count, so it
-- would swallow the first hits.
--
-- Usage:
--   local rejections = RejectionLog.new()
--   if rejections:allows(player.UserId, reason) then log:warn(...) end
--   rejections:forget(player.UserId)   -- on PlayerRemoving
----------------------------------------------------------------------

local RateLimiter = require(script.Parent.RateLimiter)

local RejectionLog = {}
RejectionLog.__index = RejectionLog

RejectionLog.THROTTLE_SEC = 10

export type RejectionLog = typeof(setmetatable(
	{} :: {
		_budget: RateLimiter.RateLimiter,
	},
	RejectionLog
))

-- `throttleSec` is for tests.
function RejectionLog.new(throttleSec: number?): RejectionLog
	return setmetatable({
		_budget = RateLimiter.new(1, 1 / (throttleSec or RejectionLog.THROTTLE_SEC)),
	}, RejectionLog)
end

function RejectionLog.allows(self: RejectionLog, actorId: number, reason: string): boolean
	return self._budget:consume(string.format("%d:%s", actorId, reason))
end

function RejectionLog.forget(self: RejectionLog, actorId: number)
	self._budget:forgetPrefix(string.format("%d:", actorId))
end

return RejectionLog

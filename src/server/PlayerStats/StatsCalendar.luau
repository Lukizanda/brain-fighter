--!strict

----------------------------------------------------------------------
-- StatsCalendar — which week and day a moment belongs to
----------------------------------------------------------------------
-- Both take Unix seconds (`os.time()`), so every server agrees. A week
-- starts on Monday at 00:00 UTC, a day at 00:00 UTC.
----------------------------------------------------------------------

local SECONDS_PER_DAY = 86400
local DAYS_PER_WEEK = 7
local SECONDS_PER_WEEK = SECONDS_PER_DAY * DAYS_PER_WEEK
-- Unix time starts on a Thursday; the first Monday is four days in.
local FIRST_MONDAY = 4 * SECONDS_PER_DAY

local StatsCalendar = {}

function StatsCalendar.weekNumber(unixSec: number): number
	return math.floor((unixSec - FIRST_MONDAY) / SECONDS_PER_WEEK)
end

function StatsCalendar.dayNumber(unixSec: number): number
	return math.floor(unixSec / SECONDS_PER_DAY)
end

return StatsCalendar

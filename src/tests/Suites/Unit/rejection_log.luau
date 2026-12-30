--!strict

----------------------------------------------------------------------
-- rejection_log — the throttle on "rejected X from Y" warnings
----------------------------------------------------------------------
-- The first hit of each (actor, reason) pair is always reported, repeats
-- inside the window are not, and a leaving player's entries go without
-- touching anyone else's.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local RejectionLog = require(ServerScriptService.Server.Utility.RejectionLog)

-- User 99 shares no digits with 7; 77 starts with it.
local LEAVER, NEIGHBOUR, OTHER = 7, 77, 99
local SHORT_WINDOW_SEC = 0.05
local WINDOW_WAIT_SEC = 0.1

return {
	name = "rejection_log",

	verify = function(): (boolean, string?)
		local rejections = RejectionLog.new()
		if not rejections:allows(LEAVER, "out of range") then
			return false, "swallowed the first rejection"
		end
		if rejections:allows(LEAVER, "out of range") then
			return false, "let a repeat through at once"
		end
		if not rejections:allows(LEAVER, "rate limit") then
			return false, "conflated two reasons"
		end
		if not rejections:allows(NEIGHBOUR, "out of range") or not rejections:allows(OTHER, "out of range") then
			return false, "conflated two players"
		end

		rejections:forget(LEAVER)
		if not rejections:allows(LEAVER, "out of range") then
			return false, "forget left the leaver's entries"
		end
		if rejections:allows(NEIGHBOUR, "out of range") or rejections:allows(OTHER, "out of range") then
			return false, "forget dropped another player's entries"
		end

		local quick = RejectionLog.new(SHORT_WINDOW_SEC)
		quick:allows(LEAVER, "out of range")
		task.wait(WINDOW_WAIT_SEC)
		if not quick:allows(LEAVER, "out of range") then
			return false, "a rejection past the window is still silent"
		end
		return true, "one line per player and reason per window"
	end,
}

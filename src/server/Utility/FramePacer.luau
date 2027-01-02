--!strict

----------------------------------------------------------------------
-- FramePacer
----------------------------------------------------------------------
-- Spreads long server work over frames, so it never shows as a freeze. A job
-- takes a pacer and calls it between small pieces; the call yields once this
-- frame's budget is spent. All jobs share the one budget.
--
--   local pace = FramePacer.new()
--   for _, piece in pieces do build(piece); pace() end
--
-- A single piece is never cut short: keep each one well under SLICE_SEC.
----------------------------------------------------------------------

local RunService = game:GetService("RunService")

-- Of the 16.7 ms frame, what paced work may take.
local SLICE_SEC = 0.004

export type Pace = () -> ()
-- How a job went: the frames it gave way for, and its longest piece.
export type Stats = { frames: number, longestSec: number }

local FramePacer = {}

local spentSec = 0
local resetConnection: RBXScriptConnection? = nil

function FramePacer.new(): (Pace, Stats)
	if not resetConnection then
		resetConnection = RunService.Heartbeat:Connect(function()
			spentSec = 0
		end)
	end
	local stats: Stats = { frames = 0, longestSec = 0 }
	local workingSince = os.clock()
	local function pace()
		local worked = os.clock() - workingSince
		stats.longestSec = math.max(stats.longestSec, worked)
		spentSec += worked
		while spentSec >= SLICE_SEC do
			stats.frames += 1
			task.wait()
		end
		workingSince = os.clock()
	end
	return pace, stats
end

return FramePacer

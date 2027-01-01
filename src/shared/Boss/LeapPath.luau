--!strict

----------------------------------------------------------------------
-- LeapPath
----------------------------------------------------------------------
-- Where a leaping boss is on its way through the air. The server moves the
-- root along it (BossLeap) and each client draws the body on it (Telegraph),
-- from the same published ends and times. Pure.
--
-- The shape is SlamPath's, which the word bomb flies too; the numbers are
-- BossConstants.LEAP.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Boss.BossConstants).LEAP
local SlamPath = require(ReplicatedStorage.Shared.Core.SlamPath)

local SHAPE: SlamPath.Shape = {
	heightStuds = C.ARC_STUDS,
	riseShare = C.RISE_SHARE,
	fallShare = C.FALL_SHARE,
}

local LeapPath = {}

-- Share of the full height at `x` (0..1) through the flight.
function LeapPath.height(x: number): number
	return SlamPath.height(SHAPE, x)
end

-- Share of the way across at `x`: all of it before the fall begins.
function LeapPath.travel(x: number): number
	return SlamPath.travel(SHAPE, x)
end

function LeapPath.at(from: Vector3, to: Vector3, x: number): Vector3
	return SlamPath.at(SHAPE, from, to, x)
end

return LeapPath

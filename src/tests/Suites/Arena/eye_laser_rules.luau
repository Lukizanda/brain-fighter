--!strict

----------------------------------------------------------------------
-- eye_laser_rules — the shipped laser: a runner is caught late, a standing target is settled on, and what `hits` covers
----------------------------------------------------------------------
-- MODULE LEVEL, pure maths: EyeLaserRules with the LIVE Brain numbers, stepped
-- by hand.
--   Runner   the aim locked `lockSec` before firing, the target running
--            straight at walk speed: still clear after EARLY_SEC, within the
--            hit radius at LATE_SEC.
--   Standing the aim starts OFFSET_STUDS off and ends on the target, at rest.
--   Passes   a full burn is durationSec / tickSec hits.
--   Hits     on the aim, off to the side, past the aim, and behind cover.
--   Radial   running straight away from the boss is not hit in the first half
--            of the burn, and not by every pass.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local EyeLaserRules = require(ReplicatedStorage.Shared.Boss.EyeLaserRules)

local DT = 1 / 60
local WALK_SPEED = 16
local EARLY_SEC = 1
local LATE_SEC = 2.7
local OFFSET_STUDS = 30
local SETTLED_STUDS = 0.2
local SETTLED_SPEED = 2
local EYES = Vector3.new(0, 10, 0)
local STANDING = Vector3.new(0, 3, 30)
local ASIDE = Vector3.new(5, 0, 0)
local FLOOR_PAST_STUDS = 3
local COVER_SHORT_STUDS = 10

-- A runner going straight away from the eyes, from the lock on: the passes
-- that hit, and the first of them (0 = none).
local function radial(p: EyeLaserRules.Params): (number, number)
	local function rootAt(elapsed: number): Vector3
		return STANDING + Vector3.new(0, 0, WALK_SPEED * (p.lockSec + elapsed))
	end
	local aim = EyeLaserRules.aimPointFor(STANDING)
	local velocity = Vector3.zero
	local elapsed, passes, total, first = 0, 0, 0, 0
	while passes < EyeLaserRules.tickCount(p) do
		local topSpeed = EyeLaserRules.trackSpeed(p, elapsed)
		elapsed += DT
		aim, velocity = EyeLaserRules.stepAim(aim, velocity, EyeLaserRules.aimPointFor(rootAt(elapsed)), topSpeed, p.trackAccel, DT)
		if elapsed >= (passes + 1) * p.tickSec - DT / 2 then
			passes += 1
			if EyeLaserRules.hits(EYES, aim, nil, rootAt(elapsed), p.hitRadius) then
				total += 1
				if first == 0 then
					first = passes
				end
			end
		end
	end
	return total, first
end

-- The names of the `hits` cases that came out wrong.
local function wrongHits(p: EyeLaserRules.Params): { string }
	local aim = EyeLaserRules.aimPointFor(STANDING)
	local reach = (aim - EYES).Magnitude
	local past = EYES:Lerp(aim, 1.5)
	local cases: { { any } } = {
		{ "on the aim", STANDING, nil, true },
		{ "to the side", STANDING + ASIDE, nil, false },
		{ "past the aim", past, nil, false },
		{ "floor just past the aim", STANDING, reach + FLOOR_PAST_STUDS, true },
		{ "behind cover", STANDING, reach - COVER_SHORT_STUDS, false },
	}
	local wrong: { string } = {}
	for _, case in cases do
		if EyeLaserRules.hits(EYES, aim, case[3], case[2], p.hitRadius) ~= case[4] then
			table.insert(wrong, case[1])
		end
	end
	return wrong
end

local function params(): EyeLaserRules.Params
	local brain: any = BossConfig.BOSS_TYPES.Brain
	return brain.skills.EyeLaser.deliveryParams
end

-- Chases `targetAt(elapsed)` for `seconds`; the distance left and the aim's speed.
local function chase(p: EyeLaserRules.Params, aim: Vector3, seconds: number, targetAt: (number) -> Vector3): (number, number)
	local velocity = Vector3.zero
	local elapsed = 0
	while elapsed < seconds - DT / 2 do
		local topSpeed = EyeLaserRules.trackSpeed(p, elapsed)
		elapsed += DT
		aim, velocity = EyeLaserRules.stepAim(aim, velocity, targetAt(elapsed), topSpeed, p.trackAccel, DT)
	end
	return (targetAt(elapsed) - aim).Magnitude, velocity.Magnitude
end

return {
	name = "eye_laser_rules",

	run = function(ctx: any)
		local p = params()
		local function runner(elapsed: number): Vector3
			return Vector3.new(WALK_SPEED * (p.lockSec + elapsed), 0, 0)
		end
		ctx.earlyGap = chase(p, Vector3.zero, EARLY_SEC, runner)
		ctx.lateGap = chase(p, Vector3.zero, LATE_SEC, runner)
		ctx.standGap, ctx.standSpeed = chase(p, Vector3.zero, p.durationSec, function()
			return Vector3.new(OFFSET_STUDS, 0, 0)
		end)
		ctx.params = p
		ctx.count = EyeLaserRules.tickCount(p)
		ctx.wrong = wrongHits(p)
		ctx.radialHits, ctx.radialFirst = radial(p)
	end,

	verify = function(ctx: any): (boolean, string?)
		local p: EyeLaserRules.Params = ctx.params
		if ctx.earlyGap <= p.hitRadius then
			return false, string.format("a runner is already caught %.1f s in (gap %.2f)", EARLY_SEC, ctx.earlyGap)
		end
		if ctx.lateGap > p.hitRadius then
			return false, string.format("a straight runner is still clear %.1f s in (gap %.2f)", LATE_SEC, ctx.lateGap)
		end
		if ctx.standGap > SETTLED_STUDS or ctx.standSpeed > SETTLED_SPEED then
			return false, string.format("the aim did not settle: gap %.2f, speed %.2f", ctx.standGap, ctx.standSpeed)
		end
		if math.abs(ctx.count * p.tickSec - p.durationSec) > p.tickSec / 2 then
			return false, string.format("tickCount %d does not fill the %.2f s burn", ctx.count, p.durationSec)
		end
		if #ctx.wrong > 0 then
			return false, "hits() is wrong for: " .. table.concat(ctx.wrong, ", ")
		end
		if ctx.radialHits >= ctx.count or (ctx.radialFirst > 0 and ctx.radialFirst <= ctx.count / 2) then
			return false, string.format("running straight away: %d hits, the first on pass %d", ctx.radialHits, ctx.radialFirst)
		end
		return true, nil
	end,
}

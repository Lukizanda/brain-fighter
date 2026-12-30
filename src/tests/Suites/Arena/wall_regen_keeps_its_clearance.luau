--!strict

----------------------------------------------------------------------
-- wall_regen_keeps_its_clearance
----------------------------------------------------------------------
-- A wall with `RegenClearance` does not return beside a character standing
-- that close, though they are outside its volume, and returns once they have
-- stepped away. Without the attribute the same rig holds nothing.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local C = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)
local breakableWallFixture = require(ServerStorage.Tests.Helpers.breakableWallFixture)

local TEST_ARENA = "BreakableWallTestClearance"
local MAX_HEALTH = 1
local REGEN_SEC = 0.5
local CLEARANCE_STUDS = 3
-- From the wall's centre plane. The wall is 2 thick and the rig 1, so the
-- near spot leaves a 1.5-stud gap and the far one 7.5.
local NEAR = Vector3.new(0, 0, 3)
local FAR = Vector3.new(0, 0, 9)
local HOLD_RETRIES = 3
local RELEASE_SLACK_SEC = C.REGEN_RETRY_SEC + 0.3

type Ctx = {
	bwFixture: breakableWallFixture.Fixture?,
	bwFailure: string?,
}

return {
	name = "wall_regen_keeps_its_clearance",

	setup = function(ctx: Ctx)
		ctx.bwFixture = breakableWallFixture.new(TEST_ARENA)
	end,

	run = function(ctx: Ctx)
		local fixture = ctx.bwFixture :: breakableWallFixture.Fixture
		local clear = fixture:wall("Clear", {
			maxHealth = MAX_HEALTH, regenSec = REGEN_SEC, regenClearance = CLEARANCE_STUDS,
		})
		local plain = fixture:wall("Plain", { maxHealth = MAX_HEALTH, regenSec = REGEN_SEC })
		local rig = fixture:character(clear.Position + NEAR)
		fixture:character(plain.Position + NEAR)
		local boss = fixture:boss()
		fixture:settle()
		fixture:fireballs(clear, boss, MAX_HEALTH)
		fixture:fireballs(plain, boss, MAX_HEALTH)
		if fixture:stateOf(clear) ~= C.State.Broken or fixture:stateOf(plain) ~= C.State.Broken then
			ctx.bwFailure = "setup: the walls did not break"
			return
		end

		task.wait(REGEN_SEC + C.REGEN_RETRY_SEC * HOLD_RETRIES)
		if fixture:stateOf(clear) ~= C.State.Broken then
			ctx.bwFailure = "the wall returned beside a character inside its clearance"
			return
		end
		if fixture:stateOf(plain) ~= C.State.Intact then
			ctx.bwFailure = "a wall with no clearance waited for a character beside it"
			return
		end

		rig:PivotTo(CFrame.new(clear.Position + FAR))
		task.wait(RELEASE_SLACK_SEC)
		if fixture:stateOf(clear) ~= C.State.Intact then
			ctx.bwFailure = "the wall did not return after the character stepped away"
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		return ctx.bwFailure == nil, ctx.bwFailure
	end,

	teardown = function(ctx: Ctx)
		if ctx.bwFixture then
			ctx.bwFixture:destroy()
		end
	end,
}

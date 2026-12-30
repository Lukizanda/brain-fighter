--!strict

----------------------------------------------------------------------
-- wall_cover_takes_real_fireballs
----------------------------------------------------------------------
-- The whole path, with nothing fired by hand: a duelist's Fireballs, sent
-- through SkillDelivery, stop on cover and break it at the second hit; the
-- third flies through the gap and hits the piece behind.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local C = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)
local SkillDelivery = require(ReplicatedStorage.Shared.Skills.SkillDelivery)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local breakableWallFixture = require(ServerStorage.Tests.Helpers.breakableWallFixture)

local TEST_ARENA = "BreakableWallTestFireballs"
local FIREBALL_TIER = 2
local MAX_HEALTH = 4
local WALL_GAP_STUDS = 15
local MUZZLE_BACK_STUDS = 15
local AIM_BEYOND_STUDS = 60
-- 30 studs at Fireball's 55 studs/s, and slack.
local FLIGHT_WAIT_SEC = 1.2

type Ctx = {
	bwFixture: breakableWallFixture.Fixture?,
	bwFailure: string?,
}

return {
	name = "wall_cover_takes_real_fireballs",

	setup = function(ctx: Ctx)
		ctx.bwFixture = breakableWallFixture.new(TEST_ARENA)
	end,

	run = function(ctx: Ctx)
		local fixture = ctx.bwFixture :: breakableWallFixture.Fixture
		local front = fixture:wall("Front", { maxHealth = MAX_HEALTH, spellDamage = true })
		local back = fixture:wall("Back", { maxHealth = MAX_HEALTH, spellDamage = true })
		back.CFrame = front.CFrame * CFrame.new(0, 0, -WALL_GAP_STUDS)
		local duelist = fixture:duelist()
		fixture:settle()

		local skill = SpellRegistry.getSpell("red", FIREBALL_TIER).skill
		local origin = front.CFrame * CFrame.new(0, 0, MUZZLE_BACK_STUDS)
		local target = (front.CFrame * CFrame.new(0, 0, -AIM_BEYOND_STUDS)).Position
		local function shoot()
			SkillDelivery.deliver(skill, {
				origin = origin,
				target = target,
				source = duelist,
				mode = "authoritative",
			} :: any)
			task.wait(FLIGHT_WAIT_SEC)
		end

		local perShot = C.SPELL_WALL_DAMAGE[skill.name]
		shoot()
		if fixture:healthOf(front) ~= MAX_HEALTH - perShot then
			ctx.bwFailure = "after one Fireball the cover's health is " .. tostring(fixture:healthOf(front))
			return
		end
		shoot()
		if fixture:stateOf(front) ~= C.State.Broken or fixture:healthOf(back) ~= MAX_HEALTH then
			ctx.bwFailure = string.format("after two: front %s, back health %s",
				tostring(fixture:stateOf(front)), tostring(fixture:healthOf(back)))
			return
		end
		shoot()
		if fixture:healthOf(back) ~= MAX_HEALTH - perShot then
			ctx.bwFailure = "the third Fireball did not pass the gap: back health " .. tostring(fixture:healthOf(back))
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

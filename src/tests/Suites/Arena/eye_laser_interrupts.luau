--!strict

----------------------------------------------------------------------
-- eye_laser_interrupts — the aim follows until the lock and chases in the burn; a freeze, death or destroy ends the laser and completes the attack once
----------------------------------------------------------------------
-- MODULE LEVEL: BossEyeLaser on stand-in bosses, aimed at a bare part, ticked
-- by hand. No player is in the stand-ins' arena.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local EyeLaserRules = require(ReplicatedStorage.Shared.Boss.EyeLaserRules)
local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local BossEyeLaser = require(ServerScriptService.Server.Boss.Scripts.BossEyeLaser)
local hungerFixture = require(ServerStorage.Tests.Helpers.hungerFixture)

local ARENA_ID = "EyeLaserInterrupts"
local PREP_SEC = 1
local DT = 0.1
local FREEZE_SEC = 5
local TARGET_OFFSET = Vector3.new(0, 0, 30)
local MOVE = Vector3.new(10, 0, 0)
-- A small step of the target and of the charge, across the lock.
local CHARGE_STEP = Vector3.new(1, 0, 0)
local CHARGE_TICKS = 9
local BURN_TICKS = 10

local function attributesUp(boss: Model): number
	local up = 0
	for _, name in {
		BossConstants.LASER_AIM_ATTRIBUTE,
		BossConstants.LASER_FIRES_AT_ATTRIBUTE,
		BossConstants.LASER_ENDS_AT_ATTRIBUTE,
		BossConstants.LASER_TARGET_ATTRIBUTE,
		BossConstants.LASER_GAP_ATTRIBUTE,
	} do
		if boss:GetAttribute(name) ~= nil then
			up += 1
		end
	end
	return up
end

-- A stand-in boss with a laser on a target part of its own.
local function make(ctx: any): any
	local boss, humanoid, root = ctx.hf:fakeBoss()
	local target = Instance.new("Part")
	target.Name = "EyeLaserTarget"
	target.Anchored = true
	target.CanCollide = false
	target.Position = root.Position + TARGET_OFFSET
	target.Parent = ctx.hf.container
	local brain: any = BossConfig.BOSS_TYPES.Brain
	local laser = BossEyeLaser.new(boss, humanoid, root, brain, function()
		return target
	end)
	table.insert(ctx.lasers, laser)
	return { boss = boss, humanoid = humanoid, root = root, target = target, laser = laser, completed = 0 }
end

local function fire(rig: any)
	rig.laser:fire(function()
		rig.completed += 1
	end)
end

local function chargeAndFire(rig: any)
	rig.laser:beginCharge(PREP_SEC)
	rig.laser:tick(PREP_SEC)
	fire(rig)
	rig.laser:tick(DT)
end

local function freeze(rig: any)
	SkillEffects.apply({ kind = "freeze", durationSec = FREEZE_SEC } :: any, rig.humanoid, nil, "test")
end

return {
	name = "eye_laser_interrupts",

	setup = function(ctx: any)
		ctx.hf = hungerFixture.new(ARENA_ID)
		ctx.lasers = {}
	end,

	run = function(ctx: any)
		local failures: { string } = {}
		ctx.failures = failures
		local function expect(ok: boolean, what: string)
			if not ok then
				table.insert(failures, what)
			end
		end

		-- The aim follows until the lock, then holds.
		local rig = make(ctx)
		local brain: any = BossConfig.BOSS_TYPES.Brain
		local lockSec: number = brain.skills.EyeLaser.deliveryParams.lockSec
		local function aimOf(): any
			return rig.boss:GetAttribute(BossConstants.LASER_AIM_ATTRIBUTE)
		end
		rig.laser:beginCharge(PREP_SEC)
		expect(attributesUp(rig.boss) == 3, "beginCharge did not publish three attributes")
		local locked = aimOf()
		for index = 1, CHARGE_TICKS do
			rig.target.Position += CHARGE_STEP
			rig.laser:tick(DT)
			if index * DT < PREP_SEC - lockSec then
				locked = EyeLaserRules.aimPointFor(rig.target.Position)
				expect(aimOf() == locked, "the aim did not follow before the lock, tick " .. index)
			else
				expect(aimOf() == locked, "the aim moved after the lock, tick " .. index)
			end
		end

		-- And chases a target that moves during the burn, not jumping to it.
		fire(rig)
		rig.target.Position += MOVE
		local wanted = EyeLaserRules.aimPointFor(rig.target.Position)
		local before = (wanted - locked).Magnitude
		rig.laser:tick(DT)
		local first = (wanted - rig.laser:aimPoint()).Magnitude
		expect(first < before and first > before / 2, "the first burn step did not move the aim part of the way")
		for _ = 2, BURN_TICKS do
			rig.laser:tick(DT)
		end
		expect((wanted - rig.laser:aimPoint()).Magnitude < before / 4, "the aim did not chase the moving target")
		rig.laser:destroy()
		expect(rig.laser:aimPoint() == nil, "an idle laser still has an aim point")

		-- Frozen mid-burn.
		rig = make(ctx)
		chargeAndFire(rig)
		expect(rig.completed == 0, "the burn completed at once")
		freeze(rig)
		rig.laser:tick(DT)
		rig.laser:tick(DT)
		expect(rig.completed == 1, "a freeze mid-burn completed " .. rig.completed .. " times")
		expect(attributesUp(rig.boss) == 0, "a freeze mid-burn left attributes")

		-- Still frozen: the next charge never starts.
		rig.laser:beginCharge(PREP_SEC)
		expect(attributesUp(rig.boss) == 0, "a frozen boss published a charge")
		fire(rig)
		expect(rig.completed == 2, "fire while frozen did not complete at once")

		-- Frozen mid-charge.
		rig = make(ctx)
		rig.laser:beginCharge(PREP_SEC)
		freeze(rig)
		rig.laser:tick(DT)
		expect(attributesUp(rig.boss) == 0, "a freeze mid-charge left attributes")
		fire(rig)
		expect(rig.completed == 1, "fire after a cancelled charge did not complete once")

		-- Death mid-burn.
		rig = make(ctx)
		chargeAndFire(rig)
		rig.humanoid.Health = 0
		rig.laser:tick(DT)
		expect(rig.completed == 1 and attributesUp(rig.boss) == 0, "death did not end the beam once")

		-- destroy() mid-burn, twice.
		rig = make(ctx)
		chargeAndFire(rig)
		rig.laser:destroy()
		rig.laser:destroy()
		rig.laser:tick(DT)
		expect(rig.completed == 1 and attributesUp(rig.boss) == 0, "destroy did not end the beam once")

		local boss, humanoid, root = ctx.hf:fakeBoss()
		expect(BossEyeLaser.new(boss, humanoid, root, { skills = {} } :: any, function()
			return nil
		end) == nil, "a type without the skill got a laser")
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.failures then
			return false, "did not run"
		end
		if #ctx.failures > 0 then
			return false, table.concat(ctx.failures, "; ")
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		for _, laser in ctx.lasers do
			laser:destroy()
		end
		ctx.hf:destroy()
	end,
}

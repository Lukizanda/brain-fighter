--!strict

----------------------------------------------------------------------
-- boss_leap_slam — every third laser is a leap to where the target stood
----------------------------------------------------------------------
-- MODULE LEVEL: BossLeap and BossStates run by hand with a stand-in boss on a
-- floor of the test's own.
--   * only every Nth laser leaps, and a leap with nowhere to land is owed;
--   * it never takes the turn of a bomb, even when one is owed;
--   * it lands on the target, or a little to the side of a crate or a spawn pad
--     there, and never over a gap, on a high place, too near or too far;
--   * with two players it takes turns, and never goes for a dead one;
--   * the boss is announced, flies, comes down on the spot, and is let go;
--   * frozen in its crouch, or its target dead or gone by then, it stays;
--     frozen, gone or without a target in the air it still lands.
--
-- NOT covered: the hit itself (boss_leap_hits_its_circle) and how it looks.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local hungerFixture = require(ServerStorage.Tests.Helpers.hungerFixture)
local BossLeap = require(ServerScriptService.Server.Boss.Scripts.BossLeap)
local BossStates = require(ServerScriptService.Server.Boss.Scripts.BossStates)

local ARENA_ID = "BossLeapTest"
local ROOT_HEIGHT = 3
local TARGET_STUDS = 60
local NEAR_STUDS = 10
local FAR_STUDS = 110
local FLOOR_SIZE = Vector3.new(300, 1, 300)
local CRATE_SIZE = Vector3.new(6, 6, 6)
local CLOSE = 0.5
local FIRST_ID, SECOND_ID = 1, 2
local S = BossStates.State

local function part(ctx: any, size: Vector3, at: Vector3): Part
	local made = Instance.new("Part")
	made.Anchored = true
	made.Size = size
	made.Position = at
	made.Parent = ctx.hf.container
	return made
end

return {
	name = "boss_leap_slam",

	setup = function(ctx: any)
		ctx.hf = hungerFixture.new(ARENA_ID)
	end,

	run = function(ctx: any)
		local spec = BossConfig.BOSS_TYPES.Brain
		local everyNth = spec.leapEveryNthLaser :: number
		local boss, humanoid, root = ctx.hf:fakeBoss()
		local home = root.Position
		local floorAt = home - Vector3.new(0, ROOT_HEIGHT + FLOOR_SIZE.Y / 2, 0)
		local floor = part(ctx, FLOOR_SIZE, floorAt)
		local target = part(ctx, Vector3.one, home + Vector3.new(TARGET_STUDS, 0, 0))
		target.CanCollide = false
		local targets: { BossLeap.Target } = { { root = target, userId = FIRST_ID } }
		local function newLeap(): BossLeap.BossLeapInstance
			return BossLeap.new(boss, humanoid, root, spec, function()
				return table.clone(targets)
			end) :: BossLeap.BossLeapInstance
		end
		local leap = newLeap()
		assert(leap, "the Brain does not leap")
		assert(BossLeap.new(boss, humanoid, root, BossConfig.BOSS_TYPES.Wizard) == nil, "the Wizard leaps")

		-- Where it lands.
		local plain = leap:findLanding(target.Position)
		assert(plain and (plain.to - target.Position).Magnitude < CLOSE, "does not land where its target stood")
		assert(not leap:findLanding(home + Vector3.new(NEAR_STUDS, 0, 0)), "leaps at someone beside it")
		assert(not leap:findLanding(home + Vector3.new(FAR_STUDS, 0, 0)), "leaps out of range")
		local crate = part(ctx, CRATE_SIZE, target.Position + Vector3.new(4, 0, 0))
		local short = leap:findLanding(target.Position)
		local off = if short then (short.to - target.Position).Magnitude else math.huge
		assert(off > CLOSE and off <= BossConstants.LEAP.MAX_OFF_STUDS + CLOSE, "does not land just beside a crate")
		crate.Size = Vector3.new(40, CRATE_SIZE.Y, 40)
		assert(not leap:findLanding(target.Position), "lands inside a crate")
		crate:Destroy()
		local pad = part(ctx, Vector3.one, target.Position - Vector3.new(0, ROOT_HEIGHT, 0))
		pad.CanCollide = false
		pad:SetAttribute(Arena.ID_ATTRIBUTE, ARENA_ID)
		CollectionService:AddTag(pad, Arena.SpawnTags.Default)
		assert(not leap:findLanding(target.Position), "lands on a spawn pad")
		local radius = spec.skills.LeapSlam.deliveryParams.radius :: number
		pad.Position += Vector3.new(0, 0, radius - 4)
		local beside = leap:findLanding(target.Position)
		assert(beside, "no landing beside a spawn pad")
		assert(Vector3.new(beside.to.X - pad.Position.X, 0, beside.to.Z - pad.Position.Z).Magnitude >= radius,
			"its circle covers a spawn pad")
		pad:SetAttribute(Arena.ID_ATTRIBUTE, "SomeOtherArena")
		local free = leap:findLanding(target.Position)
		assert(free and (free.to - target.Position).Magnitude < CLOSE, "kept off another arena's spawn pad")
		pad:Destroy()
		floor.Size = Vector3.new(TARGET_STUDS, 1, FLOOR_SIZE.Z)
		local islet = part(ctx, Vector3.new(30, 1, 30), floorAt + Vector3.new(TARGET_STUDS, 0, 0))
		assert(not leap:findLanding(target.Position), "leaps over a gap to an islet")

		floor.Size = FLOOR_SIZE
		local wall = part(ctx, Vector3.new(4, 30, 60), home + Vector3.new(TARGET_STUDS / 2, 15 - ROOT_HEIGHT, 0))
		assert(not leap:findLanding(target.Position), "leaps through the hall's wall")
		wall.Size, wall.Position = CRATE_SIZE, home + Vector3.new(TARGET_STUDS / 2, 0, 0)
		assert(leap:findLanding(target.Position), "does not leap over a crate on the way")
		wall:Destroy()
		floor.Size = Vector3.new(TARGET_STUDS, 1, FLOOR_SIZE.Z)

		-- When: every Nth, and owed after one with nowhere to land.
		for i = 1, everyNth do
			assert(not leap:takesLaser(), "leapt at laser " .. i .. " with nowhere to land")
		end
		islet:Destroy()
		floor.Size = FLOOR_SIZE
		assert(leap:takesLaser(), "the leap was not owed")
		leap:clear()

		-- Who: the nearer first, then turn about, and never the dead.
		local second = part(ctx, Vector3.one, home - Vector3.new(TARGET_STUDS - 10, 0, 0))
		second.CanCollide = false
		local rival = Instance.new("Humanoid")
		rival.Parent = second
		table.insert(targets, { root = second :: BasePart, humanoid = rival :: Humanoid?, userId = SECOND_ID })
		leap = newLeap()
		local function nextTarget(): number
			for _ = 1, everyNth - 1 do
				assert(not leap:takesLaser(), "leapt out of turn")
			end
			assert(leap:takesLaser(), "no leap on its turn")
			local id = boss:GetAttribute(BossConstants.LEAP_TARGET_ATTRIBUTE)
			leap:clear()
			return id
		end
		assert(nextTarget() == SECOND_ID, "does not start with the nearer player")
		assert(nextTarget() == FIRST_ID, "picks on the same player twice")
		assert(nextTarget() == SECOND_ID, "does not take turns")
		rival.Health = 0
		nextTarget()
		assert(nextTarget() == FIRST_ID, "leaps at the dead")
		table.remove(targets)
		second:Destroy()

		-- Through the states.
		leap = newLeap()
		local states = BossStates.build()
		local bb: any = {
			npc = boss,
			humanoid = humanoid,
			humanoidRootPart = root,
			targetRootPart = target,
			nearestPlayer = true,
			distanceToNearest = TARGET_STUDS,
			bossTypeSpec = spec,
			currentPhaseSpec = spec.phases[1],
			animations = {},
			leap = leap,
		}
		local prep, attack, cooldown = states[S.AttackPrep] :: any, states[S.Attack] :: any, states[S.Cooldown] :: any
		local function windUp()
			for _ = 1, everyNth do
				prep.onEnter(bb)
			end
			assert(boss:GetAttribute(BossConstants.PENDING_ATTACK_ATTRIBUTE) == BossConstants.LEAP_SLAM_ATTACK, "no leap announced")
			assert(boss:GetAttribute(BossConstants.LEAP_TO_ATTRIBUTE), "the landing was not published")
		end
		local flight = spec.skills.LeapSlam.deliveryParams.windupSec :: number
		local function isAt(at: Vector3): boolean
			return (root.Position - at).Magnitude < CLOSE
		end

		-- A bomb's turn stays a bomb, the leap it was owed comes at the next laser.
		local bombDue = false
		bb.bombs = {
			replacesVolley = function()
				return bombDue
			end,
			takeBackLob = function() end,
		}
		for _ = 1, everyNth - 1 do
			prep.onEnter(bb)
			assert(bb.selectedAttack == BossConstants.EYE_LASER_ATTACK, "not a laser between leaps")
		end
		bombDue = true
		for _ = 1, everyNth do
			prep.onEnter(bb)
			assert(bb.selectedAttack == BossConstants.BOMB_LOB_ATTACK, "a leap took a bomb's turn")
		end
		bombDue = false
		prep.onEnter(bb)
		assert(bb.selectedAttack == BossConstants.LEAP_SLAM_ATTACK, "the leap did not come after the bombs")
		cooldown.onEnter(bb)
		bb.bombs = nil

		windUp()
		attack.onEnter(bb)
		leap:tick(flight / 2)
		assert(root.Position.Y > home.Y + ROOT_HEIGHT, "the boss did not leave the ground")
		assert(root.Anchored and not isAt(home) and not isAt(target.Position), "it is not in the air")
		leap:tick(flight)
		assert(isAt(target.Position), "it did not come down on the spot")
		assert(not root.Anchored, "the boss was not let go")
		root.Anchored = true -- the stand-in has no legs
		cooldown.onEnter(bb)
		assert(boss:GetAttribute(BossConstants.LEAP_TO_ATTRIBUTE) == nil, "the landing outlived the attack")

		-- Frozen in the crouch.
		root.Position = home
		windUp()
		boss:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, true)
		prep.update(bb)
		attack.onEnter(bb)
		leap:tick(flight)
		assert(isAt(home), "a boss frozen in its crouch leapt")
		assert(boss:GetAttribute(BossConstants.LEAP_TO_ATTRIBUTE) == nil, "a leap taken back is still published")
		boss:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, nil)

		-- Its target dead, then gone, before the jump.
		local victim = Instance.new("Humanoid")
		victim.Parent = target
		targets[1].humanoid = victim
		windUp()
		prep.update(bb)
		assert(bb.selectedAttack, "took back a leap at someone alive")
		victim.Health = 0
		prep.update(bb)
		assert(not bb.selectedAttack and boss:GetAttribute(BossConstants.PENDING_ATTACK_ATTRIBUTE) == nil,
			"still leaps at the dead")
		assert(boss:GetAttribute(BossConstants.LEAP_TO_ATTRIBUTE) == nil, "the circle outlived its target")
		victim:Destroy()
		targets[1].humanoid = nil
		windUp()
		target.Parent = nil
		prep.update(bb)
		assert(not bb.selectedAttack, "still leaps at someone who left")
		target.Parent = ctx.hf.container

		-- And once it is in the air.
		windUp()
		attack.onEnter(bb)
		leap:tick(flight / 2)
		target.Parent = nil
		attack.update(bb)
		leap:tick(flight)
		assert(isAt(target.Position), "a boss without a target did not come down")
		target.Parent = ctx.hf.container
		root.Anchored = true
		cooldown.onEnter(bb)
		root.Position = home

		-- Frozen in the air.
		windUp()
		attack.onEnter(bb)
		leap:tick(flight / 2)
		boss:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, true)
		attack.update(bb)
		assert(boss:GetAttribute(BossConstants.PENDING_ATTACK_ATTRIBUTE) == nil, "a boss frozen in the air still warns")
		leap:tick(flight)
		assert(isAt(target.Position), "a boss frozen in the air did not come down")
		boss:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, nil)
		root.Anchored = true
		cooldown.onEnter(bb)

		-- Gone in the air.
		root.Position = home
		windUp()
		attack.onEnter(bb)
		leap:tick(flight / 2)
		leap:destroy()
		assert(isAt(target.Position), "the boss was left hanging")
	end,

	teardown = function(ctx: any)
		ctx.hf:destroy()
	end,
}

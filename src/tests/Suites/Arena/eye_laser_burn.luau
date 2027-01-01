--!strict

----------------------------------------------------------------------
-- eye_laser_burn — a full burn is tickCount hit passes; a wall or a shield takes them instead; who the beam misses, and who it holds
----------------------------------------------------------------------
-- MODULE LEVEL with the harness player: BossEyeLaser on a Boss-tagged stand-in
-- in a throwaway arena, ticked by hand with a chosen dt. The player is parked,
-- anchored, in front of it. Hits are counted from Health's damage event, with
-- the live damage cut to HIT_DAMAGE so a full burn cannot kill.
--   Standing  every pass hits, at a smooth and at a very slow frame rate;
--             the attack completes once and the attributes are gone.
--   Wall      a breakable wall between: no hits, one wear per pass.
--   Shield    a shield: no hits, SHELL_BLOCK_COST per pass, and a wall behind
--             the player is not reached.
--   Plant     the player's Pootunia between: a full burn costs them nothing and
--             it one health per pass; the next burn finishes it, then hits them.
--   Misses    aimed at a bare part: a player well to the side, one backing
--             away along the beam line (with a wall or a shield out there,
--             past the aim) and one of another arena take nothing.
--   Held      the target taken at the charge is kept when `getTarget` turns to
--             something nearer, and given up when it dies.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local EyeLaserRules = require(ReplicatedStorage.Shared.Boss.EyeLaserRules)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local Plants = require(ReplicatedStorage.Shared.Skills.Plants)
local Pootunia = require(ReplicatedStorage.Shared.Skills.Pootunia)
local SkillBuffs = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillDelivery = require(ReplicatedStorage.Shared.Skills.SkillDelivery)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local BossEyeLaser = require(ServerScriptService.Server.Boss.Scripts.BossEyeLaser)
local bombFixture = require(ServerStorage.Tests.Helpers.bombFixture)
local bossEntranceFixture = require(ServerStorage.Tests.Helpers.bossEntranceFixture)
local breakableWallFixture = require(ServerStorage.Tests.Helpers.breakableWallFixture)
local hungerFixture = require(ServerStorage.Tests.Helpers.hungerFixture)
local restoreToSafeSpawn = require(ServerStorage.Tests.Helpers.restoreToSafeSpawn)

local HIT_DAMAGE = 1
local PREP_SEC = 1
local SMOOTH_DT = 1 / 60
local SLOW_DT = 0.7
local MAX_TICKS = 600
local PLAYER_OFFSET = Vector3.new(0, 0, 30)
local WALL_OFFSET = Vector3.new(0, 0, 15)
-- Its foot: the bulb is 6.8 tall, so the beam crosses its middle.
local PLANT_OFFSET = Vector3.new(0, -3.4, 15)
local WALL_BEHIND_OFFSET = Vector3.new(0, 0, 45)
local WALL_SIZE = Vector3.new(40, 40, 2)
local WALL_HEALTH = 100
local ELSEWHERE_ARENA = "EyeLaserElsewhere"
local ASIDE_OFFSET = Vector3.new(10, 0, 30)
-- On the line from the eyes through the aim at a part PLAYER_OFFSET away,
-- extended half as far again: the eyes are 2 above the root, the aim 2 under.
local BEYOND_OFFSET = Vector3.new(0, -4, 45)
local BEYOND_WALL_OFFSET = Vector3.new(0, 0, 52)
local HELD_STEP = Vector3.new(3, 0, 0)
local SHIELD_POOL = 1000

local function spec(): any
	local brain: any = BossConfig.BOSS_TYPES.Brain
	local skill = table.clone(brain.skills.EyeLaser)
	skill.onImpact = { { kind = "damage", amount = HIT_DAMAGE } }
	return { skills = { [BossConstants.EYE_LASER_ATTACK] = skill } }
end

local function part(container: Instance, position: Vector3): BasePart
	local made = Instance.new("Part")
	made.Name = "EyeLaserAimAt"
	made.Anchored = true
	made.CanCollide = false
	made.Position = position
	made.Parent = container
	return made
end

-- One whole attack; returns the hits it dealt and how often it completed.
local function burn(ctx: any, dt: number): (number, number)
	local laser = ctx.laser
	local completed = 0
	table.clear(ctx.damage)
	laser:beginCharge(PREP_SEC)
	laser:tick(PREP_SEC)
	laser:fire(function()
		completed += 1
	end)
	for _ = 1, MAX_TICKS do
		if completed > 0 then
			break
		end
		laser:tick(dt)
	end
	laser:tick(dt)
	task.wait(bombFixture.SETTLE_SEC)
	local hits = 0
	for _, entry in ctx.damage do
		-- A plant in the way takes damage too.
		if entry.cause == BossConstants.EYE_LASER_ATTACK and Plants.markerOf(entry.humanoid.Parent) == nil then
			hits += 1
		end
	end
	return hits, completed
end

return {
	name = "eye_laser_burn",

	setup = function(ctx: any)
		bombFixture.record(ctx)
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		if not player then
			return
		end
		local bf: any = bossEntranceFixture.new()
		ctx.bf = bf
		if not bf:build(player, { entranceDelaySec = nil }) then
			return
		end
		local hf = hungerFixture.new(bf.arenaId)
		ctx.hf = hf
		local boss, humanoid, root = hf:fakeBoss()
		ctx.boss = boss
		CollectionService:AddTag(boss, SkillConstants.BOSS_TAG)
		if not bombFixture.placePlayer(player, root.Position + PLAYER_OFFSET) then
			return
		end
		local playerRoot = bombFixture.rootOf(player)
		local target = playerRoot
		ctx.laser = BossEyeLaser.new(boss, humanoid, root, spec(), function()
			return target
		end)
		if not ctx.laser then
			return
		end
		ctx.count = EyeLaserRules.tickCount(BossConfig.BOSS_TYPES.Brain.skills.EyeLaser.deliveryParams :: any)
		task.wait(bombFixture.SETTLE_SEC)

		ctx.smoothHits, ctx.smoothDone = burn(ctx, SMOOTH_DT)
		ctx.slowHits, ctx.slowDone = burn(ctx, SLOW_DT)
		ctx.leftover = boss:GetAttribute(BossConstants.LASER_AIM_ATTRIBUTE) ~= nil
			or boss:GetAttribute(BossConstants.LASER_FIRES_AT_ATTRIBUTE) ~= nil
			or boss:GetAttribute(BossConstants.LASER_ENDS_AT_ATTRIBUTE) ~= nil
			or boss:GetAttribute(BossConstants.LASER_TARGET_ATTRIBUTE) ~= nil
			or boss:GetAttribute(BossConstants.LASER_GAP_ATTRIBUTE) ~= nil

		local walls = breakableWallFixture.new(bf.arenaId)
		ctx.walls = walls
		local front = walls:wall("LaserCover", { size = WALL_SIZE, maxHealth = WALL_HEALTH })
		front.Position = root.Position + WALL_OFFSET
		walls:settle()
		ctx.wallHits = burn(ctx, SMOOTH_DT)
		ctx.wallHealth = walls:healthOf(front)
		front:Destroy()

		local behind = walls:wall("LaserBehind", { size = WALL_SIZE, maxHealth = WALL_HEALTH })
		behind.Position = root.Position + WALL_BEHIND_OFFSET
		walls:settle()
		local character = player.Character :: Model
		character:SetAttribute(HealthConstants.SHIELD_ATTRIBUTE, SHIELD_POOL)
		ctx.shieldHits = burn(ctx, SMOOTH_DT)
		ctx.shieldLeft = character:GetAttribute(HealthConstants.SHIELD_ATTRIBUTE)
		ctx.behindHealth = walls:healthOf(behind)
		character:SetAttribute(HealthConstants.SHIELD_ATTRIBUTE, nil)
		behind:Destroy()

		local pootunia = SpellRegistry.getSpell("green", 3).skill
		SkillDelivery.deliver(pootunia, {
			origin = (playerRoot :: BasePart).CFrame,
			source = character,
			target = root.Position + PLANT_OFFSET,
			mode = "authoritative",
		} :: any)
		local plant = Pootunia.plantOf(character)
		local plantHumanoid = plant and plant:FindFirstChildOfClass("Humanoid")
		if plantHumanoid then
			ctx.plantHits = burn(ctx, SMOOTH_DT)
			ctx.plantHealth = plantHumanoid.Health
			ctx.plantWants = plantHumanoid.MaxHealth - ctx.count * Plants.BOSS_HIT.amount
			ctx.plantLastHits = burn(ctx, SMOOTH_DT)
			ctx.plantLastWants = ctx.count - math.ceil(ctx.plantWants / Plants.BOSS_HIT.amount)
		end
		Pootunia.endArena(bf.arenaId)

		-- Misses: the beam aimed at a bare part, the player elsewhere.
		local decoy = part(hf.container, root.Position + PLAYER_OFFSET)
		target = decoy
		bombFixture.placePlayer(player, root.Position + ASIDE_OFFSET)
		task.wait(bombFixture.SETTLE_SEC)
		ctx.asideHits = burn(ctx, SMOOTH_DT)

		bombFixture.placePlayer(player, root.Position + BEYOND_OFFSET)
		local far = walls:wall("LaserPastAim", { size = WALL_SIZE, maxHealth = WALL_HEALTH })
		far.Position = root.Position + BEYOND_WALL_OFFSET
		walls:settle()
		ctx.beyondHits = burn(ctx, SMOOTH_DT)
		ctx.farHealth = walls:healthOf(far)
		character:SetAttribute(HealthConstants.SHIELD_ATTRIBUTE, SHIELD_POOL)
		burn(ctx, SMOOTH_DT)
		ctx.farShield = character:GetAttribute(HealthConstants.SHIELD_ATTRIBUTE)
		character:SetAttribute(HealthConstants.SHIELD_ATTRIBUTE, nil)
		far:Destroy()

		-- A boss of another arena, aimed straight at the player.
		bombFixture.placePlayer(player, root.Position + PLAYER_OFFSET)
		local otherBoss, otherHumanoid, otherRoot = hf:fakeBoss(nil, nil, nil, ELSEWHERE_ARENA)
		local ownLaser = ctx.laser
		ctx.laser = BossEyeLaser.new(otherBoss, otherHumanoid, otherRoot, spec(), function()
			return playerRoot
		end)
		task.wait(bombFixture.SETTLE_SEC)
		ctx.elsewhereHits = burn(ctx, SMOOTH_DT)
		ctx.laser:destroy()
		ctx.laser = ownLaser

		-- Held: taken at the charge, kept although getTarget turns to the decoy.
		decoy.Position = root.Position + ASIDE_OFFSET
		target = playerRoot
		ownLaser:beginCharge(PREP_SEC)
		target = decoy
		bombFixture.placePlayer(player, root.Position + PLAYER_OFFSET + HELD_STEP)
		ownLaser:tick(SMOOTH_DT)
		ctx.keptAim = ownLaser:aimPoint() == EyeLaserRules.aimPointFor((playerRoot :: BasePart).Position)
		-- Given up when it dies.
		if walls:killPlayer(player) then
			ownLaser:tick(SMOOTH_DT)
			ctx.replacedAim = ownLaser:aimPoint() == EyeLaserRules.aimPointFor(decoy.Position)
		end
		ownLaser:destroy()
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.count then
			return false, "no player, or the arena or the laser was not built"
		end
		if ctx.smoothHits ~= ctx.count or ctx.slowHits ~= ctx.count then
			return false, string.format("a standing player took %s hits (smooth) and %s (slow), expected %d",
				tostring(ctx.smoothHits), tostring(ctx.slowHits), ctx.count)
		end
		if ctx.smoothDone ~= 1 or ctx.slowDone ~= 1 then
			return false, string.format("the attack completed %s and %s times, expected once", tostring(ctx.smoothDone), tostring(ctx.slowDone))
		end
		if ctx.leftover then
			return false, "a laser attribute outlived the beam"
		end
		if ctx.wallHits ~= 0 or ctx.wallHealth ~= WALL_HEALTH - ctx.count then
			return false, string.format("behind a wall: %s hits, wall health %s", tostring(ctx.wallHits), tostring(ctx.wallHealth))
		end
		if ctx.shieldHits ~= 0 or ctx.shieldLeft ~= SHIELD_POOL - ctx.count * SkillBuffs.SHELL_BLOCK_COST then
			return false, string.format("shielded: %s hits, pool %s", tostring(ctx.shieldHits), tostring(ctx.shieldLeft))
		end
		if ctx.behindHealth ~= WALL_HEALTH then
			return false, "the beam went through the shield to the wall behind: health " .. tostring(ctx.behindHealth)
		end
		if ctx.plantHits ~= 0 or ctx.plantHealth ~= ctx.plantWants or ctx.plantWants <= 0 then
			return false, string.format("behind a plant: %s hits, plant health %s, expected %s",
				tostring(ctx.plantHits), tostring(ctx.plantHealth), tostring(ctx.plantWants))
		end
		if ctx.plantLastHits ~= ctx.plantLastWants then
			return false, string.format("the burn that kills the plant hit %s times, expected %s",
				tostring(ctx.plantLastHits), tostring(ctx.plantLastWants))
		end
		if ctx.asideHits ~= 0 then
			return false, "a player well to the side took " .. tostring(ctx.asideHits) .. " hits"
		end
		if ctx.beyondHits ~= 0 then
			return false, "a player past the aim point took " .. tostring(ctx.beyondHits) .. " hits"
		end
		if ctx.farHealth ~= WALL_HEALTH or ctx.farShield ~= SHIELD_POOL then
			return false, string.format("past the aim point: wall health %s, shield pool %s",
				tostring(ctx.farHealth), tostring(ctx.farShield))
		end
		if ctx.elsewhereHits ~= 0 then
			return false, "a player of another arena took " .. tostring(ctx.elsewhereHits) .. " hits"
		end
		if not ctx.keptAim then
			return false, "the held target was dropped for another"
		end
		if not ctx.replacedAim then
			return false, "a dead target was not replaced"
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		bombFixture.disconnect(ctx)
		if ctx.laser then
			ctx.laser:destroy()
		end
		if ctx.player and ctx.player.Character then
			ctx.player.Character:SetAttribute(HealthConstants.SHIELD_ATTRIBUTE, nil)
		end
		if ctx.bf and ctx.bf.arenaId then
			Pootunia.endArena(ctx.bf.arenaId)
		end
		bombFixture.releasePlayer(ctx.player)
		if ctx.walls then
			ctx.walls:destroy()
		end
		if ctx.hf then
			ctx.hf:destroy()
		end
		if ctx.bf then
			ctx.bf:cleanup(ctx.player)
			if ctx.player then
				restoreToSafeSpawn.restoreToSafeSpawn(ctx.player)
			end
		end
	end,
}

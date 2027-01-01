--!strict

----------------------------------------------------------------------
-- boss_leap_hits_its_circle — a leaping slam hurts inside its circle only
----------------------------------------------------------------------
-- A stand-in boss leaps at a decoy through the real attack state and the real
-- skill delivery, with the harness player just inside the published circle,
-- then just outside it, then inside it with the boss frozen in the air. The
-- impact the walls hear is the same circle.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillInterrupt = require(ReplicatedStorage.Shared.Skills.SkillInterrupt)
local BossLeap = require(ServerScriptService.Server.Boss.Scripts.BossLeap)
local BossStates = require(ServerScriptService.Server.Boss.Scripts.BossStates)
local Helpers = ServerStorage.Tests.Helpers
local bombFixture = require(Helpers.bombFixture)
local bossEntranceFixture = require(Helpers.bossEntranceFixture)
local hungerFixture = require(Helpers.hungerFixture)
local restoreToSafeSpawn = require(Helpers.restoreToSafeSpawn)

local aoeImpactEvent = ReplicatedStorage.Shared.Skills.SkillEvents.AoeImpact :: BindableEvent

local ROOT_HEIGHT = 3
local FLOOR_SIZE = Vector3.new(300, 1, 300)
local TARGET_STUDS = 60
-- From the edge of the circle, in or out.
local MARGIN_STUDS = 1
local AFTER_SEC = 0.3
local CLOSE = 0.5
local S = BossStates.State

return {
	name = "boss_leap_hits_its_circle",

	setup = function(ctx: any)
		bombFixture.record(ctx)
	end,

	run = function(ctx: any)
		local player: Player = ctx.player
		assert(player, "needs a player")
		local bf: any = bossEntranceFixture.new()
		ctx.bf = bf
		assert(bf:build(player, { entranceDelaySec = nil }), "no arena")
		local hf = hungerFixture.new(bf.arenaId)
		ctx.hf = hf
		local boss, humanoid, root = hf:fakeBoss()
		CollectionService:AddTag(boss, SkillConstants.BOSS_TAG)
		local home = root.Position

		local function part(size: Vector3, at: Vector3, collides: boolean): Part
			local made = Instance.new("Part")
			made.Anchored = true
			made.CanCollide = collides
			made.Size = size
			made.Position = at
			made.Parent = hf.container
			return made
		end
		part(FLOOR_SIZE, home - Vector3.new(0, ROOT_HEIGHT + FLOOR_SIZE.Y / 2, 0), true)
		local target = part(Vector3.one, home + Vector3.new(TARGET_STUDS, 0, 0), false)

		local spec = BossConfig.BOSS_TYPES.Brain
		local skill = spec.skills.LeapSlam
		local radius, flight = skill.deliveryParams.radius :: number, skill.deliveryParams.windupSec :: number
		local leap = BossLeap.new(boss, humanoid, root, spec, function()
			return { { root = target, userId = 0 } }
		end) :: BossLeap.BossLeapInstance
		local states = BossStates.build()
		local prep, attack, cooldown = states[S.AttackPrep] :: any, states[S.Attack] :: any, states[S.Cooldown] :: any
		local bb: any = {
			npc = boss,
			humanoid = humanoid,
			humanoidRootPart = root,
			targetRootPart = target,
			nearestPlayer = player,
			distanceToNearest = TARGET_STUDS,
			bossTypeSpec = spec,
			currentPhaseSpec = spec.phases[1],
			animations = {},
			leap = leap,
		}
		local impacts: { { center: Vector3, radius: number } } = {}
		table.insert(ctx.connections, aoeImpactEvent.Event:Connect(function(center, size, _, source)
			if source == boss then
				table.insert(impacts, { center = center, radius = size })
			end
		end))

		-- Health lost by a player `offset` from the middle of the circle.
		local function leapWithPlayerAt(offset: number, freeze: boolean): number
			root.Position = home
			assert(bombFixture.placePlayer(player, target.Position + Vector3.new(0, 0, offset)), "no character")
			task.wait(bombFixture.SETTLE_SEC)
			local victim = (player.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
			victim.Health = victim.MaxHealth
			for _ = 1, spec.leapEveryNthLaser :: number do
				prep.onEnter(bb)
			end
			local circle = boss:GetAttribute(BossConstants.LEAP_TO_ATTRIBUTE)
			assert(typeof(circle) == "Vector3" and (circle - target.Position).Magnitude < CLOSE, "no circle at the target")
			attack.onEnter(bb)
			task.wait(flight / 2)
			if freeze then
				SkillInterrupt.cancelCastsBy(boss)
			end
			task.wait(flight / 2 + AFTER_SEC)
			local lost = victim.MaxHealth - victim.Health
			leap:clear()
			root.Anchored = true
			cooldown.onEnter(bb)
			return lost
		end

		assert(leapWithPlayerAt(radius - MARGIN_STUDS, false) > 0, "not hit just inside the circle")
		assert(#impacts == 1, "the impact was not announced once")
		assert((impacts[1].center - target.Position).Magnitude < CLOSE and impacts[1].radius == radius, "the impact is not the circle")
		assert(leapWithPlayerAt(radius + MARGIN_STUDS, false) == 0, "hit just outside the circle")
		assert(leapWithPlayerAt(radius - MARGIN_STUDS, true) == 0, "a frozen boss still hit")
	end,

	teardown = function(ctx: any)
		bombFixture.disconnect(ctx)
		bombFixture.releasePlayer(ctx.player)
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

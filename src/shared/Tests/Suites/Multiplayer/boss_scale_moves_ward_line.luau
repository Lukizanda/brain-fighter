--!strict

----------------------------------------------------------------------
-- boss_scale_moves_ward_line — the ward's floor follows max health
----------------------------------------------------------------------
-- A spawned boss with its ward armed is rescaled: the health floor moves to
-- the same share of the new max.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local HealthFloor = require(ReplicatedStorage.Shared.Health.HealthFloor)
local BossSpawner = require(ServerScriptService.Server.Boss.Scripts.BossSpawner)
local BossWard = require(ServerScriptService.Server.Boss.Scripts.BossWard)
local applyDamage = require(ServerScriptService.Server.Health.Scripts.HealthService.applyDamage)

local SCALE = 1.75
local TEST_ALTITUDE_Y = 600

type Ctx = { instances: { Instance }, before: number?, after: number?, expectedBefore: number, expectedAfter: number }

return {
	name = "boss_scale_moves_ward_line",

	run = function(ctx: Ctx)
		ctx.instances = {}
		local spec = BossConfig.BOSS_TYPES[BossConfig.DEFAULT_TYPE]
		local point = Instance.new("Part")
		point.Anchored = true
		point.CFrame = CFrame.new(0, TEST_ALTITUDE_Y, 0)
		point.Parent = workspace
		table.insert(ctx.instances, point)
		local boss = BossSpawner.spawn(point, spec) :: Model
		assert(boss, "boss did not spawn")
		table.insert(ctx.instances, boss)
		local humanoid = boss:FindFirstChildOfClass("Humanoid") :: Humanoid
		local ward = BossWard.new(boss, humanoid, boss:FindFirstChild("HumanoidRootPart") :: BasePart, spec)
		assert(ward, "the default boss has no ward")

		local fraction = spec.wardAtHpFraction :: number
		ctx.expectedBefore = spec.maxHealth * fraction
		ctx.expectedAfter = spec.maxHealth * SCALE * fraction
		ctx.before = HealthFloor.get(boss)
		applyDamage.rescale({ targetHumanoid = humanoid, maxHealth = spec.maxHealth * SCALE })
		ward:onMaxHealthChanged()
		ctx.after = HealthFloor.get(boss)
		ward:destroy()
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		local ok = ctx.before == ctx.expectedBefore and ctx.after == ctx.expectedAfter
		return ok, string.format("floor %s -> %s, expected %s -> %s",
			tostring(ctx.before), tostring(ctx.after), tostring(ctx.expectedBefore), tostring(ctx.expectedAfter))
	end,

	teardown = function(ctx: Ctx)
		for _, instance in ctx.instances or {} do
			instance:Destroy()
		end
	end,
}

--!strict

----------------------------------------------------------------------
-- damage_uses_damage_basis — percentage damage and scaled health
----------------------------------------------------------------------
-- A percentage hit is a share of the target's damage basis: max health for
-- everything with no basis set (so their numbers are what they were), and
-- the unscaled health for the boss, however far its max health is raised.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local DamageBasis = require(ReplicatedStorage.Shared.Health.DamageBasis)
local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local BossSpawner = require(ServerScriptService.Server.Boss.Scripts.BossSpawner)
local BossSpores = require(ServerScriptService.Server.Boss.Scripts.BossSpores)
local applyDamage = require(ServerScriptService.Server.Health.Scripts.HealthService.applyDamage)

local DAMAGE_FRACTION = 0.32
local BOSS_SCALE = 3
local RIG_MAX_HEALTHS = { 100, 500 }
-- Well clear of the arena.
local TEST_ALTITUDE_Y = 600
-- Humanoid.Health is a 32-bit float.
local TOLERANCE = 0.01

type Sample = { label: string, expected: number, actual: number }

type Ctx = {
	player: Player?,
	instances: { Instance },
	samples: { Sample },
}

local function record(ctx: Ctx, label: string, expected: number, actual: number)
	table.insert(ctx.samples, { label = label, expected = expected, actual = actual })
end

-- Health one percentage hit takes off a target at full health.
local function hit(humanoid: Humanoid): number
	humanoid.Health = humanoid.MaxHealth
	local before = humanoid.Health
	SkillEffects.apply({ kind = "damage", fractionOfMaxHP = DAMAGE_FRACTION } :: any, humanoid, nil, "damage_uses_damage_basis")
	return before - humanoid.Health
end

return {
	name = "damage_uses_damage_basis",

	setup = function(ctx: Ctx)
		ctx.instances = {}
		ctx.samples = {}
	end,

	run = function(ctx: Ctx)
		-- Targets with no basis set (patrollers, dummies, the duel bot).
		for _, maxHealth in RIG_MAX_HEALTHS do
			local model = Instance.new("Model")
			model.Name = "Basis_Rig"
			local humanoid = Instance.new("Humanoid")
			humanoid.MaxHealth = maxHealth
			humanoid.Health = maxHealth
			humanoid.Parent = model
			model.Parent = workspace
			table.insert(ctx.instances, model)
			record(ctx, "rig basis " .. maxHealth, maxHealth, DamageBasis.of(humanoid))
			record(ctx, "rig hit " .. maxHealth, maxHealth * DAMAGE_FRACTION, hit(humanoid))
		end

		local character = ctx.player and ctx.player.Character
		local playerHumanoid = character and character:FindFirstChildOfClass("Humanoid")
		assert(playerHumanoid, "no player character")
		record(ctx, "player basis", playerHumanoid.MaxHealth, DamageBasis.of(playerHumanoid))
		record(ctx, "player hit", playerHumanoid.MaxHealth * DAMAGE_FRACTION, hit(playerHumanoid))
		playerHumanoid.Health = playerHumanoid.MaxHealth

		local spec = BossConfig.BOSS_TYPES[BossConfig.DEFAULT_TYPE]
		local point = Instance.new("Part")
		point.Anchored = true
		point.CFrame = CFrame.new(0, TEST_ALTITUDE_Y, 0)
		point.Parent = workspace
		table.insert(ctx.instances, point)
		local boss = BossSpawner.spawn(point, spec)
		assert(boss, "boss did not spawn")
		table.insert(ctx.instances, boss :: Model)
		local bossHumanoid = (boss :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid

		local unscaledHit = spec.maxHealth * DAMAGE_FRACTION
		record(ctx, "boss basis", spec.maxHealth, DamageBasis.of(bossHumanoid))
		record(ctx, "boss hit", unscaledHit, hit(bossHumanoid))

		bossHumanoid.Health = bossHumanoid.MaxHealth
		applyDamage.rescale({ targetHumanoid = bossHumanoid, maxHealth = spec.maxHealth * BOSS_SCALE })
		record(ctx, "scaled boss max", spec.maxHealth * BOSS_SCALE, bossHumanoid.MaxHealth)
		record(ctx, "scaled boss basis", spec.maxHealth, DamageBasis.of(bossHumanoid))
		record(ctx, "scaled boss hit", unscaledHit, hit(bossHumanoid))

		-- A spore pop pays the same share of the same base.
		bossHumanoid.Health = bossHumanoid.MaxHealth
		local before = bossHumanoid.Health
		BossSpores._onPopped({
			_destroyed = false,
			_popFraction = spec.sporePopDamageFraction,
			_humanoid = bossHumanoid,
		} :: any, ctx.player :: Player)
		record(ctx, "scaled boss spore pop", spec.maxHealth * (spec.sporePopDamageFraction :: number), before - bossHumanoid.Health)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		for _, sample in ctx.samples do
			if math.abs(sample.actual - sample.expected) > TOLERANCE then
				return false, string.format("%s: expected %.3f, got %.3f", sample.label, sample.expected, sample.actual)
			end
		end
		return true, string.format("%d readings match", #ctx.samples)
	end,

	teardown = function(ctx: Ctx)
		for _, instance in ctx.instances or {} do
			instance:Destroy()
		end
	end,
}

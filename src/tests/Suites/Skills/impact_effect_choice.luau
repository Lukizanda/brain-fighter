--!strict

----------------------------------------------------------------------
-- impact_effect_choice — which impact effects each spell draws
----------------------------------------------------------------------
-- The `damage` impacts are fire, and their tiers are Fireball and Inferno.
-- Only red draws them; Frost Nip, at tier 2, must show its ice alone. Boss
-- skills carry no colour or tier and keep the plain one.
--
-- The table covers the choice. Two real casts cover the colour reaching it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SkillVisuals = require(ReplicatedStorage.Shared.Skills.SkillVisuals)
local SpellExecutor = require(ReplicatedStorage.Shared.SpellExecutor)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)

-- Its own spot, well above the shipped arenas.
local ORIGIN = Vector3.new(1000, 900, 0)
local TARGET_OFFSET = Vector3.new(0, 0, 20)
local FULL_HEALTH = 100

-- Every spell with "instant" delivery, the only one that picks its impact here.
local INSTANT: { [string]: string } = {
	["Inferno"] = "impact_damage_t3",
	["Mend"] = "impact_heal",
	["Sanctuary"] = "impact_heal_t3,impact_shield",
	["Shield"] = "impact_shield",
	["Frost Nip"] = "impact_chill",
}
-- Blizzard picks them the same way: a slow in a duel, a freeze on a boss.
local STORM: { [string]: string } = {
	shared = "impact_freeze_t3,impact_buff",
	duel = "impact_chill",
}
-- The shots name theirs.
local SHOTS: { [string]: string } = {
	["Firebolt"] = "impact_damage",
	["Fireball"] = "impact_damage_t2",
}

type Ctx = { made: { Instance }, problems: { string }, realSpawn: any }

return {
	name = "impact_effect_choice",

	setup = function(ctx: Ctx)
		ctx.made = {}
		ctx.problems = {}
		ctx.realSpawn = SkillVisuals.spawnEffectOn
	end,

	run = function(ctx: Ctx)
		local function expect(label: string, got: string, want: string?)
			if got ~= want then
				table.insert(ctx.problems, string.format("%s: drew %q, expected %q", label, got, tostring(want)))
			end
		end

		local checked = 0
		for _, color in { "red", "green", "blue" } do
			for tier = 1, SpellRegistry.tierCount(color :: any) do
				local spec = SpellRegistry.getSpell(color :: any, tier)
				for which, skill in { shared = spec.skill, duel = spec.duelSkill } :: { [string]: any } do
					local label = which .. " " .. spec.name
					if skill.delivery == "instant" then
						checked += 1
						local ids = SkillVisuals.impactEffectIds(skill.onImpact, spec.tier, spec.color)
						expect(label, table.concat(ids, ","), INSTANT[spec.name])
					elseif skill.delivery == "storm" then
						local ids = SkillVisuals.impactEffectIds(skill.onImpact, spec.tier, spec.color)
						expect(label, table.concat(ids, ","), STORM[which])
					elseif skill.delivery == "projectile" then
						expect(label, tostring(skill.deliveryParams.impactEffectId), SHOTS[spec.name])
					end
				end
			end
		end
		if checked == 0 then
			table.insert(ctx.problems, "no instant spell was checked")
		end

		local bossHit: any = { { kind = "damage" }, { kind = "damage" } }
		expect("boss skill", table.concat(SkillVisuals.impactEffectIds(bossHit), ","), "impact_damage")

		local function rig(at: Vector3): (Model, Humanoid)
			local model = Instance.new("Model")
			model.Name = "ImpactChoiceRig"
			local humanoid = Instance.new("Humanoid")
			humanoid.MaxHealth = FULL_HEALTH
			humanoid.Health = FULL_HEALTH
			humanoid.Parent = model
			local root = Instance.new("Part")
			root.Name = "HumanoidRootPart"
			root.Anchored = true
			root.CanCollide = false
			root.Position = at
			root.Parent = model
			model.PrimaryPart = root
			model.Parent = workspace
			table.insert(ctx.made, model)
			return model, humanoid
		end
		local function drawnBy(color: string, tier: number): string
			local _, caster = rig(ORIGIN)
			local target, targetHumanoid = rig(ORIGIN + TARGET_OFFSET)
			local drawn: { string } = {}
			SkillVisuals.spawnEffectOn = function(effectId: string, on: any)
				if on == target.PrimaryPart then
					table.insert(drawn, effectId)
				end
			end :: any
			SpellExecutor.cast(SpellRegistry.getSpell(color :: any, tier), caster, targetHumanoid, { mode = "authoritative" })
			SkillVisuals.spawnEffectOn = ctx.realSpawn
			return table.concat(drawn, ",")
		end
		expect("cast Frost Nip", drawnBy("blue", 2), INSTANT["Frost Nip"])
		expect("cast Inferno", drawnBy("red", 3), INSTANT["Inferno"])
	end,

	teardown = function(ctx: Ctx)
		SkillVisuals.spawnEffectOn = ctx.realSpawn
		for _, instance in ctx.made or {} do
			instance:Destroy()
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, "only red draws the fire impacts"
	end,
}

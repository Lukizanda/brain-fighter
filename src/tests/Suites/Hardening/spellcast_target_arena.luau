--!strict

----------------------------------------------------------------------
-- spellcast_target_arena — a cast stays in its arena
----------------------------------------------------------------------
-- The client's picker and the server's check, on the same rigs: an NPC, a
-- boss and a dummy are fair targets in the caster's arena and not outside it.
-- The boss is found by its tag, whatever it is called. And a self spell that
-- names a target lands on its caster. Players: spellcast_player_target_arena.
----------------------------------------------------------------------

local CollectionService   = game:GetService("CollectionService")
local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena               = require(ReplicatedStorage.Shared.GameMode.Arena)
local AutoTarget          = require(ReplicatedStorage.Shared.Skills.AutoTarget)
local SkillBuffs          = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SkillConstants      = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SpellRegistry       = require(ReplicatedStorage.Shared.SpellRegistry)
local CastPipeline        = require(ServerScriptService.Server.SpellCast.CastPipeline)
local SpellCastValidation = require(ServerScriptService.Server.SpellCast.SpellCastValidation)
local EnergyLedger        = require(ServerScriptService.Server.Economy.EnergyLedger)

local ACTOR_ID = -2000012
local ARENA = "TargetArenaMine"
local OTHER_ARENA = "TargetArenaOther"
local ORIGIN = Vector3.new(1200, 900, 0)
local NEAR = Vector3.new(0, 0, 20)
local FAR = Vector3.new(0, 0, 40)
-- Shield.
local SELF_COLOR = "blue"
local SELF_TIER = 1

type Ctx = {
	made: { Instance },
	problems: { string },
}

local function makeRig(ctx: Ctx, name: string, at: Vector3, arenaId: string, tag: string?): Model
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
	Instance.new("Humanoid").Parent = model
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CanCollide = false
	root.Position = at
	root.Parent = model
	model.PrimaryPart = root
	if tag then
		CollectionService:AddTag(model, tag)
	end
	model.Parent = workspace
	table.insert(ctx.made, model)
	return model
end

local function shieldOf(model: Model): number
	return SkillBuffs.getShield(model:FindFirstChildOfClass("Humanoid") :: Humanoid)
end

return {
	name = "spellcast_target_arena",

	setup = function(ctx: Ctx)
		ctx.made = {}
		ctx.problems = {}
		EnergyLedger.forget(ACTOR_ID)
		CastPipeline.forget(ACTOR_ID)
	end,

	run = function(ctx: Ctx)
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end

		local caster = makeRig(ctx, "TargetArenaCaster", ORIGIN, ARENA, nil)
		for _, tag in SkillConstants.DAMAGEABLE_TAGS do
			-- The nearer one is out of bounds, so a picker without the arena
			-- filter takes it.
			local outside = makeRig(ctx, "TargetArenaOutside", ORIGIN + NEAR, OTHER_ARENA, tag)
			check(AutoTarget.find(caster, ARENA, {}, false) == nil, tag .. ": picked across arenas")
			local allowed, reason = SpellCastValidation.mayTarget(caster, outside)
			check(not allowed and reason == SkillConstants.ARENA_REFUSAL_REASON,
				tag .. ": the server allows a target in another arena")

			local inside = makeRig(ctx, "TargetArenaInside", ORIGIN + FAR, ARENA, tag)
			check(AutoTarget.find(caster, ARENA, {}, false) == inside, tag .. ": did not pick the one in its arena")
			check(SpellCastValidation.mayTarget(caster, inside), tag .. ": the server refuses a target in its arena")
			outside:Destroy()
			inside:Destroy()
		end

		local spec = SpellRegistry.getSpell(SELF_COLOR :: any, SELF_TIER)
		check(not SpellRegistry.needsEnemyTarget(spec), spec.name .. " is no longer a self spell")
		local named = makeRig(ctx, "TargetArenaNamed", ORIGIN + NEAR, ARENA, nil)
		EnergyLedger.devSetCeiling(ACTOR_ID, SELF_COLOR, spec.cost)
		local ok, reason = CastPipeline.cast(ACTOR_ID, caster, SELF_COLOR, SELF_TIER, named, nil)
		check(ok, "a self spell naming a target was refused: " .. tostring(reason))
		check(shieldOf(caster) > 0, "a self spell naming a target missed its caster")
		check(shieldOf(named) == 0, "a self spell landed on the target it named")
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, "picker and server keep NPC, boss and dummy to the arena; self spell ignores its target"
	end,

	teardown = function(ctx: Ctx)
		for _, instance in ctx.made or {} do
			instance:Destroy()
		end
		CastPipeline.forget(ACTOR_ID)
		EnergyLedger.forget(ACTOR_ID)
	end,
}

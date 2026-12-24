--!strict

----------------------------------------------------------------------
-- sight_refuses_hidden_instant_cast — cover stops instant spells
----------------------------------------------------------------------
-- Through CastPipeline, the path the remote and the bot share:
--   * instant spell, open ground   → lands and debits;
--   * instant spell, behind a wall → "no_line_of_sight", nothing debited,
--                                    nothing applied, and reportable;
--   * projectile, behind the wall  → cast and debited as before (the shot
--                                    itself stops at the wall);
--   * self-target, behind the wall → unchanged.
----------------------------------------------------------------------

local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SpellRegistry  = require(ReplicatedStorage.Shared.SpellRegistry)
local CastPipeline   = require(ServerScriptService.Server.SpellCast.CastPipeline)
local EnergyLedger   = require(ServerScriptService.Server.Economy.EnergyLedger)

local ACTOR_ID = -2000003
local START_HEALTH = 100
-- Its own spot, well above the shipped arenas.
local ORIGIN = Vector3.new(400, 800, 0)
local TARGET_OFFSET = Vector3.new(0, 0, 40)
local WALL_SIZE = Vector3.new(30, 30, 2)
local SETTLE_SEC = 0.15
-- Long enough for the projectile to cover the whole distance to the target,
-- so one that ignored the wall would have hit it.
local FLIGHT_SEC = 1.2

type Cast = {
	ok: boolean,
	reason: string?,
	quiet: boolean?,
	banked: number,
	cost: number,
	health: number,
}

type Ctx = {
	created: { Instance },
	open: Cast,
	hidden: Cast,
	projectile: Cast,
	selfCast: Cast,
}

local function makeRig(ctx: Ctx, name: string, at: Vector3): (Model, Humanoid)
	local model = Instance.new("Model")
	model.Name = name
	local hum = Instance.new("Humanoid")
	hum.MaxHealth = START_HEALTH
	hum.Health = START_HEALTH
	hum.Parent = model
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CanCollide = false
	root.Size = Vector3.new(2, 2, 1)
	root.Position = at
	root.Parent = model
	model.PrimaryPart = root
	model.Parent = workspace
	table.insert(ctx.created, model)
	return model, hum
end

return {
	name = "sight_refuses_hidden_instant_cast",

	setup = function(ctx: Ctx)
		ctx.created = {}
		EnergyLedger.forget(ACTOR_ID)
		CastPipeline.forget(ACTOR_ID)
	end,

	run = function(ctx: Ctx)
		local caster = makeRig(ctx, "SightCaster", ORIGIN)
		local target, targetHum = makeRig(ctx, "SightTarget", ORIGIN + TARGET_OFFSET)

		local function cast(color: string, tier: number, at: Model?, wait: number): Cast
			local cost = SpellRegistry.getSpell(color :: any, tier).cost
			EnergyLedger.devSetCeiling(ACTOR_ID, color, cost)
			targetHum.Health = START_HEALTH
			local ok, reason, quiet = CastPipeline.cast(ACTOR_ID, caster, color, tier, at, nil)
			task.wait(wait)
			return {
				ok = ok,
				reason = reason,
				quiet = quiet,
				banked = EnergyLedger.snapshot(ACTOR_ID).ceiling[color] or 0,
				cost = cost,
				health = targetHum.Health,
			}
		end

		-- Inferno (red T3) instant, Fireball (red T2) projectile,
		-- Shield (blue T2) self.
		ctx.open = cast("red", 3, target, SETTLE_SEC)

		local wall = Instance.new("Part")
		wall.Name = "SightWall"
		wall.Anchored = true
		wall.Size = WALL_SIZE
		wall.Position = ORIGIN + TARGET_OFFSET / 2
		wall.Parent = workspace
		table.insert(ctx.created, wall)

		ctx.hidden = cast("red", 3, target, SETTLE_SEC)
		ctx.projectile = cast("red", 2, target, FLIGHT_SEC)
		ctx.selfCast = cast("blue", 2, nil, SETTLE_SEC)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		local open = ctx.open
		if not open.ok or open.banked ~= 0 or open.health >= START_HEALTH then
			return false, string.format("open cast: ok=%s reason=%s banked=%d health=%d",
				tostring(open.ok), tostring(open.reason), open.banked, open.health)
		end

		local hidden = ctx.hidden
		if hidden.ok or hidden.reason ~= SkillConstants.SIGHT_REFUSAL_REASON or hidden.quiet then
			return false, string.format("hidden cast: ok=%s reason=%s quiet=%s",
				tostring(hidden.ok), tostring(hidden.reason), tostring(hidden.quiet))
		end
		if hidden.banked ~= hidden.cost then
			return false, string.format("hidden cast debited: %d of %d left", hidden.banked, hidden.cost)
		end
		if hidden.health ~= START_HEALTH then
			return false, "hidden cast dealt damage"
		end

		local shot = ctx.projectile
		if not shot.ok or shot.banked ~= 0 then
			return false, string.format("projectile behind a wall: ok=%s reason=%s banked=%d",
				tostring(shot.ok), tostring(shot.reason), shot.banked)
		end
		if shot.health ~= START_HEALTH then
			return false, "the projectile went through the wall"
		end

		local own = ctx.selfCast
		if not own.ok or own.banked ~= 0 then
			return false, string.format("self cast behind a wall: ok=%s reason=%s", tostring(own.ok), tostring(own.reason))
		end

		return true, "open instant lands; hidden instant refused unpaid; projectile and self unchanged"
	end,

	teardown = function(ctx: Ctx)
		for _, inst in ctx.created or {} do
			inst:Destroy()
		end
		CastPipeline.forget(ACTOR_ID)
		EnergyLedger.forget(ACTOR_ID)
	end,
}

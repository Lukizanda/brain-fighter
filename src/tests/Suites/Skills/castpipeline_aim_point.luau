--!strict

----------------------------------------------------------------------
-- castpipeline_aim_point — a server caster's projectile can miss
----------------------------------------------------------------------
-- `CastPipeline.cast` takes an optional `aimPoint` (the duel bot's aim
-- error). For a projectile with no `predictedBy`, the shot flies to that
-- point while every check still runs against the target:
--   * a few studs off → the splash still hits, credited to the caster;
--   * far off → nothing is hit and the mana is still spent.
-- A player's cast, and an instant spell, ignore it.
----------------------------------------------------------------------

local CollectionService   = game:GetService("CollectionService")
local Players             = game:GetService("Players")
local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SpellRegistry  = require(ReplicatedStorage.Shared.SpellRegistry)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local CastPipeline   = require(ServerScriptService.Server.SpellCast.CastPipeline)
local EnergyLedger   = require(ServerScriptService.Server.Economy.EnergyLedger)

local ACTOR_ID = -2000003
local COLOR = "red"
-- Fireball: a splash projectile, so a near miss still lands.
local SPLASH_TIER = 2
-- Inferno: instant.
local INSTANT_TIER = 3
local START_HEALTH = 100
-- Its own spot, well above the shipped arenas, with nothing in between.
local ORIGIN = Vector3.new(0, 800, 0)
local TARGET_OFFSET = Vector3.new(0, 0, 30)
local NEAR_ERROR = Vector3.new(3, 0, 0)
local FAR_ERROR = Vector3.new(15, 0, 0)
-- Long enough into the flight for the shot to exist with its velocity set.
local LAUNCH_SEC = 0.1
-- Longer than the flight to the far aim point.
local FLIGHT_SEC = 1.2
-- HealthService fills a newly tagged Damageable to full health on a
-- deferred signal. A hit dealt before that (an instant spell, same frame)
-- is wiped, so each target settles first.
local TAG_SETTLE_SEC = 0.1
-- Cosine of the largest angle between the shot and where it should head.
local MIN_AIM_DOT = 0.999

type Cast = {
	ok: boolean,
	reason: string?,
	banked: number,
	health: number,
	sourceModel: Model?,
	-- Velocity of the server's shot; nil for an instant spell.
	heading: Vector3?,
}

type Ctx = {
	rigs: { Model },
	caster: Model?,
	player: Player?,
	near: Cast?,
	far: Cast?,
	byPlayer: Cast?,
	instant: Cast?,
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
	root.Transparency = 1
	root.Position = at
	root.Parent = model
	model.PrimaryPart = root
	model.Parent = workspace
	table.insert(ctx.rigs, model)
	return model, hum
end

-- One cast at a fresh target, aimed `aimError` off it.
local function castOnce(ctx: Ctx, tier: number, aimError: Vector3, predictedBy: Player?): Cast
	local caster = ctx.caster :: Model
	local targetAt = ORIGIN + TARGET_OFFSET
	local target, targetHum = makeRig(ctx, "AimPointTarget", targetAt)
	CollectionService:AddTag(target, SkillConstants.DAMAGEABLE_TAGS[1])
	task.wait(TAG_SETTLE_SEC)

	local actorId = if predictedBy then predictedBy.UserId else ACTOR_ID
	local cost = SpellRegistry.getSpell(COLOR, tier).cost
	EnergyLedger.devSetCeiling(actorId, COLOR, cost)

	local sourceModel: Model? = nil
	local damagedEvent = ServerScriptService.Server.Health.Events.PlayerDamaged :: BindableEvent
	local damaged = damagedEvent.Event:Connect(function(_player: Player?, hum: Humanoid, result: any)
		if hum == targetHum then
			sourceModel = result.sourceModel
		end
	end)

	local shot: BasePart? = nil
	local spawned = workspace.ChildAdded:Connect(function(child: Instance)
		if child.Name == "SkillProjectile" and child:IsA("BasePart") then
			shot = child
		end
	end)

	local ok, reason = CastPipeline.cast(
		actorId, caster, COLOR, tier, target, predictedBy, targetAt + aimError
	)

	task.wait(LAUNCH_SEC)
	spawned:Disconnect()
	local velocity = shot and shot:FindFirstChildOfClass("LinearVelocity")
	local heading = if velocity then velocity.VectorVelocity else nil

	task.wait(FLIGHT_SEC)
	damaged:Disconnect()

	local result: Cast = {
		ok = ok,
		reason = reason,
		banked = EnergyLedger.snapshot(actorId).ceiling[COLOR] or 0,
		health = targetHum.Health,
		sourceModel = sourceModel,
		heading = heading,
	}
	-- Gone before the next case, so no splash reaches two targets.
	target:Destroy()
	return result
end

local function headsFor(cast: Cast, aimError: Vector3): boolean
	local heading = cast.heading
	local wanted = TARGET_OFFSET + aimError
	return heading ~= nil and heading.Unit:Dot(wanted.Unit) >= MIN_AIM_DOT
end

return {
	name = "castpipeline_aim_point",

	setup = function(ctx: Ctx)
		ctx.rigs = {}
		ctx.player = Players:GetPlayers()[1]
		EnergyLedger.forget(ACTOR_ID)
		CastPipeline.forget(ACTOR_ID)
	end,

	run = function(ctx: Ctx)
		ctx.caster = makeRig(ctx, "AimPointCaster", ORIGIN)
		ctx.near = castOnce(ctx, SPLASH_TIER, NEAR_ERROR, nil)
		ctx.far = castOnce(ctx, SPLASH_TIER, FAR_ERROR, nil)
		if ctx.player then
			ctx.byPlayer = castOnce(ctx, SPLASH_TIER, FAR_ERROR, ctx.player)
		end
		ctx.instant = castOnce(ctx, INSTANT_TIER, FAR_ERROR, nil)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		local near, far, byPlayer, instant = ctx.near, ctx.far, ctx.byPlayer, ctx.instant
		if not near or not far or not instant then
			return false, "the casts did not run"
		end
		if not byPlayer then
			return false, "no player to make the player-cast case"
		end

		for label, cast in { near = near, far = far, player = byPlayer, instant = instant } do
			if not cast.ok then
				return false, string.format("%s cast refused: %s", label, tostring(cast.reason))
			end
			if cast.banked ~= 0 then
				return false, string.format("%s cast left %d banked, expected 0", label, cast.banked)
			end
		end

		if not headsFor(near, NEAR_ERROR) or not headsFor(far, FAR_ERROR) then
			return false, "server-caster shot did not head for the aim point"
		end
		if near.health >= START_HEALTH then
			return false, "shot aimed a few studs off did not hit"
		end
		if near.sourceModel ~= ctx.caster then
			return false, "hit not credited to the caster: " .. tostring(near.sourceModel)
		end
		if far.health ~= START_HEALTH then
			return false, "shot aimed far off still hit"
		end
		if not headsFor(byPlayer, Vector3.zero) then
			return false, "a player's cast followed the aim point"
		end
		if byPlayer.health >= START_HEALTH then
			return false, "a player's cast at the target did not hit"
		end
		if instant.health >= START_HEALTH then
			return false, string.format(
				"instant cast with an aim point left the target unhurt: ok=%s reason=%s health=%d hitBy=%s",
				tostring(instant.ok), tostring(instant.reason), instant.health, tostring(instant.sourceModel)
			)
		end

		return true, string.format("near miss to %d, far miss spent and dealt nothing", near.health)
	end,

	teardown = function(ctx: Ctx)
		for _, rig in ctx.rigs or {} do
			rig:Destroy()
		end
		CastPipeline.forget(ACTOR_ID)
		EnergyLedger.forget(ACTOR_ID)
	end,
}

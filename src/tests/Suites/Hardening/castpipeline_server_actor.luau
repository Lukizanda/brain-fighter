--!strict

----------------------------------------------------------------------
-- castpipeline_server_actor — CastPipeline.cast without a Player
----------------------------------------------------------------------
-- A server-owned caster (negative id, `predictedBy = nil`) casts through
-- the same pipeline the SpellCastServer remote uses:
--   * unaffordable → refused quietly, nothing debited, nothing applied;
--   * affordable   → the ledger is debited, the target takes damage and
--                    SpellCast stays silent (its listeners take a Player);
--   * no target    → a reportable reason, AFTER the debit (a client has
--                    already drained its reservoir by then).
----------------------------------------------------------------------

local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SpellRegistry    = require(ReplicatedStorage.Shared.SpellRegistry)
local CastPipeline     = require(ServerScriptService.Server.SpellCast.CastPipeline)
local EconomyConstants = require(ServerScriptService.Server.Economy.EconomyConstants)
local EnergyLedger     = require(ServerScriptService.Server.Economy.EnergyLedger)

local ACTOR_ID = -2000002
-- Inferno: instant, targeted damage, so the hit lands on the cast call.
local COLOR = "red"
local TIER = 3
local START_HEALTH = 100
local TARGET_NAME = "HardeningCastTarget"
-- Its own spot, well above the shipped arenas, with nothing in between.
local ORIGIN = Vector3.new(0, 750, 0)
local TARGET_OFFSET = Vector3.new(0, 0, 30)
local SETTLE_SEC = 0.15

type Cast = {
	ok: boolean,
	reason: string?,
	quiet: boolean?,
	banked: number,
	health: number,
}

type Ctx = {
	rigs: { Model },
	conn: RBXScriptConnection?,
	fired: number,
	cost: number,
	unaffordable: Cast,
	noTarget: Cast,
	paid: Cast,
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

return {
	name = "castpipeline_server_actor",

	setup = function(ctx: Ctx)
		ctx.rigs = {}
		ctx.fired = 0
		ctx.cost = SpellRegistry.getSpell(COLOR, TIER).cost
		EnergyLedger.forget(ACTOR_ID)
		CastPipeline.forget(ACTOR_ID)
		local spellCast = ServerScriptService.Server.SpellCast.Events.SpellCast :: BindableEvent
		ctx.conn = spellCast.Event:Connect(function(_player, _name, _color, _tier, _cost, targetName: string?)
			if targetName == TARGET_NAME then
				ctx.fired += 1
			end
		end)
	end,

	run = function(ctx: Ctx)
		local caster = makeRig(ctx, "HardeningCastActor", ORIGIN)
		local target, targetHum = makeRig(ctx, TARGET_NAME, ORIGIN + TARGET_OFFSET)

		local function cast(banked: number, at: Model?): Cast
			EnergyLedger.devSetCeiling(ACTOR_ID, COLOR, banked)
			local ok, reason, quiet = CastPipeline.cast(ACTOR_ID, caster, COLOR, TIER, at, nil)
			task.wait(SETTLE_SEC)
			return {
				ok = ok,
				reason = reason,
				quiet = quiet,
				banked = EnergyLedger.snapshot(ACTOR_ID).ceiling[COLOR] or 0,
				health = targetHum.Health,
			}
		end

		ctx.unaffordable = cast(ctx.cost - 1, target)
		ctx.noTarget = cast(ctx.cost, nil)
		ctx.paid = cast(ctx.cost, target)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not EconomyConstants.ENFORCE then
			return false, "EconomyConstants.ENFORCE is off; the refusal under test cannot happen"
		end

		local poor = ctx.unaffordable
		if poor.ok or poor.quiet ~= true then
			return false, string.format("unaffordable cast: ok=%s quiet=%s", tostring(poor.ok), tostring(poor.quiet))
		end
		if poor.banked ~= ctx.cost - 1 then
			return false, string.format("unaffordable cast debited the ledger: %d -> %d", ctx.cost - 1, poor.banked)
		end
		if poor.health ~= START_HEALTH then
			return false, "unaffordable cast dealt damage"
		end

		local missing = ctx.noTarget
		if missing.ok or missing.quiet or not missing.reason then
			return false, string.format("targetless cast: ok=%s quiet=%s reason=%s",
				tostring(missing.ok), tostring(missing.quiet), tostring(missing.reason))
		end
		if not string.find(missing.reason, "no target", 1, true) then
			return false, "targetless cast refused for another reason: " .. missing.reason
		end
		if missing.banked ~= 0 then
			return false, string.format("targetless cast is debited before the target check; ledger still has %d", missing.banked)
		end

		local paid = ctx.paid
		if not paid.ok then
			return false, "affordable cast refused: " .. tostring(paid.reason)
		end
		if paid.banked ~= 0 then
			return false, string.format("affordable cast left %d banked, expected 0", paid.banked)
		end
		if paid.health >= START_HEALTH then
			return false, "affordable cast dealt no damage"
		end
		if ctx.fired ~= 0 then
			return false, string.format("SpellCast fired %d time(s) for a caster with no Player", ctx.fired)
		end

		return true, string.format("cost %d: refused unpaid, debited paid, target at %d", ctx.cost, paid.health)
	end,

	teardown = function(ctx: Ctx)
		if ctx.conn then
			ctx.conn:Disconnect()
		end
		for _, rig in ctx.rigs or {} do
			rig:Destroy()
		end
		CastPipeline.forget(ACTOR_ID)
		EnergyLedger.forget(ACTOR_ID)
	end,
}

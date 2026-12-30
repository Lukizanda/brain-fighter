--!strict

----------------------------------------------------------------------
-- cast_refusals_reach_client — a refused cast is answered and settled
----------------------------------------------------------------------
-- Every reason the server refuses a cast, through the code the remote runs
-- (CastRequest over the real CastPipeline). Each must reply once with its
-- reason and whether the ledger was charged, and settling that reply on the
-- predicted reservoir must leave client and ledger with the same energy. A
-- cast the executor fails is one of them, and must not report a SpellCast.
--
-- NOT covered: the RemoteEvent itself and the blocked sound.
----------------------------------------------------------------------

local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local CastAction          = require(ReplicatedStorage.Shared.CastAction)
local EnergyReservoirs    = require(ReplicatedStorage.Shared.EnergyReservoirs)
local Arena               = require(ReplicatedStorage.Shared.GameMode.Arena)
local SkillConstants      = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillDelivery       = require(ReplicatedStorage.Shared.Skills.SkillDelivery)
local SpellRegistry       = require(ReplicatedStorage.Shared.SpellRegistry)
local CastPipeline        = require(ServerScriptService.Server.SpellCast.CastPipeline)
local CastRequest         = require(ServerScriptService.Server.SpellCast.CastRequest)
local SpellCastConstants  = require(ServerScriptService.Server.SpellCast.SpellCastConstants)
local SpellCastValidation = require(ServerScriptService.Server.SpellCast.SpellCastValidation)
local EnergyLedger        = require(ServerScriptService.Server.Economy.EnergyLedger)

local ACTOR_ID = -2000011
-- Frost Nip: instant, so it needs sight; not the melt colour, so a freeze
-- holds it; and it needs a target.
local COLOR = "blue"
local TIER = 2
local START_HEALTH = 100
local ORIGIN = Vector3.new(800, 900, 0)
local NEAR = Vector3.new(0, 0, 30)
local FAR = Vector3.new(0, 0, SpellCastConstants.MAX_TARGET_DISTANCE_STUDS + 50)
local WALL_SIZE = Vector3.new(30, 30, 2)
local FAILURE = "forced by the test"
local SETTLE_SEC = 0.15

type Reply = { color: string, tier: number, reason: string, debited: boolean, balance: number? }

type Case = {
	name: string,
	reason: string,
	debited: boolean,
	-- What the ledger holds short of the cost.
	short: number?,
	limited: boolean?,
	noTarget: boolean?,
	at: Vector3?,
	-- Changes the scene first; returns what puts it back.
	prepare: ((caster: Model, target: Model) -> (() -> ())?)?,
}

type Ctx = {
	player: Player?,
	made: { Instance },
	problems: { string },
	undo: (() -> ())?,
	conn: RBXScriptConnection?,
	spellCasts: number,
}

local function kill(model: Model)
	(model:FindFirstChildOfClass("Humanoid") :: Humanoid).Health = 0
end

local CASES: { Case } = {
	{ name = "rate limit", reason = SkillConstants.RATE_LIMIT_REFUSAL_REASON, debited = false, limited = true },
	{
		name = "dead caster",
		reason = SkillConstants.DEAD_CASTER_REFUSAL_REASON,
		debited = false,
		prepare = function(caster: Model)
			kill(caster)
			return nil
		end,
	},
	{ name = "unaffordable", reason = SkillConstants.UNAFFORDABLE_REFUSAL_REASON, debited = false, short = 1 },
	{
		name = "other arena",
		reason = SkillConstants.ARENA_REFUSAL_REASON,
		debited = false,
		prepare = function(_caster: Model, target: Model)
			target:SetAttribute(Arena.ID_ATTRIBUTE, "CastRefusalElsewhere")
			return nil
		end,
	},
	{
		name = "player outside the caster's PvP arena",
		reason = SpellCastConstants.PLAYER_TARGET_REFUSAL_REASON,
		debited = false,
		prepare = function()
			local lookups = SpellCastValidation.lookups
			local before = table.clone(lookups)
			lookups.playerOf = function(model: Model): any
				return model
			end
			lookups.sessionOf = function(): any
				return nil
			end
			return function()
				lookups.playerOf = before.playerOf
				lookups.sessionOf = before.sessionOf
			end
		end,
	},
	{
		name = "no sight",
		reason = SkillConstants.SIGHT_REFUSAL_REASON,
		debited = false,
		prepare = function()
			local wall = Instance.new("Part")
			wall.Name = "CastRefusalWall"
			wall.Anchored = true
			wall.Size = WALL_SIZE
			wall.Position = ORIGIN + NEAR / 2
			wall.Parent = workspace
			return function()
				wall:Destroy()
			end
		end,
	},
	{
		name = "frozen",
		reason = SkillConstants.FROZEN_REFUSAL_REASON,
		debited = false,
		prepare = function(caster: Model)
			caster:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, true)
			return nil
		end,
	},
	{ name = "no target", reason = SkillConstants.NO_TARGET_REFUSAL_REASON, debited = true, noTarget = true },
	{ name = "out of range", reason = SkillConstants.OUT_OF_RANGE_REFUSAL_REASON, debited = true, at = FAR },
	{
		name = "dead target",
		reason = SkillConstants.DEAD_TARGET_REFUSAL_REASON,
		debited = true,
		prepare = function(_caster: Model, target: Model)
			kill(target)
			return nil
		end,
	},
	{
		name = "failed cast",
		reason = FAILURE,
		debited = true,
		prepare = function()
			local handlers = SkillDelivery.handlers :: any
			local real = handlers.instant
			handlers.instant = function()
				return { ok = false, reason = FAILURE }
			end
			return function()
				handlers.instant = real
			end
		end,
	},
}

local function makeRig(ctx: Ctx, name: string, at: Vector3): Model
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
	root.Position = at
	root.Parent = model
	model.PrimaryPart = root
	model.Parent = workspace
	table.insert(ctx.made, model)
	return model
end

local function runCase(ctx: Ctx, case: Case)
	local caster = makeRig(ctx, "CastRefusalCaster", ORIGIN)
	local target = makeRig(ctx, "CastRefusalTarget", ORIGIN + (case.at or NEAR))
	task.wait(SETTLE_SEC)
	if case.prepare then
		ctx.undo = case.prepare(caster, target)
	end

	local cost = SpellRegistry.getSpell(COLOR :: any, TIER).cost
	local banked = cost - (case.short or 0)
	EnergyLedger.devSetCeiling(ACTOR_ID, COLOR, banked)
	-- The client's prediction: it held the cost and has drained it.
	local reservoir = EnergyReservoirs.new()

	local replies: { Reply } = {}
	CastRequest.handle({
		actorId = ACTOR_ID,
		character = caster,
		color = COLOR,
		tier = TIER,
		target = if case.noTarget then nil else target,
		-- Named so that a cast which went out would raise SpellCast.
		predictedBy = ctx.player,
	}, {
		allow = function(): boolean
			return not case.limited
		end,
		reply = function(color: string, tier: number, reason: string, debited: boolean, balance: number?)
			table.insert(replies, { color = color, tier = tier, reason = reason, debited = debited, balance = balance })
		end,
		report = function() end,
	})
	if ctx.undo then
		ctx.undo()
		ctx.undo = nil
	end

	local function check(condition: any, message: string)
		if not condition then
			table.insert(ctx.problems, case.name .. ": " .. message)
		end
	end
	local reply = replies[1]
	check(#replies == 1, #replies .. " replies")
	if reply then
		check(reply.color == COLOR and reply.tier == TIER, "the reply names another spell")
		check(reply.reason == case.reason, "reason was " .. reply.reason)
		check(reply.debited == case.debited, "debited was " .. tostring(reply.debited))
		-- Only an unaffordable refusal carries the ledger's balance: the
		-- client was ahead of the ledger, so it takes the server's word.
		if case.short then
			check(reply.balance == banked, "balance was " .. tostring(reply.balance))
		else
			check(reply.balance == nil, "balance was sent for a refusal that is not about affordability")
		end
		CastAction.settleRefusal(reply.color :: any, reply.tier, reply.debited, reservoir, reply.balance)
	end

	local left = EnergyLedger.snapshot(ACTOR_ID).ceiling[COLOR] or 0
	local held = reservoir:get(COLOR :: any)
	check(left == (if case.debited then 0 else banked), "the ledger holds " .. left)
	-- Charged: the client stays drained. Unaffordable: it is resynced to the
	-- ledger. Any other refusal: the predicted drain is refunded in full.
	local expectedHeld = if case.debited then 0 elseif case.short then banked else cost
	check(held == expectedHeld, "the client holds " .. held)

	reservoir:destroy()
	caster:Destroy()
	target:Destroy()
end

return {
	name = "cast_refusals_reach_client",

	setup = function(ctx: Ctx)
		ctx.made = {}
		ctx.problems = {}
		ctx.spellCasts = 0
		EnergyLedger.forget(ACTOR_ID)
		CastPipeline.forget(ACTOR_ID)
		local spellCast = ServerScriptService.Server.SpellCast.Events.SpellCast :: BindableEvent
		ctx.conn = spellCast.Event:Connect(function(_player: any, _name: any, _color: any, _tier: any, _cost: any, targetName: any)
			if targetName == "CastRefusalTarget" then
				ctx.spellCasts += 1
			end
		end)
	end,

	run = function(ctx: Ctx)
		for _, case in CASES do
			runCase(ctx, case)
		end
		task.wait(SETTLE_SEC)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not ctx.player then
			return false, "no player: a failed cast could not have raised SpellCast"
		end
		if ctx.spellCasts ~= 0 then
			table.insert(ctx.problems, string.format("SpellCast fired %d time(s) for refused casts", ctx.spellCasts))
		end
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, #CASES .. " refusals answered; client and ledger agree after each"
	end,

	teardown = function(ctx: Ctx)
		if ctx.undo then
			ctx.undo()
		end
		if ctx.conn then
			ctx.conn:Disconnect()
		end
		for _, instance in ctx.made or {} do
			instance:Destroy()
		end
		CastPipeline.forget(ACTOR_ID)
		EnergyLedger.forget(ACTOR_ID)
	end,
}

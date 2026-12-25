--!strict

----------------------------------------------------------------------
-- CastPipeline
----------------------------------------------------------------------
-- The authoritative cast: spec resolution, caster and target checks, the
-- energy ledger, `SpellExecutor.cast` and the SpellCast signal.
-- `SpellCastService` calls it for a player's remote; a server-owned
-- caster (the duel bot) calls it directly, so both are priced and checked
-- alike. The rate limit is not here: it guards the remote.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logger        = require(ReplicatedStorage.Shared.Core.Logger)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local SpellExecutor = require(ReplicatedStorage.Shared.SpellExecutor)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

local SpellCastConstants  = require(script.Parent.SpellCastConstants)
local SpellCastValidation = require(script.Parent.SpellCastValidation)
local EconomyConstants    = require(script.Parent.Parent.Economy.EconomyConstants)
local EnergyLedger        = require(script.Parent.Parent.Economy.EnergyLedger)
local RateLimiter         = require(script.Parent.Parent.Utility.RateLimiter)

local log = Logger.new("SpellCastService")

-- Domain signal for every cast the server applied for a player: (player,
-- spellName, color, tier, cost, targetName?).
local spellCastEvent = script.Parent.Events.SpellCast :: BindableEvent

-- One log budget token per caster+reason, so a looping caller cannot
-- flood the output.
local affordLogBudget = RateLimiter.new(1, 1 / SpellCastConstants.REJECTION_LOG_THROTTLE_SEC)

local CastPipeline = {}

-- Affordability failures log in both modes. Under ENFORCE (the shipped
-- setting) the line records a refused cast; in shadow mode it is the
-- only product of the check, since nothing is refused there.
local function noteUnaffordable(actorId: number, casterName: string, reason: string)
	local key = string.format("%d:afford:%s", actorId, reason)
	if not affordLogBudget:consume(key) then
		return
	end
	local verb = if EconomyConstants.ENFORCE then "rejected" else "would reject"
	log:warn(string.format("%s SpellCast from %s — %s", verb, casterName, reason))
end

-- Cast (color, tier) at `target` as the ledger account `actorId`, from
-- `character`. `color`, `tier` and `target` are untrusted and validated
-- here. `predictedBy` is the player whose client already drew the cast;
-- nil for a server-owned caster, so every client gets the cast cue.
--
-- `aimPoint` is where a server-owned caster's projectile flies instead of
-- at the target (the duel bot's aim error). Every check still runs against
-- `target`. It is ignored for other deliveries and for a player's cast,
-- and the remote must never carry it.
--
-- Returns (true) once applied. Otherwise (false, reason, quiet): `quiet`
-- means the refusal is ordinary play, or already logged, and the caller
-- should not report it.
function CastPipeline.cast(
	actorId: number,
	character: Model?,
	color: any,
	tier: any,
	target: any,
	predictedBy: Player?,
	aimPoint: Vector3?
): (boolean, string?, boolean?)
	local spec, specReason = SpellCastValidation.resolveSpec(color, tier)
	if not spec then
		return false, specReason or "invalid spell"
	end

	local caster, casterReason = SpellCastValidation.checkCaster(character)
	if not caster then
		-- A cast arriving during the respawn gap is ordinary, so this
		-- stays quiet unless the payload itself was malformed.
		return false, casterReason or "invalid caster", casterReason == "caster is dead"
	end

	-- Every check below judges the version this caster is casting.
	spec = SpellRegistry.forCaster(spec, caster)

	local casterName = if predictedBy then predictedBy.Name else caster.Name

	-- Affordability — the ledger prices a cast from blocks the server
	-- watched this caster take and words it validated them spelling, so
	-- energy never earned fails here rather than being waved through by a
	-- rate limit standing in for a price check.
	--
	-- Debited on the accepting branch and BEFORE the remaining target
	-- checks, because a client's predicted run has already drained its
	-- reservoir by the time its relay arrives. A server that only charged
	-- for casts which fully landed would drift permanently richer than the
	-- client it is trying to price.
	local affordable, ledgerReason = EnergyLedger.checkCast(actorId, spec.color, spec.cost)
	if not affordable then
		noteUnaffordable(actorId, casterName, ledgerReason or "unaffordable")
		if EconomyConstants.ENFORCE then
			return false, ledgerReason or "unaffordable", true
		end
	end
	-- Before the debit and before any effect (freeze and the other debuffs
	-- never reach the damage path's PvP gate): a player the caster may not
	-- fight is no target at all.
	if not SpellCastValidation.mayTarget(caster, target) then
		return false, SpellCastConstants.PLAYER_TARGET_REFUSAL_REASON
	end
	-- Before the debit: the caster's client makes the same test and keeps
	-- its mana, so a refusal here must cost nothing either.
	if not SpellCastValidation.checkSight(spec, caster, target) then
		return false, SkillConstants.SIGHT_REFUSAL_REASON
	end
	-- Same place, same reason: a frozen caster's client refuses this too.
	if SpellExecutor.isHeldByFreeze(spec, caster) then
		return false, SkillConstants.FROZEN_REFUSAL_REASON
	end
	EnergyLedger.debitCast(actorId, spec.color, spec.cost)

	-- Self-buffs and placement spells legitimately arrive with no target.
	-- Anything else must name a living Model, or it's a malformed fire.
	local targetModel: Model? = nil
	if target == nil then
		if SpellRegistry.needsEnemyTarget(spec) then
			return false, string.format("%s sent with no target", spec.name)
		end
		log:info(string.format("%s cast %s on self (server apply)", casterName, spec.name))
	else
		local checked, targetReason = SpellCastValidation.checkTarget(target, caster)
		if not checked then
			return false, targetReason or "invalid target"
		end

		-- Liveness last, and quiet: a target dying between the lock and
		-- this call is ordinary play, not an exploit.
		local humanoid = checked:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			return false, "target is dead", true
		end

		targetModel = checked
		log:info(string.format("%s cast %s on %s (server apply)", casterName, spec.name, checked.Name))
	end

	local deliveryTarget: (Model | Vector3)? = targetModel
	if aimPoint and targetModel and not predictedBy and spec.skill.delivery == "projectile" then
		deliveryTarget = aimPoint
	end

	SpellExecutor.cast(spec, caster, deliveryTarget, {
		mode = "authoritative",
		predictedBy = if predictedBy then predictedBy.UserId else nil,
	})

	-- Listeners take a Player, so a server-owned caster's cast is not fired.
	if predictedBy then
		spellCastEvent:Fire(
			predictedBy, spec.name, spec.color, spec.tier, spec.cost,
			if targetModel then targetModel.Name else nil
		)
	end

	return true
end

-- Drop a caster's log budget when it leaves.
function CastPipeline.forget(actorId: number)
	affordLogBudget:forgetPrefix(string.format("%d:", actorId))
end

return CastPipeline

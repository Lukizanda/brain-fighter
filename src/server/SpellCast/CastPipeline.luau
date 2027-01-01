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
local Hittables     = require(ReplicatedStorage.Shared.Skills.Hittables)
local Modes         = require(ReplicatedStorage.Shared.GameMode.Modes)

local ChargeWarningConstants = require(ReplicatedStorage.Shared.SpellCast.ChargeWarningConstants)

local ChargeState         = require(script.Parent.ChargeState)
local SpellCastConstants  = require(script.Parent.SpellCastConstants)
local SpellCastValidation = require(script.Parent.SpellCastValidation)
local EconomyConstants    = require(script.Parent.Parent.Economy.EconomyConstants)
local EnergyLedger        = require(script.Parent.Parent.Economy.EnergyLedger)
local RejectionLog        = require(script.Parent.Parent.Utility.RejectionLog)

local log = Logger.new("SpellCastService")

-- Domain signal for every cast the server applied for a player: (player,
-- spellName, color, tier, cost, targetName?).
local spellCastEvent = script.Parent.Events.SpellCast :: BindableEvent

local unaffordableLog = RejectionLog.new()

local CastPipeline = {}

-- Affordability failures log in both modes. Under ENFORCE (the shipped
-- setting) the line records a refused cast; in shadow mode it is the
-- only product of the check, since nothing is refused there.
local function noteUnaffordable(actorId: number, casterName: string, reason: string)
	if not unaffordableLog:allows(actorId, reason) then
		return
	end
	local verb = if EconomyConstants.ENFORCE then "rejected" else "would reject"
	log:warn(string.format("%s SpellCast from %s — %s", verb, casterName, reason))
end

-- Does this player's cast have to be paid for with a hold? In a duel, for
-- every spell that takes one: the rival is warned by it. A server-owned caster
-- waits its own hold.
local function needsHold(spec: SpellRegistry.Spec, caster: Model, predictedBy: Player?): boolean
	if not predictedBy or SpellRegistry.chargeTimeFor(spec.tier) <= 0 then
		return false
	end
	local arenaId = Hittables.arenaOfSource(caster)
	return arenaId ~= nil and Modes.isDuelArena(arenaId)
end

local function wasHeld(spec: SpellRegistry.Spec, caster: Model): boolean
	local held, endedAgo = ChargeState.heldFor(caster, spec.color)
	if not held or held < SpellRegistry.chargeTimeFor(spec.tier) - SpellCastConstants.HOLD_LAG_ALLOWANCE_SEC then
		return false
	end
	local warned = spec.color == ChargeWarningConstants.COLOR and spec.tier == ChargeWarningConstants.TIER
	if warned and ChargeState.paidFor(caster) < SpellCastConstants.WARNED_PAID_SEC then
		return false
	end
	return spec.placeAheadStuds ~= nil or endedAgo <= SpellCastConstants.HOLD_CARRY_SEC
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
-- A spell that needs no enemy (a self-buff, a placement) ignores a supplied
-- target: its own client never sends one, and applying it there would shield
-- or heal whoever was named. A spell its player puts down
-- (`placeAheadStuds`) or whose client finds it a place (`placeNearStuds`) takes a spot as its target, judged by PlaceSpot; with
-- none it goes where the caster stands.
--
-- Returns (true) once applied. Otherwise (false, reason, quiet, debited,
-- balance): `quiet` means the refusal is ordinary play, or already logged,
-- and the caller should not report it; `debited` means the ledger kept the
-- cost; `balance` is the ledger's amount of that colour, sent only when the
-- client's prediction has drifted from it (an unaffordable cast), so the
-- client can take the server's word instead of refunding itself further ahead.
function CastPipeline.cast(
	actorId: number,
	character: Model?,
	color: any,
	tier: any,
	target: any,
	predictedBy: Player?,
	aimPoint: Vector3?
): (boolean, string?, boolean?, boolean?, number?)
	local spec, specReason = SpellCastValidation.resolveSpec(color, tier)
	if not spec then
		return false, specReason or "invalid spell", false, false
	end

	local caster, casterReason = SpellCastValidation.checkCaster(character)
	if not caster then
		-- A cast arriving during the respawn gap is ordinary, so this
		-- stays quiet unless the payload itself was malformed.
		return false, casterReason or "invalid caster",
			casterReason == SkillConstants.DEAD_CASTER_REFUSAL_REASON, false
	end

	-- Every check below judges the version this caster is casting.
	spec = SpellRegistry.forCaster(spec, caster)

	local needsTarget = SpellRegistry.needsEnemyTarget(spec)
	local spot: any = nil
	if not needsTarget then
		if (spec.placeAheadStuds or spec.placeNearStuds) and typeof(target) == "Vector3" then
			spot = target
		end
		target = nil
	end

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
			local balance = EnergyLedger.snapshot(actorId).ceiling[spec.color] or 0
			return false, SkillConstants.UNAFFORDABLE_REFUSAL_REASON, true, false, balance
		end
	end
	-- Before the debit and before any effect (freeze and the other debuffs
	-- never reach the damage path's PvP gate): a rig in another arena, or a
	-- player the caster may not fight, is no target at all.
	local allowed, arenaReason = SpellCastValidation.mayTarget(caster, target)
	if not allowed then
		return false, arenaReason, false, false
	end
	-- Before the debit: the caster's client makes the same test and keeps
	-- its mana, so a refusal here must cost nothing either.
	if not SpellCastValidation.checkSight(spec, caster, target) then
		return false, SkillConstants.SIGHT_REFUSAL_REASON, false, false
	end
	-- Same place, same reason: a frozen caster's client refuses this too.
	if SpellExecutor.isHeldByFreeze(spec, caster) then
		return false, SkillConstants.FROZEN_REFUSAL_REASON, false, false
	end
	-- And here: a spot that went bad on the way costs nothing.
	local floor: Vector3? = nil
	if spot then
		local spotReason: string?
		floor, spotReason = SpellCastValidation.checkSpot(spec, caster, spot)
		if not floor then
			return false, spotReason or SkillConstants.NO_ROOM_REFUSAL_REASON, true, false
		end
	end
	-- Last before the debit, so a hold is used up only by a cast that is paid.
	local held = needsHold(spec, caster, predictedBy)
	if held then
		if not wasHeld(spec, caster) then
			return false, SkillConstants.HOLD_REFUSAL_REASON, false, false
		end
		ChargeState.spend(caster)
	end
	EnergyLedger.debitCast(actorId, spec.color, spec.cost)

	-- Self-buffs and placement spells legitimately arrive with no target.
	-- Anything else must name a living Model, or it's a malformed fire.
	local targetModel: Model? = nil
	if target == nil then
		if needsTarget then
			return false, SkillConstants.NO_TARGET_REFUSAL_REASON, false, true
		end
		log:info(string.format("%s cast %s on self (server apply)", casterName, spec.name))
	else
		local checked, targetReason = SpellCastValidation.checkTarget(target, caster)
		if not checked then
			return false, targetReason or "invalid target", false, true
		end

		-- Liveness last, and quiet: a target dying between the lock and
		-- this call is ordinary play, not an exploit.
		local humanoid = checked:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			return false, SkillConstants.DEAD_TARGET_REFUSAL_REASON, true, true
		end

		targetModel = checked
		log:info(string.format("%s cast %s on %s (server apply)", casterName, spec.name, checked.Name))
	end

	local deliveryTarget: (Model | Vector3)? = targetModel or floor
	if aimPoint and targetModel and not predictedBy and spec.skill.delivery == "projectile" then
		deliveryTarget = aimPoint
	end

	local result = SpellExecutor.cast(spec, caster, deliveryTarget, {
		mode = "authoritative",
		predictedBy = if predictedBy then predictedBy.UserId else nil,
	})
	-- Should not happen: every check above passed. No refund, because an
	-- earlier effect of the same spell may have landed.
	if not result.ok then
		local reason = result.reason or SkillConstants.CAST_FAILED_REFUSAL_REASON
		log:warn(string.format("%s's %s passed every check but failed — %s", casterName, spec.name, reason))
		return false, reason, true, true
	end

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
	unaffordableLog:forget(actorId)
end

return CastPipeline

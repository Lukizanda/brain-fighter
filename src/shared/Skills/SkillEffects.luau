--!strict

----------------------------------------------------------------------
-- SkillEffects
----------------------------------------------------------------------
-- Pure effect handlers for the unified skill pipeline.
-- Each handler: (spec, target, source?) → Result
--
-- Never branches on caster type. Context-specific concerns (cost,
-- mana, staff tips, cooldowns) stay in the caller (SpellExecutor or
-- BossStates). Registries receive only the EffectSpec and an opaque
-- target/source.
--
-- Damage path — there is one. Every `damage` and `heal` effect goes to
-- the DamageSink injected by HealthService (`setDamageSink`), which is
-- `applyDamage` on the server. Nothing here writes `Humanoid.Health`.
-- With no sink — the client's predicted run, or a VM without
-- HealthService — the handlers refuse rather than write, which is the
-- Phase 5.6 invariant stated in code: a predicted run has nowhere to
-- put damage.
--
-- `cause` is the skill name SkillDelivery passes through so the kill
-- feed can credit a spell kill (see wiki/systems/Health.md).
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DamageBasis    = require(ReplicatedStorage.Shared.Health.DamageBasis)
local DamageTypes    = require(ReplicatedStorage.Shared.Health.DamageTypes)
local Logger         = require(ReplicatedStorage.Shared.Core.Logger)
local SkillBuffs     = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SkillInterrupt = require(ReplicatedStorage.Shared.Skills.SkillInterrupt)
local SkillTypes     = require(ReplicatedStorage.Shared.Skills.SkillTypes)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

type EffectSpec = SkillTypes.EffectSpec

export type Result = { ok: boolean, reason: string? }

local log = Logger.new("SkillEffects")

-- The only writer of Humanoid.Health. Injected by HealthService at server
-- start; nil on the client and before injection. See DamageTypes.DamageSink.
local _sink: DamageTypes.DamageSink? = nil

-- The Model behind a caster: the source itself, or the Model holding it.
local function sourceModelFrom(source: any): Model?
	if typeof(source) ~= "Instance" then return nil end
	local inst = source :: Instance
	return (if inst:IsA("Model") then inst else inst:FindFirstAncestorOfClass("Model")) :: Model?
end

-- The Player behind a caster, when there is one. `source` is the caster
-- Model (or its Humanoid): a player character, a boss, an NPC. Only a
-- player character resolves to a Player, and that is what the sink uses
-- for the PvP gate, the hitmarker and kill credit.
local function sourcePlayerFrom(source: any): Player?
	local model = sourceModelFrom(source)
	return if model then Players:GetPlayerFromCharacter(model) else nil
end

-- Per-Humanoid freeze bookkeeping. Re-freezes extend the expiry
-- rather than overwriting the saved WalkSpeed (which would record 0).
-- `conns` holds the one-shot Died/Destroying cleanup connections; without
-- them a humanoid that dies or despawns mid-freeze leaks its entry forever
-- (the timer paths bail on the deadline check and never purge).
type FreezeState = {
	originalSpeed: number,
	restoreAt: number,
	conns: { RBXScriptConnection },
}
local _freezeState: { [Humanoid]: FreezeState } = {}

-- Boss freeze immunity: the os.clock() time before which a Boss-tagged rig
-- refuses a new freeze, stamped when its last freeze ended. Weak-keyed so a
-- despawned boss leaves nothing behind. See SkillConstants.BOSS_FREEZE_IMMUNITY_SEC.
local _freezeImmuneUntil: { [Humanoid]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Shared code cannot read BossSpawner, so a boss is recognised by the tag
-- SkillConstants mirrors from it.
local function isBossRig(h: Humanoid): boolean
	local character = h.Parent
	return character ~= nil and CollectionService:HasTag(character, SkillConstants.BOSS_TAG)
end

-- Timer callbacks fire a hair early; treat "within epsilon of the
-- deadline" as expired so an extend-then-restore race can't strand state.
local RESTORE_EPSILON_SEC = 0.01

-- Raise or drop the flag that drives the ice shards.
--
-- This handler runs on both VMs, and deliberately writes on both. The
-- server's write is the one that replicates, so every client sees a
-- frozen rig; the casting client's own write never leaves that machine
-- but paints its shards on the cast frame instead of after the round
-- trip. When the server's value lands it matches, so no second signal
-- fires. Same arrangement `_shield` uses — see [[systems/VisualEffects]].
--
-- Nothing here draws. `FreezeVfxController` owns every Instance.
local function setFrozenFlag(h: Humanoid, frozen: boolean)
	local character = h.Parent
	if not character then return end
	-- nil rather than false to clear: an attribute set to false still
	-- exists, and a rig would accumulate one dead flag per freeze it ever
	-- survived.
	character:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, if frozen then true else nil)
end

-- The speed this rig should walk at right now, published by whoever owns
-- that number (see SkillConstants.BASE_WALK_SPEED_ATTRIBUTE). Read at
-- restore time, not at cast time: a boss that changed phase while frozen
-- gets the new phase's speed back, not the one it had when it froze.
-- Players carry no such attribute, so this returns nil for them and the
-- caller falls back to the speed the freeze found.
local function baseWalkSpeedOf(h: Humanoid): number?
	local character = h.Parent
	if not character then return nil end
	local authored = character:GetAttribute(SkillConstants.BASE_WALK_SPEED_ATTRIBUTE)
	return if type(authored) == "number" then authored else nil
end

-- Single teardown path for a freeze: timer expiry passes
-- restoreSpeed=true, death/removal passes false (no point writing
-- WalkSpeed on a dead or destroyed humanoid).
local function purgeFreeze(h: Humanoid, restoreSpeed: boolean)
	local state = _freezeState[h]
	if not state then return end
	_freezeState[h] = nil
	-- Boss rigs earn a re-freeze lockout the moment a freeze ends.
	if isBossRig(h) then
		_freezeImmuneUntil[h] = os.clock() + SkillConstants.BOSS_FREEZE_IMMUNITY_SEC
	end
	for _, conn in state.conns do
		conn:Disconnect()
	end
	if restoreSpeed and h.Parent then
		h.WalkSpeed = baseWalkSpeedOf(h) or state.originalSpeed
	end
	setFrozenFlag(h, false)
	SkillInterrupt.unsilence(h)
end

-- Per-Humanoid burn bookkeeping, the `_freezeState` shape minus the parts
-- a burn has no use for: nothing is saved and restored, so an entry is
-- only a deadline plus the cleanup connections.
type BurnState = {
	expiresAt: number,
	conns: { RBXScriptConnection },
}
local _burnState: { [Humanoid]: BurnState } = {}

-- Fallback for a `burn` spec that omits durationSec. Callers are expected
-- to pass one (SpellRegistry pins Inferno's), so this only ever covers a
-- hand-built spec in a test or a console poke.
local DEFAULT_BURN_SEC = 3.0

-- Raise or drop the flag that drives the flames. Writes on both VMs for
-- the same reason `setFrozenFlag` does — see the note there.
local function setBurningFlag(h: Humanoid, burning: boolean)
	local character = h.Parent
	if not character then return end
	character:SetAttribute(SkillConstants.BURNING_ATTRIBUTE, if burning then true else nil)
end

-- Single teardown path: timer expiry, death and despawn all land here.
-- Idempotent, so overlapping Died/HealthChanged fires are harmless.
local function purgeBurn(h: Humanoid)
	local state = _burnState[h]
	if not state then return end
	_burnState[h] = nil
	for _, conn in state.conns do
		conn:Disconnect()
	end
	setBurningFlag(h, false)
end

local function resolveHumanoid(target: any): Humanoid?
	if typeof(target) ~= "Instance" then return nil end
	local inst = target :: Instance
	if inst:IsA("Humanoid") then return inst :: Humanoid end
	if inst:IsA("Model") then return (inst :: Model):FindFirstChildOfClass("Humanoid") end
	return nil
end

----------------------------------------------------------------------
-- Handlers
----------------------------------------------------------------------

local SkillEffects = {}

-- Called once by HealthService at server start. Passing nil detaches
-- (tests). Not a require: ReplicatedStorage must never reach into
-- ServerScriptService, and the client build must have no sink at all.
function SkillEffects.setDamageSink(sink: DamageTypes.DamageSink?)
	_sink = sink
end

SkillEffects.handlers = {

	damage = function(spec: EffectSpec, target: any, source: any, cause: string?): Result
		local h = resolveHumanoid(target)
		if not h then return { ok = false, reason = "damage requires Humanoid target" } end
		local sink = _sink
		if not sink then return { ok = false, reason = "no damage sink on this VM" } end
		-- Stasis-style debuffs multiply damage dealt TO this target, whatever
		-- the spec's shape, so it is folded in before the request is built.
		local amp = SkillBuffs.damageAmp(h)
		local base: number = if spec.fractionOfMaxHP
			then (spec.fractionOfMaxHP :: number) * DamageBasis.of(h)
			else (spec.amount or 0)
		-- The sink decides what happens (PvP gate, modifiers, already dead);
		-- a nil result is its refusal, not a failed effect.
		sink.process({
			sourcePlayer   = sourcePlayerFrom(source),
			targetHumanoid = h,
			baseDamage     = base * amp,
			damageType     = spec.damageType or DamageTypes.DamageType.Spell,
			hitZone        = spec.hitZone or DamageTypes.HitZone.Torso,
			timestamp      = os.clock(),
			cause          = cause,
			sourceModel    = sourceModelFrom(source),
		})
		return { ok = true }
	end,

	heal = function(spec: EffectSpec, target: any, source: any, cause: string?): Result
		-- Heals the target if present, else falls back to the source (self-heal).
		local h = resolveHumanoid(target) or resolveHumanoid(source)
		if not h then return { ok = false, reason = "heal requires a Humanoid" } end
		local sink = _sink
		if not sink then return { ok = false, reason = "no damage sink on this VM" } end
		local fraction: number = spec.fractionOfMaxHP or 0
		sink.heal({
			sourcePlayer   = sourcePlayerFrom(source),
			targetHumanoid = h,
			amount         = fraction * h.MaxHealth,
			cause          = cause,
		})
		return { ok = true }
	end,

	freeze = function(spec: EffectSpec, target: any, _source: any): Result
		local h = resolveHumanoid(target)
		if not h then return { ok = false, reason = "freeze requires Humanoid target" } end
		local duration: number = spec.durationSec or SkillConstants.DEFAULT_FREEZE_DURATION_SEC
		local now = os.clock()
		local state = _freezeState[h]
		-- Boss immunity window: a fresh freeze inside it is refused quietly.
		-- ok = true (not a failure) so the cast neither refunds nor errors and
		-- the spell's other effects still land.
		if not state then
			local immuneUntil = _freezeImmuneUntil[h]
			if immuneUntil and now < immuneUntil then
				return { ok = true }
			end
		end
		if state then
			-- Extend the freeze; reschedule cleanup only if the deadline moved
			local extended = math.max(state.restoreAt, now + duration)
			if extended > state.restoreAt then
				state.restoreAt = extended
				task.delay(extended - now, function()
					local s = _freezeState[h]
					if s and os.clock() >= s.restoreAt - RESTORE_EPSILON_SEC then
						purgeFreeze(h, true)
					end
				end)
			end
		else
			-- Fallback only — purgeFreeze prefers the live base attribute.
			state = { originalSpeed = baseWalkSpeedOf(h) or h.WalkSpeed, restoreAt = now + duration, conns = {} }
			_freezeState[h] = state
			h.WalkSpeed = 0
			-- One-shot death/removal cleanup: the timer paths above never
			-- purge a humanoid that dies or despawns mid-freeze. HealthChanged
			-- backs up Died because the Dead state transition is unreliable on
			-- partial/synthetic rigs; purgeFreeze is idempotent so overlapping
			-- fires are harmless.
			table.insert(state.conns, h.Died:Connect(function()
				purgeFreeze(h, false)
			end))
			table.insert(state.conns, h.HealthChanged:Connect(function(health: number)
				if health <= 0 then purgeFreeze(h, false) end
			end))
			table.insert(state.conns, h.Destroying:Connect(function()
				purgeFreeze(h, false)
			end))
			-- Fresh freeze interrupts the target's pending scheduled casts
			-- (e.g. remaining shots of a FireballVolley stagger) AND silences
			-- any new casts the target tries to start while frozen — without
			-- silence, the boss state machine would just kick off another
			-- FireballVolley on its next Attack tick. Already-launched
			-- projectiles are independent and keep flying. Both ops are
			-- skipped on the extend-freeze branch because the target was
			-- already silenced when the first freeze landed.
			SkillInterrupt.cancelCastsBy(target)
			SkillInterrupt.silence(target)
			setFrozenFlag(h, true)
			task.delay(duration, function()
				local s = _freezeState[h]
				if s and os.clock() >= s.restoreAt - RESTORE_EPSILON_SEC then
					purgeFreeze(h, true)
				end
			end)
		end
		return { ok = true }
	end,

	-- Sets the target alight for `durationSec`, and does nothing else.
	--
	-- No damage, no debuff, no interrupt: this is a render flag and the
	-- flames are drawn from it by `client/Vfx/InfernoVfxController`. Inferno
	-- pairs it with a `damage` entry that lands the whole payload on the
	-- same frame, so adding a tick here would silently rebalance the game's
	-- heaviest spell during what is meant to be a visual pass. See the note
	-- on `SkillConstants.BURNING_ATTRIBUTE` for why the seam exists anyway.
	--
	-- Simpler than `freeze` because there is nothing to restore. There is no
	-- saved WalkSpeed to put back and no silence to lift, so the teardown is
	-- just "clear the flag" and re-burning only has to push the deadline out.
	burn = function(spec: EffectSpec, target: any, _source: any): Result
		local h = resolveHumanoid(target)
		if not h then return { ok = false, reason = "burn requires Humanoid target" } end
		local duration: number = spec.durationSec or DEFAULT_BURN_SEC
		local now = os.clock()
		local state = _burnState[h]

		if state then
			-- Re-burn: push the deadline out if this one outlasts what is
			-- already running, and leave the flames up in the meantime.
			local extended = math.max(state.expiresAt, now + duration)
			if extended > state.expiresAt then
				state.expiresAt = extended
				task.delay(extended - now, function()
					local s = _burnState[h]
					if s and os.clock() >= s.expiresAt - RESTORE_EPSILON_SEC then
						purgeBurn(h)
					end
				end)
			end
			return { ok = true }
		end

		state = { expiresAt = now + duration, conns = {} }
		_burnState[h] = state
		setBurningFlag(h, true)

		-- Same three exits `freeze` covers: a rig that dies or despawns
		-- mid-burn never reaches the timer's deadline check, and would keep
		-- both its flag and its registry entry forever.
		table.insert(state.conns, h.Died:Connect(function()
			purgeBurn(h)
		end))
		table.insert(state.conns, h.HealthChanged:Connect(function(health: number)
			if health <= 0 then purgeBurn(h) end
		end))
		table.insert(state.conns, h.Destroying:Connect(function()
			purgeBurn(h)
		end))

		task.delay(duration, function()
			local s = _burnState[h]
			if s and os.clock() >= s.expiresAt - RESTORE_EPSILON_SEC then
				purgeBurn(h)
			end
		end)
		return { ok = true }
	end,

	knockup = function(spec: EffectSpec, target: any, _source: any): Result
		local h = resolveHumanoid(target)
		if not h then return { ok = false, reason = "knockup requires Humanoid target" } end
		local force: number = spec.force or SkillConstants.DEFAULT_KNOCKUP_FORCE
		local char = h.Parent
		local hrp = char and (char :: Model):FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hrp then return { ok = false, reason = "no HumanoidRootPart" } end
		local bp = hrp :: BasePart
		bp.AssemblyLinearVelocity = Vector3.new(
			bp.AssemblyLinearVelocity.X,
			force,
			bp.AssemblyLinearVelocity.Z
		)
		return { ok = true }
	end,

	-- Grants a flat absorb pool. Falls back to the source the same way
	-- heal does, so a self-cast Shield (target=nil) lands on the caster.
	--
	-- The pool is only authoritative where `applyDamage` runs — the
	-- server. A client-set attribute never replicates upward, so a shield
	-- that isn't relayed through SpellCastService protects nothing; see
	-- wiki/systems/SkillPipeline.md § Damage paths.
	shield = function(spec: EffectSpec, target: any, source: any): Result
		local h = resolveHumanoid(target) or resolveHumanoid(source)
		if not h then return { ok = false, reason = "shield requires a Humanoid" } end
		local amount: number = spec.amount or 0
		if amount <= 0 then return { ok = false, reason = "shield requires a positive amount" } end
		if not SkillBuffs.grantShield(h, amount) then
			return { ok = false, reason = "shield target has no character Model" }
		end
		return { ok = true }
	end,

	-- Timed stat modifier. `buffKind` names the modifier (not `kind`,
	-- which is already taken by the effect dispatch itself).
	buff = function(spec: EffectSpec, target: any, source: any): Result
		local h = resolveHumanoid(target) or resolveHumanoid(source)
		if not h then return { ok = false, reason = "buff requires a Humanoid" } end
		local buffKind = spec.buffKind
		if typeof(buffKind) ~= "string" then
			return { ok = false, reason = "buff requires a buffKind" }
		end
		local magnitude: number = spec.magnitude or 1
		if not SkillBuffs.applyBuff(h, buffKind :: string, magnitude, spec.durationSec) then
			return { ok = false, reason = "buff target not resolvable" }
		end
		return { ok = true }
	end,
}

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

-- Read-only probe: is `target` currently tracked by the freeze registry?
-- For tests/diagnostics — the 5.1 leak fix is verified by this going
-- false after a mid-freeze death or despawn.
function SkillEffects.isFrozen(target: any): boolean
	local h = resolveHumanoid(target)
	return h ~= nil and _freezeState[h] ~= nil
end

-- Same read-only probe for the burn registry. Exists for the same reason:
-- a rig that died or despawned mid-burn must leave nothing behind, and the
-- only way to assert that is to ask the registry directly.
function SkillEffects.isBurning(target: any): boolean
	local h = resolveHumanoid(target)
	return h ~= nil and _burnState[h] ~= nil
end

----------------------------------------------------------------------
-- Preconditions
----------------------------------------------------------------------
-- "Would this effect be refused?", answered without applying it.
--
-- Every reason an effect handler can return `ok = false` is knowable from
-- (spec, target, source) alone — none of them depends on the outcome of a
-- simulation. That is what lets CastAction check affordability and
-- resolvability BEFORE it drains, instead of draining, running the whole
-- thing, and refunding when it turns out the cast had nowhere to land.
--
-- These mirror the guards at the top of each handler exactly. They must
-- never be STRICTER than the handler, or a cast the game would have
-- honoured gets refused. Looser is survivable — the handler still refuses,
-- and CastAction's backstop refunds — but the pair is meant to agree, and
-- the Skills suite pins the ones that matter.
--
-- Pure. Reads only. Safe to call from a predicted run.
local function needsTargetHumanoid(reason: string)
	return function(_spec: EffectSpec, target: any, _source: any): Result
		if not resolveHumanoid(target) then return { ok = false, reason = reason } end
		return { ok = true }
	end
end

SkillEffects.preconditions = {
	damage  = needsTargetHumanoid("damage requires Humanoid target"),
	freeze  = needsTargetHumanoid("freeze requires Humanoid target"),
	burn    = needsTargetHumanoid("burn requires Humanoid target"),

	-- knockup also needs somewhere to put the velocity.
	knockup = function(_spec: EffectSpec, target: any, _source: any): Result
		local h = resolveHumanoid(target)
		if not h then return { ok = false, reason = "knockup requires Humanoid target" } end
		local char = h.Parent
		local hrp = char and (char :: Model):FindFirstChild("HumanoidRootPart")
		if not hrp or not hrp:IsA("BasePart") then return { ok = false, reason = "no HumanoidRootPart" } end
		return { ok = true }
	end,

	-- heal, shield and buff all fall back to the source, so a self-cast
	-- with target = nil is legal for them and not for the two above.
	heal = function(_spec: EffectSpec, target: any, source: any): Result
		if not (resolveHumanoid(target) or resolveHumanoid(source)) then
			return { ok = false, reason = "heal requires a Humanoid" }
		end
		return { ok = true }
	end,

	shield = function(spec: EffectSpec, target: any, source: any): Result
		local h = resolveHumanoid(target) or resolveHumanoid(source)
		if not h then return { ok = false, reason = "shield requires a Humanoid" } end
		if (spec.amount or 0) <= 0 then
			return { ok = false, reason = "shield requires a positive amount" }
		end
		-- SkillBuffs.grantShield hangs the pool off the character Model, so
		-- a Humanoid with no Model ancestor cannot hold one.
		if not h:FindFirstAncestorOfClass("Model") then
			return { ok = false, reason = "shield target has no character Model" }
		end
		return { ok = true }
	end,

	buff = function(spec: EffectSpec, target: any, source: any): Result
		if not (resolveHumanoid(target) or resolveHumanoid(source)) then
			return { ok = false, reason = "buff requires a Humanoid" }
		end
		if typeof(spec.buffKind) ~= "string" then
			return { ok = false, reason = "buff requires a buffKind" }
		end
		return { ok = true }
	end,
}

-- Pure precondition check for one effect spec. Never mutates.
function SkillEffects.canApply(spec: EffectSpec, target: any, source: any?): Result
	local check = SkillEffects.preconditions[spec.kind]
	if not check then
		return { ok = false, reason = "unknown effect kind: " .. tostring(spec.kind) }
	end
	return check(spec, target, source)
end

-- `cause` names what is applying the effect — the skill name, from
-- SkillDelivery — and rides the damage request to the kill feed. Only the
-- damage and heal handlers read it.
function SkillEffects.apply(spec: EffectSpec, target: any, source: any?, cause: string?): Result
	local handler = SkillEffects.handlers[spec.kind]
	if not handler then
		log:warn(("unknown effect kind: %s"):format(tostring(spec.kind)))
		return { ok = false, reason = "unknown effect kind: " .. tostring(spec.kind) }
	end
	return handler(spec, target, source, cause)
end

return SkillEffects

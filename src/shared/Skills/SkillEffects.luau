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

local BotDuelTags    = require(ReplicatedStorage.Shared.BotDuel.BotDuelTags)
local CharacterRefs  = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local DamageBasis    = require(ReplicatedStorage.Shared.Health.DamageBasis)
local DamageTypes    = require(ReplicatedStorage.Shared.Health.DamageTypes)
local Logger         = require(ReplicatedStorage.Shared.Core.Logger)
local Shove          = require(ReplicatedStorage.Shared.Skills.Shove)
local SkillBuffs     = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SkillInterrupt = require(ReplicatedStorage.Shared.Skills.SkillInterrupt)
local SkillTypes     = require(ReplicatedStorage.Shared.Skills.SkillTypes)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

type EffectSpec = SkillTypes.EffectSpec

-- `heldByShield` comes from a damage effect only: the target's shield took all
-- of it. SkillDelivery reads it for effects marked `stoppedByShield`.
export type Result = { ok: boolean, reason: string?, heldByShield: boolean? }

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

-- Per-Humanoid record of what is changing a rig's walk speed: a freeze, a
-- chill, a Flame Cloak's boost, or several at once. One record for them all,
-- because they share one property: `applyWalkSpeed` below is the only writer of WalkSpeed while a
-- record exists, so whichever ends first cannot restore the full speed
-- under the other.
--
-- Each deadline is nil while that status is off. Re-applying pushes the
-- deadline out and never pulls it in. `conns` holds the death/despawn
-- cleanup, without which a rig that dies mid-hold leaks its record.
type Hold = {
	originalSpeed: number,
	frozenUntil: number?,
	chilledUntil: number?,
	-- Faster and higher, until `endBoost`. Its owner keeps the time.
	boost: { speedFactor: number, originalJumpHeight: number }?,
	conns: { RBXScriptConnection },
}
local _holds: { [Humanoid]: Hold } = {}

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

-- A fighter in a duel: a player's character or the duel bot's rig. The bot
-- also carries the NPC tag, so its own tag is what tells it from an NPC.
local function isDuelist(h: Humanoid): boolean
	local character = h.Parent
	if not character then return false end
	return CollectionService:HasTag(character, BotDuelTags.RIG_TAG)
		or Players:GetPlayerFromCharacter(character) ~= nil
end

-- Timer callbacks fire a hair early; treat "within epsilon of the
-- deadline" as expired so an extend-then-restore race can't strand state.
local RESTORE_EPSILON_SEC = 0.01

-- Raise or drop a status flag on the rig. The server's write replicates, so
-- every client draws the same rig frozen (or chilled) and a late joiner
-- finds the value there. Nothing here draws: `FreezeVfxController` owns
-- every Instance.
local function setFlag(h: Humanoid, attribute: string, on: boolean)
	local character = h.Parent
	if not character then return end
	-- nil rather than false to clear: an attribute set to false still
	-- exists, and a rig would accumulate one dead flag per freeze it ever
	-- survived.
	character:SetAttribute(attribute, if on then true else nil)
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

-- The speed the rig's current statuses leave it. A freeze beats a chill.
local function applyWalkSpeed(h: Humanoid, hold: Hold)
	local base = baseWalkSpeedOf(h) or hold.originalSpeed
	if hold.boost then
		base *= hold.boost.speedFactor
	end
	if hold.frozenUntil then
		h.WalkSpeed = 0
	elseif hold.chilledUntil then
		h.WalkSpeed = base * SkillConstants.CHILL_WALK_SPEED_FACTOR
	else
		h.WalkSpeed = base
	end
end

-- End the freeze, the chill or both; every exit (timer, melt, death,
-- despawn) comes through here. `restoreSpeed` is false for a dead or
-- destroyed rig, where writing WalkSpeed is pointless. Returns whether
-- anything ended.
local function release(h: Humanoid, freeze: boolean, chill: boolean, restoreSpeed: boolean): boolean
	local hold = _holds[h]
	if not hold then return false end
	local ended = false
	if freeze and hold.frozenUntil then
		ended = true
		hold.frozenUntil = nil
		-- Boss rigs earn a re-freeze lockout the moment a freeze ends.
		if isBossRig(h) then
			_freezeImmuneUntil[h] = os.clock() + SkillConstants.BOSS_FREEZE_IMMUNITY_SEC
		end
		SkillInterrupt.unsilence(h)
		setFlag(h, SkillConstants.FROZEN_ATTRIBUTE, false)
	end
	if chill and hold.chilledUntil then
		ended = true
		hold.chilledUntil = nil
		setFlag(h, SkillConstants.CHILLED_ATTRIBUTE, false)
	end
	if restoreSpeed and h.Parent then
		applyWalkSpeed(h, hold)
	end
	if not hold.frozenUntil and not hold.chilledUntil and not hold.boost then
		_holds[h] = nil
		for _, conn in hold.conns do
			conn:Disconnect()
		end
	end
	return ended
end

-- The rig's record, made on the first status to land on it.
local function holdFor(h: Humanoid): Hold
	local existing = _holds[h]
	if existing then return existing end
	-- originalSpeed is the fallback only: applyWalkSpeed prefers the live
	-- base attribute.
	local hold: Hold = { originalSpeed = baseWalkSpeedOf(h) or h.WalkSpeed, conns = {} }
	_holds[h] = hold
	hold.conns = CharacterRefs.onGone(h, function()
		hold.boost = nil
		release(h, true, true, false)
	end)
	return hold
end

-- Re-reads the deadline when the timer fires: a re-application may have
-- pushed it out, and that one armed its own timer.
local function endFreezeAfter(h: Humanoid, seconds: number)
	task.delay(seconds, function()
		local hold = _holds[h]
		local deadline = hold and hold.frozenUntil
		if deadline and os.clock() >= deadline - RESTORE_EPSILON_SEC then
			release(h, true, false, true)
		end
	end)
end

local function endChillAfter(h: Humanoid, seconds: number)
	task.delay(seconds, function()
		local hold = _holds[h]
		local deadline = hold and hold.chilledUntil
		if deadline and os.clock() >= deadline - RESTORE_EPSILON_SEC then
			release(h, false, true, true)
		end
	end)
end

local function freezeRig(h: Humanoid, duration: number): Result
	local now = os.clock()
	local existing = _holds[h]
	local frozenUntil = existing and existing.frozenUntil
	if frozenUntil then
		-- Extend; the target is already stopped and silenced.
		if existing and now + duration > frozenUntil then
			existing.frozenUntil = now + duration
			endFreezeAfter(h, duration)
		end
		return { ok = true }
	end
	-- Boss immunity window: a fresh freeze inside it is refused quietly.
	-- ok = true (not a failure) so the cast neither refunds nor errors and
	-- the spell's other effects still land.
	local immuneUntil = _freezeImmuneUntil[h]
	if immuneUntil and now < immuneUntil then
		return { ok = true }
	end
	local hold = holdFor(h)
	hold.frozenUntil = now + duration
	applyWalkSpeed(h, hold)
	-- Fresh freeze interrupts the target's pending scheduled casts
	-- (e.g. remaining shots of a FireballVolley stagger) AND silences
	-- any new casts the target tries to start while frozen — without
	-- silence, the boss state machine would just kick off another
	-- FireballVolley on its next Attack tick. Already-launched
	-- projectiles are independent and keep flying.
	SkillInterrupt.cancelCastsBy(h)
	SkillInterrupt.silence(h)
	setFlag(h, SkillConstants.FROZEN_ATTRIBUTE, true)
	endFreezeAfter(h, duration)
	return { ok = true }
end

-- Half speed and nothing else: casting stays open.
local function chillRig(h: Humanoid, duration: number): Result
	-- The damage of the same spell may have landed first and killed the target;
	-- its cleanup has already run, so a slow now would outlive it.
	if h.Health <= 0 then return { ok = true } end
	local now = os.clock()
	local hold = holdFor(h)
	local chilledUntil = hold.chilledUntil
	if chilledUntil and chilledUntil >= now + duration then
		return { ok = true }
	end
	hold.chilledUntil = now + duration
	applyWalkSpeed(h, hold)
	setFlag(h, SkillConstants.CHILLED_ATTRIBUTE, true)
	endChillAfter(h, duration)
	return { ok = true }
end

-- Per-Humanoid burn bookkeeping, the `Hold` shape minus the parts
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
-- the same reason `setFlag` does — see the note there.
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
		local h = CharacterRefs.humanoidOf(target)
		if not h then return { ok = false, reason = "damage requires Humanoid target" } end
		local sink = _sink
		if not sink then return { ok = false, reason = "no damage sink on this VM" } end
		-- A damageAmp buff (Blizzard's frozen boss) multiplies damage dealt TO this target, whatever
		-- the spec's shape, so it is folded in before the request is built.
		local amp = SkillBuffs.damageAmp(h)
		local base: number = if spec.fractionOfMaxHP
			then (spec.fractionOfMaxHP :: number) * DamageBasis.of(h)
			else (spec.amount or 0)
		-- The sink decides what happens (PvP gate, modifiers, already dead);
		-- a nil result is its refusal, not a failed effect.
		local dealt = sink.process({
			sourcePlayer   = sourcePlayerFrom(source),
			targetHumanoid = h,
			baseDamage     = base * amp,
			damageType     = spec.damageType or DamageTypes.DamageType.Spell,
			hitZone        = spec.hitZone or DamageTypes.HitZone.Torso,
			timestamp      = os.clock(),
			cause          = cause,
			sourceModel    = sourceModelFrom(source),
		})
		return { ok = true, heldByShield = dealt ~= nil and dealt.heldByShield == true }
	end,

	heal = function(spec: EffectSpec, target: any, source: any, cause: string?): Result
		-- Heals the target if present, else falls back to the source (self-heal).
		local h = CharacterRefs.humanoidOf(target) or CharacterRefs.humanoidOf(source)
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

	-- Stops the target, cancels its pending casts and silences it.
	freeze = function(spec: EffectSpec, target: any, _source: any): Result
		local h = CharacterRefs.humanoidOf(target)
		if not h then return { ok = false, reason = "freeze requires Humanoid target" } end
		return freezeRig(h, spec.durationSec or SkillConstants.DEFAULT_FREEZE_DURATION_SEC)
	end,

	-- Slows a duelist (player character or duel bot) and freezes anything
	-- else, for the same duration. One effect rather than two filtered by
	-- target, so a spell states it once and cannot apply both.
	chill = function(spec: EffectSpec, target: any, _source: any): Result
		local h = CharacterRefs.humanoidOf(target)
		if not h then return { ok = false, reason = "chill requires Humanoid target" } end
		local duration: number = spec.durationSec or SkillConstants.DEFAULT_FREEZE_DURATION_SEC
		return if isDuelist(h) then chillRig(h, duration) else freezeRig(h, duration)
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
		local h = CharacterRefs.humanoidOf(target)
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

		local burning: BurnState = { expiresAt = now + duration, conns = {} }
		_burnState[h] = burning
		setBurningFlag(h, true)

		-- Same three exits `freeze` covers: a rig that dies or despawns
		-- mid-burn never reaches the timer's deadline check, and would keep
		-- both its flag and its registry entry forever.
		burning.conns = CharacterRefs.onGone(h, function()
			purgeBurn(h)
		end)

		task.delay(duration, function()
			local s = _burnState[h]
			if s and os.clock() >= s.expiresAt - RESTORE_EPSILON_SEC then
				purgeBurn(h)
			end
		end)
		return { ok = true }
	end,

	knockup = function(spec: EffectSpec, target: any, _source: any): Result
		local h = CharacterRefs.humanoidOf(target)
		if not h then return { ok = false, reason = "knockup requires Humanoid target" } end
		local force: number = spec.force or SkillConstants.DEFAULT_KNOCKUP_FORCE
		local bp = CharacterRefs.rootOf(h.Parent)
		if not bp then return { ok = false, reason = "no HumanoidRootPart" } end
		bp.AssemblyLinearVelocity = Vector3.new(
			bp.AssemblyLinearVelocity.X,
			force,
			bp.AssemblyLinearVelocity.Z
		)
		return { ok = true }
	end,

	-- Pushes every duel opponent within `reachStuds` of the caster that it can
	-- see `pushStuds` away from it. The target is not used: this is about who
	-- is near the source. Nobody near is still ok. See Skills/Shove.
	shove = function(spec: EffectSpec, _target: any, source: any): Result
		local model = sourceModelFrom(source)
		if not model or not CharacterRefs.rootOf(model) then
			return { ok = false, reason = "shove requires a caster with a root" }
		end
		Shove.push(model, spec.reachStuds or 0, spec.pushStuds or 0, isDuelist)
		return { ok = true }
	end,

	-- Grants a flat absorb pool, for `durationSec` if it has one. Falls back to the source the same way
	-- heal does, so a self-cast Shield (target=nil) lands on the caster.
	--
	-- The pool is only authoritative where `applyDamage` runs — the
	-- server. A client-set attribute never replicates upward, so a shield
	-- that isn't relayed through SpellCastService protects nothing; see
	-- wiki/systems/SkillPipeline.md § Damage paths.
	shield = function(spec: EffectSpec, target: any, source: any): Result
		local h = CharacterRefs.humanoidOf(target) or CharacterRefs.humanoidOf(source)
		if not h then return { ok = false, reason = "shield requires a Humanoid" } end
		local amount: number = spec.amount or 0
		if amount <= 0 then return { ok = false, reason = "shield requires a positive amount" } end
		if not SkillBuffs.grantShield(h, amount, spec.durationSec) then
			return { ok = false, reason = "shield target has no character Model" }
		end
		return { ok = true }
	end,

	-- Timed stat modifier. `buffKind` names the modifier (not `kind`,
	-- which is already taken by the effect dispatch itself).
	buff = function(spec: EffectSpec, target: any, source: any): Result
		local h = CharacterRefs.humanoidOf(target) or CharacterRefs.humanoidOf(source)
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
	local h = CharacterRefs.humanoidOf(target)
	local hold = h and _holds[h]
	return hold ~= nil and hold.frozenUntil ~= nil
end

-- Same probe for the slow. True under a freeze too, while both run.
function SkillEffects.isChilled(target: any): boolean
	local h = CharacterRefs.humanoidOf(target)
	local hold = h and _holds[h]
	return hold ~= nil and hold.chilledUntil ~= nil
end

-- Would a freeze on `target` be quietly refused right now? True only inside a
-- boss's refreeze protection; one that is still frozen can be extended.
function SkillEffects.refusesFreeze(target: any): boolean
	local h = CharacterRefs.humanoidOf(target)
	local immuneUntil = h and _freezeImmuneUntil[h]
	return immuneUntil ~= nil and os.clock() < immuneUntil and not SkillEffects.isFrozen(h)
end

-- Runs `speedFactor` times as fast and jumps `jumpHeightStuds` high until
-- `endBoost`. A slow or a freeze still takes its share. Flame Cloak only, which
-- owns when it ends; death and despawn end it here.
function SkillEffects.boost(target: any, speedFactor: number, jumpHeightStuds: number)
	local h = CharacterRefs.humanoidOf(target)
	if not h or h.Health <= 0 then return end
	local hold = holdFor(h)
	local original = if hold.boost then hold.boost.originalJumpHeight else h.JumpHeight
	hold.boost = { speedFactor = speedFactor, originalJumpHeight = original }
	h.JumpHeight = jumpHeightStuds
	applyWalkSpeed(h, hold)
end

function SkillEffects.endBoost(target: any)
	local h = CharacterRefs.humanoidOf(target)
	local hold = h and _holds[h]
	if not h or not hold or not hold.boost then return end
	h.JumpHeight = hold.boost.originalJumpHeight
	hold.boost = nil
	release(h, false, false, true)
end

-- The caster of a red spell thaws: the freeze, the chill and the damage
-- amplification that comes with a freeze all end. Returns whether there was ice to
-- melt. Authoritative runs only; `SpellExecutor.cast` is the caller.
function SkillEffects.melt(caster: any): boolean
	local h = CharacterRefs.humanoidOf(caster)
	if not h then return false end
	local hold = _holds[h]
	if not hold then return false end
	-- Before the flags drop, so a client never sees them clear without the
	-- reason. Clients compare the value, so it only has to differ each time.
	local character = h.Parent
	if character then
		character:SetAttribute(SkillConstants.MELTED_AT_ATTRIBUTE, workspace:GetServerTimeNow())
	end
	SkillBuffs.clearBuff(h, "damageAmp")
	return release(h, true, true, true)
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
		if not CharacterRefs.humanoidOf(target) then return { ok = false, reason = reason } end
		return { ok = true }
	end
end

SkillEffects.preconditions = {
	damage  = needsTargetHumanoid("damage requires Humanoid target"),
	freeze  = needsTargetHumanoid("freeze requires Humanoid target"),
	chill   = needsTargetHumanoid("chill requires Humanoid target"),
	burn    = needsTargetHumanoid("burn requires Humanoid target"),

	-- knockup also needs somewhere to put the velocity.
	knockup = function(_spec: EffectSpec, target: any, _source: any): Result
		local h = CharacterRefs.humanoidOf(target)
		if not h then return { ok = false, reason = "knockup requires Humanoid target" } end
		if not CharacterRefs.rootOf(h.Parent) then return { ok = false, reason = "no HumanoidRootPart" } end
		return { ok = true }
	end,

	-- shove needs only a caster to push away from.
	shove = function(_spec: EffectSpec, _target: any, source: any): Result
		local model = sourceModelFrom(source)
		if not model or not CharacterRefs.rootOf(model) then
			return { ok = false, reason = "shove requires a caster with a root" }
		end
		return { ok = true }
	end,

	-- heal, shield and buff all fall back to the source, so a self-cast
	-- with target = nil is legal for them and not for the two above.
	heal = function(_spec: EffectSpec, target: any, source: any): Result
		if not (CharacterRefs.humanoidOf(target) or CharacterRefs.humanoidOf(source)) then
			return { ok = false, reason = "heal requires a Humanoid" }
		end
		return { ok = true }
	end,

	shield = function(spec: EffectSpec, target: any, source: any): Result
		local h = CharacterRefs.humanoidOf(target) or CharacterRefs.humanoidOf(source)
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
		if not (CharacterRefs.humanoidOf(target) or CharacterRefs.humanoidOf(source)) then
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

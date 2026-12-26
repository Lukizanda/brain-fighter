--!strict

----------------------------------------------------------------------
-- SkillBuffs
----------------------------------------------------------------------
-- Per-Humanoid registry for the two status effects that aren't freeze:
--
--   buff   — timed stat modifiers (currently only "damageAmp", the
--            multiplier Stasis puts on a frozen target so follow-up
--            spells hit harder).
--   shield — a flat absorb pool that eats incoming damage before it
--            reaches Health.
--
-- Why the shield is an attribute and the buffs are a table:
-- `DamageModifierRegistry.shieldModifier` (shared/Health) already reads
-- and drains a `_shield` attribute off the character Model inside
-- `applyDamage.process` — the exact path boss attacks take. Storing the
-- pool anywhere else would mean reimplementing absorption on a path
-- that already has it. So ownership splits: Skills *grants* the pool,
-- Health *drains* it. Nothing else writes the attribute.
--
-- A grant may have a duration. Those are tracked here as taps, and the drain
-- sites do not know about them: what damage took is worked out from the pool
-- when a tap is granted or runs out.
--
-- Buffs have no such consumer, so they live in a plain per-Humanoid
-- table read by SkillEffects.damage at apply time.
--
-- Registry semantics are per-VM, same as SkillInterrupt: the client
-- casts player spells and the server re-applies them via
-- SpellCastService, so both VMs build their own view.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)

export type BuffKind = "damageAmp"

-- expiresAt = nil means the buff runs until purged (death/despawn).
type BuffEntry = {
	magnitude: number,
	expiresAt: number?,
}

local NO_AMP = 1.0

local _buffs: { [Humanoid]: { [string]: BuffEntry } } = {}

-- What is left of one timed grant.
type ShieldTap = { amount: number }
-- `lasting` is the part of the pool with no clock. Taps are oldest first.
type ShieldState = { lasting: number, taps: { ShieldTap } }

local _shields: { [Humanoid]: ShieldState } = {}

-- One-shot Died/HealthChanged/Destroying connections, hooked the first
-- time a humanoid gains a buff or a shield. Mirrors SkillInterrupt: the
-- happy paths (expiry, absorb-to-zero) don't cover a humanoid that dies
-- mid-effect, and an indefinite shield has no timer to fall back on.
local _cleanupConns: { [Humanoid]: { RBXScriptConnection } } = {}

local function resolveHumanoid(target: any): Humanoid?
	if typeof(target) ~= "Instance" then return nil end
	local inst = target :: Instance
	if inst:IsA("Humanoid") then return inst :: Humanoid end
	if inst:IsA("Model") then return (inst :: Model):FindFirstChildOfClass("Humanoid") end
	return nil
end

local function resolveCharacter(h: Humanoid): Model?
	return h:FindFirstAncestorOfClass("Model")
end

-- Drop every entry for `h` and disconnect its hooks. Idempotent — the
-- three cleanup signals can all fire for one death.
local function purge(h: Humanoid)
	local conns = _cleanupConns[h]
	if conns then
		_cleanupConns[h] = nil
		for _, conn in conns do
			conn:Disconnect()
		end
	end
	_buffs[h] = nil
	_shields[h] = nil
	local character = resolveCharacter(h)
	if character then
		character:SetAttribute(HealthConstants.SHIELD_ATTRIBUTE, nil)
	end
end

local function ensureCleanupHook(h: Humanoid)
	if _cleanupConns[h] then return end
	local conns: { RBXScriptConnection } = {}
	_cleanupConns[h] = conns
	table.insert(conns, h.Died:Connect(function()
		purge(h)
	end))
	-- Backs up Died, which never fires on partial/synthetic rigs.
	table.insert(conns, h.HealthChanged:Connect(function(health: number)
		if health <= 0 then purge(h) end
	end))
	table.insert(conns, h.Destroying:Connect(function()
		purge(h)
	end))
end

local SkillBuffs = {}

-- The pool projects a spherical shell around its holder, centred on
-- HumanoidRootPart. Two systems have to agree on it exactly: SkillDelivery
-- stops projectiles at its surface, and ShieldVfx draws the bubble. If they
-- disagree, shots die on empty air or pass visibly through the glass.
--
-- Fixed rather than measured off the live rig: a bounding box breathes with
-- the walk animation, and a hit volume that grows and shrinks per frame is
-- neither testable nor fair. 4.2 studs comfortably contains an R15 rig (HRP
-- sits mid-torso, ~2.8 studs below the top of the head) and matches the
-- bubble that shipped with the visual.
SkillBuffs.SHELL_RADIUS_STUDS = 4.2

-- What deflecting one projectile costs the pool.
--
-- Flat, and deliberately far below what the shot would have dealt. The
-- shell is a barrier that destroys projectiles, not a damage sponge that
-- happens to stop them: charging full damage per deflection made a 40
-- pool worth 2.6 of Brain's fireballs, which inside a 30-shot volley is
-- indistinguishable from no shield at all.
--
-- Damage that arrives any other way — GroundSlam, melee, anything that
-- reaches the body — still drains the pool at full value through
-- `DamageModifierRegistry.shieldModifier`. The asymmetry is the point:
-- deflection is cheap, absorption is not.
SkillBuffs.SHELL_BLOCK_COST = 5

-- Distance along `delta` at which the segment starting at `from` first
-- enters the shell around `center`, or nil if it never does. Returns 0
-- when the segment starts inside — a projectile already within a shell
-- is already blocked. `padding` widens the shell by the projectile's
-- half-extent so contact is surface-to-surface rather than to its centre.
--
-- Analytic rather than a shapecast because the shell has no Part behind
-- it: the bubble ShieldVfx draws is a per-client cosmetic, invisible to
-- the server that owns boss fire. It lives here, next to the radius,
-- because two systems on two VMs have to agree on the same sphere —
-- SkillDelivery for the authoritative block and CosmeticProjectile for
-- the visual one. A second copy of this maths is a desync waiting to
-- happen.
function SkillBuffs.shellEntry(from: Vector3, delta: Vector3, center: Vector3, padding: number): number?
	local length = delta.Magnitude
	if length <= 0 then return nil end
	local dir = delta / length

	local radius  = SkillBuffs.SHELL_RADIUS_STUDS + padding
	local toStart = from - center
	local proj    = toStart:Dot(dir)
	local gap     = toStart:Dot(toStart) - radius * radius
	-- Outside and travelling away.
	if gap > 0 and proj > 0 then return nil end

	local discriminant = proj * proj - gap
	if discriminant < 0 then return nil end

	local entry = -proj - math.sqrt(discriminant)
	if entry > length then return nil end
	return math.max(entry, 0)
end

----------------------------------------------------------------------
-- Buffs
----------------------------------------------------------------------

-- Apply a timed stat modifier. A second application of the same kind
-- overwrites rather than stacks — re-casting Stasis on an already-
-- amplified target refreshes the window instead of squaring the
-- multiplier.
function SkillBuffs.applyBuff(target: any, buffKind: string, magnitude: number, durationSec: number?): boolean
	local h = resolveHumanoid(target)
	if not h then return false end
	ensureCleanupHook(h)
	local entries = _buffs[h]
	if not entries then
		entries = {}
		_buffs[h] = entries
	end
	entries[buffKind] = {
		magnitude = magnitude,
		expiresAt = durationSec and (os.clock() + durationSec) or nil,
	}
	return true
end

-- End a buff early. Harmless when it is not running.
function SkillBuffs.clearBuff(target: any, buffKind: string)
	local h = resolveHumanoid(target)
	local entries = h and _buffs[h]
	if h and entries then
		entries[buffKind] = nil
		if next(entries) == nil then _buffs[h] = nil end
	end
end

-- Expiry is evaluated lazily on read rather than by a timer: an expired
-- entry on a living humanoid is harmless (it's filtered here) and bounded
-- by the number of buff kinds, while death and despawn are covered by
-- purge. That removes a whole class of timer/death races.
local function readBuff(h: Humanoid, buffKind: string): number?
	local entries = _buffs[h]
	if not entries then return nil end
	local entry = entries[buffKind]
	if not entry then return nil end
	if entry.expiresAt and os.clock() >= entry.expiresAt then
		entries[buffKind] = nil
		if next(entries) == nil then _buffs[h] = nil end
		return nil
	end
	return entry.magnitude
end

-- Multiplier applied to damage dealt TO this target. 1.0 when unbuffed.
function SkillBuffs.damageAmp(target: any): number
	local h = resolveHumanoid(target)
	if not h then return NO_AMP end
	return readBuff(h, "damageAmp") or NO_AMP
end

-- Read-only probe for tests/diagnostics.
function SkillBuffs.hasBuff(target: any, buffKind: string): boolean
	local h = resolveHumanoid(target)
	return h ~= nil and readBuff(h, buffKind) ~= nil
end

----------------------------------------------------------------------
-- Shield
----------------------------------------------------------------------

local function poolOf(character: Model): number
	local value = character:GetAttribute(HealthConstants.SHIELD_ATTRIBUTE)
	return if typeof(value) == "number" then value :: number else 0
end

-- Bring the taps in line with the pool. Damage since the last look comes off
-- the oldest tap first, so the time a shield has left is not wasted on it.
local function settleShield(state: ShieldState, pool: number)
	local spent = state.lasting - pool
	for _, tap in state.taps do
		spent += tap.amount
	end
	for _, tap in state.taps do
		local taken = math.clamp(spent, 0, tap.amount)
		tap.amount -= taken
		spent -= taken
	end
	-- Below zero when something else raised the pool: that part has no clock.
	state.lasting = math.max(0, state.lasting - spent)
end

-- One tap has run out: whatever damage left of it goes.
local function expireTap(h: Humanoid, tap: ShieldTap)
	local state = _shields[h]
	local index = state and table.find(state.taps, tap)
	local character = resolveCharacter(h)
	if not state or not index or not character then return end
	local pool = poolOf(character)
	settleShield(state, pool)
	table.remove(state.taps, index)
	if tap.amount > 0 then
		character:SetAttribute(HealthConstants.SHIELD_FADED_AT_ATTRIBUTE, workspace:GetServerTimeNow())
		character:SetAttribute(HealthConstants.SHIELD_ATTRIBUTE, pool - tap.amount)
	end
end

-- Add `amount` to the target's absorb pool. Grants add up, each lasting its
-- own `durationSec`; without one it lasts until damage drains it or the
-- holder dies (Sanctuary).
function SkillBuffs.grantShield(target: any, amount: number, durationSec: number?): boolean
	local h = resolveHumanoid(target)
	if not h then return false end
	local character = resolveCharacter(h)
	if not character then return false end
	ensureCleanupHook(h)
	local pool = poolOf(character)
	local state: ShieldState = _shields[h] or { lasting = 0, taps = {} }
	_shields[h] = state
	settleShield(state, pool)
	if durationSec then
		local tap: ShieldTap = { amount = amount }
		table.insert(state.taps, tap)
		task.delay(durationSec, expireTap, h, tap)
	else
		state.lasting += amount
	end
	character:SetAttribute(HealthConstants.SHIELD_ATTRIBUTE, pool + amount)
	return true
end

-- Drain up to `amount` from the pool; returns how much was actually
-- absorbed (0 when unshielded).
--
-- Shell deflection only. A projectile eaten at the bubble never reaches
-- an effect handler, so nothing else could charge the pool for it; this
-- is that charge. Damage that lands on the body drains the pool in
-- exactly one place, `DamageModifierRegistry.shieldModifier`, on its way
-- through `applyDamage` — and since every spell goes that way too
-- (2026-09 refactor, chunk 4), a hit is never charged twice: the shell
-- charge happens only when the shot was destroyed short of the body.
-- Nothing else writes the attribute.
function SkillBuffs.consumeShield(target: any, amount: number): number
	if amount <= 0 then return 0 end
	local h = resolveHumanoid(target)
	if not h then return 0 end
	local character = resolveCharacter(h)
	if not character then return 0 end
	local existing = character:GetAttribute(HealthConstants.SHIELD_ATTRIBUTE)
	local current = typeof(existing) == "number" and (existing :: number) or 0
	if current <= 0 then return 0 end
	local absorbed = math.min(current, amount)
	character:SetAttribute(HealthConstants.SHIELD_ATTRIBUTE, current - absorbed)
	return absorbed
end

-- Remaining absorb pool, 0 when unshielded. Read-only — the drain side
-- belongs to `consumeShield` and DamageModifierRegistry.
function SkillBuffs.getShield(target: any): number
	local h = resolveHumanoid(target)
	if not h then return 0 end
	local character = resolveCharacter(h)
	if not character then return 0 end
	local existing = character:GetAttribute(HealthConstants.SHIELD_ATTRIBUTE)
	return typeof(existing) == "number" and (existing :: number) or 0
end

-- Exposed for tests and for future respawn wiring; normal teardown runs
-- off the Died/Destroying hooks.
function SkillBuffs.purge(target: any)
	local h = resolveHumanoid(target)
	if h then purge(h) end
end

return SkillBuffs

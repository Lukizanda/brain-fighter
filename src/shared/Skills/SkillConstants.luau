--!strict

----------------------------------------------------------------------
-- SkillConstants
----------------------------------------------------------------------
-- Names shared between the systems that *write* skill state and the
-- client controllers that *render* it. They live here rather than next
-- to either side because a typo on one end fails silently: the writer
-- sets an attribute nobody watches, or the watcher waits on one nobody
-- sets, and in both cases the visual simply never appears.
----------------------------------------------------------------------

-- Set on a frozen rig's character Model while the freeze is active, and
-- cleared when it lifts. `SkillEffects.handlers.freeze` writes it;
-- `client/Vfx/FreezeVfxController` watches it and owns the ice shards.
--
-- An attribute rather than a direct call into FreezeVfx, for the same
-- reason `_shield` is one: it replicates. The status is authored on the
-- server and every client's copy of the character carries it, so the
-- shards appear for everyone without a broadcast, and a late joiner sees
-- an already-frozen boss because the value is there when they arrive.
local FROZEN_ATTRIBUTE = "_frozen"

-- Set on a duelist's character while it is slowed (Frost Nip), and cleared
-- when the slow ends. Can be up together with `_frozen`; a freeze wins, for
-- the walk speed and for what is drawn. Same writer and same watcher.
local CHILLED_ATTRIBUTE = "_chilled"

-- When the rig last melted its own ice by casting red, as a
-- `workspace:GetServerTimeNow()` stamp written just before the two flags
-- above clear. It is how a client tells ice that melted (crack, drip,
-- steam) from ice that ran out. Read as "did it change", never as a
-- deadline.
local MELTED_AT_ATTRIBUTE = "_meltedAt"

-- Casting any spell of this colour melts the caster's own ice, and it is
-- the only colour a frozen caster may cast.
local MELT_COLOR = "red"

-- The colour whose spells draw the `damage` impact effects: they are fire.
local DAMAGE_IMPACT_COLOR = "red"

-- Walk speed while chilled, as a share of the rig's base speed.
local CHILL_WALK_SPEED_FACTOR = 0.5

-- Set on a rig that is currently on fire, and cleared when the flames go
-- out. `SkillEffects.handlers.burn` writes it; `client/Vfx/InfernoVfxController`
-- watches it and owns every flame, the Highlight and the light.
--
-- Purely a render flag today: `burn` deals no damage and applies no
-- debuff, so nothing in the gameplay layer reads this. That is deliberate
-- rather than an oversight — Inferno's whole 50%-of-MaxHP payload lands in
-- its `damage` entry on the same frame, and a burn that also ticked would
-- be a balance change smuggled in behind a VFX pass. The flag exists as
-- the seam: a real fire DoT later becomes a handler that reads this
-- instead of a second status invented from scratch.
--
-- Same replication argument as `_frozen`: the server writes it on the
-- character Model, so every client draws the same burning boss without a
-- broadcast, and a late joiner sees an already-burning rig because the
-- value is simply there when they arrive.
local BURNING_ATTRIBUTE = "_burning"

-- Set on a rig while it wears a Flame Cloak (Skills/FlameCloak writes it).
-- Not BURNING_ATTRIBUTE: that one means an Inferno hit it.
local CLOAKED_ATTRIBUTE = "_cloaked"

-- The speed a rig walks at when nothing is holding it still: what its
-- spawner authored, kept current by whatever owns that number afterwards
-- (BossController rewrites it on every phase change).
--
-- It exists because `Humanoid.WalkSpeed` has two writers with different
-- lifetimes. A freeze pins WalkSpeed to 0 and has to put something back
-- when it lifts; saving the value it found is only right if nothing else
-- changed the rig's speed meanwhile. A boss that changes phase mid-freeze
-- did exactly that, and the old freeze restored the previous phase's
-- speed — permanently, since nothing writes WalkSpeed again until the
-- next phase. So the base is published on the character Model and the
-- freeze restores *that*, read at restore time rather than at cast time.
--
-- Absent on player characters, which have no spawner authoring a speed.
-- The freeze falls back to the WalkSpeed it found for those.
local BASE_WALK_SPEED_ATTRIBUTE = "BaseWalkSpeed"

-- The colour and tier of a spell currently being charged, set on the
-- caster's character Model while a colour panel is held and cleared on
-- release. `server/SpellCast/ChargeStateService` writes them from the
-- ChargeState remote; `client/Vfx/ChargeShroudController` watches them and
-- owns the shroud.
--
-- Two attributes rather than one packed string because the tier is the
-- thing that animates: a client tweening the shroud between sizes wants a
-- number it can lerp, and parsing "red:3" on every write to get one would
-- be a string operation on the hot path for no gain.
--
-- The same replication argument as `_frozen` and `_shield`, and it is the
-- whole reason the shroud is affordable: the character is server-owned, so a
-- server-written attribute lands on every client's copy of that rig with
-- no fan-out RemoteEvent on the way out. The shroud is a PvP tell — the
-- point is that your opponent can see you winding up the big one — and that
-- costs one attribute write per tier crossing, not a broadcast per frame.
--
-- CHARGE_TIER_ATTR is 0 (or absent) while nothing is charging. A tier of
-- 0 with a colour set is a legal transient: the press has registered but
-- the charge has not reached T1.
local CHARGE_COLOR_ATTR = "_chargeColor"
local CHARGE_TIER_ATTR = "_chargeTier"

-- The CollectionService tag BossSpawner puts on every boss rig. The one
-- definition: everything that recognises a boss reads this.
local BOSS_TAG = "Boss"

-- CollectionService tags whose Models carry a Humanoid and can therefore
-- be targeted by a skill. Player characters are NOT tagged — they're
-- enumerated through `Players` instead.
--
-- Shared so the set can't drift: `SkillDelivery` uses it to decide what a
-- projectile can hit, and the status-VFX controllers (`FreezeVfxController`,
-- `InfernoVfxController`) use it to decide whose status attributes to
-- watch. If those lists disagreed, the rigs in the gap would be freezable
-- and burnable but never draw shards or flames.
local DAMAGEABLE_TAGS: { string } = { "Damageable", "NPC", BOSS_TAG }

-- After a freeze on a Boss-tagged rig ENDS, that rig cannot be frozen
-- again for this long (design: wiki/design/ai-playtest.md, Fix 2). Stops
-- Frost Nip / Blizzard chaining a boss into permanent lock. Players are
-- exempt, so PvP freezes are unchanged. A refused freeze is a silent
-- no-op that still reports ok, so the rest of the spell lands.
local BOSS_FREEZE_IMMUNITY_SEC = 4

-- On every barrier slab `SkillVisuals.spawnBarrier` puts in the world.
-- `client/Vfx/BarrierCrumbleController` watches it and owns the rubble.
--
-- The interesting half is that the controller listens for the tag being
-- *removed*, which is what Destroy fires. The slab's death is the whole
-- trigger: `Debris` reclaims it on the server when its duration is up,
-- every client's replicated copy dies with it, and each one breaks its
-- own into falling chunks from the CFrame, Size and Color still readable
-- on the destroyed Part.
--
-- Same argument as the attributes above, one step further — the server
-- doesn't broadcast the collapse, it just deletes a thing that was
-- already replicated, and the collapse is what every client makes of
-- that. Nothing new crosses the wire for a wall expiring.
local BARRIER_TAG = "SkillBarrier"

-- When the barrier it sits on will be reclaimed, so each client can crack
-- the slab open in the seconds before it goes. Written by `spawnBarrier`,
-- read by `client/Vfx/BarrierCrumbleController`.
--
-- **A `workspace:GetServerTimeNow()` stamp, and it has to be.** This is a
-- deadline crossing the wire, and every per-VM clock is wrong for that:
-- `os.clock()` is time since that process started, so a client's reading
-- has no relationship to the server's, and `tick()`/`os.time()` drift
-- between machines. `GetServerTimeNow` is the one clock both VMs agree
-- on. The failure it avoids is silent and awful — the wall would crack on
-- a schedule that looked plausible on the machine you tested from and was
-- minutes off on everyone else's.
--
-- An absolute deadline rather than a remaining-seconds countdown, for the
-- same reason the status attributes are absolute: it replicates once and
-- stays correct, and a client that joins mid-life computes the right
-- amount of cracking from it instead of starting its own timer from zero.
local BARRIER_EXPIRES_AT = "_barrierExpiresAt"

----------------------------------------------------------------------
-- Delivery/effect fallback defaults
----------------------------------------------------------------------
-- `deliveryParams`/`spec` fields SkillDelivery and SkillEffects fall back
-- to when a SpellRegistry entry omits them. Named here rather than as
-- bare literals in the `params.x or <N>` fallback chains so a value
-- shared by more than one handler can't quietly drift between them.

-- projectile (SkillDelivery)
local DEFAULT_PROJECTILE_COUNT = 1
local DEFAULT_PROJECTILE_SPEED = 30
local DEFAULT_PROJECTILE_SPREAD_DEGREES = 0
local DEFAULT_PROJECTILE_LIFETIME_SEC = 3
local DEFAULT_PROJECTILE_PROXIMITY_RADIUS = 3
local DEFAULT_PROJECTILE_STAGGER_SEC = 0
local DEFAULT_PROJECTILE_TRACK_TARGET = false
local DEFAULT_PROJECTILE_IMPACT_RADIUS = 0
local DEFAULT_PROJECTILE_COLOR = Color3.fromRGB(255, 120, 0)
local DEFAULT_PROJECTILE_SIZE = 1.5

-- How much of a shot's sideways spread it also gets up and down.
local PROJECTILE_SPREAD_PITCH_FRACTION = 0.4
-- After the last shot of a cast is launched, the caster is held this long.
local PROJECTILE_FINISH_GRACE_SEC = 0.1

-- barrier (SkillDelivery's world_spawn, SkillVisuals.spawnBarrier, and the
-- Stone Wall spell)
local DEFAULT_BARRIER_LIFETIME_SEC = 6

-- aoe (SkillDelivery)
local DEFAULT_AOE_RADIUS = 12
local DEFAULT_AOE_WINDUP_SEC = 0.5
local DEFAULT_AOE_COMPLETE_SEC = 1.0

-- freeze / knockup (SkillEffects)
local DEFAULT_FREEZE_DURATION_SEC = 1.0
local DEFAULT_KNOCKUP_FORCE = 50

----------------------------------------------------------------------
-- Line of sight (LineOfSight)
----------------------------------------------------------------------

-- The refusal reason of an instant spell cast at a target out of sight,
-- carried from the server to the casting client.
local SIGHT_REFUSAL_REASON = "no_line_of_sight"
-- The refusal reason of any other colour cast while frozen. Carried to the
-- client the same way, for a cast that crossed the freeze on the wire.
local FROZEN_REFUSAL_REASON = "frozen"

-- The other reasons the server refuses a cast. Every refusal is sent to the
-- casting client as (color, tier, reason, debited); `debited` says whether the
-- ledger kept the cost, and the client refunds its prediction when it did not
-- (CastAction.settleRefusal).
local RATE_LIMIT_REFUSAL_REASON = "rate limit"
local DEAD_CASTER_REFUSAL_REASON = "caster is dead"
local UNAFFORDABLE_REFUSAL_REASON = "cannot afford"
-- An NPC, boss or dummy in another arena (TargetRules).
local ARENA_REFUSAL_REASON = "target is in another arena"
local NO_TARGET_REFUSAL_REASON = "no target"
local OUT_OF_RANGE_REFUSAL_REASON = "target out of range"
local DEAD_TARGET_REFUSAL_REASON = "target is dead"
-- The spot sent for a placed spell has no floor or no space (PlaceSpot).
local NO_ROOM_REFUSAL_REASON = "no room there"
-- SpellExecutor gave no reason of its own.
local CAST_FAILED_REFUSAL_REASON = "cast failed"
-- A duel spell released before it was held for its time (CastPipeline).
local HOLD_REFUSAL_REASON = "not held long enough"

-- Attribute, set to true on an invisible part that must block sight all the
-- same: the hidden collision box of cover whose visible art does not collide.
-- Without it LineOfSight looks through any fully transparent part.
local BLOCKS_SIGHT_ATTRIBUTE = "BlocksSight"
-- Ray origin above the root for a caster rig with no Head.
local SIGHT_EYE_OFFSET_STUDS = 1.5
-- How far out from the centre of the target's body the outer sample points
-- sit, as a share of its half size. Below 1 so a ray aims at body, not air.
local SIGHT_BODY_INSET = 0.8
-- Characters, letter blocks and invisible parts one ray may pass before it
-- counts as blocked.
local SIGHT_MAX_PASS_THROUGH = 32

return {
	SIGHT_REFUSAL_REASON   = SIGHT_REFUSAL_REASON,
	BLOCKS_SIGHT_ATTRIBUTE = BLOCKS_SIGHT_ATTRIBUTE,
	SIGHT_EYE_OFFSET_STUDS = SIGHT_EYE_OFFSET_STUDS,
	SIGHT_BODY_INSET       = SIGHT_BODY_INSET,
	SIGHT_MAX_PASS_THROUGH = SIGHT_MAX_PASS_THROUGH,
	FROZEN_REFUSAL_REASON  = FROZEN_REFUSAL_REASON,
	RATE_LIMIT_REFUSAL_REASON   = RATE_LIMIT_REFUSAL_REASON,
	DEAD_CASTER_REFUSAL_REASON  = DEAD_CASTER_REFUSAL_REASON,
	UNAFFORDABLE_REFUSAL_REASON = UNAFFORDABLE_REFUSAL_REASON,
	ARENA_REFUSAL_REASON        = ARENA_REFUSAL_REASON,
	NO_TARGET_REFUSAL_REASON    = NO_TARGET_REFUSAL_REASON,
	OUT_OF_RANGE_REFUSAL_REASON = OUT_OF_RANGE_REFUSAL_REASON,
	DEAD_TARGET_REFUSAL_REASON  = DEAD_TARGET_REFUSAL_REASON,
	NO_ROOM_REFUSAL_REASON      = NO_ROOM_REFUSAL_REASON,
	CAST_FAILED_REFUSAL_REASON  = CAST_FAILED_REFUSAL_REASON,
	HOLD_REFUSAL_REASON         = HOLD_REFUSAL_REASON,
	FROZEN_ATTRIBUTE   = FROZEN_ATTRIBUTE,
	CHILLED_ATTRIBUTE  = CHILLED_ATTRIBUTE,
	MELTED_AT_ATTRIBUTE = MELTED_AT_ATTRIBUTE,
	MELT_COLOR         = MELT_COLOR,
	DAMAGE_IMPACT_COLOR = DAMAGE_IMPACT_COLOR,
	CHILL_WALK_SPEED_FACTOR = CHILL_WALK_SPEED_FACTOR,
	BURNING_ATTRIBUTE  = BURNING_ATTRIBUTE,
	CLOAKED_ATTRIBUTE  = CLOAKED_ATTRIBUTE,
	BASE_WALK_SPEED_ATTRIBUTE = BASE_WALK_SPEED_ATTRIBUTE,
	CHARGE_COLOR_ATTR  = CHARGE_COLOR_ATTR,
	CHARGE_TIER_ATTR   = CHARGE_TIER_ATTR,
	DAMAGEABLE_TAGS    = DAMAGEABLE_TAGS,
	BOSS_TAG           = BOSS_TAG,
	BOSS_FREEZE_IMMUNITY_SEC = BOSS_FREEZE_IMMUNITY_SEC,
	BARRIER_TAG        = BARRIER_TAG,
	BARRIER_EXPIRES_AT = BARRIER_EXPIRES_AT,

	DEFAULT_PROJECTILE_COUNT           = DEFAULT_PROJECTILE_COUNT,
	DEFAULT_PROJECTILE_SPEED           = DEFAULT_PROJECTILE_SPEED,
	DEFAULT_PROJECTILE_SPREAD_DEGREES  = DEFAULT_PROJECTILE_SPREAD_DEGREES,
	DEFAULT_PROJECTILE_LIFETIME_SEC    = DEFAULT_PROJECTILE_LIFETIME_SEC,
	DEFAULT_PROJECTILE_PROXIMITY_RADIUS = DEFAULT_PROJECTILE_PROXIMITY_RADIUS,
	DEFAULT_PROJECTILE_STAGGER_SEC     = DEFAULT_PROJECTILE_STAGGER_SEC,
	DEFAULT_PROJECTILE_TRACK_TARGET    = DEFAULT_PROJECTILE_TRACK_TARGET,
	DEFAULT_PROJECTILE_IMPACT_RADIUS   = DEFAULT_PROJECTILE_IMPACT_RADIUS,
	DEFAULT_PROJECTILE_COLOR           = DEFAULT_PROJECTILE_COLOR,
	DEFAULT_PROJECTILE_SIZE            = DEFAULT_PROJECTILE_SIZE,

	PROJECTILE_SPREAD_PITCH_FRACTION   = PROJECTILE_SPREAD_PITCH_FRACTION,
	PROJECTILE_FINISH_GRACE_SEC        = PROJECTILE_FINISH_GRACE_SEC,

	DEFAULT_BARRIER_LIFETIME_SEC = DEFAULT_BARRIER_LIFETIME_SEC,

	DEFAULT_AOE_RADIUS      = DEFAULT_AOE_RADIUS,
	DEFAULT_AOE_WINDUP_SEC  = DEFAULT_AOE_WINDUP_SEC,
	DEFAULT_AOE_COMPLETE_SEC = DEFAULT_AOE_COMPLETE_SEC,

	DEFAULT_FREEZE_DURATION_SEC = DEFAULT_FREEZE_DURATION_SEC,
	DEFAULT_KNOCKUP_FORCE       = DEFAULT_KNOCKUP_FORCE,
}

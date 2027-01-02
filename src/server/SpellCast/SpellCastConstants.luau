--!strict

----------------------------------------------------------------------
-- SpellCastConstants
----------------------------------------------------------------------
-- Server-side trust thresholds for the SpellCastServer remote
-- (Phase 5.4).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BlockTapConfig = require(ReplicatedStorage.Shared.BlockShoot.BlockTapConfig)
local ChargeWarningConstants = require(ReplicatedStorage.Shared.SpellCast.ChargeWarningConstants)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)

local SpellCastConstants = {}

-- The range the client's auto-targeter (SpellMenuGui) will lock within,
-- read from SpellRegistry so both sides share one number instead of two
-- independently-declared 150s.
local CLIENT_AUTO_TARGET_RANGE_STUDS = SpellRegistry.AUTO_TARGET_RANGE_STUDS

-- Both caster and target keep moving during the client→server hop, so
-- a target locked at exactly the client's limit can be measurably
-- further away by the time the server reads it. 50 studs covers a
-- round trip at full sprint without meaningfully widening the bound.
local TARGET_DRIFT_ALLOWANCE_STUDS = 50

SpellCastConstants.MAX_TARGET_DISTANCE_STUDS =
	CLIENT_AUTO_TARGET_RANGE_STUDS + TARGET_DRIFT_ALLOWANCE_STUDS

-- The same drift for a placed spell's spot, which is far nearer: half a second
-- at a run.
SpellCastConstants.SPOT_REACH_SLACK_STUDS = 8

-- The duel hold check (CastPipeline). The server times a charge from when its
-- `start` arrived to when the cast did, so jitter between the two makes an
-- honest hold look short: this much short is still accepted.
SpellCastConstants.HOLD_LAG_ALLOWANCE_SEC = 0.4
-- The spell a rival is warned of must also be held this long with the mana for
-- it. The spell menu climbs to a tier mana has just opened from the one below.
SpellCastConstants.WARNED_PAID_SEC = SpellRegistry.chargeTimeFor(ChargeWarningConstants.TIER)
	- SpellRegistry.chargeTimeFor(ChargeWarningConstants.TIER - 1)
	- SpellCastConstants.HOLD_LAG_ALLOWANCE_SEC
-- The charge's `end` and the cast travel on different remotes, so a finished
-- hold still pays for a cast that arrives this soon after it. A spell its
-- player puts down is cast by a later tap, and its hold has no time limit.
SpellCastConstants.HOLD_CARRY_SEC = 1

-- Refusal reason for a cast at a player the caster may not fight (see
-- `SpellCastValidation.mayTarget`). The caster's own picker never offers such
-- a target. The other refusal reasons are in SkillConstants.
SpellCastConstants.PLAYER_TARGET_REFUSAL_REASON = "no target: player outside the caster's PvP arena"
-- The same for a turret plant: the caster's own, or any outside a duel.
SpellCastConstants.PLANT_TARGET_REFUSAL_REASON = "no target: not a rival's plant"

-- Flood guard, NOT the affordability check: CastPipeline prices every cast
-- against EnergyLedger (`EconomyConstants.ENFORCE`). The floor is derived from what
-- the economy physically permits: energy only enters a reservoir by
-- memorizing a word, every letter in that word costs one popped block,
-- and the input gates pops at COOLDOWN. One block per cast is the most
-- generous possible reading (a one-letter dictionary word carrying a
-- high-value tile), so this can never reject real play while still
-- stopping a remote loop dead.
local MIN_BLOCKS_PER_CAST = 1

SpellCastConstants.CAST_BURST_CAPACITY = 3
SpellCastConstants.CAST_REFILL_PER_SEC = 1 / (MIN_BLOCKS_PER_CAST * BlockTapConfig.COOLDOWN)

-- ChargeState flood guard (Phase 5.8, hold-to-charge).
--
-- Derived from the cast budget above rather than picked: one held cast
-- sends at most one `start`, one `tier` per crossing (three while T4 is
-- parked) and one `end`. Six events per cast, and casts
-- are already capped at CAST_REFILL_PER_SEC, so this is that ceiling
-- times the per-cast event count and nothing more.
--
-- The consequence of a drop is cosmetic — a shroud that misses a tier step
-- or lingers a moment — which is why the budget is generous rather than
-- tight. This remote writes two attributes and touches no gameplay state;
-- there is nothing here worth being stingy about.
local CHARGE_EVENTS_PER_CAST = 6

SpellCastConstants.CHARGE_BURST_CAPACITY = CHARGE_EVENTS_PER_CAST * 2
SpellCastConstants.CHARGE_REFILL_PER_SEC =
	SpellCastConstants.CAST_REFILL_PER_SEC * CHARGE_EVENTS_PER_CAST

return SpellCastConstants

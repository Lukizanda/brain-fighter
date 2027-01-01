--!strict

----------------------------------------------------------------------
-- SpellRegistry
----------------------------------------------------------------------
-- Pure-Luau config layer for the spell roster (R/G/B × T1/T2/T3; T4
-- is parked — see MAX_ENABLED_TIER).
-- Source of truth for spell name, color, tier, cost, targeting mode,
-- and the SkillSpec that SkillDelivery/SkillEffects interpret.
--
-- The roster and tier thresholds are pinned to
-- wiki/design/gameplay-loop.md § "Spell roster (prototype)" and
-- § "Spell tier thresholds". If those numbers move in the design doc,
-- this module is what changes — every other system reads through
-- getSpell/listAffordableSpells.
--
-- The skill table is pure data — delivery kind, per-kind params, and
-- onImpact effects. No behavior lives here; SpellExecutor delegates
-- to SkillDelivery which delegates to SkillEffects.
--
-- A spell may also carry a `duelSkill`: what it does when cast in a duel
-- (wiki/design/pvp-spells.md). `forCaster` is the only thing that chooses
-- between the two; everyone else reads `skill` off the Spec it returns.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Players = game:GetService("Players")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillTypes = require(ReplicatedStorage.Shared.Skills.SkillTypes)
local Colors = require(ReplicatedStorage.Shared.Core.Colors)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

local L = Locale.line

local log = Logger.new("SpellRegistry")

local SpellRegistry = {}

export type Color = Colors.SpellColor
export type TargetingMode = "auto" | "placement"

export type Spec = {
	-- The key code looks a spell up by. Players are shown `displayName`.
	name: string,
	displayName: Locale.Line,
	color: Color,
	tier: number,
	cost: number,
	targetingMode: TargetingMode,
	-- True for spells that resolve on the caster (Mend, Shield, Pootunia, Flame
	-- Cloak).
	-- The cast UI used to infer this from color — "green means self" — which
	-- broke the moment a self-buff shipped in another school (blue Shield),
	-- since blue spells demand an enemy in range and pass that enemy as the
	-- target. Read it through needsEnemyTarget rather than branching on
	-- color anywhere.
	selfTarget: boolean?,
	-- Set for a spell its player puts down: how far ahead of them it goes.
	-- The cast then carries a spot (client/SpellPlacing), and without one it
	-- goes where the caster stands.
	placeAheadStuds: number?,
	-- Set for a spell that finds its own clear spot about this far from its
	-- caster (PlaceSpot.pick). Their client picks it and the cast carries it;
	-- without one it goes where the caster stands.
	placeNearStuds: number?,
	skill: SkillTypes.SkillSpec,
	-- What the spell does when its caster is in a duel; nil when it does the
	-- same everywhere. Read it through `forCaster`.
	duelSkill: SkillTypes.SkillSpec?,
}

-- Pinned from gameplay-loop.md § Spell tier thresholds.
-- Cast cost equals the threshold (drain == threshold by design).
local TIER_COSTS: { number } = { 5, 10, 20, 40 }

-- Highest tier the roster currently ships.
--
-- T4 is parked (2026-09-23). Volley, the only spell that ever reached it,
-- was authored as a projectile proof-of-concept rather than designed, and
-- no school has a fourth tier worth casting yet — so the ladder stops at
-- T3 until one exists. The spec literal stays in SPELLS below and the
-- 40-mana rung stays in TIER_COSTS (the Studio mana-fill cheat keys off
-- it); this constant is the single thing that takes the tier out of play,
-- because everything downstream reads tierCount/NUM_TIERS rather than
-- counting the cost table. Set it back to #TIER_COSTS to re-enable.
local MAX_ENABLED_TIER = 3
local NUM_TIERS = MAX_ENABLED_TIER

-- Max range for auto-targeting. Spells won't lock onto anything farther
-- than this. Shared by the client targeter (SpellMenuGui) and the
-- server's trust check (SpellCastConstants.MAX_TARGET_DISTANCE_STUDS,
-- which adds its own drift allowance on top) so the two can't drift
-- apart the way they used to as two independently-declared 150s.
local AUTO_TARGET_RANGE_STUDS = 150

-- How fast a held cast charges, in mana-equivalent per second.
--
-- Hold-to-charge (wiki/systems/ChargeCast.md) does not get its own timing
-- table. Mana *flows* into the charge at a constant rate and the tier
-- thresholds are the costs directly above, so `chargeTimeFor` is a
-- division rather than a second set of numbers to keep in sync with the
-- first. At 5/sec that is T1 = 0s (a tap), T2 = 1s and T3 = 3s — the top
-- of the ladder is a commitment for free, because it costs 4× a Firebolt
-- and therefore takes 4× the mana to pour in. (T4, were it live, would be
-- a 7 s hold on the same arithmetic.)
--
-- This is the single tuning lever for how a hold *feels*. Moving it moves
-- every tier's timing together, which is the point: the ratios between
-- tiers are the cost table's business, not this constant's.
local MANA_FLOW_PER_SEC = 5

-- Firebolt (T1) tuning. The parked Volley (T4) has its own params block in
-- its spec literal below.
local FIREBOLT_SPEED = 80
local FIREBOLT_LIFETIME_SEC = 1.5
local FIREBOLT_PROXIMITY_RADIUS = 3
local FIREBOLT_SIZE = 0.5
local FIREBOLT_DAMAGE_FRAC = 0.07
local FIREBOLT_COLOR = Color3.fromRGB(255, 140, 40)

-- Flame Cloak (user, 2027-01-01, wiki/design/flame-cloak.md): its caster runs
-- at double speed and jumps higher (12 studs, normally 7.2), and hurts the boss
-- by running through it, up to twice a cast.
local FLAME_CLOAK_DURATION_SEC = 5
local FLAME_CLOAK_SPEED_FACTOR = 2
local FLAME_CLOAK_JUMP_STUDS = 12
local FLAME_CLOAK_PASSES = 2
local FLAME_CLOAK_DAMAGE_FRAC = 0.10
-- In a duel it is one ram, and shorter: a chase has to end.
local FLAME_CLOAK_DUEL_DURATION_SEC = 3
local FLAME_CLOAK_DUEL_PASSES = 1

-- Inferno (T3) tuning. The damage fraction is the spell's entire payload
-- and lands on the cast frame; the burn that follows is cosmetic — see
-- SkillConstants.BURNING_ATTRIBUTE. Three seconds was picked to outlast
-- the impact eruption (impact_damage_t3, ~1.8 s) so the flames are still
-- going when the blast clears, without lingering long enough to read as a
-- damage-over-time the spell does not have.
local INFERNO_DAMAGE_FRAC = 0.32
local INFERNO_BURN_SEC = 3.0

-- Damage in a duel, as a share of the duelist's 100 health. Inferno is held
-- to half so that saving for it is not the best plan: it cannot be dodged.
local FIREBOLT_DUEL_DAMAGE_FRAC = 0.175
local FLAME_CLOAK_DUEL_DAMAGE_FRAC = 0.40
local INFERNO_DUEL_DAMAGE_FRAC = 0.50
local FROST_NIP_DUEL_DAMAGE_FRAC = 0.25

-- Defensive tuning. Shield is the reaction spell (user, 2026-12-26,
-- wiki/design/pvp-spells.md): one tap absorbs one Ground Slam (25) and lasts
-- a few seconds. Taps add up, each with its own clock, so a player who sees
-- a big spell coming can stack two, but nobody can store shields up for later.
local SHIELD_TAP_ABSORB = 25
local SHIELD_TAP_SEC = 4
-- In a duel every tap also pushes opponents near the caster away (user,
-- wiki/design/pvp-spells.md § The blue swap).
local SHIELD_SHOVE_REACH_STUDS = 15
local SHIELD_SHOVE_PUSH_STUDS = 20
local MEND_HEAL_FRAC = 0.15

-- Pootunia (user, 2026-12-31, wiki/design/pvp-spells.md § Pootunia): a plant
-- beside the caster that lobs bombs at their opponent and heals those
-- beside it, 3 health a second for each player, so about 50 over its life.
local POOTUNIA_DURATION_SEC = 16
local POOTUNIA_HEAL_RADIUS_STUDS = 8
-- Inside the heal, so its caster is healed without having to walk to it, and
-- clear of them by more than its own width.
local POOTUNIA_PLACE_NEAR_STUDS = 7
local POOTUNIA_HEAL_TICK_SEC = 0.5
local POOTUNIA_HEAL_PER_SEC_FRAC = 0.03
-- In a duel the rival can destroy it. Hits take their duel share of a
-- duelist's 100 from this, so one Firebolt (17.5) leaves it standing and two,
-- or one of any 10-mana attack, do not.
local POOTUNIA_HEALTH = 25
-- Four big bombs, at 2, 6, 10 and 14 s. Each lands where its target stood when
-- it was fired, over cover and all, so moving is the answer to it.
local POOTUNIA_FIRST_BOMB_SEC = 2
local POOTUNIA_BOMB_EVERY_SEC = 4
local POOTUNIA_BOMB_FLIGHT_SEC = 1.8
local POOTUNIA_BOMB_RADIUS_STUDS = 7
-- It leaves a stink cloud over the whole circle, which hurts whoever is in it
-- once a second: a spot they lose for a while, more than a hit.
local POOTUNIA_CLOUD_SEC = 4
local POOTUNIA_CLOUD_TICK_SEC = 1
-- Shares of health, for the blast and for each beat of its cloud. Together a
-- boss that stands in it all loses 4.1%, a duelist 22.
local POOTUNIA_BOMB_DAMAGE_FRAC = 0.025
local POOTUNIA_CLOUD_DAMAGE_FRAC = 0.004
local POOTUNIA_BOMB_DUEL_DAMAGE_FRAC = 0.10
local POOTUNIA_CLOUD_DUEL_DAMAGE_FRAC = 0.03

local STONE_WALL_DURATION_SEC = SkillConstants.DEFAULT_BARRIER_LIFETIME_SEC
local STONE_WALL_SIZE = Vector3.new(16, 10, 2)
-- Near enough to hide behind, far enough not to rise under its caster.
local STONE_WALL_PLACE_STUDS = 12
local STONE_WALL_COLOR = Color3.fromRGB(120, 118, 110)

-- Stone Wall in a duel: the Charging Wall (user, 2026-12-26,
-- wiki/design/pvp-spells.md). A wall a thinking rival could wait out or walk
-- around now slams at them. 25 is under Flame Cloak's 40 for the same mana,
-- because the caster also gets the cover.
local CHARGING_WALL_DAMAGE_FRAC = 0.25
local CHARGING_WALL_PLACE_STUDS = STONE_WALL_PLACE_STUDS
-- From the cast to the shake, its rise (about 0.7 s) included.
local CHARGING_WALL_STAND_SEC = 2
-- The warning. Its direction is locked throughout, so moving aside works.
local CHARGING_WALL_SHAKE_SEC = 0.6
local CHARGING_WALL_SPEED = 40
local CHARGING_WALL_TRAVEL_STUDS = 70
-- In BreakableWallConstants.SPELL_WALL_DAMAGE points: two Firebolts.
local CHARGING_WALL_HEALTH = 2

-- Frost Nip slows a duelist and freezes a boss or NPC, for this long either
-- way (SkillEffects `chill`).
local FROST_NIP_CHILL_SEC = 3
local FROST_NIP_DAMAGE_FRAC = 0.10

-- Blizzard (user, 2026-12-30, wiki/design/pvp-spells.md § Blizzard): a storm
-- that stays where the target stood. In a duel it drives a hiding rival out;
-- a boss that stays in it freezes. The ring shows for WARN before it acts.
local BLIZZARD_RADIUS_STUDS = 10
local BLIZZARD_WARN_SEC = 0.6
local BLIZZARD_DURATION_SEC = 4
-- In a duel: 8 damage a second, and a slow that outlasts the stay by this.
local BLIZZARD_TICK_SEC = 0.5
local BLIZZARD_DUEL_DAMAGE_PER_SEC_FRAC = 0.08
local BLIZZARD_SLOW_AFTER_SEC = 1
-- On a boss or NPC: inside for DWELL, then frozen once, and weak while frozen.
-- The amp is a `buff` of its own, so a later spell can weaken without freezing.
local BLIZZARD_DWELL_SEC = 1
local BLIZZARD_FREEZE_SEC = 5
local BLIZZARD_DAMAGE_AMP = 1.5

-- Per-color, tier-indexed spell table. Pinned to gameplay-loop.md
-- § Spell roster (prototype).
-- skill is pure SkillSpec data — SpellExecutor owns dispatch.
local SPELLS: { [Color]: { Spec } } = {
	red = ({
		{
			name = "Firebolt",
			displayName = L("spell.firebolt", "Firebolt"),
			color = "red",
			tier = 1,
			cost = TIER_COSTS[1],
			targetingMode = "auto",
			skill = {
				name = "Firebolt",
				delivery = "projectile",
				deliveryParams = {
					count = 1,
					speed = FIREBOLT_SPEED,
					spreadDegrees = 0,
					lifetimeSec = FIREBOLT_LIFETIME_SEC,
					proximityRadius = FIREBOLT_PROXIMITY_RADIUS,
					size = FIREBOLT_SIZE,
					color = FIREBOLT_COLOR,
					staggerSec = 0,
					trackTarget = true,
					cosmeticEffectId = "projectile_red_t1",
					impactEffectId = "impact_damage",
				},
				onImpact = { { kind = "damage", fractionOfMaxHP = FIREBOLT_DAMAGE_FRAC } },
			},
		},
		{
			name = "Flame Cloak",
			displayName = L("spell.flame_cloak", "Flame Cloak"),
			color = "red",
			tier = 2,
			cost = TIER_COSTS[2],
			targetingMode = "auto",
			selfTarget = true,
			skill = {
				name = "Flame Cloak",
				delivery = "cloak",
				deliveryParams = {
					durationSec = FLAME_CLOAK_DURATION_SEC,
					speedFactor = FLAME_CLOAK_SPEED_FACTOR,
					jumpHeightStuds = FLAME_CLOAK_JUMP_STUDS,
					maxPasses = FLAME_CLOAK_PASSES,
				},
				-- One pass through a body.
				onImpact = { { kind = "damage", fractionOfMaxHP = FLAME_CLOAK_DAMAGE_FRAC } },
			},
		},
		{
			name = "Inferno",
			displayName = L("spell.inferno", "Inferno"),
			color = "red",
			tier = 3,
			cost = TIER_COSTS[3],
			targetingMode = "auto",
			skill = {
				name = "Inferno",
				delivery = "instant",
				deliveryParams = {},
				-- Order matters only for readability; both land on the same
				-- frame. `burn` is the render flag that keeps the target
				-- alight after the eruption — it deals nothing.
				onImpact = {
					{ kind = "damage", fractionOfMaxHP = INFERNO_DAMAGE_FRAC },
					{ kind = "burn", durationSec = INFERNO_BURN_SEC },
				},
			},
		},
		{
			name = "Volley",
			displayName = L("spell.volley", "Volley"),
			color = "red",
			tier = 4,
			cost = TIER_COSTS[4],
			targetingMode = "auto",
			skill = {
				name = "FireballVolley",
				delivery = "projectile",
				deliveryParams = {
					count = 3,
					speed = 50,
					spreadDegrees = 12,
					lifetimeSec = 3,
					proximityRadius = 3,
					size = 0.6,
					color = Color3.fromRGB(255, 80, 0),
					staggerSec = 0.12,
					cosmeticEffectId = "projectile_red_t4",
				},
				onImpact = { { kind = "damage", amount = 12 } },
			},
		},
	} :: { Spec }),
	green = ({
		{
			name = "Mend",
			displayName = L("spell.mend", "Mend"),
			color = "green",
			tier = 1,
			cost = TIER_COSTS[1],
			targetingMode = "auto",
			selfTarget = true,
			skill = {
				name = "Mend",
				delivery = "instant",
				deliveryParams = {},
				onImpact = { { kind = "heal", fractionOfMaxHP = MEND_HEAL_FRAC } },
			},
		},
		{
			name = "Stone Wall",
			displayName = L("spell.stone_wall", "Stone Wall"),
			color = "green",
			tier = 2,
			cost = TIER_COSTS[2],
			targetingMode = "placement",
			placeAheadStuds = STONE_WALL_PLACE_STUDS,
			skill = {
				name = "Stone Wall",
				delivery = "world_spawn",
				deliveryParams = {
					durationSec = STONE_WALL_DURATION_SEC,
					size = STONE_WALL_SIZE,
					color = STONE_WALL_COLOR,
					-- Attaches to the barrier itself. The usual impact-VFX
					-- route resolves from onImpact effect kinds, which this
					-- spell has none of.
					cosmeticEffectId = "impact_wall",
				},
				-- The barrier Part IS the effect; nothing to apply on impact.
				onImpact = {},
			},
		},
		{
			name = "Pootunia",
			displayName = L("spell.pootunia", "Pootunia"),
			color = "green",
			tier = 3,
			cost = TIER_COSTS[3],
			targetingMode = "auto",
			selfTarget = true,
			placeNearStuds = POOTUNIA_PLACE_NEAR_STUDS,
			skill = {
				name = "Pootunia",
				delivery = "plant",
				deliveryParams = {
					durationSec = POOTUNIA_DURATION_SEC,
					health = POOTUNIA_HEALTH,
					healRadiusStuds = POOTUNIA_HEAL_RADIUS_STUDS,
					healTickSec = POOTUNIA_HEAL_TICK_SEC,
					firstBombSec = POOTUNIA_FIRST_BOMB_SEC,
					bombEverySec = POOTUNIA_BOMB_EVERY_SEC,
					bombFlightSec = POOTUNIA_BOMB_FLIGHT_SEC,
					bombRadiusStuds = POOTUNIA_BOMB_RADIUS_STUDS,
					bombImpact = { { kind = "damage", fractionOfMaxHP = POOTUNIA_BOMB_DAMAGE_FRAC } },
					cloudSec = POOTUNIA_CLOUD_SEC,
					cloudTickSec = POOTUNIA_CLOUD_TICK_SEC,
					cloudImpact = { { kind = "damage", fractionOfMaxHP = POOTUNIA_CLOUD_DAMAGE_FRAC } },
				},
				-- One heal tick.
				onImpact = { { kind = "heal", fractionOfMaxHP = POOTUNIA_HEAL_PER_SEC_FRAC * POOTUNIA_HEAL_TICK_SEC } },
			},
		},
	} :: { Spec }),
	blue = ({
		{
			name = "Shield",
			displayName = L("spell.shield", "Shield"),
			color = "blue",
			tier = 1,
			cost = TIER_COSTS[1],
			targetingMode = "auto",
			selfTarget = true,
			skill = {
				name = "Shield",
				delivery = "instant",
				deliveryParams = {},
				onImpact = { { kind = "shield", amount = SHIELD_TAP_ABSORB, durationSec = SHIELD_TAP_SEC } },
			},
		},
		{
			name = "Frost Nip",
			displayName = L("spell.frost_nip", "Frost Nip"),
			color = "blue",
			tier = 2,
			cost = TIER_COSTS[2],
			targetingMode = "auto",
			skill = {
				name = "Frost Nip",
				delivery = "instant",
				deliveryParams = {},
				onImpact = { { kind = "chill", durationSec = FROST_NIP_CHILL_SEC }, { kind = "damage", fractionOfMaxHP = FROST_NIP_DAMAGE_FRAC } },
			},
		},
		{
			name = "Blizzard",
			displayName = L("spell.blizzard", "Blizzard"),
			color = "blue",
			tier = 3,
			cost = TIER_COSTS[3],
			targetingMode = "auto",
			skill = {
				name = "Blizzard",
				delivery = "storm",
				deliveryParams = {
					radiusStuds = BLIZZARD_RADIUS_STUDS,
					warnSec = BLIZZARD_WARN_SEC,
					durationSec = BLIZZARD_DURATION_SEC,
					dwellSec = BLIZZARD_DWELL_SEC,
				},
				onImpact = {
					{ kind = "freeze", durationSec = BLIZZARD_FREEZE_SEC },
					{
						kind = "buff",
						buffKind = "damageAmp",
						magnitude = BLIZZARD_DAMAGE_AMP,
						durationSec = BLIZZARD_FREEZE_SEC,
					},
				},
			},
		},
	} :: { Spec }),
}

-- `skill` with its damage changed and everything else shared.
local function withDamage(skill: SkillTypes.SkillSpec, fractionOfMaxHP: number): SkillTypes.SkillSpec
	local variant = table.clone(skill)
	variant.onImpact = table.clone(skill.onImpact)
	for index, effect in variant.onImpact do
		if effect.kind == "damage" then
			local changed: SkillTypes.EffectSpec = table.clone(effect)
			changed.fractionOfMaxHP = fractionOfMaxHP
			variant.onImpact[index] = changed
		end
	end
	return variant
end

-- `skill`, a shot, spending its real damage on a shield it meets instead of
-- the flat cost a boss's volley pays (SkillDelivery `shellTakesDamage`).
local function wearingShields(skill: SkillTypes.SkillSpec): SkillTypes.SkillSpec
	local variant = table.clone(skill)
	variant.deliveryParams = table.clone(skill.deliveryParams)
	variant.deliveryParams.shellTakesDamage = true
	return variant
end

-- `skill` with its `kind` effect stopped by a shield that takes all of the
-- skill's damage (EffectSpec `stoppedByShield`).
local function shieldStops(skill: SkillTypes.SkillSpec, kind: string): SkillTypes.SkillSpec
	local variant = table.clone(skill)
	variant.onImpact = table.clone(skill.onImpact)
	for index, effect in variant.onImpact do
		if effect.kind == kind then
			local changed: SkillTypes.EffectSpec = table.clone(effect)
			changed.stoppedByShield = true
			variant.onImpact[index] = changed
		end
	end
	return variant
end

-- The duel versions. A spell not listed here is the same in a duel.
do
	local green = SPELLS.green
	local stoneWall, pootunia = green[2], green[3]
	stoneWall.duelSkill = {
		name = stoneWall.skill.name,
		delivery = "charging_wall",
		deliveryParams = {
			size = STONE_WALL_SIZE,
			color = STONE_WALL_COLOR,
			cosmeticEffectId = stoneWall.skill.deliveryParams.cosmeticEffectId,
			placeDistanceStuds = CHARGING_WALL_PLACE_STUDS,
			rivalRangeStuds = AUTO_TARGET_RANGE_STUDS,
			standSec = CHARGING_WALL_STAND_SEC,
			shakeSec = CHARGING_WALL_SHAKE_SEC,
			speed = CHARGING_WALL_SPEED,
			maxTravelStuds = CHARGING_WALL_TRAVEL_STUDS,
			health = CHARGING_WALL_HEALTH,
		},
		onImpact = { { kind = "damage", fractionOfMaxHP = CHARGING_WALL_DAMAGE_FRAC } },
	}
	local duelPlant = table.clone(pootunia.skill)
	duelPlant.deliveryParams = table.clone(pootunia.skill.deliveryParams)
	duelPlant.deliveryParams.bombImpact = { { kind = "damage", fractionOfMaxHP = POOTUNIA_BOMB_DUEL_DAMAGE_FRAC } }
	duelPlant.deliveryParams.cloudImpact = { { kind = "damage", fractionOfMaxHP = POOTUNIA_CLOUD_DUEL_DAMAGE_FRAC } }
	pootunia.duelSkill = duelPlant
	local firebolt, flameCloak, inferno = SPELLS.red[1], SPELLS.red[2], SPELLS.red[3]
	local blue = SPELLS.blue
	local shield, frostNip, blizzard = blue[1], blue[2], blue[3]
	local duelShield = table.clone(shield.skill)
	duelShield.onImpact = table.clone(shield.skill.onImpact)
	table.insert(duelShield.onImpact, {
		kind = "shove",
		reachStuds = SHIELD_SHOVE_REACH_STUDS,
		pushStuds = SHIELD_SHOVE_PUSH_STUDS,
		cosmeticEffectId = "shield_shockwave",
	} :: SkillTypes.EffectSpec)
	shield.duelSkill = duelShield
	firebolt.duelSkill = wearingShields(withDamage(firebolt.skill, FIREBOLT_DUEL_DAMAGE_FRAC))
	local ram = withDamage(flameCloak.skill, FLAME_CLOAK_DUEL_DAMAGE_FRAC)
	ram.deliveryParams = table.clone(flameCloak.skill.deliveryParams)
	ram.deliveryParams.durationSec = FLAME_CLOAK_DUEL_DURATION_SEC
	ram.deliveryParams.maxPasses = FLAME_CLOAK_DUEL_PASSES
	ram.deliveryParams.endsOnHit = true
	flameCloak.duelSkill = ram
	inferno.duelSkill = withDamage(inferno.skill, INFERNO_DUEL_DAMAGE_FRAC)
	-- A Shield up in time stops the slow too (user, 2026-12-29).
	frostNip.duelSkill = shieldStops(withDamage(frostNip.skill, FROST_NIP_DUEL_DAMAGE_FRAC), "chill")
	blizzard.duelSkill = {
		name = blizzard.skill.name,
		delivery = "storm",
		deliveryParams = {
			radiusStuds = BLIZZARD_RADIUS_STUDS,
			warnSec = BLIZZARD_WARN_SEC,
			durationSec = BLIZZARD_DURATION_SEC,
			tickSec = BLIZZARD_TICK_SEC,
		},
		onImpact = {
			{ kind = "damage", fractionOfMaxHP = BLIZZARD_DUEL_DAMAGE_PER_SEC_FRAC * BLIZZARD_TICK_SEC },
			{ kind = "chill", durationSec = BLIZZARD_SLOW_AFTER_SEC, stoppedByShield = true },
		} :: { SkillTypes.EffectSpec },
	}
end

-- Take the parked tiers out of play. Trimming here rather than deleting
-- the spec literals keeps parking a tier a one-constant change, and means
-- every reader — tierCount, getSpell, listAffordableSpells and the charge
-- resolver that walks them — sees the same ceiling without asking.
for _, specs in SPELLS do
	for tier = #specs, MAX_ENABLED_TIER + 1, -1 do
		table.remove(specs, tier)
	end
end

local function assertValidColor(color: string, fnName: string)
	if not Colors.isSpellColor(color) then
		error(
			string.format(
				"SpellRegistry.%s: invalid color %q (expected 'red', 'green', or 'blue')",
				fnName,
				tostring(color)
			),
			3
		)
	end
end

local function assertValidTier(tier: number, fnName: string)
	if tier < 1 or tier > NUM_TIERS or tier ~= math.floor(tier) then
		error(
			string.format(
				"SpellRegistry.%s: invalid tier %s (expected 1–%d)",
				fnName,
				tostring(tier),
				NUM_TIERS
			),
			3
		)
	end
end

-- Tier costs, read-only by convention. Exposed because the HUD draws the
-- thresholds as notches on the reservoir bar and would otherwise need a
-- second copy of the table — the exact drift this module exists to stop.
SpellRegistry.TIER_COSTS = TIER_COSTS
SpellRegistry.NUM_TIERS = NUM_TIERS
SpellRegistry.MANA_FLOW_PER_SEC = MANA_FLOW_PER_SEC
SpellRegistry.AUTO_TARGET_RANGE_STUDS = AUTO_TARGET_RANGE_STUDS
-- One Shield tap, the unit the bubble is drawn in (ShieldVfxController).
SpellRegistry.SHIELD_TAP_ABSORB = SHIELD_TAP_ABSORB

-- How long a colour panel must be held before `tier` is reachable.
--
-- Zero for T1: a tap fires the cheapest spell, and every tier above it is
-- priced in seconds by how much more mana it costs than that tap. See
-- MANA_FLOW_PER_SEC above for why this is derived rather than tabulated.
function SpellRegistry.chargeTimeFor(tier: number): number
	assertValidTier(tier, "chargeTimeFor")
	return (TIER_COSTS[tier] - TIER_COSTS[1]) / MANA_FLOW_PER_SEC
end

-- How many tiers this colour actually has. Schools are allowed to be
-- shorter than the ladder — red was the only one that ever reached T4,
-- and that tier is parked — so anything drawing per-tier UI (the rings on
-- the cast panel) has to ask rather than assume NUM_TIERS.
function SpellRegistry.tierCount(color: Color): number
	assertValidColor(color, "tierCount")
	return #SPELLS[color]
end

-- Returns the Spec for the given color/tier. Errors on invalid args so
-- callers can't silently pull nil and propagate it into the executor.
function SpellRegistry.getSpell(color: Color, tier: number): Spec
	assertValidColor(color, "getSpell")
	assertValidTier(tier, "getSpell")
	return SPELLS[color][tier]
end

-- The arena a caster stands in. A player's is on the Player, written by the
-- server; a rig (the duel bot, a boss) carries its own.
local function arenaIdOf(caster: Humanoid | Model): string
	local character = if caster:IsA("Humanoid") then caster.Parent else caster
	if not character then
		return Arena.DEFAULT_ID
	end
	local player = if character:IsA("Model") then Players:GetPlayerFromCharacter(character) else nil
	return Arena.idOf(player or character)
end

-- The Spec this caster casts: `spec` with its duel version as `skill` when
-- their arena is a duel, else `spec` itself. The only place that decides, so
-- the client's prediction, the server and the bot cannot disagree. Asking
-- again about a Spec it returned gives the same Spec.
function SpellRegistry.forCaster(spec: Spec, caster: Humanoid | Model): Spec
	local duelSkill = spec.duelSkill
	if not duelSkill or not Modes.isDuelArena(arenaIdOf(caster)) then
		return spec
	end
	local chosen = table.clone(spec)
	chosen.skill = duelSkill
	chosen.duelSkill = nil
	return chosen
end

-- What players call the spell registered as `name`; nil when no spell is.
function SpellRegistry.displayNameFor(name: string): Locale.Line?
	for _, specs in SPELLS do
		for _, spec in specs do
			if spec.name == name then
				return spec.displayName
			end
		end
	end
	return nil
end

-- Does casting this spell require an enemy locked in range?
--
-- False for self-buffs (they resolve on the caster) and for placement
-- spells (they resolve on a spot in the world). Callers should treat a
-- false here as "cast with target = nil" — SkillEffects.heal and .shield
-- both fall back to the source, and the world_spawn delivery places
-- relative to the caster's origin.
function SpellRegistry.needsEnemyTarget(spec: Spec): boolean
	return not spec.selfTarget and spec.targetingMode ~= "placement"
end

-- Returns specs of the given color whose cost <= energy, sorted by tier
-- ascending. Used by the cast-menu HUD to render the affordable list
-- for a single color reservoir.
function SpellRegistry.listAffordableSpells(color: Color, energy: number): { Spec }
	assertValidColor(color, "listAffordableSpells")
	local affordable: { Spec } = {}
	for _, spec in SPELLS[color] do
		if spec.cost <= energy then
			table.insert(affordable, spec)
		end
	end
	-- SPELLS is declared in tier order so insertion is already ascending,
	-- but sort explicitly so the API contract doesn't rely on table layout.
	table.sort(affordable, function(a, b)
		return a.tier < b.tier
	end)
	return affordable
end

log:info(string.format("Loaded — %d colors × up to %d tiers", 3, NUM_TIERS))

return SpellRegistry

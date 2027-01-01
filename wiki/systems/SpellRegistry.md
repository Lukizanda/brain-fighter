---
type: system
description: Pure-Luau config layer for the spell roster (R/G/B × T1–T3; T4 parked 2026-09-23) — name, color, tier, cost, targeting mode, skill:SkillSpec. Single source of truth consumed by SpellExecutor and the cast-menu HUD.
updated: 2027-01-01
---

# SpellRegistry

Config-only module for the spell roster. Owns the per-spell name, color, tier, cost, targeting mode, and a `skill: SkillSpec` that `SkillDelivery` / `SkillEffects` consume. (Prior to the Skills pipeline refactor, this field was `effectSpec: EffectSpec` — the shape changed in commit `03b6080`.)

The roster is **pinned** to [[design/gameplay-loop]] § "Spell roster (prototype)" and § "Spell tier thresholds". If those numbers move in the design doc, this module is the single thing that changes — every other system reads through `getSpell` / `listAffordableSpells`.

## T4 is parked (2026-09-23)

`MAX_ENABLED_TIER = 3`. Red's Volley was the only T4 spell and it was a projectile proof-of-concept rather than a designed one, so the ladder stops at T3 until a fourth tier has a design — see [[design/gameplay-loop]] § "Spell typing & roster".

What the constant does, and why it is the only lever:

- The `Volley` spec literal **stays in `SPELLS`**, and the 40-mana rung stays in `TIER_COSTS` (the Studio mana-fill cheat keys off it). A loop after the table trims every school to `MAX_ENABLED_TIER`, so nothing downstream sees the parked spec at all.
- `NUM_TIERS = MAX_ENABLED_TIER`, so `getSpell("red", 4)` and `chargeTimeFor(4)` now **error** rather than return nil. [[systems/SpellCastService]] already pcalls `getSpell`, so a forged `red/4` cast is rejected as `unknown spell red/4` — verified live.
- Everything that draws or resolves tiers reads `tierCount(color)` or `NUM_TIERS`: the cast panel's rings, the charge orb's scale, `CastAction.resolveSpecAtCharge`, the server's charge-state clamp. None of them needed touching.

Un-parking is `MAX_ENABLED_TIER = #TIER_COSTS` plus whatever the new T4 is supposed to do.

## Files

- `src/shared/SpellRegistry/init.luau` — module: types, tier costs, spell table, public API
- `src/shared/SpellRegistry/__tests.luau` — pure-Luau smoke tests (`runAll() -> (passed, failed)`)

## API

```lua
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)

-- Spec lookup. Errors on invalid color or tier (so callers can't
-- silently pull nil and propagate into the executor).
local spec = SpellRegistry.getSpell("red", 2)
-- spec.name == "Flame Cloak", spec.cost == 10, spec.selfTarget == true

-- Affordable list for a single color reservoir, sorted by tier ascending.
local options = SpellRegistry.listAffordableSpells("red", 35)
-- → { Firebolt, Flame Cloak, Inferno }  (T4 is parked; there is no fourth entry)
```

## Spec shape

```lua
export type Color = Colors.SpellColor -- alias of Core.Colors.SpellColor ("red"|"green"|"blue")
export type TargetingMode = "auto" | "placement"

export type Spec = {
  name: string,
  color: Color,
  tier: number,         -- 1 | 2 | 3  (4 while T4 is parked is not reachable)
  cost: number,         -- equals TIER_COSTS[tier] by design (drain == threshold)
  targetingMode: TargetingMode,
  selfTarget: boolean?,         -- resolves on the caster (Mend, Shield, Pootunia, Flame Cloak)
  placeAheadStuds: number?,     -- its player puts it down, this far ahead (Stone Wall 12)
  placeNearStuds: number?,      -- finds its own clear spot, about this far out (Pootunia 7)
  skill: SkillTypes.SkillSpec,  -- delivery + onImpact effects
}
```

`skill.onImpact` is a list of `EffectSpec` entries. `skill.delivery` selects a `SkillDelivery` handler (`"instant"`, `"projectile"`, `"aoe"`, `"world_spawn"`). Adding a new spell here only requires defining the `skill` shape — no executor changes needed.

### Targeting: ask, don't infer

`SpellRegistry.needsEnemyTarget(spec)` is the single predicate for "does this cast need an enemy locked in range?" — false for `selfTarget` spells *and* for `placement` spells, both of which cast with `target = nil`.

It exists because the cast UI used to infer this from **colour** ("green means self"), which broke the moment a self-buff shipped outside green: blue Shield demanded an enemy in range and passed *that enemy* as the target. Nothing should branch on colour to decide targeting again.

## Tier thresholds

| Tier | Cost (= drain) |
|---|---|
| T1 | 5 |
| T2 | 10 |
| T3 | 20 |
| T4 *(parked)* | 40 |

Declared as `TIER_COSTS = { 5, 10, 20, 40 }` in `init.luau`; the fourth rung is inert while T4 is parked. Cost and drain are equal by design — see [[design/gameplay-loop]] § "Spell economy".

## Auto-target range

`SpellRegistry.AUTO_TARGET_RANGE_STUDS = 150` is the single source for how far the client's auto-targeter (`AutoTarget.find`, [[systems/AutoTarget]], since 2026-12-24) will lock onto an enemy. Candidates since 2026-09-09: models tagged `NPC`, models tagged `Damageable` (the lobby TargetDummy), the boss (`workspace.Boss`; by its `Boss` tag since 2026-12-30) and, since 2026-12-24, players in the caster's own PvP arena; before that the Damageable dummy was never a candidate, so attack spells fizzled in the lobby. It used to be two independently-declared `150`s — one in `SpellMenuGui` and one as `SpellCastConstants.CLIENT_AUTO_TARGET_RANGE_STUDS` (server-side trust check) — that a future tuning pass could have silently pulled apart. `SpellCastConstants.MAX_TARGET_DISTANCE_STUDS` now reads this value and adds its own drift allowance on top; see [[systems/SpellCastService]] § Tuning.

## The 9-spell roster

| Color | Tier | Name | Targeting | Delivery | onImpact |
|---|---|---|---|---|---|
| Red | T1 | Firebolt | `auto` | `projectile` | `damage fractionOfMaxHP=0.07` |
| Red | T2 | Flame Cloak (replaced Fireball 2027-01-01) | self | `cloak` | `damage fractionOfMaxHP=0.10` for each pass, two at most |
| Red | T3 | Inferno | `auto` | `instant` | `damage fractionOfMaxHP=0.32 + burn durationSec=3` |
| ~~Red~~ | ~~T4~~ | ~~Volley~~ | — | — | **parked** — spec still in the file, trimmed out of the roster |
| Green | T1 | Mend | self | `instant` | `heal fractionOfMaxHP=0.15` |
| Green | T2 | Stone Wall | `placement` | `world_spawn` | _(none; the barrier Part is the effect — `durationSec=6`)_ |
| Green | T3 | Pootunia (replaced Sanctuary 2026-12-31) | self | `plant` | One heal tick: `heal fractionOfMaxHP=0.015` every 0.5 s. A blast (`deliveryParams.bombImpact`): `damage` 0.025, 0.10 in a duel. Its cloud, once a second for 4 s (`cloudImpact`): 0.004, 0.03 in a duel |
| Blue | T1 | Shield | self | `instant` | `shield amount=25 durationSec=4` (`SHIELD_TAP_ABSORB`, `SHIELD_TAP_SEC`) |
| Blue | T2 | Frost Nip | `auto` | `instant` | `chill durationSec=3 (FROST_NIP_CHILL_SEC) + damage fractionOfMaxHP=0.10` |
| Blue | T3 | Blizzard (replaced Stasis 2026-12-31) | `auto` | `storm` | Boss: `freeze durationSec=5 + buff damageAmp ×1.5 for 5s` after 1 s inside. Duel: 4 damage every 0.5 s and the slow |

`chill` slows a duelist and freezes a boss or NPC ([[systems/SkillPipeline]] § Chill and melt).

These numbers are first-prototype starting points. Tuning is expected — see [[design/gameplay-loop]] § "Playtest verification".

## Errors

- `getSpell(color, tier)` — `error` if `color` is not `"red"|"green"|"blue"` or `tier` is outside `1..NUM_TIERS` (`1|2|3` while T4 is parked).
- `listAffordableSpells(color, energy)` — `error` if `color` is invalid. Any non-negative `energy` is accepted; below-T1 returns `{}`.

## Duel versions (2026-12-25)

A spell may carry `duelSkill`, what it does when cast in a duel. Today only
damage differs: Firebolt 17.5%, Inferno 50%, Frost Nip 25%
([[design/pvp-spells]]); everything else is shared. Flame Cloak's version is one
40% ram that ends it, and lasts 3 s instead of 5 ([[design/flame-cloak]]).

Firebolt also carries `shellTakesDamage` (`wearingShields`): it
spends its damage on a shield instead of the flat 5 (2026-12-26).

Since 2026-12-26 Stone Wall changes more than damage: its duel version is the
Charging Wall, a `charging_wall` delivery that hits for 25% (tunables
`CHARGING_WALL_*`; [[systems/SkillPipeline]] § The Charging Wall).

`SpellRegistry.forCaster(spec, caster)` is the only chooser. It returns a clone
with `duelSkill` as `skill` when the caster's arena is a duel
(`Modes.isDuelArena`), else the original object; asking again gives the same
Spec. Callers: `SpellExecutor`, `CastPipeline`, `SpellCastController`,
`DuelBot`, `PlaytestBot`. Tests: `duel_spell_choice`, `duel_damage`.

## Cross-references

- Pinned design source → [[design/gameplay-loop]] § "Spell roster (prototype)"
- Downstream consumer → [[systems/SpellExecutor|SpellExecutor]] (shipped) and the unified [[systems/SkillPipeline]]
- Cast UX surface → [[systems/HUD]] SpellMenu builder (shipped)
- Build plan → [[design/build-plan]] (Phase 1)

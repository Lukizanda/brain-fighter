---
type: system
description: The sight rule for instant spells — one shared test (LineOfSight) used by the server's cast check, the caster's prediction and the duel bot; a refused cast costs nothing and shows "Can't see them!". Applies to every mode, built 2026-12-24.
updated: 2027-01-01
---

# LineOfSight

`src/shared/Skills/LineOfSight.luau`. An instant spell aimed at an enemy
(Inferno, Frost Nip; Blizzard needs none) needs line of sight. Projectiles already stop at
walls; self and placement spells have no target. It applies to every mode,
including the boss fight and human duels. Decision:
[[design/bot-duel]] § The sight rule.

## The test

- Rays run from the caster's Head to the target's Head, root, top and two
  flanks. One clear ray is enough.
- The body measured is the root plus every part hung from it by animation
  joints, at rest pose, so server and client measure the same rig whatever a
  client has added or posed locally.
- **Blocks:** visible, collidable parts and terrain, Stone Walls included.
- **Does not block:** rigs with a Humanoid, letter blocks, fully transparent
  or non-colliding parts, water. An invisible part with **`BlocksSight = true`**
  (`SkillConstants.BLOCKS_SIGHT_ATTRIBUTE`) still blocks while it collides.
  Broken cover stops blocking because its `CanCollide` is off.

## Incident: invisible cover (2026-12-25)

Art commit `4106c28` made the bot arena's six `Cover` boxes fully transparent and
dressed them. The sight rule passes transparent parts, so **instant spells went
through cover**, both in the user's playtest that day and in duel-spells stage 1's
first 14 scripted duels. Confirmed in a running arena (`canSee` true through all
six). Fixed by marking the boxes `BlocksSight`; the guard is
`bot_duel_cover_blocks_sight`.

**Open, not built:** a scan found 191 fully transparent, solid, queryable parts.
The boss review island has 76 (cores, ridges) that instant spells should pass
through, read from the rule and not tested there. They need `BlocksSight` before
that arena ships ([[design/boss-arena]]). Most of the rest are hub collision
boxes, walls and pads.

## Who calls it

| Caller | On a hidden target |
|---|---|
| `SpellCastValidation.checkSight`, from `CastPipeline` ([[systems/SpellCastService]]) | refuses with `no_line_of_sight`, before the ledger debit |
| `client/SpellCastController` | nothing drained or sent; "Can't see them!" and a fizzle |
| `DuelBot` ([[systems/BotDuel]]) | does not choose or release the spell |

## What the caster sees

- **While charging**, the orb dims and its name reads "Can't see them!" when no enemy
  in range is visible (re-tested every 0.1 s).
- **On release**, the orb breaks into shards under a "Can't see them!" label.
- **Server-only refusal** (visible on the client, hidden a moment later on the
  server): `SpellCastServer` fires back to the caster, who gets the mana back
  (`CastAction.settleRefusal`), the sound and the cue. A later charge's orb is left
  alone.

Auto-target picks the nearest **visible** enemy for a spell that needs sight
([[systems/CastAction]] § Consumers). Which models are candidates at all is the
separate arena/PvP rule, `shared/Skills/TargetRules`, shared by client and server
([[systems/AutoTarget]]); the boss is found by its `Boss` tag.

## Verification

Tests: `sight_blocks_only_cover`, `sight_refuses_hidden_instant_cast`,
`castaction_refund` (Skills). On a client (2026-12-24): the "Blocked" orb and
label behind a wall with no mana spent, a server-only refusal refunding, and
Inferno skipping a hidden dummy for a visible one.

Not verified: the late-refusal orb fix on a live client, the rule against the
boss in its real arena, and human against human. The boss-fight simulator
([[design/ai-playtest]]) has to be re-run with the rule before it ships.

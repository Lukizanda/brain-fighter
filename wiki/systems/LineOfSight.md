---
type: system
description: The sight rule for instant spells — one shared test (LineOfSight) used by the server's cast check, the caster's prediction and the duel bot; a refused cast costs nothing and shows "Blocked". Applies to every mode, built 2026-12-24.
updated: 2026-12-24
---

# LineOfSight

`src/shared/Skills/LineOfSight.luau`. An instant spell aimed at an enemy
(Inferno, Frost Nip, Stasis) needs line of sight. Projectiles already stop at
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
  or non-colliding parts, water.

## Who calls it

| Caller | On a hidden target |
|---|---|
| `SpellCastValidation.checkSight`, from `CastPipeline` ([[systems/SpellCastService]]) | refuses with `no_line_of_sight`, before the ledger debit |
| `client/SpellCastController` | nothing drained or sent; "Blocked" and a fizzle |
| `DuelBot` ([[systems/BotDuel]]) | does not choose or release the spell |

## What the caster sees

- **While charging**, the orb dims and its name reads "Blocked" when no enemy
  in range is visible (re-tested every 0.1 s).
- **On release**, the orb breaks into shards under a "Blocked" label.
- **Server-only refusal** (visible on the client, hidden a moment later on the
  server): `SpellCastServer` fires back to the caster, who gets the mana back
  (`CastAction.refund`), the sound and the cue. A later charge's orb is left
  alone.

Auto-target picks the nearest **visible** enemy for a spell that needs sight
([[systems/CastAction]] § Consumers).

## Verification

Tests: `sight_blocks_only_cover`, `sight_refuses_hidden_instant_cast`,
`castaction_refund` (Skills). On a client (2026-12-24): the "Blocked" orb and
label behind a wall with no mana spent, a server-only refusal refunding, and
Inferno skipping a hidden dummy for a visible one.

Not verified: the late-refusal orb fix on a live client, the rule against the
boss in its real arena, and human against human. The boss-fight simulator
([[design/ai-playtest]]) has to be re-run with the rule before it ships.

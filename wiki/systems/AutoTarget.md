---
type: system
description: Which enemy an enemy-targeted spell locks — shared/Skills/AutoTarget, called by SpellCastController; NPCs, Damageable rigs, the boss, and another player only in the caster's own PvP arena. The server enforces the player rule too. Built 2026-12-24, never played with two clients.
updated: 2026-12-30
---

# AutoTarget

`src/shared/Skills/AutoTarget.luau`, added 2026-12-24 ([[design/no-wait]]
stage 1). The client's picker used to live in `SpellCastController` and never
considered players, so from the code a human duel could not be fought.

## Candidates

A living model within `SpellRegistry.AUTO_TARGET_RANGE_STUDS`, under
`workspace`:

- every model tagged with one of `SkillConstants.DAMAGEABLE_TAGS`: `Damageable`
  (the lobby's dummy), `NPC` (the duel bot is one) and `Boss` (found by tag since
  2026-12-30, not as `workspace.Boss`);
- other players' characters.

Each is kept only if `shared/Skills/TargetRules.mayTarget` allows it: same arena,
and between two players only where that arena's mode has `allowsPvP`. So never a
player in the hub, never a boss-fight teammate, never anything across arenas. A
rig's arena is `Hittables.arenaOfSource`, the reading the damage path uses.

With `needsSight` it returns the nearest one the caster can see, else the
nearest hidden one flagged unseen, so the caller can show "Blocked"
([[systems/LineOfSight]]).

`AutoTarget.find(character, arenaId, others, needsSight)` takes the other
players as `{ arenaId, character }`, so a test can hand it stand-ins.

## Where the mode comes from

`Arena.slotModeOf(arenaId)` reads the `Mode` attribute of the `ArenaSlot` with
that id (`ArenaLighting` uses it too). The hub and `Default` have no slot, so
they never allow players. **A cloned human duel arena (no-wait stage 3) must
keep the slot tag and `Mode`**, or the opponent will not be picked.

## The server's half

`SpellCastValidation.mayTarget` asks the same `TargetRules`, so the client never
offers a target the server refuses
([[concepts/ClientServerPredictionParity]]). Two players are judged by
`SessionRegistry`; any other pairing (NPC, boss, dummy, the bot's casts) by the
arena each rig is in (since 2026-12-30; [[systems/SpellCastService]]).

## Tests and verification

`Suites/Skills/autotarget_picks_only_opponents`,
`Suites/Hardening/spellcast_player_target_arena`, `spellcast_target_arena`. **Never played with two
clients** ([[design/build-plan]] § Pick up here).

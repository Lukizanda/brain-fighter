---
type: system
description: The duel bot — BotDuelService gives a session's bot opponent an R15 body and a DuelBot brain for one round; it pops, memorizes, charges and casts through the same server paths a player does (BlockConsume, EnergyLedger, CastPipeline) under a negative combatant id. Built 2026-12-24 on one fixed scene arena.
updated: 2026-12-24
---

# Bot Duel

The engineering reference for `src/server/BotDuel/`. The plan, the decisions,
the arena and what is still unverified are on [[design/bot-duel]]; the mode,
the combatant and the scoring are on [[systems/GameMode]].

## Ownership

| Thing | Owner | Lives in |
|---|---|---|
| A duel's life; `Combatant.Character` (sole writer) | `BotDuelService` | `src/server/BotDuel/BotDuelService.server.luau` |
| The rig: building, spawn pad, clips, destroy | `BotRig` | `BotRig.luau` |
| The brain: states and fairness rules | `DuelBot` | `DuelBot.luau` |
| What the bot sees and may take (reads only) | `BotSenses` | `BotSenses.luau` |
| Where it walks (sole caller of `MoveTo` on the rig) | `BotMovement` | `BotMovement.luau` |
| Tunables | `BotDuelConstants` | `BotDuelConstants.luau` |
| Tag and attribute names the clients read | `BotDuelTags` | `src/shared/BotDuel/BotDuelTags.luau` |
| The skill persona and word planning | `PlaytestPersonas`, `BotVocabulary` | `src/shared/Playtest/` |

## Life of a duel

`RoundStarted` for a session with an opponent starts a duel: the bot's ledger
row is forgotten (the round reset covers players only), the arena Model is
found (a cloned one through [[systems/ArenaInstancer]], else the `ArenaSlot`
Model) and a brain and a rig are made. A session with no arena Model gets a rig
that stands still.

- **Death.** The dead rig stays as `Character` until its replacement exists,
  because kill routing matches on it. The replacement comes after the mode's
  `respawnTime` with `Protection` for `SPAWN_PROTECTION_DURATION`
  ([[systems/Health]] § Protection). The first rig of a round is unprotected.
- **End.** `RoundEnded`, `ArenaLifecycle.onClosing`, `BindToClose`, or a 1 s
  watchdog for the ways that fire nothing (session gone or halted, no human
  left). The watchdog also retries a failed rig build. Removal drops the bot's
  rate limit, log budget and ledger row.

## The body

R15, built at runtime from a plain `HumanoidDescription` (nothing to sync),
with a welded visor and antenna and no joint edits. 100 health, walk speed 16,
server network owner, `ModelStreamingMode = Atomic`. Tags `DuelBot` and `NPC`;
attributes `ArenaId`, `ActorId` (the combatant's negative `UserId`),
`NameplateLabel` ("Scribble [BOT]") and `BaseWalkSpeed`. The `NPC` tag is what
lets player spells auto-target, hit and freeze it; it has no `Damageable` tag.

It stands on the pad tagged `BotDuelSpawn`, falling back (with one warning) to
the duel pad farthest from the human.

**Declared handicap:** every hit on the bot is multiplied by
`DAMAGE_TAKEN_MULTIPLIER` (1.5), granted through [[systems/Health]]'s
`Vulnerability`. A tuning value.

## The brain

`Think → Pop → Memorize → Decide → Charge (and cast) → Think`, ticked at 10 Hz,
movement alongside. Dead or outside an active round, the word and charge are
dropped and banked energy stays. Frozen, nothing advances and a charge is
cancelled.

| Verb | Path |
|---|---|
| Pop | `BlockConsume.consume` ([[systems/BlockShoot]]) |
| Memorize | `EnergyLedger.reportMemorize`; an invalid word is spoiled by swapping tiles so the ledger really fizzles it |
| Charge | `ChargeState.set` / `finish` on the rig ([[systems/ChargeCast]]) |
| Cast | `CastPipeline.cast` with no predictor ([[systems/SpellCastService]]) |

- **Persona:** the `Average` row of `PlaytestPersonas` (search time, tap rate,
  word lengths, invalid-word rate, cast choice, dodge). In Studio only, the
  `BotDuelPersona` Workspace attribute swaps it for a balance run.
- **Sight:** it plans only from blocks of its arena that its head can see, and
  never releases an instant spell the sight rule would refuse
  ([[systems/LineOfSight]]).
- **Fairness:** never a special block (spore, ward, key letter), never one in
  the human's two home zones, never the block nearest the human; no attack for
  3 s after the human respawns; at most one freeze in 12 s; no Inferno within
  12 s of its Stasis.
- **Windup:** real hold times for T2 and T3, a 0.8 s windup for T1.
- **Movement:** a 35–60 stud band with strafe arcs, goals clamped to
  x -20..62, z ±42 and checked for clearance, twelve waypoints round cover and
  when stuck. Every position is an offset from the arena Model's pivot, read at
  round start.

Not built: the aim error in [[design/bot-duel]] § Decisions (nothing in
`server/BotDuel/` offsets a shot), the loss tip and analytics events (stage 7).

## What the clients draw

The rig is a combatant to the status VFX already. Four cues needed a change:

| Cue | Change |
|---|---|
| Nameplate | `NameplateGui` also watches the `DuelBot` tag |
| Charge orb and spell name | `ChargeOrbController` watches tagged rigs |
| Shield bubble and deflection | `ShieldVfxController` watches tagged rigs; `WorldVfxController` counts `DuelBot` rigs as shell holders |
| Collect stream | `Vfx/collectStream` resolves an id with no Player to the rig with that `ActorId` |

## Tests

`Suites/BotDuel/` (11), plus `bot_duel_*` in Multiplayer ([[systems/Tests]]).
The bot's charge orb, shield and deflection have not been seen on a client.

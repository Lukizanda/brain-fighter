---
type: system
description: The duel bot — BotDuelService gives a session's bot opponent an R15 body and a DuelBot brain for one round; it pops, memorizes, charges and casts through the same server paths a player does (BlockConsume, EnergyLedger, CastPipeline) under a negative combatant id. Built 2026-12-24; each duel runs in an arena cloned for the player. A lost duel shows one tip and each duel is reported to analytics.
updated: 2027-01-01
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
| Tag and attribute names the clients read; sole writer of `BotState` is `DuelBot` | `BotDuelTags` | `src/shared/BotDuel/BotDuelTags.luau` |
| The loss tip: what is sent, its words, its panel | `BotDuelLossTip`, `BotDuelTips`, `BotDuelTipGui`, `BotDuelTipBuilder` + `BotDuelTipConfig` | `server/BotDuel/BotDuelLossTip.luau`, `shared/BotDuel/BotDuelTips.luau` (remote in `shared/BotDuel/Remotes/`), `client/UI/BotDuelTipGui.client.luau`, `shared/Hud/BotDuelTip{Builder,Config}.luau` |
| The duel's analytics events | `BotDuelAnalytics` | `BotDuelAnalytics.luau` |
| The skill persona and word planning | `PlaytestPersonas`, `BotVocabulary` | `src/shared/Playtest/` |

## Life of a duel

`ArenaLifecycle.onOpened` makes the brain and the rig before the human arrives: the
bot waits on its pad, protected, its brain not ticking. `RoundStarted` begins the duel:
the protection is lifted, the clock and the analytics start. An authored arena never
"opens", so there both are made at `RoundStarted`. The bot's ledger row is forgotten (the
round reset covers players only) and the arena Model is found (a cloned one through
[[systems/ArenaInstancer]], else the `ArenaSlot` Model); without one the rig stands still.

- **The human is held** until the round is Active (`holdsUntilStart`,
  [[systems/GameMode]] § Start hold).

- **Death.** The dead rig stays as `Character` until its replacement exists,
  because kill routing matches on it. The replacement comes after the mode's
  `respawnTime` with `Protection` for `BotDuelConstants.RESPAWN_PROTECTION_SEC`
  ([[systems/Health]] § Protection). In the round the first rig is unprotected.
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
`DAMAGE_TAKEN_MULTIPLIER` (1.5 since 2026-12-25; it was 5 for a day, before
duel damage rose. A starting value: under 2, no single spell destroys a
full-health bot, though Stasis then Inferno did 112.5 until Blizzard replaced it), granted through [[systems/Health]]'s
`Vulnerability`. A tuning value.

## The brain

**Opening (2026-12-31).** On the round's first tick it plans a walk to the nearest waypoint
the human has no line to, and takes it while it thinks (`_runsForCover`). With nothing to
hide behind it stands and thinks, as it always did. Tests `bot_opens_by_running_for_cover`,
`bot_waits_and_both_are_held`.

`Think → Pop → Memorize → Decide → Charge (and cast) → Think`, ticked at 10 Hz,
movement alongside; `Decide` can turn into `Hunt`. The state is published on the
rig as the `BotState` attribute (`think`, `pop`, `memorize`, `decide`, `charge`,
`hunt`), so a pause can be told from a stall. Dead or outside an active round, the word and charge are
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
- **Think time:** the persona's search time × `SEARCH_TIME_SCALE` (0.45), 6.1 s a
  word for `Average`. A search tries `PLAN_LENGTH_TRIES` (12) lengths and repeats
  after `REPLAN_SEC` (1). After `CLEAR_AFTER_MISSES` (3) searches that find
  nothing it pops one visible letter just to have it replaced.
- **Spare shot:** when the persona would rather save, it casts Frost Nip as soon
  as it can pay for it (`SPARE_SHOT`). Since Frost Nip became tier 2 (10 mana,
  1 s hold, 2026-12-26) `Average` does that on its own. It keeps 10 blue back
  for Shield (§ Shield).
- **Sight:** it plans only from blocks of its arena that its head can see, and
  never releases an instant spell the sight rule would refuse
  ([[systems/LineOfSight]]).
- **Fairness:** never a special block (ward, key letter), never one in
  the human's two home zones, never the block nearest the human; no attack for
  3 s after the human respawns; at most one slow or freeze in 12 s (`FREEZE_INTERVAL_SEC`), and one Frost Nip
  in 20 s (`FROST_NIP_INTERVAL_SEC`); no Inferno within
  12 s of its Blizzard. It casts Blizzard only when the persona has
  nothing, the human is out of sight and it has 20 blue, and it walks out of
  the human's storm after its reaction delay (2026-12-31).
- **Pootunia (2026-12-31):** at 60 health or less it plants its own, keeping its green for
  it instead of a Charging Wall, and stays beside it under 85. It notices the human's
  plant, and each bomb coming down on it, by the persona's `reactChance`: Firebolts
  for the plant (one Fireball until 2027-01-01), a walk out of the circle for the bomb. A cloud it stands in it always
  notices, and it does not walk into one by itself (`BotMovement.avoid`): it used to
  leave a circle in time and stroll back into the cloud. The same goes for the circle of
  a bomb it is leaving, before it lands. In the one duel watched it took
  about two minutes to plant.
- **Flame Cloak (2027-01-01):** the bot never casts it yet (`DuelBot`); its red goes to
  Firebolt and Inferno ([[design/flame-cloak]] stage 3).
- **Windup:** real hold times for T2 and T3 plus 0.5 s at full charge
  (`FULL_CHARGE_SHOW_SEC`, so the right spell name is read), a 0.8 s windup for
  T1.
- **Aim:** a projectile is loosed at a point up to `AIM_ERROR_STUDS` (3) from the
  human, level and spread evenly over the disc, passed to `CastPipeline.cast` as
  `aimPoint`. Instant spells are not offset.
- **Hunt:** with a shot paid for, a live human and no way to reach them (sight or
  range), it walks over the waypoints to a spot that can see them within
  `HUNT_MAX_RANGE_STUDS` (100), or failing that the nearest. It does not track
  them live: the position is re-read every 3 s (`HUNT_RESCOUT_SEC`). It gives up
  after 10 s (`HUNT_MAX_SEC`), waits 12 s after a hunted shot before hunting
  again, and does not hunt a human respawned less than 8 s ago.
- **Movement:** a 35–60 stud band with strafe arcs, goals clamped to
  x -30..94, z ±64 and checked for clearance, 42 waypoints (linked up to 48 studs) round
  cover and when stuck. A side step never enters another cloud (`bot_sidesteps_around_clouds`). Every position is an offset from the arena Model's pivot, read at
  round start. It stands still while popping, and while charging a shot it went
  hunting for.

**Chill and melt (2026-12-25).** The bot is a duelist, so Frost Nip slows it. It
can melt a slow by casting red, but not a freeze (its brain stops while frozen).
It no longer stands waiting for an ice spell whose gap has more than 5 s
(`DECIDE_WAIT_SEC`) to run. Over three live duels (about 457 s): 12 Frost Nips,
median gap 27 s, the player slowed about 8% of the time. Test
`bot_spaces_frost_nips`.

**Duel length and win rate (2026-12-25):** both miss their targets in scripted
duels ([[design/pvp-spells]] § Measuring).

**Cover breaks (2026-12-25).** The cover boxes (18 since 2026-12-31, six before) take spell damage and grow
back after 15 s ([[systems/BreakableWalls]] § Spell damage). No bot code changed.

**Charging Wall (2026-12-26).** When its persona has nothing better to cast, the
bot raises one if it holds 15 green (`WALL_MIN_GREEN`, the price and a Mend), has
a clear line within reach, and 15 s have passed since the last
(`WALL_INTERVAL_SEC`). It never waits or hunts for one. Facing the human's wall,
it asks `ChargingWall.threatTo` once the direction is locked, notices it at the
persona's reaction chance (60%), and after its delay (0.7 s) steps off the lane
by the nearer clear side, which outranks standing still for `EVADE_SEC`. It does
not shoot walls down. Test `bot_casts_and_dodges_walls`.

Not built: `bot_duel_rematch` (there is no rematch).

**Kill limit 1** (`BOT_DUEL_KILL_LIMIT`, 2026-12-24): the first defeat ends the
round; the `DuelKillLimit` attribute applies to human duels only (also 1 since
2026-12-25). If both sides fall between two once-a-second win checks it is a draw, so a
player who beats the bot and falls in the same second draws. `bot_duel_rules`
covers it. **No live round has ended at one defeat yet.** By reasoning from the
recorded rounds, not play: against a Novice about 93% still run the full 3
minutes with no defeat; for Average, 4 of 7 would have ended early (0:52–2:45).

**The scripted player can duel.** With `PlaytestBot` naming a persona and
`PlaytestArena = "PvPBotDuel"`, the client bot plays duel after duel from the
human side (`client/Playtest/DuelSteering`).

## Shield (2027-01-01)

`BotShield` decides, `DuelBot` casts. It answers a human's Inferno only.
- It notices a red charge 1.5 s old that it can see, and rolls the persona's 60% once per
  charge. It reads the shroud's tier, never the human's mana.
- It taps twice (once if it can pay for one) 0.3 s before the Inferno could land, not on
  noticing, because a tap lasts 4 s and the human may hold on. It renews taps that run out.
- A charge that has not reached Inferno 0.3 s after it could have is ignored.
- It drops its own charge for this unless that shot goes off first.
- A Frost Nip needs 20 blue banked, so 10 stay for two taps. Blizzard does not keep them.
- **Watch:** a human who keeps holding Inferno drains its blue about every 4 s.

## Loss tip and analytics (stage 7)

**Tip.** `BotDuelService` remembers the spell of the last blow the bot's rig
killed the human with (`PlayerEliminated`, matched on `result.sourceModel`). If
the bot wins the round it sends that cause over the `BotDuelLossTip` remote, and
`BotDuelTipGui` shows one line from `BotDuelTips` under the round-over card for
`INTERMISSION_DURATION` (5 s, was 8) and hides early if the player leaves the
arena. 5 s may be short for a young reader (the user to judge). Each damage spell has its own line; anything else gets a general one. The
wording was written by the build session and **awaits the user's review**.

Since 2026-12-30 the panel is a Builder + Config pair
([[concepts/BuilderConfigLayout]]): `BotDuelTipGui` owns when it shows and what it
says, and its ScreenGui is gated by [[concepts/HudGate]] (`ArenaOnly`).

**Events**, through the shared `AnalyticsSink` ([[systems/Analytics]]):

| Event | Value | Fields | When |
|---|---|---|---|
| `bot_duel_start` | 1 | persona name, `portal` | a duel starts |
| `bot_duel_end` | length in seconds | persona name, `win` / `loss` / `draw` / `abandoned` | it ends; a closed arena or a departed human is `abandoned` |
| `pvp_queue_after_bot` | 1 | — | once per player per server: a `PvPDuel` round starts for someone who has duelled the bot there |

Despite its name the third counts a human duel **starting**, not the queue press.

## What the clients draw

The rig is a combatant to the status VFX already. Four cues needed a change:

| Cue | Change |
|---|---|
| Nameplate | `NameplateGui` also watches the `DuelBot` tag |
| Charge shroud and spell name | `ChargeShroudController` watches tagged rigs |
| Shield bubble and deflection | `ShieldVfxController` watches tagged rigs; `WorldVfxController` counts `DuelBot` rigs as shell holders |
| Collect stream | `Vfx/collectStream` resolves an id with no Player to the rig with that `ActorId` |

## Tests

`Suites/BotDuel/` (25), plus `bot_duel_*` in Multiplayer and
`bot_duel_template_is_valid` and `bot_duel_layout_fits_the_bot` in Arena ([[systems/Tests]]). Seen on a client
(2026-12-24): the charge orb and spell name, a freeze on the player, the loss
card with the tip, and the shield bubble drawing (shield set by hand). Not seen:
the bot casting its own shield, and a deflection.

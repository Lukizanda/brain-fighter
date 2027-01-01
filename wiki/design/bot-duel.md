---
type: design
description: Phase 11 plan (2026-12-24; decided, and stages 1-7 and I4 built the same day; place saved as version 654; two-client check and stage 8 tuning open): a bot duel mode so one player can try versus mode without waiting for a second human. A new PvPBotDuel mode with one human seat and a scored bot opponent, a server-owned R15 bot that pops, memorizes and casts through the real pipeline, one bot of moderate difficulty from a playtest persona (three tiers were proposed and not chosen), a dedicated arena with its own portal. Holds the team's findings, the architecture, eight stages and the user's decisions.
updated: 2027-01-01
---

# Bot Duel

Companion to [[systems/GameMode]], [[systems/Lobby]], [[design/lobby]] and
[[design/ai-playtest]].

**Status (2026-12-24): stages 1, 1b, 2–7 and I0–I4 built; stage 8 (tuning) not
started.** The two-client check has not been run; the place is saved (version 654, not published)
(§ Stages, § Pick up here). The sections up to § Risks are the team's proposal;
§ Decisions says what the user changed. The code as built is on
[[systems/BotDuel]], [[systems/ArenaInstancer]], [[systems/GameMode]] and
[[systems/LineOfSight]]. The proposal was written from the wiki and the code,
before anything ran.

## Why

The user (2026-12-24): people should be able to try versus mode by duelling a bot.
Today a duel needs exactly two real players, and the lobby queue keeps a lone
player in the hub until a second one arrives ([[systems/Lobby]] § The queue). On a
quiet server nobody can try PvP at all.

## The team (roles played by agents, 2026-12-24)

| Role | Who | Output |
|---|---|---|
| Product owner | the parent session | scope, the merged plan, this page, the decisions list |
| Senior game designer | Opus subagent, read-only | pillars, match rules, how the bot plays, tiers, entry, identity |
| Senior level designer | Opus subagent, read-only (asked for by the user) | the dedicated arena: footprint, cover, letter zones, bot navigation, authoring checklist |
| Systems architect | Sonnet subagent, read-only | where the duel path assumes `Player`, three designs, the recommended one |
| Bot engineer | Sonnet subagent, read-only | body, brain, the seams into the real pipeline, presentation gaps |

## Findings that shape the plan

1. **Kills are slow in a duel.** Spell damage is a fraction of the target's max
   health: 7 / 16 / 32% ([[design/gameplay-loop]] § Spell roster). By the
   designer's arithmetic on the playtest personas, a Novice deals about 7% a
   minute and an Average player about 36%, so a Novice cannot score one kill in
   a 3-minute duel and first-to-3 is rarely reached even between humans.
   Lowering the bot's max health changes nothing. *Arithmetic, not measured:
   the two-client duel check is still open.*
2. **A duel pad holds 5 letter blocks** ([[design/lobby]] § Stage 6). That is
   too few for a bot and a child to share.
3. **A bot can never score today.** A non-player attacker reaches the damage
   path with no source player, so the kill feed says "Environment" and nobody
   is credited (`SkillEffects`, `applyDamage`). `GameModeService` returns early
   for a non-player victim.
4. **A tagged humanoid rig gets most of combat for free.** With `Humanoid`,
   `HumanoidRootPart`, the `NPC` tag and an `ArenaId`, player spells already
   auto-target, hit, damage and freeze it, and it can cast through
   `SpellExecutor`. It must **not** carry the `Damageable` tag: `DeathHandler`
   would respawn it from a template.
5. **Four cues are drawn for players only**: the nameplate, the charge orb and
   spell name, the shield bubble, and the collect stream. Each needs a small
   client change.
6. **The energy ledger is keyed by an id, not a `Player`**
   (`EnergyLedger.reportMemorize`), so the bot can earn and spend mana under
   the same rules as a human with no second economy.
7. **Client auto-target is by range (150 studs), not by arena.** Bot pads must
   stand well apart from each other and from the human pads.
8. **Side finding, not part of this plan:** the respawn `ForceField` does not
   stop spells, because `applyDamage` writes health directly. This affects
   human duels today. **Removed 2026-12-30:** the `ForceField` is deleted; protection
   is `Protection.grant` ([[systems/Health]] § Protection).

## Design pillars (designer)

| # | Pillar | Failed if |
|---|---|---|
| B1 | Never wait | over 15 s from choosing the bot duel to the countdown, with a pad free |
| B2 | A first win comes soon | a Novice beats the easiest tier in under 70% of duels |
| B3 | Every hit can be read | a bot spell lands without at least 0.8 s of visible orb |
| B4 | It teaches real duels | the bot uses a spell, cost or rule a human lacks (declared handicaps excepted) |
| B5 | It feeds PvP | under 25% of bot duellists queue for a human in the same session |

## Match rules (proposed)

A new mode, `PvPBotDuel`, with `PvPDuel`'s clock (3 min), countdown (5 s) and
respawn (4 s). Differences:

- One human seat (`minPlayers = maxPlayers = 1`).
- Kill limit by tier: 1 on the easiest, 3 on the others (decision 4). *(As built 2026-12-24: the one bot duel ends at 1; no tiers.)*
- The human leaving ends the round as `Abandoned`; no loss is shown.
- A bot win needs round-over copy that reads correctly ("Winner: Scribble
  [BOT]"); the existing `ScoreLimit` outcome carries it.

## How the bot plays (proposed)

It plays the same game, slower and in the open.

- **Shown:** it pops real blocks from the pad's pool, with the collect stream
  flowing to it; it holds still while it "thinks", which is the child's
  opening; it charges with the same orb and spell name at the real hold times
  (T2 1 s, T3 3 s), and fakes a 0.8 s windup for T1, which has no hold; it
  strafes between words; it heals by tier. The two easier tiers show their
  letters overhead.
- **Never:** instant words, free mana, reading the child's buffer, leading its
  shots, Stasis into Inferno, more than one freeze in 12 s, an attack within
  3 s of the child's respawn.
- **Yields letters:** it never takes the block nearest the child and loses a
  contested pop.
- **On a loss:** one tip taken from the killing blow.

## Difficulty (proposed)

Three declared tiers, chosen by the player. No hidden adaptation; after two
losses the result card offers the tier below, after two wins the tier above.
Values are the personas of [[design/ai-playtest]] § Personas; rows marked * are
new and are the designer's guesses.

| | Rookie (Novice) | Regular (Average) | Champion (Strong) |
|---|---|---|---|
| Taps a second | 0.8 | 1.6 | 3.0 |
| Words | 3–4 letters, 1,000 | 3–6, 6,000 | 4–9, full |
| Search time | 12 s + 3 s/letter | 6 + 1.5 | 3 + 0.7 |
| Invalid-word rate | 25% | 10% | 2% |
| Cast policy | T1 at once | T2 at 10, T3 if 20 banked | saves T3, no Stasis combo* |
| Heals* | none | Mend at ≤40, Pootunia at ≤60 (2026-12-31) | Shield, Pootunia at ≤70 (was Sanctuary at ≤30) |
| Dodge reaction | 30% / 1.2 s | 60% / 0.7 s | 90% / 0.4 s |
| Aim error* | 6 studs | 3 | 1 |
| Damage taken* | x6 | x1.5 | x1 |
| Kill limit* | 1 | 3 | 3 |

*(Kill limit as built 2026-12-24: 1 for the only bot duel, [[systems/BotDuel]].)*

Target win rates for the child (goals, not predictions):

| Child | Rookie | Regular | Champion |
|---|---|---|---|
| Novice | 80% | 15% | under 5% |
| Average | 95% | 65% | 10–15% |
| Strong | 99% | 90% | 55% |

Tune in this order: damage taken, search time, aim error, cast policy. The
tells are not a tuning lever.

## Architecture (proposed)

**The roster stays human-only; the bot is a scored opponent.** The architect
weighed three designs:

| Design | Verdict |
|---|---|
| (a) The mode keeps the bot's score itself, as `PvEBoss` keeps `defeated[arenaId]` | Rejected: the scoreboard and kill feed would get a second writer, or the bot's row is missing |
| (b) Widen the roster to a `Combatant` type so the bot is a member | Rejected: every `getPlayers()` consumer must filter, `FireClient` errors on a table, and `sendRosterHome` removes the bot each round. 15+ files |
| **(c) A scored opponent beside a human-only roster** | **Recommended.** About 12 files |

```mermaid
flowchart LR
  P[Bot Duel portal] --> L[LobbyService<br/>queue, unchanged]
  L --> S[Session: PvPBotDuel<br/>roster = 1 human]
  S --> RM[RoundManager<br/>creates the Combatant<br/>adds it to its ScoreTracker]
  RM --> ST[ScoreTracker<br/>two rows: human + bot]
  RM -- RoundStarted / RoundEnded --> B[BotDuelService<br/>sole writer of combatant.Character]
  B --> R[R15 rig on the pad]
  B --> BR[DuelBot brain]
  BR --> BC[BlockConsume.consume]
  BR --> EL[EnergyLedger.reportMemorize]
  BR --> CP[CastPipeline.cast]
  CP --> SE[SpellExecutor → SkillDelivery]
  SE -- sourceModel --> AD[applyDamage → PlayerEliminated]
  AD --> G[GameModeService<br/>credits the session's opponent]
  G --> ST
```

### Ownership

| Thing | Owner | Lives in |
|---|---|---|
| What a non-player combatant is (`UserId` negative, `Name`, `Character?`, `isBot`) | `Combatant` (new, shared) | `src/shared/GameMode/Combatant.luau` |
| Whether a session has an opponent, and its score row | `RoundManager`, from `config.botOpponent` | `Scripts/GameModeService/RoundManager.luau` |
| The bot duel's rules | `PvPBotDuel` (new), delegating to `PvPDuel` | `src/shared/GameMode/Modes/PvPBotDuel.luau` |
| Who is credited for a kill | `GameModeService` (existing owner) | `Scripts/GameModeService/init.server.luau` |
| The bot's rig, its life and death, its brain | `BotDuelService` + `DuelBot` (new) | `src/server/BotDuel/` |
| Tunables | `BotDuelConstants` (new) | `src/server/BotDuel/BotDuelConstants.luau` |
| Tier personas | `PlaytestPersonas` (existing) | `src/shared/Playtest/PlaytestPersonas.luau` |

One id serves everything: the combatant's negative `UserId` is the score-row
key, the energy-ledger key and the collect stream's destination. It must be a
large negative number (the architect suggests -1000001), because Studio test
players use -1 and -2 (inferred).

### Seams into the real pipeline (one per system)

| Verb | Today | Seam |
|---|---|---|
| Pop | Inline, `Player`-typed handler in `BlockShootService` | Extract `BlockConsume.consume(actor, block)`, actor = `{id, arenaId, character}`. The remote handler keeps the client reply. A bot pop does not fire `BlockConsumed` (Analytics, the recorder and the boss expect a `Player`) |
| Memorize | `EnergyLedger.reportMemorize(id, tiles, ...)` | **None.** The bot resets and forgets its own ledger row, since the round reset covers players only |
| Cast | Inline in `SpellCastService` | Extract `CastPipeline.cast(actorId, character, color, tier, target, predictedBy)`. With no predictor, every client gets the cast cue |
| Charge | `ChargeStateService` reads `player.Character` | Extract `ChargeState.set/finish(model, ...)` |
| Attribution | `sourcePlayerFrom(source)` only | Optional `sourceModel` on the damage request and result; `PlayerEliminated` keeps its signature |

### What the human must see (client changes, about 70 lines)

| Cue | Keys on today | Change |
|---|---|---|
| Collect stream and its sound | `GetPlayerByUserId` | Fall back to a tagged rig whose `ActorId` matches |
| Charge orb and spell name | players only | Include tagged rigs |
| Shield bubble and deflection | players only | `ShieldVfxController` and `CosmeticProjectile`, together |
| Nameplate and health | players and `TrainingDummy` | A `DuelBot` tag path, with the "[BOT]" label |
| Hit direction on the human's screen | `sourcePlayer.Character` | Optional `sourcePosition` on the request |
| Cast, projectile, impact, freeze, burn | Model or position | None |

Scoreboard, kill feed and round-over card should need no change, since they
are keyed by a `userId` and a name (inferred; check that a negative id renders).

### Body, brain, movement

- **Body:** a standard R15 rig built at runtime from a `HumanoidDescription`,
  so there is no asset to sync (Rojo maps neither `Workspace` nor
  `ServerStorage`). Max health 100, `BreakJointsOnDeath = false`, network owner
  the server, walk and idle loaded server-side as `NPCController` does. Check
  the current engine API before building.
- **Brain:** `Think → Pop → Memorize → Decide → Charge → Cast → Think`, with
  movement in parallel; `Frozen` and `Dead` override. `BotVocabulary.plan`
  moves from `src/client/Playtest/` to `src/shared/Playtest/` and serves both
  bots. The bot plans only from blocks in its own arena that pass reach and
  line of sight, waits its persona's search time, taps at its persona's rate,
  and drops the plan if a block is taken.
- **Host:** not the NPC system (it is Patroller-specific). The boss is the
  pattern: the server decides and writes attributes, clients draw.
- **Movement:** plain `Humanoid:MoveTo` in a distance band, as the playtest
  bot does; strafe arcs with a direction flip every 1–3 s; goals clamped to
  the pad with a floor raycast.
- **Cost:** one `Heartbeat` connection, brain at 10 Hz, movement goals at 4 Hz,
  vocabulary preloaded once. Destroyed on round end, the human leaving, and
  `BindToClose`.

## Pads and entry (proposed)

- **Dedicated bot pads**, scene-authored like `Duel1`/`Duel2`: an `ArenaSlot`
  with its own `ArenaId` and `Mode = PvPBotDuel`, two spawn pads, a block
  volume of about 16 blocks, a death zone and a return pad. This follows
  [[design/arena-instancing]]: stay single-server, author more pads.
  `LobbyService` and `SessionRegistry` need no queue change. Start with one,
  author a second once it works.
- **Entry:** a "Bot Duel" portal in the hub whose panel carries the three tier
  buttons. The client sends the portal and the tier; the server validates both
  (the client decides nothing, [[systems/Lobby]]). This is the one
  `LobbyService` change: it accepts a tier and publishes it for
  `BotDuelService` to read.
- **Later, not in the first build:** a "Fight a bot while you wait?" offer
  after 20 s alone in the duel queue; a "A real duellist is waiting" banner
  during a bot duel; rematch from the result card (new work, since a finished
  round sends the roster home).

## Honesty, rewards, analytics (proposed)

- Always labelled "[BOT]" on the nameplate, scoreboard, kill feed and result
  card. Never implies a human was found.
- Bot-duel kills show in that session's scoreboard and feed, and are **kept
  off leaderstats** and any later PvP record. This needs an explicit
  exclusion: the leaderstats mirror follows whichever session a player is in.
- Events: `bot_duel_start` (tier, source), `bot_duel_end` (tier, outcome,
  duration), `bot_duel_rematch`, `pvp_queue_after_bot` (the B5 measure),
  and a "played a bot first" field on the human duel start.

## Stages

Each stage is one commit and is testable alone. Stages 1 and 2 touch different
systems and can be built side by side; the rest go in order.

| Stage | Status, 2026-12-24 |
|---|---|
| 1, 1b | Built, suite-tested |
| 2, 3 | Built, suite-tested |
| 4, 6 | Built, suite-tested, one live round |
| 5 | Greybox in Studio, now the clone template (I4), saved in place version 654 |
| 7 | Built: loss tip and analytics (leaderstats exclusion came with 2); tip wording awaits the user |
| 8 | First pass done 2026-12-24 (§ Tuning results); kill limit 1 built, not yet seen to end a live round; the user's playtest open |
| 9 (level art) | Added 2026-12-24 at the user's request. Shell pass **done** the same day: floor, walls, doorway, alcove, lighting and signage only, in a `Dressing` folder inside the template, with its own lighter "practice room" look. Cover, pads and letter zones stayed greybox until tuning fixes the layout. **2026-12-25:** the user saw the cover and pads as placeholder grey boxes, so `tools/levelart/botduel/cover.luau` now dresses them where they stand (padded vinyl screens, painted floor marks, in `Dressing.CoverArt` / `Dressing.PadArt`; the greybox parts are hidden and still collide). Re-run that file after moving or resizing cover or pads |
| I0–I4 | [[design/arena-instancing]]: I1–I4 built; I0 client half on localhost only; two-client check open |

The plan as written:

| Stage | Item | Done when | Tests |
|---|---|---|---|
| 1 | **Seams, no behaviour change**: `BlockConsume`, `CastPipeline`, `ChargeState`, `sourceModel` on damage, `BotVocabulary` moved to shared | suites unchanged and green; a rig-sourced hit reports `sourceModel` | `damage_carries_source_model` |
| 1b | **The sight rule** (§ The sight rule): instant spells need line of sight, on server and client alike, with the caster told why a cast was refused | an instant spell at a target behind cover is refused, costs nothing and shows its reason; one in the open is unchanged; the fight simulator re-run | a `Skills` case each way |
| 2 | **Mode and scored opponent**: `Combatant`, `RoundManager` opponent, `ScoreTracker` skipping non-instances, `PvPBotDuel` | a bot-duel session starts with one human and has two score rows | `bot_duel_rules`, `bot_duel_has_two_rows` |
| 3 | **Kill routing** in `GameModeService` | lethal hits score both ways; a fall credits nobody | `bot_duel_kill_credit` (stub rig) |
| 4 | **Passive rig**: `BotDuelService` spawn, death, respawn, removal; nameplate with "[BOT]"; spawn protection through `Protection.grant` | the rig is targetable, damageable, freezable, dies, comes back, and nothing is left after the round | `bot_duel_rig_lifecycle`, `bot_is_hittable_and_freezable`, `bot_destroy_leaves_nothing` |
| 5 | **One pad and the portal** (Studio work, then save the place) | one client goes hub → beats a passive rig → hub; the human duel portal never picks the bot pad | `scene_slots_have_sessions` |
| 6 | **Brain**, in four steps: movement; pop + collect stream; plan + memorize; charge + cast + orb and shield cues | the bot damages an idle player within N seconds, stops while frozen and after the round | `bot_pop_removes_block_and_credits_ledger`, `bot_memorize_banks_energy`, `bot_cast_prices_and_damages_player`, `bot_visibility_ignores_occluded_blocks` |
| 7 | **Tiers**: three personas, tier buttons on the portal panel, declared damage handicap, kill limit by tier, the loss tip, leaderstats exclusion, analytics events | each tier plays to its row of the table; a tier chosen on the client is validated on the server | tier validation test; a playtest per tier |
| 8 | **Tuning** against the target win rates, then the later entry features | the user has played each tier | |

Rough size, from the two engineers' counts: about 900 lines of bot and seams,
about 150 of mode and scoring, about 200 of tests, plus the Studio pad.

## Risks

- The bot replaces PvP instead of feeding it. B5 is the measure.
- It is mistaken for the tutorial, which is unbuilt and still needed.
- Shared duel bugs surface here first, because the two-client duel check has
  never been run.
- The numbers in § Difficulty rest on personas written for the boss fight, and
  the Novice row is the designer's least certain input.
- `chooseCast` in `PlaytestPersonas` was written against the boss; it needs
  its inputs remapped to a human target.

## Decisions (user, 2026-12-24)

| # | Question | Decision |
|---|---|---|
| 1 | When to build | **Start now**, ahead of the unlisted publish |
| 2 | Where bot duels run | **A dedicated arena for 1v1 against the bot**, planned by a senior level designer (§ The arena) |
| 3 | Difficulty | **One bot, moderate difficulty.** More bot types later if needed. The mode is for training and practice before a duel with real people, and for internal balance testing |
| 4 | A declared damage handicap | **Acceptable.** The answer was given against the three-tier proposal; how much the one moderate bot needs is a tuning value for stage 8 |
| 5 | Entry | **Its own portal** in the hub, to the bot duel only |
| 6 | Bot-duel kills on leaderstats | **Kept off** |
| 7 | Identity | **"Scribble" accepted as a placeholder** (R15 robot-wizard; the per-tier trim falls away with the tiers) |

Not asked, still open: whether to retune human duels (kill limit, blocks per
pad). The team's view is to do it separately, once the two-client duel has
measured real kill times.

### What the decisions change in the sections above

The proposal sections are kept as the team wrote them. Read them with these
changes:

- **§ Difficulty:** one persona, starting from the **Average** column
  ("Regular"): 1.6 taps a second, 3–6 letter words, search 6 s + 1.5 s a
  letter, 10% invalid words, T2 at 10 mana and T3 if 20 is banked, Mend at
  ≤40, dodge 60% / 0.7 s, aim error 3 studs. Kill limit 3 *(1 since 2026-12-24)*. The tier table and
  the win-rate targets by tier are not built; the single target is that an
  Average child wins about 65% and a Novice can score at least one kill.
- **§ Pads and entry:** one dedicated arena, not a pool of pads. The portal
  panel has no tier buttons, so `LobbyService` needs **no change at all**: the
  portal is an ordinary `TargetMode = PvPBotDuel` portal.
- **§ Stages:** stage 7 shrinks to the loss tip, the leaderstats exclusion and
  the analytics events. Stage 5 builds the designer's arena, greybox first.
- **Balance testing is a second purpose.** The persona's numbers live in
  `PlaytestPersonas`, so a balance run can swap the persona by attribute in
  Studio without a player-facing tier. Whether the existing `PlaytestBot` (a
  client bot driving a real player) should be pointed at the duel bot for
  bot-versus-bot runs is a follow-up, not in these stages.

## The bigger arena: "Face-Off" (user, 2026-12-31)

The user: the arena "is still too small, can we make it at least 2 times bigger, and when
the duel starts, we should be able to see our opponent, and then we run for cover. Right now
it feels like im spawning into an empty room by myself". Of three greyboxes they chose
**Face-Off**, and for the countdown **both held in place**. Built the same day; the place is
saved (version 828, not published). **This replaces the numbers of § Footprint, § Layout,
§ Letter economy and § What it asks of the bot below**, kept for the reasoning.

| | Now | Was |
|---|---|---|
| Floor | 200 x 140, 2.14 times the area | 136 x 96 |
| Pads | human (-40, 0), bot (40, 0): 80 apart, facing, nothing between | 100 apart, a cabinet before each; two human pads |
| Cover | 18 breakable boxes, 8 high | 6 |
| Letters | 22 in 11 zones | 16 in 9 |
| Lamps | about 34 up | about 22 |

- **Cover** (offsets, mirrored): (44, 18) 4 x 16, (18, 32) 4 x 14, (0, 52) 16 x 4,
  (76, 17) 4 x 14, (64, 48) 14 x 4. The nearest is about 16 studs from a pad: one second.
- **Letter zones:** Home (82, 40) `Common`, Side (38, 44) and Lane (0, 36) `Standard`,
  Centre (0, 0) `Premium`; 2 letters each. From anywhere at least 4 are in sight.
- **No larger than this:** spells reach 110 to 150 studs, so at double length and width
  most of the room would be out of range.
- **The bot:** goals inside x -30..94, z ±64; 42 waypoints, linked up to 48 studs. The
  human's refuge is behind the two western back cabinets.
- **The opening.** The bot stands on its pad from the moment the arena opens and cannot be
  hurt. The human is put on their mark, turned to face it, and held there for the 5 s
  countdown; they can look around. At GO both are free and the bot runs to the nearest spot
  the human cannot see, thinking of its first word on the way. Nobody has mana at GO.
  Only the bot duel does this; human duels still let you walk in the countdown.
- **Source:** `tools/levelart/botduel/arena.luau`. The old arena is kept in the place as
  `ServerStorage["BotDuel_Backup_136x96_2026-12-31"]` until the user is happy.
- **Not checked:** a person playing it, a phone, two clients, duel length and win rate.

## The arena (senior level designer, 2026-12-24)

**Proposed; the four questions at the end are open.** No Studio instance was
connected, so nothing in the place was measured: positions come from the wiki
and the code, and the layout was checked by a 2D script for sightlines, zone
gaps and waypoints. Nothing has been played.

### Three facts found while planning it

1. **Instant spells ignore cover.** Inferno, Frost Nip and Stasis go through
   `SkillDelivery`'s `instant` handler, which applies the effect to the target
   with no sight check; only projectiles stop at walls. So "hide when the orb
   gets big" does not work against the 32% spell today (question 1). *The
   handler and the client targeter were re-read by the parent session.*
2. **A letter block is 6 studs, not 4** (`BLOCK_SCALE` 1.5), and blocks need
   10.4 studs between centres ([[systems/BlockSpawner]] § Spacing).
3. **Side finding, outside this plan:** the client's `findAutoTarget` scans
   `NPC`- and `Damageable`-tagged rigs and the boss, never players. Human
   duels may have no auto-target at all. To check with the two-client duel.
   *(Confirmed and fixed 2026-12-24: [[systems/AutoTarget]].)*

### Level pillars

| Pillar | Failed if |
|---|---|
| Read, hide, return | cover is over 2 s away anywhere in the midfield |
| Safe to spell, not to win | a player can damage the bot from full cover |
| Never starved | either side sees under 4 poppable letters for 5 s |
| Same for both sides | swapping sides shifts a bot-versus-bot win rate by over 5 points |

### Footprint and placement

Inner floor **136 (X) x 96 (Z)**, flat, mirrored on both axes except for the
return alcove. Centre **(-600, 203, -600)**; 203 is the floor top, matching the
hub ([[systems/Lobby]] § The hub, in the scene).

| Neighbour | Known position | Gap |
|---|---|---|
| Hub | south wall Z ≈ -42 | about 500 |
| `Duel1` / `Duel2` | X ≈ -1000, 80 wide; Z unverified | at least 265 on X alone |
| Default plaza | centre X 53, radius 150 | about 430 |
| `IslandGreybox` | centre Z 528 | about 900 |

Every gap is beyond the 150-stud target range and the 200-stud pop reach. The
first greybox step is to measure these in the place.

### Layout

Offsets are (x, z) from the centre. The human is west, the bot east.

```
1 char = 4 studs X, 1 row = 8 studs Z, +Z up
..................................
.......hhh..sssssssssss..hhh......
.......hhh...............hhh......
.............PP.....PP............
....H...S.................S.......
........S.mmm..ccccc..mmm.S..B....
........S.mmm..ccccc..mmm.S.......
....H...S.................S.......
.............PP.....PP............
.......hhh...............hhh......
R......hhh..sssssssssss..hhh......
..................................
H human pads   B bot pad   S home screens   P pillars   R return pad
h home letters   s lane letters   m mid letters   c centre letters
```

- **Pads:** human at (-50, ±12) facing +X; bot at (50, 0) facing -X. Both
  lines between them are blocked at spawn. There are two human pads because
  `SpawnManager` scores threats from the human-only roster and cannot avoid
  the bot; with both tagged pads in the west, the human always respawns at home.
- **Cover, six boxes, 8 high:** two home screens at (±36, 0), 4 x 8 x 28; four
  pillars at (±14, ±20), 4 x 8 x 12. Height 8 hides a body, is above the jump,
  and should leave the orb visible over the top (to check in step 3).
- **No `BreakableWall`:** `BreakableWallService` ignores non-boss sources, and
  permanent cover keeps balance runs comparable. *(Superseded 2026-12-25: at the
  user's request the cover breaks and regrows, [[systems/BreakableWalls]].)*
- **Lanes:** a centre lane 24 wide and exposed, two flanks 22 wide.
- **Cover distance:** the worst midfield spot is 27 studs from cover, about
  1.7 s at walk speed 16 (inferred). A T3 hold is 3 s.
- **Perimeter:** opaque walls, 16 high. No invisible colliders, which block
  taps ([[design/boss-arena]] § Fall containment). Flat floor: ledges add bot
  traps and perches.

### Letter economy

16 blocks, all on quotas, no `ColorOnly`, volume centres 12.5 above the floor
so bodies pass underneath.

| Zone | Offset | Size | `BlockQuota` | `LetterTable` |
|---|---|---|---|---|
| `Zone_Home` x4 | (±36, ±31) | 12 x 4 x 22 | 2 each | `Common` |
| `Zone_Lane` x2 | (0, ±37) | 38 x 4 x 10 | 2 each | `Standard` |
| `Zone_Mid` x2 | (±24, 0) | 8 x 4 x 12 | 1 each | `Standard` |
| `Zone_Centre` | (0, 0) | 16 x 4 x 16 | 2 | `Premium` |

- Each side has 4 home letters; 8 are contested. The bot never plans from the
  human's home letters and yields the contested ones; the human may take the
  bot's (question 2).
- The lesson in the layout: common letters at home, better ones in the open.
  `Premium` has no vowels, so the centre upgrades a word rather than supplying
  one.
- Zones are at least 11 studs apart and 6 from cover; quota volumes only check
  spacing against their own blocks, so these numbers matter.

### What it asks of the bot

- **Straight `MoveTo` is not enough** with six solid boxes, but
  `PathfindingService` is not needed. This amends § Body, brain, movement.
- **Goals** are clamped to x -20..62, z ±42, and rejected if they lie inside
  cover or a body-width sweep (radius 2.5) hits anything.
- **Twelve waypoints:** x {-24, 0, 24} by z {-32, 0, 32}, plus (50, 0) and
  (50, ±32). Every reachable spot has a clear straight line to at least one.
- **Stuck rule:** under 2 studs of progress in 1 s, go to the nearest visible
  waypoint. This also covers a cast Stone Wall.
- **Distance band:** 35–60 studs.
- **A new tag, `BotDuelSpawn`,** marks the bot's pad; `BotDuelService` reads it.
- The human has a refuge at (-44, 0) where the bot has no line to them and
  home letters are still in view (question 3).

### Scene-authoring checklist

Everything is anchored and carries `ArenaId = BotDuel1`, except the hub portal.

| Instance | Tag / attributes |
|---|---|
| Model `Workspace.BotDuelArena` | tag `ArenaSlot`; `ArenaId`, `Mode = PvPBotDuel` |
| `HumanSpawn_1`, `HumanSpawn_2` | tag `PvPArenaSpawn` |
| `BotSpawn` | tag `BotDuelSpawn` (new). Never `PvPArenaSpawn` |
| 9 `Zone_*` parts | tag `BlockSpawnVolume`; `LetterTable`, `BlockQuota`; `CanCollide` off, unrotated |
| `DeathZone`, 240 x 20 x 180, top 20 below the floor | tag `DeathZone`; `CanCollide` off, `CanTouch` on, transparency 1 |
| `LobbyReturnPad` at (-82, -38), in a 20 x 16 walled alcove off the west wall | tag `ModePortal`; `TargetArenaId = Lobby`, `ModeLabel = "Return to Lobby"` |
| `Workspace.Lobby.Portal_BotDuel.Pad` | tag `ModePortal`; `ArenaId = Lobby`, `TargetMode = PvPBotDuel`, `ModeLabel = "Bot Duel"`, `SignHeight = 38` under a 27-stud arch; no `TargetArenaId` |

`LobbyService` writes `Occupancy`, `Capacity` and `Waiting`. Put the hub pad at
least 44 studs from the other portals so panel ranges do not overlap.

### Greybox build order (stage 5; about 40 parts)

Stage 2 must land first, or the slot gets no session and
`scene_slots_have_sessions` fails.

1. Measure the hub arches, hub bounds and duel pads. *Check:* the gaps above hold.
2. Floor, walls, alcove, `DeathZone`. *Check:* jump and dash at every wall.
3. Six cover boxes. *Check:* raycast pad to pad at heights 2 and 5; cover cannot
   be mounted; an orb behind cover shows from a player camera.
4. Pads and the `ArenaSlot`. *Check:* the boot log shows the session and 2 spawn points.
5. Zones. *Check:* 16 blocks, no spacing warnings.
6. Return pad and hub portal. *Check:* hub → arena → hub; the Duel portal never
   sends anyone here.
7. Walk a rig through all waypoints. *Check:* no stalls.
8. **Save the place.** Geometry is not synced by Rojo.

Art pass, later: `Flagstone` floor, `Bedrock` cover (never tan Letterstone,
which reads as breakable), `Cliff` walls, `Kit_SetPieces` pads; hub lighting.

### Built (2026-12-24)

The greybox exists in Studio and is wired: `Workspace.BotDuelArena` (a Model
tagged `ArenaSlot`, `ArenaId = BotDuel1`, `Mode = PvPBotDuel`, pivot
(-600, 203, -600), 16 letters across 9 zones) and
`Workspace.Lobby.Portal_BotDuel` (pad `TargetMode = PvPBotDuel`). It is place
content, not on disk, and **the place has not been saved**.

Later the same day (stage I4) the Model moved to
`ServerStorage.ArenaTemplates.BotDuel` with `ArenaId = Template:BotDuel`; the
fixed arena `BotDuel1` no longer exists and each portal join clones one
(`BotDuel-<n>`, [[design/arena-instancing]] § Stages). The template and the hub portal were saved to Roblox as place version 654 on 2026-12-24 (a save, not a publish).

### Answers (user, 2026-12-24)

| # | Question | Decision |
|---|---|---|
| 1 | Should cover block instant spells? | **Yes, for everyone**, and the player must be told why the spell failed: "we need to provide feedback to players why their spell failed against another non boss target" (§ The sight rule) |
| 2 | May the human take the bot's home letters? | **Yes** |
| 3 | Is a safe home refuge acceptable? | **Yes** |
| 4 | One arena or two at launch? | **Neither as asked.** The user: "players should never have to wait for this kind of game mode". How to guarantee that is § No waiting, open |

### The sight rule (new work from answer 1)

A shared combat rule, so it is its own stage (1b in § Stages) and not part of
the bot.

- **Rule:** an instant spell released with no line of sight to its target is
  refused and costs no mana. Projectiles are unchanged; they already stop at
  walls.
- **Owner:** the cast validation the server already runs (`SpellCastValidation`,
  reached through the new `CastPipeline`), so players and the bot obey one
  check. The client must predict with the same test, or a refused cast shows
  as a silent desync ([[concepts/ClientServerPredictionParity]]).
- **Feedback:** the caster sees and hears why. Proposed: the charge orb breaks
  with a short "Blocked" label and a fizzle sound, and the target's outline
  dims while it is out of sight, so the player learns before releasing. The
  user asked for this against non-boss targets; whether the boss needs the
  same cue is to settle when it is built.
- **Reach beyond this mode:** it changes the boss fight (a player behind cover
  can no longer land Inferno or Stasis) and human duels. The fight simulator
  ([[design/ai-playtest]]) should be re-run with the rule before it ships, and
  the suites for `Skills` gain a case each way.

### No waiting (decided 2026-12-24: clone on demand)

One human fills a bot arena for up to 3 minutes plus the intermission, so one
arena means the second player waits. Three ways to make sure nobody does:

| | Way | Cost | Trade |
|---|---|---|---|
| A | **One arena per server seat, fixed in the scene.** Author one master arena and generate the copies with an Edit-mode script, on a grid with at least 300 studs between centres | Studio work only; no new code. The portal is already a pool portal, and a one-seat session takes a player the moment it is free | With as many arenas as the server has seats there is always a free one. The world grows by about 40 parts and 16 idle blocks per seat; a layout change means re-running the script |
| B | **An arena cloned on demand for each player, destroyed afterwards** ([[design/arena-instancing]] switch path A) | New code: a factory, `BlockSpawnerService` and the slot scan listening at runtime, teardown. That page estimates 4–5 days for human duels; here it is simpler, because the arena is made for one known player and no queue can pick it during teardown | Unbounded and tidy, but it reverses the 2026-09-20 decision to stay with fixed arenas, and every later arena-scoped system must handle add and remove |
| C | A reserved server per duel | About 2 weeks; cannot be tested in Studio | Out of proportion for a practice mode |

The parent session recommended A. **The user chose B (2026-12-24): clone an
arena on demand**, and asked for it to be planned by a separate session with
its own team, as a big item. That plan lives on [[design/arena-instancing]],
which this decision reopens for the bot duel. Until it lands, stages 1 to 4
and 6 do not depend on it: they can be built and tested against one
scene-authored arena, which then becomes the template the factory clones.

Since 2027-01-01 the template has eight invisible walls to 50 studs and a ceiling.
See [[design/boss-arena]] § Containment for Flame Cloak.

## Arena cloning (plan in, 2026-12-24)

Planned by a separate session with its own team; the plan is
[[design/arena-instancing]] § Bot duel: an arena cloned for each player. No
Studio instance was connected, so everything about the place file is unverified
and is that plan's first stage.

- **What other games do:** no published figure, and the official docs recommend
  neither reserved servers nor same-server cloning. Cloning in one server is a
  normal choice for a solo practice room: no loading screen, no teleport
  failure path, testable in a playtest.
- **Shape:** a template under `ServerStorage.ArenaTemplates.BotDuel`; a new
  `ArenaInstancer` clones it onto a 500-stud grid when a player uses the
  portal, capped at the server's seats plus 4 spare cells; the server asks the
  engine to stream the arena to the player (3 s timeout) before moving them; a
  1-second sweep closes any arena whose roster has emptied; one round per
  arena.
- **Size:** about 4 focused days, about 600 lines of code and 300 of tests, in
  five stages (I0 to I4).
- **Its five decisions were made by the user the same day**, all as
  recommended: template authored in Studio, one round per arena, 500-stud
  spacing, hold the player in the hub while the arena streams in, human duel
  pads stay fixed.

### Combined order

| Bot duel | Arena cloning | Note |
|---|---|---|
| 1, 1b, 2, 3, 4 | I0 (Studio spike), I1, I2 | Independent; can run side by side |
| | I3 (portal path) | Needs a one-seat mode; a test mode serves until stage 2 lands |
| 5 (the arena, greybox, as one fixed scene arena) | | The bot duel is playable here, with waiting |
| 6, 7 | | |
| | I4 (move the arena to the template) | After stage 5; from here nobody waits |
| 8 (tuning) | | |

### What the cloning plan corrects on this page

1. **`LobbyService` does change**, by about 60 lines: a branch for instanced
   modes, an `Instanced` attribute for the button copy ("Start"), an uncapped
   count, and a prune for portals that have left the workspace. § What the
   decisions change said it needed none; that held for a fixed arena only.
2. **`PvPBotDuel` must not inherit `PvPDuel`'s forfeit rule.** A roster below
   two ends a duel as `Forfeit` at once, and a bot duel's roster is always one.
3. **The brain's waypoints, goal clamps and refuge must be offsets from the
   arena Model's pivot, read each round**, never world coordinates and never
   cached at boot. § The arena already gives them as offsets from the centre.
4. **`BotDuelService` cleans up on the arena closing** as well as on round end.
5. **The `NPC` tag may hand the bot to `NPCService`,** which builds a set for
   every arena on `RoundStarted`. To settle in stage 4.

### Found on the way, outside both plans

- **A return pad inside an arena that runs rounds may do nothing today.** Read
  in `LobbyService`, not run: joining queues the player, and the flush then
  drops anyone whose session runs rounds. If so, it affects human duels and
  the boss arena now, and leaving a bot duel depends on fixing it. The cloning
  plan's Studio spike (I0) checks it.
- A dead player sent home appears to be loaded twice.
- `transferPlayer` has no stream wait; the wait added for cloned arenas would
  help every long transfer.

## Verified (2026-12-24)

- **Suites:** 174/175 on the gate run; the one failure, `NPC deals damage to
  player in Combat`, passed on an immediate re-run of the NPC suite alone
  ([[systems/Tests]]).
- **A live round in `BotDuel1`**, entered through the hub portal: the bot
  spawned at its pad, walked, collected letters and memorized YOW, TARN, INFER
  and WIRE in the first 90 s. It did not cast while the player stood behind the
  human-side screen; with the player in the open it cast Fireball (16 damage)
  and Frost Nip (5) within 60 s. The return pad sent the player to the hub and
  the bot was removed.
- **On a client** (child sessions): the "Blocked" orb and label behind a wall
  with no mana spent; a server-only refusal refunding; Inferno skipping a
  hidden dummy for a visible one; the nameplate "Scribble [BOT]"; a player
  Firebolt taking the bot 100 → 89.5 (the 1.5x handicap).
- **Two independent read-only code reviews:** no blockers; all findings fixed
  by the original writers.

**For stage 8 tuning:** the bot dealt about 21 damage in a minute to a player
standing in the open, and none while the player hid at spawn. `Screen_Bot`
hides 12 of the 16 letters from the bot's spawn.

**Second gate and client checks** (same day, after I4, the brain changes and
stage 7):

- **Suites:** 180/181; the one failure was a fault in the new
  `castpipeline_aim_point` test, and Skills re-ran 10/10 ([[systems/Tests]]).
- **Cloned arenas on a client** (one client, localhost): three joins, about
  0.07 s each, all parts present; the return pad mid-round removed the arena
  cleanly ([[design/arena-instancing]] § Stages).
- **A full round in a cloned arena**, player standing at spawn throughout: the
  bot hunted and landed Frost Nip at 88 s, Fireball at 142 s and Frost Nip at
  170 s (26 damage); a draw at the 180 s limit. It was in `think` in 27 of 36
  five-second samples.
- **Seen on a client** (build session): the charge orb and spell name in natural
  play; a loss reading "Winner: Scribble [BOT]" with the tip (player health set
  to 4 by hand); a freeze on the player (persona `Rusher`, both in the open);
  the shield bubble (bot `_shield` set by hand).

**For stage 8 tuning, from the second round:** about 26 damage in 3 minutes
against a passive player, so **the bot cannot win a round as tuned**; `think`
dominates (about 13.5 s a word for persona `Average`); the first cast comes
about 60–90 s in; a 3-stud aim error mostly matters against a moving player, and
at the full offset may make Firebolt (3-stud hit radius) miss often.

## Not verified

- The bot casting its own shield, and a deflection.
- A player win.
- The refuge spot.
- Two clients at once: separate arenas at the same time, no cross-targeting or
  popping, one leaving destroys only their own arena, effects and sounds do not
  cross, the portal's count.
- Real-network entry time.
- The late-refusal orb fix on a live client.
- The sight rule against the boss in its real arena; human against human.
- `BindToClose` cleanup.
- The boss-fight simulator re-run with the sight rule (**required before the
  rule ships**).

## Built differently from the plan

- The sight cue dims the caster's orb and names it "Blocked"; the target's
  outline is not dimmed.
- `bot_duel_rematch` is not sent: there is no rematch. No "played a bot first"
  field on the human duel start; `pvp_queue_after_bot` is sent instead, when a
  human duel starts for someone who has duelled the bot in that server.
- Not in the plan: the bot hunts for sight when it has a paid-for shot, stands
  still while popping, holds a full charge 0.5 s and publishes `BotState`
  ([[systems/BotDuel]] § The brain).
- No forfeit rule, and `allowsPvP = false`, so no third player can hurt the
  duellist.

## Found on the way

Open, none fixed:

- Human duels may have no auto-target (now [[design/no-wait]] § Stage 1, **built 2026-12-24**; the findings below describe the code before it): the client scans `NPC`- and
  `Damageable`-tagged rigs and the boss, never players. Not tried in play.
- The respawn `ForceField` does not stop spells ([[systems/Health]]
  § Protection). **Closed:** the `ForceField` was removed 2026-12-30 and a respawn
  gets `Protection`.
- `transferPlayer` has no stream wait; only cloned arenas wait for streaming.
- `PvPDuel.killLimits` keeps one entry for each arena closed mid-round. **Closed**
  2026-12-30: `RoundManager.disable` calls the mode's `onRoundEnd` for a round cut
  short.
- The server's damage log names a bot's or an NPC's source "Environment".
- A dead player sent home appears to be loaded twice.

Fixed in this work: a return pad inside a round-running arena did nothing
([[systems/Lobby]] § The queue). Using it in a human duel now ends the duel as
a forfeit.

## Tuning results (stage 8, 2026-12-24)

**Constants changed** ([[systems/BotDuel]]): `SEARCH_TIME_SCALE` 0.45 (new),
`PLAN_LENGTH_TRIES` 3 → 12, `REPLAN_SEC` 2 → 1, `CLEAR_AFTER_MISSES` 3 (new),
`SPARE_SHOT` Frost Nip (new), `DAMAGE_TAKEN_MULTIPLIER` 1.5 → 5. Two structural
fixes: it pops a letter after three failed searches, and casts Frost Nip as soon
as it can pay 5 instead of saving 10 blue.

**Against the scripted player (small samples):** Average wins 4 of 7 (target
about 65%), all 1–0 on the timer; the bot's first cast at a median 26 s (was
60); bot damage a minute 14.4 against Average and 21.1 against Novice; thinking
about 54% of the time (was about 80%); Novice 0 of 3 and never scores a defeat;
no round ended by score. The offline model was too generous to the player.

**Built after:** kill limit 1 for bot duels ([[systems/BotDuel]]).

**Scene (stage 9 shell pass).** A `Dressing` folder in
`ServerStorage.ArenaTemplates.BotDuel`: 122 instances, none collidable or
queryable, sight raycasts identical before and after, clone cost 0.94 → 3.83 ms;
182/182 suites with it in place. Also removed:
`Workspace.TEMP_IslandWalkthrough.TempIslandPad` (10 x 0.6 x 10 neon teal, at
(-715, 203.3, 28)); `TempReviewPad`, the only portal to the island boss arena,
and `TempIslandArrival` stay. Saved as place version 688 (TeamCreate save, **not published**;
publishing is the user's call), with the dressing and the pad removal.

## Chill and melt (2026-12-25)

The user played the duel, found Frost Nip too punishing and chose "Chill and
melt": a 3 s half-speed slow with casting open, and any red cast melts your own
ice ([[systems/SkillPipeline]] § Chill and melt). Bot spacing:
[[systems/BotDuel]]. The user has played it, and the build session saw one slow,
one red cast and one melt live. **Unverified:** two clients, a live player
melting a real Stasis, the refund when a freeze lands mid-cast, how readable
chilled and frozen are at duel distance, and the Wizard fight (the only boss that
freezes players, 1.5 s; no arena uses it). Next changes: [[design/pvp-spells]].

## Handicap with duel damage (2026-12-25)

Duel spells hit harder ([[design/pvp-spells]] § Stage 1 as built), so
`DAMAGE_TAKEN_MULTIPLIER` went from 5 back to 1.5. The tuning results above were
measured at the old damage and no longer describe the bot.

## Pick up here

The full list is [[design/build-plan]] § Pick up here. For this page:

1. **Two bot duels at once** with two clients: separate arenas, no
   cross-targeting or popping, one leaving closes only their own. The place is saved (version
   688, not published).
2. **The user's playtest** of the tuned bot (feel, Frost Nip freeze frequency,
   a novice's experience, loss-tip wording and whether 5 s is long enough) and of the dressed arena.
3. **Blocklist review** (`nimbalyst-local/blocklist-review.md`). The blocklist
   was approved because the bot spelled "SEX"; **built**, the list awaits review
   ([[systems/Dictionary]] § Blocked words).
4. **Second art pass** (cover, pads, letter zones) after the layout settles.
   Dressing must not block sight, stand on the floor or carry tags (§ Stages).

**Known weak:** a novice cannot score against the bot. Work through § Not
verified alongside these.

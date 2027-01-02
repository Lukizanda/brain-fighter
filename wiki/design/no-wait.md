---
type: design
description: The no-waiting criterion (user, 2026-12-24) — "people should be able to start playing the game without waiting". A read-only audit of every wait from Play to a round, a seven-stage plan and the user's five decisions. Stages 1 (human duels are not fightable, from code) and 2 (dead time) are built, with no two-client play yet; the rest is not started.
updated: 2027-01-03
---

# No Waiting

The criterion, in the user's words (2026-12-24): **"people should be able to
start playing the game without waiting"**.

Audit and plan by a read-only planning session ("No-wait audit and plan"),
2026-12-24, against commit `b5f2ed3`. "Verified" means read in the code or in
the open place file. **Nothing was played.** The user's answers are in
§ Decisions; where they change the plan, that section wins.

**Status (2026-12-24, end of day):** stages 1 and 2 are **built and
suite-tested**; stage 1 has **never been played with two clients**. Stages 3–7
are not started. The sections below up to § Decisions are the plan as written,
before stages 1–2.

## Pick up here

The full list is [[design/build-plan]] § Pick up here. For this page:

1. **Two-client human duel check** (seven steps): each spell both ways in the
   open; cover blocks the instant ones; no targeting in the hub or between boss
   teammates; targeting returns after a respawn; then swap roles.
2. **Confirm the reading** of answers 1 and 2 (§ Decisions).
3. **Set Maximum Visitor Count to 20** (decision 5).
4. **Build stage 3.** It needs a `Duel` template authored from the practice
   arena with pads on opposite sides, keeping the `ArenaSlot` tag and `Mode`
   ([[systems/AutoTarget]]). It shares `LobbyService` with boss-scaling stage 4,
   so the two take turns.

## Built

- **Stage 1:** [[systems/AutoTarget]] and the server's `mayTarget`
  ([[systems/SpellCastService]]); stored template copies are no longer hittable.
  The audit's claim was confirmed from the code.
- **Stage 2:** 5 s intermission, skipped for an empty roster; a short-handed
  countdown stops; "Back to the hub in…"; a late joiner gets the boss bar
  ([[systems/GameMode]], [[systems/Boss]]).

## Does the game meet it?

**Partly.** The bot duel ([[design/bot-duel]]) and the first boss entry on a
quiet server meet it. Four places do not:

- **A duel with no opponent:** no limit, and the player idles in the hub.
- **A duel with both pads busy:** about 3¼ minutes for each duel ahead.
- **The opponent leaves during the countdown:** the survivor stands on the pad
  until someone else queues.
- **The boss portal just after a round ends:** up to 17–25 s, even with the
  arena empty.

A bigger problem: **from the code, a human duel cannot be fought at all.** The
client's auto-target considers only `NPC`- and `Damageable`-tagged rigs and the
boss, never players (`src/client/SpellCastController/init.client.luau:82-136`),
so an enemy-targeted spell stops with "no target in range" (`:152-160`) unless
some other target is in range. **This is unverified in play:** the two-client
duel check has never been run.

## Audit

Line numbers are as of `b5f2ed3`. Files, under `src/`:
`server/GameMode/Scripts/GameModeService/{init.server,RoundManager}.luau`,
`server/GameMode/Scripts/SessionRegistry.luau`,
`server/Lobby/{LobbyService.server,QueueRules}.luau`,
`server/Arena/{ArenaInstancer,ArenaInstancerConstants}.luau`,
`server/Boss/BossService.server.luau`, `client/UI/BossHudGui.client.luau`,
`shared/GameMode/{GameModeConstants,Modes/PvPDuel,Modes/PvEBoss}.luau`,
`shared/Boss/BossConfig.luau`, `shared/Core/GameConfig.luau`.

| Where | Today | Worst-case wait | Verdict | Evidence | Basis |
|---|---|---|---|---|---|
| First join | Character loads on `PlayerAdded`; no round depends on it | Device load time | OK | `GameModeService/init.server.luau:184-189` | Verified; load time unknown |
| Hub, something to do | Pop, spell, cast at one dummy; 8 letters shared by everyone, 3 s refill | None when quiet | OK alone, weak when busy | `GameConfig.luau:39,57`; [[systems/BlockSpawner]] | Counts from the wiki; crowding inferred |
| Hub walk to a portal | About 135 studs to Bot Duel, 180–190 to the others | About 8–12 s at speed 16 | Not a wait, but slow | Place: `LobbySpawnPad_1`, the three portal `Pad`s | Positions verified, time calculated |
| Bot duel entry | Own arena, stream hold of at most 3 s, 5 s countdown | About 9 s | OK | `ArenaInstancerConstants.luau:43`; `GameModeConstants.luau:32` | Verified |
| Bot duel, again at once | Refused with "Last arena still closing" until the sweep runs | About 1–5 s, then press again | Minor violation | `QueueRules.luau:71-74`; `ArenaInstancer.luau:367-400` | Verified |
| Duel, no opponent | Queue holds until two are waiting | **No limit** | **Violates** | `LobbyService.server.luau:173-183` | Verified |
| Duel, both pads busy | A running duel takes nobody | **About 195 s per duel ahead** (5 + 180 + 10) | **Violates** | `RoundManager.luau:467-479`; `PvPDuel.luau:58-71` | Verified |
| Duel, opponent leaves in countdown | Round returns to waiting; survivor stays on the pad | **No limit** if nobody else queues | **Violates** | `RoundManager.luau:387-391` | Verified |
| Boss, round running | Joins at once; no player cap; boss health is not scaled | About 1 s | OK | `RoundManager.luau:462-474`; `BossConfig.luau:31` | Verified |
| Boss, late joiner | Gets the timer, but no boss bar until the boss is next hurt or changes phase. May land in the last seconds | None | OK, rough edge | `BossService.server.luau:234-248`; `BossHudGui.client.luau:95-115` | Verified |
| Boss, between rounds | Queues in the hub: 10 s intermission, up to 2 s of ticks, 5 s countdown | **17 s**; **25 s** on `IslandReview` (8 s entrance) | **Violates mildly** | `GameModeConstants.luau:7,17`; `BossConfig.luau:41`; `BossService.server.luau:317-343` | Verified |
| Boss, everyone left | The empty arena still runs its 10 s intermission | The same 17–25 s, for no reason | **Violates** | `PvEBoss.luau:89-91`; `RoundManager.luau:348-368` | Verified |
| After any round | 10 s result card, then the hub, then walk and countdown | About 25 s between bot duels | **Violates mildly** | `SessionRegistry.luau:111-133` | Verified, total calculated |
| Respawn | 4 s everywhere; the boss island adds a walk of about 30 studs | About 4–7 s | OK, a designed penalty | `GameModeConstants.luau:56` | Verified |
| Long moves (boss, going home) | No stream wait; the engine can pause the game on arrival | Unmeasured | Risk | `SessionRegistry.luau:364-410` | Missing wait verified; pause inferred |
| Solo player, empty server | Boss and bot duel work; Duel never starts | No limit in Duel | **Violates for Duel** | As above | Verified |
| Full server (60) | 4 duel, everyone else shares one boss arena with 40 letters (about 58 on the island) | Minutes for Duel | **Violates** | As above | Counts from the wiki; crowding inferred |

**Spot check (2026-12-24, wiki session):** the cited lines in
`SpellCastController`, `LobbyService`, `QueueRules`, `ArenaInstancer`,
`RoundManager`, `PvPDuel`, `PvEBoss`, `GameModeService`, `SessionRegistry`,
`BossService`, `BossHudGui`, `BossConfig`, the constants and
`GameStateGui.client.luau:49` were read at `b5f2ed3` and say what the audit
says. No server code tags a player character `Damageable` or `NPC`. The place
positions, the boss-island letter count and the hub distances were not checked.

## What cannot be removed

**A human duel needs a second human.** No plan removes that wait; it can only be
made shorter or playable.

## Staged plan

As proposed. Stage 4 is narrowed by § Decisions.

### Stage 1: make human duels fightable (S, blocker) — built, unplayed

- **Player experience:** spells lock onto the opponent.
- **Owner:** `SpellCastController`.
- **Change:** another player is a target only if they share my `ArenaId` and my
  arena's mode has `allowsPvP`. The slot-to-mode lookup in
  `ArenaLighting.client.luau:137-149` moves into `Arena.luau` so both use it.
- **Tests:** a duel opponent is picked; a boss teammate, a hub player and a
  player in another arena are not.
- **Risk:** targeting teammates in the boss fight, which the mode check prevents.
- **Then:** the two-client duel check (user-driven). It gates stage 3.

### Stage 2: remove dead time (S) — built

- **Empty rooms:** `RoundManager` ends the intermission as soon as the roster is
  empty.
- **Intermission:** 10 s becomes 5 s. The card says "Back to the hub in…",
  because "Next round in…" (`GameStateGui.client.luau:49`) is untrue.
- **Late joiners:** `BossService` sends current health and phase to a player who
  joins mid-fight.
- **Tests:** an empty roster skips the intermission; a roster with a player
  still gets the full one; late-join sync.
- **Risk:** a boss corpse still lingers 2 s, which the 5 s countdown covers.

### Stage 3: a cloned arena per human pair (M)

- **Player experience:** any two people who want a duel get one at once. Pads
  are never the limit.
- **Owners:** `ArenaInstancer` (arenas), `LobbyService` with `QueueRules`
  (pairing), `PvPDuel` (names its template).
- **Changes:** an instanced arena holds a list of players, and `enter` streams
  to all of them and rechecks each. Today any mode with an `arenaTemplate` skips
  the queue (`QueueRules.luau:47-56`); that must apply only to one-player modes,
  while two-player modes queue, pair, then open. If either drops out before the
  round is live, the arena closes and the other returns to the **front** of the
  queue, which also fixes the stranded survivor.
- **Reuses:** grid, stamping, lifecycle, sweep and teardown, unchanged
  ([[systems/ArenaInstancer]]).
- **Studio scene:** author `ServerStorage.ArenaTemplates.Duel`, remove
  `Workspace.DuelPads`, save the place. The bot template cannot be used as is:
  both human pads are on the same side.
- **Tests:** pairing order; one of two leaves during streaming; survivor
  requeued first; template valid; no arena left behind.
- **Risk:** teardown with two players in flight. Needs a two-client check.

### Stage 4: practise while you wait (M–L)

- **Player experience, as proposed:** press Duel. If someone is waiting, fight
  them; if not, go straight into a bot duel with the banner "Practising. Looking
  for an opponent". When one appears: "Opponent found", 3 s, then the human duel.
- **Rules:** pressing Duel is the consent. Practising players stay queued and
  can be matched with each other. A dead player moves only after respawning. If
  the bot round ends first, the player returns to the hub and the queue's 1 s
  tick opens another practice arena. The return pad means "stop looking" as well
  as "leave". The Bot Duel portal stays pure practice.
- **Bot arena:** nothing new. The roster empties and the sweep closes it; the
  new arena takes ownership at the transfer, which also removes the "still
  closing" refusal.
- **Queue state:** `transferPlayer` clears the queued flag and `PlayerState` can
  only say `InArena`, so `SessionRegistry`, already the only writer of those
  attributes, publishes two more: `QueuedFor` and `MatchStartsAt` (server time).
  A new `MatchQueueGui` only reads them.
- **Other files:** `LobbyService`, `QueueRules` (keep practising players when
  pruning), `ArenaInstancer` (allow entry from the player's own practice arena),
  `BotDuelAnalytics` (a "matched" outcome, so tuning data is not filled with
  false "abandoned" results).
- **Already covered:** health and energy reset when the human round starts.
- **Tests:** pairing two practisers; the opponent leaves during the notice; dead
  at match time; return pad cancels; no double ownership.
- **Risks:** a freeze or burn from the bot carrying into the countdown (clear or
  test it); losing a bot duel you were winning, which costs nothing because it
  is off leaderstats.

### Stage 5: Play again (M)

- **Player experience:** a button on the result card. Bot duel opens a fresh
  arena directly; Duel requeues; Boss keeps the player in for the next round.
- **Owners:** `LobbyService` for the request, `SessionRegistry` for who is sent
  home.
- **Reuses:** stage 4's arena-to-arena move. "One round per arena" still holds.

### Stage 6: stream ahead on every long move (S)

- Move `awaitStream` out of `ArenaInstancer` and use it for boss entry and for
  going home.
- Measure on a real connection first; localhost shows nothing.

### Stage 7: hub (S, Studio only) — done 2026-12-25

Done as part of the lobby rework ([[systems/Lobby]] § The hub, in the scene):
spawn 110 studs from the middle door, 24 letters, a second dummy, the
temporary pad removed, place saved.

- Move the spawn pads about 100 studs nearer the portals.
- Raise the hub from 8 letters to about 24 and add a second dummy.
- Remove the two `TEMP` pads at the boss-arena swap.
- Save the place.

### Order

| Can run in parallel | Must follow | Touches the Studio scene |
|---|---|---|
| Stages 1, 2 and 7 | 3 after 1; 4 after 3; 5 after 2 and 4; 6 after 3 | 3 and 7 |

- Stages 3–6 share `LobbyService`, `ArenaInstancer` or `SessionRegistry`, so
  they are built one at a time.
- Stages 3 and 7 need Studio free. Copy the bot template only after its dressing
  pass is saved ([[design/bot-duel]] § Stages).
- **The planner's smallest set that meets the criterion: stages 1–4.** Stages
  5–7 shorten the gaps between rounds.

## Not proposed

- **A boss arena per party (L).** Joining in progress already works. The island
  is wider than the grid was planned for, and word kits and fossil walls do not
  work in cloned arenas ([[systems/ArenaInstancer]]).
- **Matching across servers.** It needs teleports and loading screens, and
  practice already covers an empty server.

## Could not be determined

- Whether a human duel fails in play exactly as the code reads; it needs two
  clients.
- Real-network times: first load, arena streaming, and any pause on the long
  trip to the boss island and back.
- The server cost of many bot duels at once. The server size of 20 rests on
  content per player, not on a load test.
- How crowded a boss fight can get before it stops being fun; neither boss
  health nor letters scale.
- Current social-slot limits (the planner found only
  [2023 forum posts](https://devforum.roblox.com/t/experience-join-improvements-server-size-join-queues-and-social-slots-reservations/2294621)).
- Which boss arena will be live at publish: the main portal still leads to the
  old `Default` arena, and the island is behind a `TEMP` pad. **Resolved
  2026-12-25:** `Portal_PvE` targets `IslandReview` and the `TEMP` pad is gone
  ([[design/boss-arena]], noted 2026-12-30).

## Decisions (user, 2026-12-24)

| # | Question | Decision |
|---|---|---|
| 1 | No opponent yet | **Wait in the hub as today.** Not automatic practice, not an offer button. (The planner had recommended going straight into practice.) |
| 2 | An opponent appears while you are in a bot duel | **Move after a 3-second "Opponent found" notice.** |
| 3 | Human duel arena | **A copy of the practice arena with the pads on opposite sides** (16 letters), with its own look so it does not read as practice. |
| 4 | Boss fight | ~~**Stays shared**, joining in progress~~ **Replaced 2027-01-03:** a private copy per team, nobody joins later ([[design/team-gathering]]). |
| 5 | Server size | **20**, set by the user as **"Maximum Visitor Count"** in the Creator Dashboard. **Not done yet, as far as known:** the dashboard showed 50 (Studio reports 60). |

The planner's reasons for 20: one boss arena and one hub suit about 20 players;
a smaller cap makes a part-filled server score better in
[matchmaking](https://create.roblox.com/docs/matchmaking/scoring), where friends
outweigh every other signal by default and social slots keep room for them. No
code changes: the arena grid reads `MaxPlayers` at runtime.

**A later decision cuts against the criterion** (2026-12-24,
[[design/boss-scaling]]): once the boss is below 90% health, a clear majority of
fighters can refuse a joiner, who is then **locked out until the round ends**.
The user accepted this; friends and party members skip the vote.

### Reconciling answers 1 and 2

> [!NOTE]
> **An interpretation by the orchestrating session, awaiting the user's
> confirmation.**

Pressing Duel with nobody waiting leaves the player queued in the hub, as today;
nothing is automatic. The queue place is **kept** if the player then walks into
the Bot Duel portal themselves, and when an opponent appears they get the
3-second notice and are moved.

- **Stage 4 shrinks** from "Duel puts you in practice" to "your duel queue place
  survives a bot duel you chose". Today it does not: opening a practice arena
  leaves every queue (`QueueRules.luau:79`). The queue-state attributes, the
  notice, the arena-to-arena move and the "matched" outcome are still needed.
- The Bot Duel portal is no longer pure practice for a player who holds a duel
  queue place.
- Stage 5's "Duel requeues" no longer implies practice.
- **This does not meet the criterion by itself:** a player who presses Duel
  alone and does nothing still waits, with no limit.

---
type: design
description: Phase 6 plan (2026-08-20) — a welcome lobby and PvE/PvP mode selection. The finding is that mode choice is a session-container problem, not a menu problem; GameModeService and RoundManager are server-wide singletons. Decision = hub place with in-place arena zones, co-op queued PvE, 1v1 queued duels on a pad pool. Records what PvP needs that the lobby does not provide. Stage 6 (duels) shipped 2026-09-19.
updated: 2026-12-30
---

# Lobby & Mode Selection

Companion to [[design/build-plan]] Phase 6. Prompted by the decision to add a PvP
mode: players need somewhere to stand, and something to choose.

## The finding

A "welcome lobby" reads like UI work. It is not. It decomposes into three
separable things, and only one of them is expensive:

1. **A place to stand** — hub geometry, portals. Greybox work, see [[design/ArtDirection]].
2. **A selection mechanism** — already covered by [[concepts/BuilderConfigLayout]].
3. **A session container** — the thing that answers *which arena am I in, and what
   round state is it running*. This does not exist.

Today `GameModeService` + `RoundManager` are a **server-wide singleton**: one
round, one mode, everybody in it. `Modes/init.luau` registers exactly `NoOp`
after `FFADeathmatch` / `TeamDeathmatch` / `TeamService` were deleted in
`6610291`. `BlockSpawner` treats every tagged `BlockSpawnVolume` in the world as
one pool. That topology has no way to express "these three players are fighting
the boss and those two are duelling."

Mode selection is therefore a refactor of code that already exists, wearing a
menu as a hat.

## The decision: hub place with in-place arena zones

One `.rbxl`. A lobby zone plus arena zones in the same server; entering a mode
moves your character between zones, it does not leave the place.

**Rejected — multi-place + `TeleportService`.** The scalable answer, and the
wrong one right now. It needs three published places, a Rojo project per place,
shared code packaged rather than required, and cross-place identity. That last
one is decisive: [[design/persistence-progression]] is **Phase 5.5 and not
built**, so a player teleported today arrives with nothing. It also splits a
pre-soft-launch population across places, which makes a 1v1 queue unfillable.

**Rejected — whole-server mode vote, no hub.** The cheapest option: the lobby
becomes `RoundManager`'s `Waiting`/`PostRound` state with a vote UI, and the
whole server plays one mode per round. No per-arena refactor at all. Rejected
because it makes PvE hostage to PvP — a solo player in an empty server can never
start anything, and the mode you want is decided by whoever else logged in.

**Why the hub survives being outgrown.** Moving to reserved servers later
changes *where a session lives*, not *what a session is*. The session
abstraction below is the part that gets reused; the zone-vs-place distinction
sits behind it.

## Session model

A **session** is one mode instance bound to one arena slot, running its own
round lifecycle.

| Concept | Meaning |
|---|---|
| **Arena slot** | A physical, tagged region of the hub place. Fixed set, authored in Studio. Has an `ArenaId` attribute. |
| **Session** | `modeDef` + `slot` + roster + `RoundManager` state. At most one per slot. |
| **Queue** | Per-mode list of players who have opted in and are waiting for a slot. |

| **Registry** | `SessionRegistry` (ModuleScript, refactor chunk 8) — owns `sessions[arenaId]`, `playerSessions[player]`, `queued`; `create` / `destroy` / `transferPlayer` / `setQueued` / `forPlayer` / `forArena` / `rosterOf`. The only writer of the `ArenaId` / `PlayerState` attributes. |
| **Scores** | One `ScoreTracker` per session, constructed and owned by its `RoundManager` (chunk 8). A round start resets that roster and nobody else. |

`RoundManager`'s existing `Waiting → Countdown → Active → PostRound` machine is
the right lifecycle — it stopped being a singleton in stage 1. The timer and the
countdown are `timeLimit` / `countdownSec` on each mode's config (chunk 8 deleted
`ROUND_TIMER_ENABLED` and `ROUND_COUNTDOWN_ENABLED`): absent means no timer / no
countdown, which is what Lobby and NoOp say; the duel mode sets both.

### Slot allocation

- **PvE — one boss arena, co-op.** `minPlayers = 1`, and everyone queued at round
  start goes in together. A solo player therefore never waits: they queue, the
  round starts, they fight. This is the resolution of "queued PvE" that keeps one
  code path with PvP without stranding lone players — the alternative, a private
  boss arena per player, needs an arena pool sized to the server.
- **PvP — a pool of duel pads, 2 authored for v1.** 1v1 means two players occupy
  a slot and everyone else waits, so the pad count is the concurrency limit.
  Queue holds when all pads are busy; the portal shows the wait.

Two pads is a guess, not a measurement. It is the cheapest number that isn't 1
(where a single duel blocks the whole server) and it is authored geometry, so
raising it later is Studio work plus a tag, not code.

## Mode selection UX

**Diegetic portals, not a menu screen.** Two physical portals in the hub, each
with a floating sign. Reasons: it matches the chunky-lowpoly read of
[[design/ArtDirection]], it costs no new UI mode in a game whose verbs are all
single taps (the same argument that reshaped [[systems/ChargeCast]]), it gives
queue counts a place to live, and walking somewhere teaches better than clicking
somewhere.

The HUD's only job is a small confirm/cancel panel on approach — built with
Builder + Config + LayoutManager like everything in `src/client/UI/`.

**Live queue counts on the PvP portal** (`2/2 duelling · 1 waiting`). A portal
with no numbers on it reads as broken when nobody else is on.

## Player state

Each player is `InLobby | Queued | InArena`. This is the gate a lot of existing
systems need and currently lack.

**Revised 2026-09-07 — the lobby teaches the full loop**, so the suppression
list is much shorter than first planned. What stays on screen is everything the
core verb touches; what hides is round and competition chrome:

- **Hidden in lobby:** health bar, `BossHudGui`, `DamageFeedbackGui`,
  `KillFeedGui`, `ScoreboardGui`, `RoundTimerGui`, `GameStateGui`,
  `DeathScreenGui`, `TeamScoreGui`
- **Live in lobby:** letter tiles, `MemorizeButton`, `SpellMenuGui`,
  `MindFullIndicatorGui`, `DashButtonGui` (`BuffTrayGui` was listed here until it was removed, 2026-12-30)
- `BlockTapController` — live in the lobby; lobby blocks need no special case

The mechanism is [[concepts/HudGate]]: a declared policy per element, made a
**required argument** on `HudLayoutManager:register` so a new HUD element cannot
silently leak into the lobby. Six GUIs own their own `ScreenGui` rather than
registering, and are gated on `.Enabled` through the same policy table.

## In the lobby for v1

- **Tutorial entry** — [[systems/Tutorial]] (Phase 5.3) gets a natural front door.
- **Settings access** — cut in refactor chunk 12 (F25): `SettingsMenuGui` wrote
  attributes nothing read. [[design/refactor-plan-2026-09]] filed a tracker
  item (BRA.21) for a real settings surface when one is needed.
- **Practice blocks + a target dummy** — the lobby teaches the **whole** loop:
  tap a block, buffer letters, memorize for real energy, cast at a dummy. The
  earlier "buffer but grant no energy" plan taught the setup without the payoff,
  and was specifying the wrong seam anyway — energy is granted at memorize, not
  at pop, so there was no per-block grant to suppress. Lobby blocks are just
  blocks. The dummy is a `Damageable`-tagged model; `DeathHandler` already
  clones a template and respawns it, so it is Studio work rather than code.
- **Live queue counts** — above.

**Not in v1:** the word-PB / progression board. It depends on Phase 5.5
persistence. Leave wall space for it.

## What this does *not* unblock

The lobby is worth building now — it also serves PvE, the tutorial, and later the
progression surface. It is **not** the PvP critical path, and shipping it must not
be mistaken for shipping PvP.

| Blocker | State |
|---|---|
| ~~**Spell damage does not respect the PvP gate**~~ | **Closed 2026-09-08** (refactor chunk 4). Every spell now goes through `applyDamage.process`, and the gate is `allowsPvP` on the mode config, resolved through the victim's session — see § PvP gate below. |
| ~~**Client-trusted affordability**~~ | **Closed 2026-09-08** (refactor chunk 6). `EnergyLedger.checkCast` prices every cast from validated memorizes, the ledger resets per round, and `EconomyConstants.ENFORCE = true` refuses casts a player provably never earned — see [[systems/SpellCastService]] § Validated memorize. |
| ~~**Round timer / countdown off**~~ | **Closed 2026-09-09 / 2026-09-19.** Refactor chunk 8 moved both onto the mode config (`timeLimit`, `countdownSec`); `PvPDuel` sets both (stage 6). |
| **Contested blocks** | Closed by Phase 5.7 stage 4 — noted here because it was PvP-only and unreachable in solo play, which is the class of bug this phase will keep finding. |

**Sequencing consequence:** Phase 6 stages 1–5 (container + arenas + broadcast +
hub + PvE) are safe to build against the current trust model, because PvE co-op
cheating is self-cheating. Stage 6 (duels) should land **after** Phase 5.4.
*(Gate judged met on 2026-09-19: validated memorize with `ENFORCE = true` is the
affordability check a 1v1 needs. Stage 6 shipped the same day.)*

## PvP gate (2026-09-08)

Decided as Q2 of the [[design/system-audit-2026-09]] and landed in refactor chunk 4. Whether player A may damage player B is **a property of the mode B is playing under**, so that a duel and the lobby can coexist on one server:

- `GameModeDefinition.getConfig().allowsPvP: boolean?` — absent means false. `LobbyMode` and `NoOpMode` say false; `PvPDuel` (stage 6) says true.
- `SessionRegistry.allowsPvPFor(victim)` answers from the **victim's** session — the victim is by definition in the arena the hit happened in. A player with no session yet (before boot) gets `false`. (Chunk 4 shipped this as an `AllowsPvP` BindableFunction bound by `GameModeService`; chunk 8 deleted it in favour of the module.)
- `HealthService` injects that answer into `applyDamage` as `allowsPvPFor(victim)`; `applyDamage.process` drops player-on-player damage when it is false. Self-damage, NPC-on-player and player-on-NPC are never gated.

`GameConfig.PLAYER_VS_PLAYER_ENABLED` is deleted. The round timer/countdown flags follow it onto the mode config in chunk 8 (Q7).

**Charge tier stays client-trusted (Q4(a), 2026-09-08).** `SpellCastService` takes the client's `tier` and does not check the hold duration against `chargeTimeFor(tier)`; a client that lies about charging buys itself *speed*, not mana, because it still pays `spec.cost` out of a ledger it had to earn. Accepted as a known tell-skip for now and to be revisited once duels are actually playable — see [[systems/SpellCastService]] § "Not checked: hold duration".

## Interface note

`GameModeDefinition` is kill-centric: `onPlayerKill`, `scoreLimit`,
`checkWinCondition(scores)` over kills/deaths/assists. That fits a duel almost
unchanged. It fits a boss fight badly — modelling "the boss died" as a player
kill is the kind of bend that reads fine for one mode and rots on the third.
Add an objective-shaped win condition rather than overloading kills.

## Broadcast audience

*Added 2026-08-20 after stage 1 shipped.* `RoundManager`'s `FireAllClients` was
not a one-off — it was the first of a class, and the original stage table treated
it as a detail. **Seventeen** `FireAllClients` sites remain in `src/`. They do
**not** all matter equally, and the split is by what the *consumer* does with the
payload, not by which system sends it:

| | Sites | With two arenas live |
|---|---|---|
| **Screen-space (HUD)** — 9 | `BossPhaseChanged` ×3 (`BossService` 73/84/109) + `BossHealthChanged` ×3 (85/94/108) → `BossHudGui`; `ScoreUpdate` ×1 (`ScoreTracker` 140) → `ScoreboardGui`; `KillFeed` ×2 (149/265) → `KillFeedGui` | **Broken.** A duellist gets the boss's health bar on screen and the boss room's kill feed. Position is irrelevant — it's a GUI. |
| **World-space (VFX)** — 8 | `VfxBroadcast` ×5, `VfxBroadcastService` ×1, `SkillDelivery` ×1, boss windup (`BossStates` 176) | **Costs, doesn't break.** Particles spawn at a world position, so a player in another arena never sees them — but pays to instantiate them. |

**Only the HUD half is Phase 6 work** (stage 3 below). The VFX half is a
throughput problem owned by [[systems/VisualEffects]]' `PERF` guardrails, which
already exist and already budget per-effect; routing them per-roster would add a
roster lookup to the hottest path in the game to save work the distance culling
mostly saves anyway. Recorded here so the next person to grep `FireAllClients`
doesn't have to re-derive which of the eleven are load-bearing.

**Update 2026-12-30 (audit S5).** The counts above are as of 2026-08-20. Outside
the dev harness, the only `FireAllClients` calls left in `src/` are in
`VfxBroadcast`, so the screen-space half is closed. The world-space half was
measured in one bot duel: 46 world-VFX remotes to one client in 99 s (0.47/s,
about 30 B/s; `point` 22, `collect` 22, `attached` 2; none farther than 400
studs, the player being in that arena). With N concurrent arenas each client
receives (N-1) times that from arenas it cannot see and instantiates the effects
anyway: `WorldVfxController` has no distance cull, so the "distance culling
mostly saves" above does not mean the client skips them. **Decision: no change
before launch**, as the cost is small at expected concurrency. The cheapest
future fix is a client-side cull in `WorldVfxController` against
`ARENA_ROLLOFF_MAX_DISTANCE` (400, `VfxConfig`), or a
`BroadcastAudience.forArena` audience if payloads gain an `arenaId`.

`DevSmokeTestKillFeed.server.luau` also has three sites. It is a dev harness —
leave it.

## Stages

| Stage | Item | Gate |
|---|---|---|
| 1 | ✅ **Done 2026-08-20 (`b38a99c`).** `RoundManager.new(deps)` with `arenaId`, a roster and `:disable()`/`:destroy()`; `GameModeService` owns `sessions[arenaId]` + `playerSessions[player]`, one `Default` session at boot. Per-roster `FireClient` landed with it, and `_waitForPlayers` gates on roster count. **Diverged from plan:** `task.cancel` was removed rather than kept — the old `stop()` never cleared `roundThread` on natural exit, so a second `stop()` would have thrown; a `_generation` counter checked at each await point covers the overlap case cancel was there for. Verified by a client-side listener plus a two-session disjoint-roster cross-talk test. | — |
| 2 | ✅ **Done 2026-08-20.** `ArenaId` attribute on `BlockSpawnVolume`; `BlockSpawner.new(opts)` is one pool per arena with `:disable()`/`:destroy()`, and `BlockSpawnerService` groups the tagged volumes by id. `SpawnManager` resolves per arena via `registerArena` + `getBestSpawn(player, arenaId)`. New shared `GameMode/Arena.luau` holds the `ArenaId` / `Default` / `SpawnTags` vocabulary. **The subtle part was density:** `count = density × volume / 1000` summed *every* tagged volume, which is the right answer for one arena and the wrong one for two — verified per-arena with two probe pools resolving to 10 and 5 rather than 15 each. **Absent `ArenaId` resolves to `Default`**, because the shipped arena's eight volumes are tagged but unattributed and requiring the attribute would have emptied it silently. The three new spawn tags are declared but nothing carries them yet. | — |
| 3 | ✅ **Done 2026-08-20.** All nine HUD sites route through a new `shared/GameMode/BroadcastAudience.luau` — a late-binding pointer at `GameModeService`'s session tables, resolved per fire. `ScoreTracker` and `BossService` both needed it because neither *holds* a roster the way `RoundManager` does. **The boss judgement call:** rather than thread a session through `BossService` (a refactor stage 5 immediately redoes), it resolves `Arena.idOf(BossPoint)` — one attribute read per boss cycle, roster resolved per fire. Fallback on an unresolved lookup is *everyone* (pre-stage-3 behaviour) plus a throttled warn, never an empty audience. **Deliberately incomplete:** ScoreTracker's scores are still server-wide, so another arena's names still appear on the scoreboard — only the audience moved, since the payload shape is frozen for `ScoreboardGui`/`KillFeedGui`. VFX lane untouched as planned. **Not fully verified:** the two-session disjoint-roster test did not run (MCP `start_stop_play` wedged); single-session boot is clean. | Before stage 6 |
| 4 | **Hub greybox + player state.** Lobby arena slot with its own session, `transferPlayer`, hub greybox, two portals, practice blocks, `InLobby/Queued/InArena` and the HUD suppression table above. Lands as 4a/4b/4c — see § Stage 4 detail. | — |
| 5 | ✅ **Done 2026-09-19.** `Modes/PvEBoss.luau` runs the shipped `Default` arena (registry default + `ActiveGameMode`): 5 s countdown, 300 s clock, ends on the new `BossDefeated(arenaId)` Bindable or an emptied roster, no winner credited. Mode callbacks carry the arena id; `RoundManager.onIntermissionEnd` → `SessionRegistry.sendRosterHome`; `LobbyService` refuses joins during PostRound. Verified: Multiplayer suite 7/7 (three new `pve_*` tests) and one playtest — portal → countdown → boss stamped `Default` → `RoundTimerGui` at 4:45 → server-side kill → `Win condition met` → NPC set + boss cycle torn down (no respawn) → 10 s → `Transferred Default → Lobby`, `PlayerState=InLobby`, combat HUD disabled. See § Stage 5 detail. | — |
| 6 | ✅ **Done 2026-09-19.** `Modes/PvPDuel.luau` on two scene-authored pads (`ArenaSlot` tag + `ArenaId`/`Mode` attributes → sessions at boot): exactly two (`minPlayers = maxPlayers = 2`, a capped round fills before it starts), `allowsPvP = true`, kill limit and clock as Workspace tunables (`DuelKillLimit`, `DuelTimeLimitMin`, fallback 3 / 3 min), leaving is a forfeit. The portal queue is real: `TargetMode` pool portals, intake only when a pad can start, 1 s flush; stage 5's PostRound refusal became a queue. Outcome ids on `RoundEnded` and the PostRound payload drive the card copy (`BOSS DEFEATED`, `OPPONENT LEFT`, …); `RoundTimerGui` ported; round-start heal. Gate judged met by the user: validated memorize with `ENFORCE = true`. See § Stage 6 detail. | — |
| 7 | **Wiki + tests.** ✅ *GameMode page rewritten 2026-09-09 (chunk 8) off its NoOp-only record; session lifecycle tests landed as `Suites/Multiplayer/{sessions_isolate_scores, transfer_moves_roster_and_attributes, registry_views_agree}`.* `wiki/systems/Lobby.md` written 2026-09-20 → [[systems/Lobby]]. **Stage 7 done; Phase 6 closed.** | — |

*Stage numbering changed 2026-08-20: broadcast audience inserted as the new stage
3, pushing hub/PvE/duel/wiki from 3–6 to 4–7. Stages 1 and 2 are unmoved.*

## Stage 4 detail

*Planned 2026-09-07.* Stage 4 is the largest stage in this phase because it is
the first one a player can see. Four decisions were taken before writing it, and
they are what make the rest of the stage mechanical.

### Decision 1 — the lobby is an arena slot with a session

Rejected: "the lobby is the absence of a session" (`playerSessions[player] ==
nil`). It looks cheaper and is not. Stages 1–3 spent their whole budget making
*arena id* the key that spawns, block pools and broadcast audiences agree on; a
lobby with no id puts a `nil` branch back into every one of them, and the
practice blocks — which are `BlockSpawner` output like any other block — would
have no pool to belong to.

So: `Arena.LOBBY_ID = "Lobby"`, a `Modes/LobbyMode.luau`, and a second session
created at boot. The lobby session is **created but never `start()`ed**, which
is how it runs no round without `RoundManager` learning what a lobby is. That
needs one new field on the mode config, `runsRounds: boolean`, because
"GameModeService should skip `start()` for this mode" is a property of the mode,
not something to special-case on an arena id.

The payoff is that the interesting primitive falls out for free:

```lua
GameModeService.transferPlayer(player, targetArenaId)
```

Remove from one roster, add to another, restamp the player's attributes, respawn
at the target arena's pads. Stage 5 (queue → boss arena → back) and stage 6
(queue → duel pad → back) are both *calls to this function*. Getting it built and
exercised in stage 4 is most of why stage 4 is worth doing before the modes
exist.

### Decision 2 — the portals really move you, against the NoOp mode

The stage table said "still `NoOp` behind the portals", which reads as: press the
portal, become `Queued`, nothing happens. That leaves `InArena` unreachable, and
`InArena` is the state the entire HUD suppression table is written against — it
would ship unverified and then be debugged in stage 5 alongside brand-new mode
code.

Instead the PvE portal transfers into the existing `Default` session. That
session runs `NoOp`, so there is no boss and nothing to win, but the player
crosses the boundary for real: roster moves, arena id changes, combat HUD comes
back, blocks in that arena become poppable and grant energy. A return pad carries
them back. The mode is still `NoOp`; the *transfer* is not.

The PvP portal enqueues honestly. Zero duel pads are authored in stage 4, so the
queue holds and the sign reads `0/0 duelling · 1 waiting`. That is a real queue
with a real answer, not a stub — stage 6 authors two pads and the same code
starts dequeuing.

### Decision 3 — player state lives on the Player instance

`PlayerState` (`InLobby` / `Queued` / `InArena`) and `ArenaId` are written by the
server as **attributes on the `Player` instance**. No remote, no handshake, no
join-order race: attributes replicate to every client automatically and are
readable the moment a client asks. `Arena.idOf` already reads an `ArenaId`
attribute off scene parts, so the same word means the same thing on a player.

This also answers the portal signs. Occupancy and queue length go on the portal
part as attributes; the sign is a client-built `BillboardGui` that reads them.
Zero remotes on the whole read path.

### Decision 4 — portal confirm is a Builder panel, not a ProximityPrompt

Per § Mode selection UX. A `ProximityPrompt` has nowhere to put
`2/2 duelling · 1 waiting`, and it is a visual language nothing else in this game
speaks. `PortalPanelBuilder` + `PortalPanelConfig` + a client coordinator, the
same triple as every other surface.

**The client does not decide anything.** The panel fires a `PortalRequest` remote
naming the portal; the server re-checks that the player is `InLobby` and actually
standing near that portal before transferring. A client-trusted portal is
precisely the class of bug § What this does *not* unblock is about.

### Sub-stages

Stage 4 lands in three commits, in this order, each independently verifiable.

**4a — session container (server only, no geometry).** ✅ **Done 2026-09-07.** `Arena.LOBBY_ID`,
`Arena.STATE_ATTRIBUTE`, `Arena.PlayerState`; `Modes/LobbyMode.luau` +
`runsRounds` on the mode config; `GameModeService` creates the lobby session at
boot, joins players to it instead of `Default`, and gains `transferPlayer`.
Verified by attribute reads and a scripted transfer — no world changes needed.

*Known trap:* the respawn loop in `onPlayerAdded` only fires when
`isPlayerRoundActive(player)`. A player who dies in the lobby is therefore never
respawned at all today. 4a rewrites that gate as "has a session", resolving the
arena through the existing `arenaIdForPlayer`.

*Shipped, with two consequences worth writing down.* Verified live: a joining
player reads `PlayerState=InLobby ArenaId=Lobby`, `TransferPlayer:Invoke` moves
them to `InArena`/`Default` and back, and an unknown arena id is refused rather
than silently dropping the player out of every roster.

**The arena round no longer starts on its own.** `_waitForPlayers` gates on
roster count, and the Default roster is now empty at boot, so the arena sits in
`WaitingForPlayers` until somebody transfers in. That is correct — it is what
"a round is a session, not a server" means — but it changes what three HUD
scripts see: `GameStateGui`, `RoundTimerGui` and `DeathScreenGui` all key off
`roundState`, and a lobby player now receives no `GameStateChanged` at all. They
are on 4c's suppression list anyway. Nothing in the gameplay chain — blocks,
energy, casting, boss — turned out to be coupled to round state, which is why
this was safe to land before the HUD work.

**A session left empty mid-round stays Active.** Transferring the last player
out does not end the round. Harmless for `NoOp`; stage 6 must not inherit it, or
a duel pad will never free. It belongs to the mode's win condition, not to
`transferPlayer`, so it is deliberately not fixed here.

*Also deliberate:* the transfer **pivots** the character rather than reloading
it. Reloading is the more obvious "fresh start" but it resets health, drops the
equipped Tool and rebuilds every `ResetOnSpawn` ScreenGui, on a path a player
crosses repeatedly. Restoring health belongs to a mode's round start, where it
can mean something.

**4b — the hub.** ✅ **Done 2026-09-07.** `Workspace.Lobby` greybox authored via MCP under a
`ChangeHistoryService` waypoint: floor and walls, two portal pads with arches,
`LobbySpawn` pads, a small `BlockSpawnVolume`, a `Damageable` target dummy, and
a `LobbyReturn` pad inside the existing arena. All tagged and
`ArenaId`-attributed. The existing `Arena.SpawnZone.SpawnLocation` stops being
where players land — 4a shipped with no lobby pads authored, so both arenas
currently resolve through `SpawnManager`'s misconfigured-scene fallback to the
same `SpawnLocation`, and a transfer moves a player's roster without moving
their body.

*Revised 2026-09-07, and it got smaller.* 4b was planned to stamp `ArenaId` onto
every spawned block so `BlockShootService` could refuse lobby blocks energy and
reject cross-arena pops. Both halves are now dropped. The first because
[[concepts/HudGate]] § Practice blocks established that the player-facing grant
happens at **memorize**, not at pop — there was no per-block grant to suppress,
and since the lobby grants real energy, lobby pops must reach the shadow ledger
too or the memorize they feed becomes unaffordable when `ENFORCE` flips. The
second because the hub sits hundreds of studs from the arena and
`BlockShootValidation.checkRange` already refuses a pop at that distance; an
arena-id check would be a second lock on a door that is shut. Lobby blocks are
ordinary blocks, and 4b is Studio work plus tags.

*Shipped.* Hub origin `(-600, 202, 28)`, floor top at `y = 203` to match the
arena plaza, 533 studs clear of the nearest arena block volume. 140 × 140 walled
shell with corner pillars, two portal arches (`ModePortal`-tagged pads carrying
`TargetArenaId` / `ModeLabel` / `Occupancy` / `Capacity` / `Waiting`, the last
three declared empty for 4c to write), five `LobbySpawn` pads, a 70 × 20 × 56
practice-block volume, a target dummy, and a `LobbyReturnPad` in the arena.
Verified live: `[Lobby] registered with 5 spawn points`, `[Default] registered
with 1`, `2 arena(s): Default=40, Lobby=8`, and a transfer now moves the body
— `(-650, 207, 28)` ↔ `(257, 206, 26)` — where in 4a it moved only the roster.

**The spawn change had two halves, and only one is obvious.** Disabling
`Arena.SpawnZone.SpawnLocation` is what makes Roblox's own initial spawn land a
joining player in the hub. The non-obvious half is that the arena's pad *also*
had to be tagged `FFASpawn`: `SpawnManager`'s `SpawnLocation` fallback is
deliberately **not** arena-filtered (it is the misconfigured-scene path), so
with `Default` still resolving through it, adding a `SpawnLocation` to the lobby
would have made the hub a candidate arena spawn and teleported arena players
into it. Both arenas now resolve by tag and neither reaches the fallback.

**The dummy cost no code, as predicted.** `DeathHandler` logged `Created
template for 'TargetDummy'` on sight and `HealthService` adopted it. Two notes:
`HealthService` sets it to its own 100 HP, overriding the 200 authored on the
rig — the health system owns that number, which is correct. And the
`DamageableTemplates` copy in `ServerStorage` draws its own `Damageable
initialized` line, because `HealthService` scans the tag rather than the
workspace. Cosmetic, pre-dates this stage, left alone.

**Found by screenshot, not by log:** the block volume was originally centred on
the hub and swallowed the dummy, so blocks spawned in front of the one thing
you are meant to cast at. Server logs were clean throughout. The dummy moved
north to `(-570, ., 80)` and the volume's z-extent pulled back to `[0, 56]`.

**The geometry lives in `BrainFighter.rbxl`, not in git** — Rojo maps only
`ReplicatedStorage`, `ServerScriptService`, `StarterGui` and `StarterPlayer`, so
`Workspace.Lobby` is safe from a sync deleting it, and equally is not versioned
until the place file is saved and committed. Same as the arena greybox it sits
beside.

**4c — what the player sees.** ✅ **Done 2026-09-07.** HUD suppression per [[concepts/HudGate]]: a
required policy argument on `HudLayoutManager:register` for the nine
region-registered elements, and `HudGate.bindScreenGui` for the six that own
their own `ScreenGui`. That page owns the design and the per-element policy
table; this one owns only the fact that stage 4c is when it lands.

Also 4c: `PortalPanelBuilder` + `PortalPanelConfig` + `PortalPanelGui`, the
portal sign billboards, the `BlockTapController` read of `PlayerState` (not a
`GuiObject`, so outside HudGate), and `EnergyReservoirs:reset()` cleared by the
client on the transition into `Active` — see [[concepts/HudGate]] § Resolved.
That last one is not a lobby bug: `RoundManager._activeRound` resets scores and
not energy, so round 2 of any session already inherits round 1's mana. The
lobby only makes it visible.

*Shipped, and the interesting part was a Roblox detail.* Verified client-side,
which is the only verification that counts here: in the hub the health bar,
kill feed, boss HUD, scoreboard, game state and damage feedback are all off
while the buffer, memorize button, spell menu, MindFull indicator and buff tray (removed 2026-12-30)
stay live; walking a portal turns the first set back on. `LobbyService` logged
the whole loop — `took Boss Fight -> Default`, `took Return to Lobby -> Lobby`,
`queued for Duel (position 1)`, `left the queue`, and
`Portal refused ... out of range (80 studs)`.

**The bug worth recording: property-changed signals are deferred.** HudGate
tells its own writes from the owner's so it can suppress without revealing. The
first implementation set an `applying` flag around the write and cleared it
immediately after — but Roblox fires `GetPropertyChangedSignal` deferred, so the
flag was already false when the handler ran. The gate read its own suppression
back as *the owner wanting the element hidden*, and nothing ever came back on
entering an arena. The first playtest showed a correct lobby and an arena with
no health bar. The fix keys off the gate's state at the time of the write
instead of a flag: with the gate open the gate never writes, so any change is
the owner's; with it closed, a value going **true** can only be the owner and is
recorded, and a value going false is assumed to be ours.

**The second bug worth recording: `Tween:Cancel()` re-fires `Completed`.**
Found in play 2026-09-10. Declining a portal with "Not now", stepping off the
pad and stepping back on showed no panel at all — and the same happened on any
second approach, dismissal or not. `PortalPanelBuilder:setShown(false)`
connected a `Completed` handler that hid the frame, and `setShown(true)`
cancelled that tween to start the fade in. Roblox fires `Completed` again on
`Cancel()` — with `Enum.PlaybackState.Cancelled`, and even for a tween that had
already finished naturally — and, being deferred, it landed just after
`Visible = true` and just before the show tween moved `BackgroundTransparency`
off 1. The stale handler's "am I fully faded?" guard therefore read true and hid
a panel on its way in. The tell is a frame at the panel's normal transparency
with `Visible = false`: the fade ran, the frame was not on screen. Fix: hide
only on `Enum.PlaybackState.Completed`, and disconnect the handler before
cancelling so a stale fade cannot speak after its turn. Sibling of the deferred
`GetPropertyChangedSignal` bug above — same lesson, different signal. The
dismissal bookkeeping in `PortalGui` (`dismissedPortal`, cleared on walking out
of range) was correct throughout.

**`LobbyOnly` has no users, and the reason is the return pad.** The policy table
assigned the portal panel `LobbyOnly`, which is wrong the moment the arena
contains a portal of its own. The panel is `Always`; **proximity** decides
whether it is on screen and the arena check decides which portals are near you.
The enum value stays for a surface that really is lobby-only.

**Two non-findings that look like findings.** `DashButtonGui` stays hidden in
both zones — it is touch-only and its owner never asked for it, which is the
"never reveals" rule doing its job rather than a gate failure. And
`RoundTimerGui` returns early on `ROUND_TIMER_ENABLED = false`, so it has no
ScreenGui at all today; its binding is correct and dead until stage 6 turns the
timer back on.

The return pad moved from 17 studs off the arena spawn to 52, onto the bridge:
arriving in the arena inside the return prompt's range greeted the player with
"Return to lobby".

### Verification

`start_stop_play` has wedged repeatedly, so stage 4 is designed to need **one**
playtest, not a loop. Everything 4a asserts is an attribute, so it is checkable
by a probe script rather than by eye. The one thing that genuinely requires a
client is HUD suppression, which is verified the way this project verifies
anything player-facing: a client-side visibility count and a client screenshot,
never a server log. Two playtests maximum before escalating.

### Deliberately not in stage 4

- **Real queue dequeuing.** No pads exist to dequeue into (stage 6).
- ~~**ScoreTracker's server-wide scores.** Still stage 5.~~ Closed 2026-09-09
  (refactor chunk 8): one tracker per session, broadcasting to its own members.
- **Tutorial entry.** Wall space is left for it; [[systems/Tutorial]] is 5.3.
- **The progression board.** Blocked on Phase 5.5 persistence.

## Stage 5 detail

*Planned 2026-09-16, after Phase 7 closed.* Stage 5 turns the shipped arena
from an idle No-Op round into a co-op boss fight with a beginning and an end:
portal → countdown → boss → defeat or timeout → back to the hub. Almost all
of it is server-side wiring over pieces that already exist; the mode file
itself is small.

### Decision 1 — the PvE arena is the shipped `Default` slot

The PvE portal already carries `TargetArenaId = Default`; the `BossPoint`,
the eight `BlockSpawnVolume`s and the `FFASpawn` pads all resolve to `Default`
through the unstamped-means-Default reading in `Arena.idOf`. Authoring a
second arena would be a Studio afternoon for no design payoff until a second
concurrent PvE slot is wanted, which nothing asks for yet. So `Default` *runs*
`PvEBoss`: the `ActiveGameMode` attribute is set to `PvEBoss` and the
registry's `DEFAULT_MODE` moves with it, so a fresh `.rbxl` without the
attribute still boots into the fight. `NoOp` stays registered — the three
Multiplayer suite tests build their own `TEST_ARENA` sessions on it and the
attribute can still select it for an idle server.

The cost is a name: the PvE arena is called `Default`. `Arena.SpawnTags.PvEArena`
stays declared and unused; the mode's `spawnTag` is `Arena.SpawnTags.Default`
because that is the tag the scene carries. Renaming is a Studio change the
day a second slot exists, not a code change now.

### Decision 2 — the objective is a Boss-domain signal, and modes learn their arena

`GameModeDefinition` is kill-centric: `checkWinCondition(scores)` sees only a
score table. A boss dying is not a player kill and must not be modelled as one
(build-plan Phase 6 § Interface change). Two small changes:

- **`BossDefeated` BindableEvent** in `shared/Boss/BossEvents/` beside the
  three RemoteEvents, fired by `BossService` from the `Died` handler with the
  arena id. Boss owns the fact that a boss died; the mode only listens. It
  lives in the shared folder so the mode module — which sits in
  `ReplicatedStorage` like its siblings — never reaches into
  `ServerScriptService`. A server-fired Bindable is inaudible to clients,
  which is fine: the HUD already gets the phase-0 sentinel.
- **Mode callbacks gain the arena id.** `onRoundStart(arenaId)`,
  `onRoundEnd(arenaId)` and `checkWinCondition(scores, arenaId)`. One mode
  table serves every session running that mode, so without the id a mode
  cannot keep per-session state. `Lobby` and `NoOp` ignore the extra argument.

`PvEBoss` keeps `defeated[arenaId]`, cleared on `onRoundStart`, set by the
Bindable, read by `checkWinCondition`. It also returns "end" when the score
table is empty — the roster left — which is the stage-4a trap ("a session
left empty mid-round stays Active") closed where 4a said it belonged: in the
mode's win condition. `getRoundLeader` returns nil: co-op has no leader.

Timing: `BossService` schedules a respawn `respawnDelaySec` (5 s) after death;
`RoundManager` polls the win condition every second and `RoundEnded` cancels
the pending respawn through `stopArena`. Four seconds of margin, no new
coupling. If `respawnDelaySec` ever drops near 1 s this needs revisiting.

### Decision 3 — the fail state is the clock, not a wipe

Players keep respawning after `respawnTime` as they do today; there is no
team-wipe rule. Instead `PvEBoss` sets a finite `timeLimit`
(`GameModeConstants.PVE_ROUND_TIME_LIMIT_SEC`) and a short `countdownSec`
(`PVE_COUNTDOWN_SEC`) so a group taking the portal together lands together.
Timeout → `getRoundLeader` → nil → round over with no winner. This is the
first mode with a `timeLimit` since the global flag was cut, so
`RoundTimerGui` goes live for the first time; it is the one HUD element still
hand-built (chunk 12 loose end) and this stage is where any drift shows.

A wipe rule can be added later as a second reason for `checkWinCondition` to
say "end"; nothing here precludes it.

### Decision 4 — "back to the lobby" is a session-registry hook, not mode code

`RoundManager` deliberately knows nothing about lobbies (stage 4a), and a mode
should not be transferring players. `SessionRegistry.create` already builds
each `RoundManager`'s dependency table; it gains an `onIntermissionEnd`
callback that `RoundManager` fires once the PostRound wait finishes while the
session is still live. The registry's callback transfers every roster member
to `Arena.LOBBY_ID`. The lobby never runs a round and `NoOp`'s never ends, so
neither ever fires it; only modes with a finite round do. The loop then
re-enters `_waitForPlayers` with an empty roster, the boss is already gone
(torn down on `RoundEnded`), and the next portal join starts a clean round.

### Decision 5 — drop-in co-op, closed during the intermission

> **Replaced 2027-01-03:** no dropping in; teams gather at the door ([[design/team-gathering]]).

A player taking the PvE portal while the round is `Active` transfers
immediately and joins the fight in progress — that is what "a lone player
never waits" costs, and it is what makes co-op free. The one bad window is
`PostRound`: a transfer there lands in an arena about to bounce everyone
home. `LobbyService.onJoin` refuses while the target session is `PostRound`,
through the existing `refuse()` path — which today only logs on the server;
the panel gives no reason. Surfacing it, and holding the player in the
portal queue to flush on the next `WaitingForPlayers`, is stage 6 work,
where queues have to become real anyway.

### What the player sees

Countdown banner, then `RoundTimerGui` counting down, boss health bar, and on
defeat or timeout the `GameStateGui` round-over card. That card reads
"No winner" for a boss kill because the payload has no outcome field — the
honest copy is "BOSS DEFEATED" / "TIME'S UP", and it is a small follow-up on
`GameStateChanged` + `GameStateConfig`, not part of this stage.

### Sub-stages

*Status (2026-09-19): 5a–5c done and verified — suite 7/7, one playtest of the
full portal → boss → lobby loop. See the stage row above for the observations.
Studio: `Workspace.ActiveGameMode` was `TeamDeathmatch` (stale since `6610291`)
and is now `PvEBoss`; no undo waypoint was available from the MCP context, and
the `.rbxl` needs saving.*

**5a — mode + interface (server only).** `Modes/PvEBoss.luau`, the two PvE
constants, the arena-id argument on the three callbacks, `BossDefeated` event
+ `BossService` fire, `onIntermissionEnd` hook and the registry's transfer
callback, `LobbyService` PostRound refusal, `DEFAULT_MODE` flip. Tests in
`Suites/Multiplayer/`: `pve_round_ends_on_boss_defeated`,
`pve_round_ends_on_empty_roster`, `pve_intermission_returns_roster_to_lobby`.

**5b — Studio + playtest.** `ActiveGameMode = PvEBoss` on Workspace (under a
waypoint; the `.rbxl` needs saving). One playtest: lobby → portal → countdown
→ boss spawns with `ArenaId=Default` → `RoundTimerGui` visible → (defeat via
the harness or timeout) → `RoundEnded` → transferred to `Lobby`, `PlayerState`
back to `InLobby`, combat HUD gone.

**5c — wiki.** [[systems/GameMode]] modes table, [[systems/Boss]] lifecycle +
the "Round integration" future-work item closes, this page's stage row,
build-plan, `log.md`.

### Deliberately not in stage 5

- Portal queue flushing (stage 6).
- Team-wipe fail state.
- Outcome copy on the round-over card.
- A second PvE arena slot, or renaming `Default`.

## Stage 6 detail

*Planned and shipped 2026-09-19, the day after stage 5.* Stage 6 turns the PvP
portal's honest-but-empty queue into duels: two authored pads, a mode that
needs exactly two, a queue that fills a pad only when it can start it, and a
round-over card that finally says what happened. Three calls were the user's
(decisions 4, 5 and the round-start heal); the rest fell out of the session
model stages 1–5 built.

### Decision 1 — duel pads are scene-authored slots

`Arena.SLOT_TAG = "ArenaSlot"`. A Model carrying that tag plus `ArenaId` and
`Mode` (a key from `Modes/init.luau`) attributes gets a session at boot:
`GameModeService.createSceneSlots` walks the tag and calls
`SessionRegistry.create` for each, after the code-created Lobby and Default
sessions. The mode lookup is `Registry.find`, which is strict — an unknown key
warns and creates nothing, because a pad silently running the boss fight
would be worse than a pad that does not exist.

`Workspace.DuelPads/{Duel1,Duel2}` are the two pads, 80 × 80 greybox at
`x ≈ −1000` (west of the hub, out of sign range): floor, low walls, corner
pillars, two `PvPArenaSpawn` pads at opposite ends, a `BlockSpawnVolume` (a
duel is still a spelling fight — 5 blocks each), a `DeathZone` under the
floor, and a `LobbyReturnPad` portal on the north side with a neon marker.
Every part carries `ArenaId`. Authored via MCP under a `ChangeHistoryService`
waypoint that, as in stage 5, returned nil from the bridge — so no undo, and
the `.rbxl` needs saving. Lobby and Default stay code-created: whether they
exist is not configurable.

**Dressed 2026-12-30** as the school's match court (`tools/levelart/duel/dress.luau`;
art in each pad's `Dressing` folder): navy end west, teal end east, tall windows,
trusses, a double door in place of the neon marker. The greybox parts, tags and
collision are unchanged. The art on the wall line **collides on purpose**: the
player's camera only stops at visible colliding parts, and without it a duel
opened with the camera behind a crest board.

The payoff of stages 2, 9 and 11 showed here: block pools, the boss and NPC
sets are all scene-gated (a tagged volume, a `BossPoint`, patrol markers in
the arena), so the pads got letter blocks and nothing else with no code.

### Decision 2 — roster bounds live on the mode config, and a capped round fills before it starts

`ModeConfig.minPlayers?` (absent → `MIN_PLAYERS`) and `maxPlayers?` (absent →
unbounded). `RoundManager.minPlayers()` replaces the global gate in
`_waitForPlayers`, and the loop re-checks it after the countdown — a
duellist stepping back onto the return pad during the 5 s would otherwise
have handed the other a win on the first Active tick; instead the session
logs "Roster fell to 1 during the countdown — back to waiting".

`RoundManager.freeSeats()` is the one rule the queue asks: `PostRound` → 0
(about to bounce everyone home, stage 5 decision 5); no `maxPlayers` →
unbounded (drop-in co-op); capped and `WaitingForPlayers` → the empty seats;
capped and running → 0. That last case is the sentence in bold: nobody lands
in a duel already under way.

### Decision 3 — one queue, two portal shapes

A portal with `TargetArenaId` names one session; a portal with the new
`TargetMode` attribute (`Lobby.Attributes.TargetMode`, `"PvPDuel"` on the
duel pad) names every session running that mode — `candidateSessions`,
sorted fullest-first so a pad someone left during its countdown is topped up
before a fresh one opens. Both shapes go through the same queue: Join
enqueues, the portal is flushed at once, and a 1 s heartbeat
(`Lobby.QUEUE_FLUSH_SEC`) keeps flushing, because sessions open on their own
clock and nothing in `RoundManager` announces it server-side.

The intake rule is `intake(session, waiting)`: the session's free seats, but
only when the queue can bring it to its minimum. Two seats and one player
waiting is zero — the wait is better spent in the hub with the practice
blocks than alone on an empty pad, and it is what makes "a group taking the
portal together lands together" true for duels. The boss portal falls out of
the same rule: `minPlayers` 1, unbounded seats, so anyone moves the moment
the arena is not between rounds. Stage 5's `PostRound` *refusal* is gone —
the player queues and flushes on the next `WaitingForPlayers`, which is
exactly the follow-up decision 5 named.

`Capacity` is now published by `LobbyService` rather than authored: the sum
of `maxPlayers` across the portal's sessions when every one is capped
(`0/4 in` for two pads), 0 — uncapped — otherwise. `Occupancy` is the roster
count across them.

### Decision 4 — leaving is a forfeit (user, 2026-09-19)

`PvPDuel.checkWinCondition`: a kill at the limit → that player, `ScoreLimit`;
a roster below `DUEL_PLAYERS` → the survivor, `Forfeit`; an empty roster →
nobody, `Abandoned`. The return pad and a disconnect are the same event to
the score table, so one rule answers both of this page's open questions and
frees the pad within a second. On the clock, `getRoundLeader` credits the
kill leader (`TimeUp`) or nobody (`Draw`), including at zero kills.

Rejected: voiding the round (a duel nobody can lose), and holding the
survivor on the pad for a new opponent (more queue code, and a half-empty pad
blocks the pool).

### Decision 5 — the kill limit and the clock are designer tunables (user)

`workspace.DuelKillLimit` and `workspace.DuelTimeLimitMin`, read by
`PvPDuel.getConfig()` with `DUEL_KILL_LIMIT = 3` and `DUEL_TIME_LIMIT_MIN = 3`
as fallbacks when the attribute is absent or not a positive number — the
`ActiveGameMode` mechanism again. The limit is snapshotted per arena on
`onRoundStart`, so retuning mid-duel changes the next duel, not the one being
fought. Both attributes are set on the place at their defaults.

### Decision 6 — the round says why it ended

`GameModeConstants.RoundOutcome` ids: `BossDefeated`, `BossSurvived`,
`ScoreLimit`, `Forfeit`, `TimeUp`, `Draw`, `Abandoned`.
`checkWinCondition` gained a third return and `getRoundLeader` became
`(scores, arenaId) → (leaderId?, outcome?)`; `RoundManager` substitutes
`TimeUp` for a nil time-out outcome, fires `RoundEnded(winnerId, winnerName,
arenaId, outcome)` and puts `outcome` on the PostRound payload. `PvEBoss`
reports `BossDefeated` / `Abandoned` / `BossSurvived`.

Client side, `Hud/RoundOutcomeCopy` is the one place the ids become words —
"BOSS DEFEATED" / "The boss is down", "OPPONENT LEFT" / "Winner: X", "TIME'S
UP" / "Draw" — shared by `GameStateBuilder.setOutcome` (replacing
`setWinner`) and the timer strip, so the two surfaces cannot drift. This
closed stage 5's "No winner after a boss kill" follow-up.

`RoundTimerGui` was ported to `RoundTimerBuilder` + `RoundTimerConfig` in
the same commit — the last hand-built HUD element from refactor chunk 12 —
and now attaches the HUD scale like its five siblings.

### Also — full health on round start (user)

`HealthService` listens to `RoundStarted` and heals every living roster
member to `MaxHealth` through `applyDamage.heal` with cause `round_start`,
so `Humanoid.Health` keeps its one writer. Every mode, not just duels: a
duellist arriving at 30 HP from a previous round would fight at a
disadvantage nobody chose, and a boss party deserves the same start. Dead
members are skipped — the respawn owner is about to hand them a body.

### Verification

Multiplayer suite 10/10 — `duel_win_condition`, `duel_waits_for_two` and
`scene_slots_have_sessions` new. One playtest, read from the client VM where
it counts: boot created `Duel1`/`Duel2` sessions (`need 2`, 2 spawn points
and 5 blocks each, no boss, no NPCs); Join on the duel pad → `PlayerState =
Queued`, sign `0/4 in - 1 waiting`, panel `Leave queue`, player still in the
hub; cancel → `InLobby`, `Waiting = 0`; the boss portal → transferred at
once through the same queue path (`took Boss Fight -> Default`), 70 → 100 HP
at round start (`Environment healed … cause=round_start`), the ported strip
at `4:59`; a server-side boss kill → card `BOSS DEFEATED` / `The boss is
down` / `Next round in 3...`, strip matching; intermission → `Transferred
Default → Lobby`, both ScreenGuis gated off, sign back to `0 inside`. The
1v1 itself needs two clients and is user-driven — the snippet and the log
lines to expect are in `nimbalyst-local/stage6-duel-two-client.md`.

### Deliberately not in stage 6

- **Spectating** for waiting duellists.
- **A refusal reason on the panel.** With `PostRound` now queueing, the
  remaining refusals (range, wrong arena, unknown portal) are all cases the
  client already declines to offer.
- ~~**`wiki/systems/Lobby.md`** — still stage 7.~~ Written 2026-09-20 → [[systems/Lobby]].
- **A bigger pad pool.** Asked 2026-09-20: should a new pad be created when
  the hub is busy? Decision: no — stay single-server with scene-authored
  pads and author more when a playtest shows the queue backing up. The two
  switch paths (in-server cloning, reserved servers) are costed in
  [[design/arena-instancing]].
- **The charge-tier hold check** (Q4(a), 2026-09-08) was explicitly deferred
  "until duels are actually playable". They are now; it is the next
  trust-model item to re-judge, and it belongs to [[systems/SpellCastService]].

## Milestone

Two clients join, land in the lobby with no combat HUD, pop a practice block,
and walk to different portals. One fights the boss solo while the other waits at
a full duel pad and can see why. Both return to the lobby when their round ends,
and the server never had more than one session per slot.

## Open questions

- ~~**Does leaving mid-round forfeit?**~~ *Resolved 2026-09-19 (user): yes —
  the survivor is credited (`Forfeit`) the tick the roster drops below two.
  See § Stage 6 detail, decision 4.*
- ~~**What happens to a duel when one player disconnects?**~~ *Resolved
  2026-09-19: the same rule — a disconnect and the return pad are the same
  event to the score table.*
- **Spectating.** Free tension-builder for waiting duellists, or a whole feature.
  Not scoped here.
*(Resolved 2026-09-07 — lobby energy carryover. Answer: reset at round start,
not at arena entry. Folded into § Stage 4 plan step 5.)*

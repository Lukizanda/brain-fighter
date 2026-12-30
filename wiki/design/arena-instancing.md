---
type: design
description: Arena instancing. **Plan of 2026-12-24 (decided by the user; I1-I4 built the same day, live for the bot duel, checked on localhost with one client; two-client check and real-network timing open):** the bot duel clones its arena on demand for one known player and destroys it afterwards, so nobody waits. Holds the answer to "what do most Roblox games do", the template and its ArenaId stamp, the grid and cap, the lifecycle from portal to teardown, every arena-scoped system re-verified against the code with file:line, the teardown order, streaming, tests, five stages (about 4 days) and the open decisions. Below it, unchanged, the 2026-09-20 record for human duel pads (decision then: stay with fixed scene-authored pads; that still holds for `Duel1`/`Duel2`).
updated: 2026-12-30
---

# Arena Instancing — scaling the duel pool

Companion to [[design/lobby]] (stage 6, the pad pool) and [[systems/GameMode]]
(sessions, `ArenaId` scoping). Prompted by the question "if the hub is busy,
should a new duel pad be created so nobody waits?" asked the day after stage 6
shipped. **Decision (user, 2026-09-20): stay single-server with scene-authored
pads for now.** This page exists so the switch, if it ever comes, is a
bounded task rather than a rediscovery.

**Reopened 2026-12-24 for the bot duel only.** The user chose on-demand cloning
for [[design/bot-duel]] ("players should never have to wait for this kind of
game mode"). The plan is the next section. Everything from § The three Roblox
patterns down is the September record and is unchanged; where the new plan
found it out of date, the new section says so.

## Bot duel: an arena cloned for each player (plan, 2026-12-24)

**Status (2026-12-24): I1–I4 built; the path is live for the bot duel.** I0's
client half is closed for localhost only, the two-client check has not been run,
and the place with the template is saved as version 654, not published (§ Stages). The code as built is on
[[systems/ArenaInstancer]]; the plan below is as written before the build,
except § Stages' status table and note, and § I0 measurements.

The plan was written by a planning session with three read-only subagents (code
audit, lifecycle audit, Roblox docs research) with no Studio instance
connected, so its statements about the place file were unverified then. Code
references were read before the build; paths are under `src/`.

### What most Roblox games do

**Short answer: there is no published figure, and the official docs do not
recommend one pattern. Both are normal. For a small room for one player on the
server they are already on, cloning in the same server is the ordinary choice,
and it is the right one here.**

| Statement | Basis |
|---|---|
| Roblox documents reserved servers for "private matches, co-op sessions, or any scenario where you control who joins" | Official docs, [teleport-private-servers](https://create.roblox.com/docs/projects/teleport-private-servers) |
| Roblox also documents the same-server move: a character "about to teleport by `CFrame` change to another player's house in a distant location" with the destination pre-fetched | Official docs, [streaming techniques](https://create.roblox.com/docs/workspace/streaming/techniques) |
| Teleports "can still fail at the last moment without throwing an error", and reserved-server failures "benefit from retries" | Official docs, [teleport](https://create.roblox.com/docs/projects/teleport) |
| No official page says which pattern to use for per-match arenas | Searched, none found |
| Developer Forum advice for duels is split between "send the fighting players to a reserved server" and "clone that map, and pivot it" | DevForum, thin: scattered replies, no consensus thread |
| Tycoon plots, obby practice rooms, 1v1 pads and private rooms are commonly built inside one server; large matches and separate maps (dungeons, round-based games) commonly use reserved servers | **General knowledge, no source found** |
| Which named games use which pattern | **Not verified.** The September table below names three games; no source was found for any of them |

Why cloning fits a solo practice room: no loading screen, no teleport failure
path, no second place to publish, the player's energy and HUD state stay in
memory, and it can be tested in a Studio playtest. What it costs is that every
arena-scoped system must cope with an arena appearing and vanishing, which is
the rest of this section. A reserved server would add a loading screen each
way to a mode whose first pillar is "never wait".

Two corrections to the September record, from the current docs:

- `TeleportService:ReserveServer` is deprecated ("no longer supported"); the
  current form is `TeleportAsync` with `TeleportOptions.ReservedServerId`.
- "Teleports cannot run in a Studio local server" is out of date: "You can
  test `TeleportAsync()` teleports in Studio's Test and Team Test modes
  without publishing your experience." The 2-week estimate for path B rested
  partly on that.

### How this differs from the September path A

| September (human duel pads) | Bot duel |
|---|---|
| A queue decides when a pad is needed | The arena is made for one known player, at their request |
| A warm pool and an idle timeout | No pool: make on request, destroy when empty |
| Teardown races the queue picking the same pad | No queue ever offers an instanced arena, so that race does not exist |
| `BlockSpawnerService` listens for `BlockSpawnVolume` tags | An explicit open/close call per arena (below), because a pool needs all its volumes at once and teardown must be ordered |
| Streaming not considered | Streaming is on in this place and is the main new risk |

### Design in one picture

```mermaid
sequenceDiagram
    autonumber
    actor P as Player (in the hub)
    participant L as LobbyService
    participant I as ArenaInstancer (new)
    participant A as ArenaLifecycle (new)
    participant B as BlockSpawnerService
    participant R as SessionRegistry
    participant D as BotDuelService

    P->>L: PortalRequest(portal, "join")
    L->>L: cooldown, validate (unchanged)
    L->>I: open(mode, player)
    I->>I: free cell, clone template, stamp ArenaId, PivotTo, parent
    I->>R: create(arenaId, mode), session:start()
    I->>A: opened(arenaId, model)
    A->>B: build and start the pool
    I->>P: RequestStreamAroundAsync(spawn, timeout)
    I->>I: revalidate the player
    I->>R: transferPlayer(player, arenaId)
    Note over R,D: Countdown, Active, PostRound. The roster goes home, or the player leaves
    I->>I: sweep sees an empty roster
    I->>A: closing(arenaId)
    A->>D: stop the brain, destroy the rig
    A->>B: pool:destroy(), unregister
    I->>R: destroy(arenaId)
    I->>I: model:Destroy(), cell quarantined, then free
```

### Ownership

| Thing | Owner | Lives in |
|---|---|---|
| Which instanced arenas exist, their cells, their state, opening and closing them | `ArenaInstancer` (new module) | `src/server/Arena/ArenaInstancer.luau` |
| Cell allocation, quarantine, the cap (pure) | `ArenaGrid` (new) | `src/server/Arena/ArenaGrid.luau` |
| Stamping and validating a template (pure over a Model) | `ArenaTemplate` (new) | `src/server/Arena/ArenaTemplate.luau` |
| "An arena opened / is closing" callbacks | `ArenaLifecycle` (new) | `src/server/Arena/ArenaLifecycle.luau` |
| Stride, columns, origin, timeouts, quarantine | `ArenaInstancerConstants` (new) | `src/server/Arena/ArenaInstancerConstants.luau` |
| Block pools, including making and destroying one at runtime | `BlockSpawnerService` (existing owner) | `src/server/BlockSpawner/BlockSpawnerService.server.luau` |
| Whether a mode's arenas are instanced, and from which template | the mode config: `arenaTemplate: string?` | `GameModeDefinition.luau`, `Modes/PvPBotDuel.luau` |
| Who may use a portal; choosing the instanced path | `LobbyService` (existing owner) | `src/server/Lobby/LobbyService.server.luau` |
| Sessions and moving players | `SessionRegistry` (unchanged API) | |
| The bot's rig and brain, removed on `closing` | `BotDuelService` ([[design/bot-duel]]) | |

`ArenaLifecycle` is a plain module holding callback lists
(`onOpened(fn)`, `onClosing(fn)`), called synchronously in a `pcall` each. It
is deliberately **not** a `BindableEvent`: teardown order matters, and a
deferred signal would run the listeners after the Model is gone. (A deferred
signal already cost one test on this project, [[design/ai-playtest]].)

### The template and its ArenaId (question 2)

- **Where:** `ServerStorage.ArenaTemplates.BotDuel`, authored in Studio and
  saved in the place file. Rojo maps neither `Workspace` nor `ServerStorage`
  (`default.project.json`), so the template is place-file content, like all
  other geometry, and Rojo never touches it. `ServerStorage` does not
  replicate to clients (official docs), so an idle template costs clients
  nothing. Bot-duel stage 5 authors the arena in `Workspace`; stage I4 moves
  it. The alternative, building it from a layout table in git, is open
  decision 1.
- **The trap:** `Arena.idOf` reads the attribute on the instance itself and
  returns `"Default"` when it is missing; it does not walk ancestors
  (`shared/GameMode/Arena.luau:88`). So a clone needs its id on **every**
  tagged part, and any part that misses it silently joins the boss arena.
- **A second trap:** `CollectionService:GetTagged` returns tagged instances
  outside `Workspace` too (inferred, to confirm in I0).
  `BlockSpawnerService.collectVolumesByArena` (`BlockSpawnerService.server.luau:81`)
  has no `IsDescendantOf(workspace)` check, so a tagged template in
  `ServerStorage` would be read at boot. `createSceneSlots`
  (`GameModeService/init.server.luau:85`) and `LobbyService.livePortals`
  (`:243`) already filter.
- **So:** the template carries a sentinel `ArenaId = "Template:BotDuel"` on
  every part that will need one. `ArenaTemplate.stamp(clone, arenaId)`
  rewrites every descendant (and the root) that has the attribute, **before**
  the clone is parented, so no listener ever sees the sentinel in `Workspace`.
  `ArenaTemplate.validate(model)` runs once at boot and fails loudly if any
  descendant carrying an arena tag (`ArenaSlot`, `PvPArenaSpawn`,
  `BotDuelSpawn`, `BlockSpawnVolume`, `DeathZone`, `ModePortal`,
  `BreakableWall`, `ArenaEntryPad`, `ArenaArrivalPoint`) has no `ArenaId`, or
  if the model has no pads; an invalid template makes the portal refuse rather
  than send someone to a broken arena.
- **Ids:** `BotDuel-<n>` from a counter that only goes up. An id is never
  reused, so a late timer holding a dead arena's id can never act on a new
  arena. Cells are reused; ids are not.
- **The clone keeps the `ArenaSlot` tag and `Mode` attribute** on its root.
  The client's `ArenaLighting` reads them
  (`client/Arena/ArenaLighting.client.luau:137,188`), and
  `scene_slots_have_sessions` stays true because a clone has a session for as
  long as it is in `Workspace`.
- **Not in the template:** `Damageable` dummies (`DeathHandler` respawns a
  clone into a captured parent, `server/Health/Scripts/DeathHandler.server.luau:129-155`),
  word kits and fossil walls (their watchers only start if a boot pool needs
  them, `BlockSpawnerService.server.luau:194,201`). The designer's layout has
  none of these.

### Placement (question 3)

- **Grid:** cells on one plane at the hub's floor height. Cell 0 is the
  designer's position, centre (-600, 203, -600). Rows grow toward -Z; columns
  alternate around X = -600. `GRID_COLUMNS = 6`.
- **Stride: 500 studs on both axes.** The floor is 136 x 96 with a return
  alcove off the west wall, so the nearest two arenas have at least 360 studs
  of empty space between floors. That clears both ranges that ignore arenas:
  client auto-target at 150 studs (`client/SpellCastController/init.client.luau:60-105`,
  no arena filter) and pop reach at 200.
- **Sight:** walls are 16 high and opaque, and neighbours sit on the same
  plane, so from a normal camera a neighbour is hidden behind the player's own
  wall (arithmetic, to check in greybox). A high camera can see them. Hiding
  them fully needs a stride above the 1,024-stud streaming target radius,
  which pushes far cells several thousand studs out; open decision 3.
- **Distance from origin:** no official safe figure exists. The docs say only
  that parts "do not simulate or render properly at a great distance from the
  origin"; one forum report shows close-zoom jitter at 3,000 studs. With 6
  columns, 24 cells reach Z = -2,100 and 54 cells reach Z = -4,600. Lowest
  free cell first keeps normal play near cell 0.
- **Cap:** `Players.MaxPlayers` (read at runtime; the place's value is not in
  git) plus `SPARE_CELLS = 4`. One player holds at most one arena, so the cap
  can only be reached by a leak or by cells in quarantine.
- **At the cap:** `open` returns nil, the request is refused with a
  `log:warn` naming the live arenas, and the player stays in the hub. It is
  treated as a bug to investigate, not as a queue.
- **First step of I0:** measure in the place that nothing lies in Z < -300
  within X -1,700..1,000 (the duel pads' Z is unverified).

### Lifecycle, step by step (question 4)

1. **Client.** `PortalGui` sends `PortalRequest(portal, "join")`, as for any
   portal. The only client change is button copy: the server publishes
   `Instanced = true` on the portal and the button reads "Start" instead of
   "Join queue". The client still decides nothing.
2. **Validation is unchanged** (`LobbyService.server.luau:266-302, 341-364`):
   cooldown, a tagged `BasePart` in `Workspace`, a living character within 34
   studs, and the portal's `ArenaId` equal to the player's. The hub portal is
   scene-authored; nothing about it is instanced.
3. **`LobbyService.onJoin` branches on the mode.** Today a pool portal with no
   session of its mode is refused (`:312-316`), which is exactly the bot
   duel's resting state. New: if `GameModes.find(TargetMode).getConfig().arenaTemplate`
   is set, skip the queue and call `ArenaInstancer.open(mode, player)`. It is
   refused if the player already has an arena opening or open. `publishCounts`
   reports instanced modes as uncapped, so the sign reads "3 inside" and not
   "3/3 in".
4. **`open`, without yielding:** take the lowest free cell; clone; stamp;
   `PivotTo` the cell; set `ModelStreamingMode = Atomic`; parent to
   `Workspace.InstancedArenas`; `SessionRegistry.create` then
   `session:start()` (`create` does not start the loop,
   `SessionRegistry.luau:175`; `GameModeService` only starts sessions at boot,
   `init.server.luau:295-302`); `ArenaLifecycle.opened`, which builds the
   block pool. Position and properties are set before parenting, as the docs
   advise ("set the `Parent` property last"); the pool reads absolute
   positions once, so the order is also a correctness rule
   (`BlockSpawnerService.server.luau:85-113`).
5. **Then, yielding:** mark the player `Queued` (the existing state, so the
   panel can read "Preparing"), call
   `player:RequestStreamAroundAsync(spawnPosition, STREAM_TIMEOUT_SEC)`, then
   **revalidate**: the player is still in the server, alive, still in the
   lobby session, and the arena is still `Opening`. If not, close the arena.
6. **`SessionRegistry.transferPlayer(player, arenaId)`**, unchanged: roster
   move, attributes, pad pick, `PivotTo`. `PvPBotDuel` has one seat, so the
   round loop sees its minimum within a second and starts the countdown.
7. **Ending.** `ArenaInstancer` runs one 1-second sweep (the cadence
   `LobbyService` already uses, for the same reason: nothing announces roster
   changes). An arena that has had its player and now has an empty roster is
   closed. Every exit reduces to that one condition:

   | Exit | How the roster empties |
   |---|---|
   | Round ends | PostRound, 10 s intermission, `sendRosterHome` (`SessionRegistry.luau:109`) |
   | Return pad mid-duel | transfer to `Lobby`; the mode ends the round as `Abandoned` |
   | Disconnect | `unassign` on `PlayerRemoving` (`init.server.luau:194`) |
   | Leaves during the countdown | the loop returns to waiting, which would otherwise wait forever (`RoundManager.luau:360-364`) |
   | Never arrives | step 5 closes it directly |

   If the round is still `Active` when the roster empties, the sweep waits up
   to `CLOSE_GRACE_SEC = 3` so the loop can fire `RoundEnded(Abandoned)` for
   its listeners, then closes regardless.
8. **One round per arena.** After the intermission the player is in the hub
   and the arena is destroyed; another duel is another request. Rematch in
   place is open decision 2.

**`LobbyService` needs** (about 60 lines): the branch in `onJoin`, the
`Instanced` attribute, the uncapped count for instanced modes, and pruning
`queues` keys whose portal has left `Workspace` (`publishCounts` creates an
entry for every portal, `:59, :218`, so each clone's return pad would leak
one). See also § Found outside this scope, 1.

### Arena-scoped systems, re-verified (question 5)

"Add" is an arena appearing after boot; "remove" is its Model being destroyed.

| System | Where | Add | Remove | Change |
|---|---|---|---|---|
| Block pools | `BlockSpawnerService.server.luau:78, 157` boot scan | **Broken**: no pool | **Leaks**: blocks are parented to `workspace`, not the arena (`shared/BlockSpawner/init.luau:437`), and the pool keeps refilling | Subscribe to `ArenaLifecycle`: on opened, collect the model's volumes, `new`, `start`, register; on closing, `pool:destroy()` (`init.luau:1540`, exists and is sound), `BlockPoolRegistry.unregister`. Add the `Workspace` filter to the boot scan. Hide volumes on open |
| Letter zones, quotas | read once per volume (`:99-115`) | Works through the pool | With the pool | None beyond the pool |
| `BlockPoolRegistry` (boss hunger) | `server/BlockSpawner/BlockPoolRegistry.luau:37, 43` | Works if registered | Leaks unless unregistered | Called by the pool change |
| Word kits, fossils | `BlockSpawnerService.server.luau:195, 201`; `WordKitWatcher.luau:167` | Kit gates broken for a late pool; watchers may not be running | Mostly clean | **None: keep them out of the template.** Fix only if an instanced arena ever wants them |
| Sessions | `SessionRegistry.luau:175, 205` | Works; caller must `start()` | Clears roster, spawn tag, tracker. **Fires no `RoundEnded`; unmaps players without moving them** | None; the instancer orders its calls (below) |
| Scene slot scan | `GameModeService/init.server.luau:82` | Boot only | n/a | None: the instancer creates the session itself |
| `RoundManager` | `RoundManager.luau:158-520` | Works | `destroy` is flag-based; the loop exits within 1 s | None |
| `SpawnManager` | `SpawnManager.luau:75` re-scan per call | Works, if the Model is parented before `create` | With no pads it falls back to **any** `SpawnLocation` (`:93-99`) | None; ordering only |
| Respawn | `init.server.luau:151-172` | Works | After the 4 s wait it reads the arena again; a player unmapped by `destroy` lands in `Default` with no session | None if players are transferred home before `destroy` |
| `LobbyService` | `:240` live scan; `:59` queue table | Works | Leaks a queue entry per return pad | Prune dead keys |
| `DeathZoneService` | `server/Arena/DeathZoneService.server.luau:52-64` | Works (tag listener) | `Destroy` drops the connections | None |
| `BreakableWallService` + visuals | `server/Arena/BreakableWallService.server.luau:433`; `client/Arena/BreakableWallVisuals.client.luau:451` | Works | Unregisters, cancels regen | None (no walls in this arena) |
| Arena entry pads | `server/Arena/ArenaEntryService.luau:215-285` | Works | Cleans up | None (none in this arena) |
| `BossService` | `server/Boss/BossService.server.luau:155` per round start | No `BossPoint`, so no boss | Stops only on `RoundEnded` (`:532`) | None for the bot duel |
| `NPCService` | `server/NPC/NPCService.server.luau:163-205` | Makes an empty set each round | Torn down only on `RoundEnded` | Covered by the close grace; see § Found outside this scope, 3 |
| `PvPDuel` kill limits | `shared/GameMode/Modes/PvPDuel.luau:122-128` | Works | An entry leaks if destroyed mid-round | Harmless; ids are never reused. Closed 2026-12-30: `RoundManager.disable` calls `onRoundEnd` |
| `ArenaLighting` (client) | `client/Arena/ArenaLighting.client.luau:137, 188` | Works | Fine | A new mode needs a preset entry, or it gets the hub look (bot-duel stage 5) |
| `PortalGui` (client) | `client/UI/PortalGui.client.luau:107-136` | Works | Sign removed | Button copy only |
| Block visuals (client) | `client/LetterBlockAnimator.client.luau:396-403` | Works | Cleans up | None |
| Auto-target (client) | `client/SpellCastController/init.client.luau:60-105` | No arena filter | Fine | None; the stride handles it |
| `Hittables` | `shared/Skills/Hittables.luau:97` per call | Works | Fine | None |
| World VFX | `shared/Vfx/VfxBroadcast.luau:154-200`, `FireAllClients` | Works | Late effects draw in empty space; an Instance argument can arrive nil | Test, not a planned change |
| Scores, kill feed | `ScoreTracker.luau:317, 343` | Works | Destroyed with the session | None |
| Arena-name literals | grep | None in non-test code | | The September rule still holds |

The September list was right on both of its "boot-time only" items and on its
runtime-safe items. It missed three things: blocks living outside the arena
Model, the `LobbyService` queue-key leak, and that `destroy` fires no
`RoundEnded`.

### Teardown and what can be in flight (question 6)

**`ArenaInstancer.close(arenaId, reason)`, in this order, idempotent:**

1. Mark the arena `Closing`.
2. Transfer anyone still mapped to its session to `Lobby`. Normally nobody is;
   this is what prevents the sessionless respawn in `Default`.
3. `ArenaLifecycle.closing(arenaId)`, synchronously: `BotDuelService` stops
   the brain and destroys the rig; `BlockSpawnerService` destroys the pool.
4. `SessionRegistry.destroy(arenaId)`.
5. `model:Destroy()`.
6. Quarantine the cell for `CELL_QUARANTINE_SEC = 15`, then free it.

| In flight | Where | What happens |
|---|---|---|
| Block refill and kit timers | `init.luau:874, 966` | No-op once the pool is destroyed (`_running` / `_destroyed`) |
| Timed blocks | `init.luau:1094` | Cleared by `pool:destroy()` |
| The bot's brain, timers, rig | `BotDuelService` (to build) | **Must stop on `closing`, not only on `RoundEnded`**; a rig parented outside the Model survives `Destroy` |
| Round loop | `RoundManager.luau:468` | Exits within 1 s on the flag |
| A dead player's respawn | `init.server.luau:157` | The player was transferred home first, so they respawn in the hub. A dead player who is transferred is loaded twice (`SessionRegistry.luau:379` and the pending thread); this exists today for every mode |
| `transferPlayer` waiting on `CharacterAdded` | `SessionRegistry.luau:380` | Can wait forever if the player leaves; exists today |
| Projectiles, volleys, area windups | `shared/Skills/SkillDelivery.luau:548, 694, 855` | Finish in empty space; nobody is within 360 studs |
| A cast Stone Wall | `SkillVisuals.luau:442+`, parented to `workspace` | Outlives the arena until its own timer. **This is what the cell quarantine is for** |
| Freeze, burn, shield | `SkillEffects.luau:257-362` | Purged on the character's `Destroying` |
| Human leaves or disconnects mid-duel | | The sweep, § Lifecycle step 7 |
| Server closing | no `BindToClose` in `GameModeService` | Nothing to do: an arena holds no saved state. The bot duel's end-of-duel analytics event is lost, as for any mode today |

### Streaming and cost (question 7)

Verified from the docs unless marked.

- Streaming is on in this place ([[design/ai-playtest]] § Second bot run). The
  docs' defaults are a minimum radius of 64 and a target radius of 1,024; the
  place's own values are **unverified**.
- A new Model far from every player is not sent until a player's focus is
  near (inferred from the docs' wording on deferred instances). So moving the
  player first is exactly the case that left the playtest bot standing in a
  room with no pad.
- **`Atomic`** sends "all of its initial descendants … together", so the
  floor, walls, pads and return pad arrive as one unit.
- **`RequestStreamAroundAsync(position, timeOut)`** yields until the area is
  sent or the timeout passes. The docs give "no guarantees of what will be
  streamed in", and the default timeout is effectively infinite, so always
  pass one. `STREAM_TIMEOUT_SEC = 3`; on timeout the player is moved anyway
  and the engine's pause (`StreamingIntegrityMode`, value unverified) is the
  backstop.
- **Fallback if I0 shows pieces missing:** `PersistentPerPlayer` with
  `Model:AddPersistentPlayer(player)`, which sends the whole Model to that one
  player regardless of distance.
- Blocks are outside the Model and stream by distance. The far corners of the
  arena are beyond the 64-stud minimum radius, so a late block is possible;
  the client already handles blocks arriving and leaving.
- **Clone cost:** no source gives a number. About 60 instances is small by
  general knowledge; I0 measures it. No warm pool is planned; add one only if
  I0 shows a visible hitch.
- **Not sourced, to confirm in I0:** `Clone` copies attributes (tags are
  confirmed by a forum test only); tags and attributes are present on the
  client when the instance arrives.
- The time from request to countdown is the clone (milliseconds, expected)
  plus the stream wait (at most 3 s). Pillar B1 allows 15 s.

### Tests (question 8)

| Test | Checks |
|---|---|
| `arena_grid_allocates_lowest_free` (unit) | lowest free cell first; no two live cells closer than the stride; the cap; quarantine then reuse |
| `arena_template_stamps_every_tagged_part` (unit) | after `stamp`, no descendant holds the sentinel or lacks an id; `validate` rejects a template with one unattributed tagged part |
| `boot_scan_ignores_non_workspace` | a tagged volume in `ServerStorage` creates no pool and adds nothing to `Default` |
| `pool_opens_and_closes_at_runtime` | opened gives the quota total of blocks; after closing there are no blocks of that arena, the registry returns nil, and nothing spawns after twice the respawn delay |
| `instancer_round_trip` | `open` on a fixture template built by the test: session exists and is started, pads resolve, blocks spawn. `close`: no session, no instance anywhere carries the id, the cell is quarantined then free |
| `instancer_ids_never_reused`, `close_is_idempotent` | as named |
| `close_moves_stragglers_home` | with the harness player mapped in, `close` leaves them in `Lobby` with attributes set, not unmapped |
| `sweep_close_rule` (unit) | the pure rule over (state, had occupant, roster count, round active, seconds empty) |
| `bot_duel_template_is_valid` | the real template passes `validate` (after I4) |

Reusable today: `Helpers/arenaEntryFixture` (create, transfer, restore,
destroy), `transfer_moves_roster_and_attributes`, `registry_views_agree`.
`ctx.player` is the real player; there is no fake.

One playtest (I3): hub → arena → hub twice, with a console check that no
instance, session or pool of either id remains. One user-driven two-client
check (I4): both players in their own arenas at once, neither can target the
other's bot or pop the other's blocks, and one leaving leaves the other's
duel untouched.

### Stages

| Stage | Work | Done when | Size |
|---|---|---|---|
| I0 | **Spike in Studio, no game code.** Read `Players.MaxPlayers`, the streaming properties and the bounds of existing geometry. Time a 60-part clone. From a client 600 studs away, time `Atomic` + `RequestStreamAroundAsync` and check tags and attributes on arrival. Confirm `GetTagged` sees `ServerStorage`. Check the return pad (§ Found outside this scope, 1) | the numbers are written into this section and the stride, timeout and grid origin are confirmed or changed | ½ day, 1 playtest |
| I1 | `ArenaLifecycle`; `BlockSpawnerService` runtime pools and the `Workspace` filter; `LobbyService` dead-key prune | the two pool tests pass; suites unchanged and green | about 150 lines + 80 of tests, ½–1 day |
| I2 | `ArenaGrid`, `ArenaTemplate`, `ArenaInstancer.open` / `close`, constants | the grid, template and instancer tests pass against a fixture template | about 300 lines + 150 of tests, 1 day |
| I3 | Portal path: `arenaTemplate` on the mode config, the `LobbyService` branch, the stream wait and revalidation, the sweep, `Instanced` and the button copy | `sweep_close_rule` passes; the single-client playtest above | about 150 lines + 60 of tests, 1 day, 1 playtest |
| I4 | **Convert**, after bot-duel stage 5: move the authored arena to `ServerStorage.ArenaTemplates.BotDuel` with the sentinel id, save the place; `BotDuelService` subscribes to `closing` | `bot_duel_template_is_valid` passes; the two-client check | ½ day plus the user's check |

| Stage | Status, 2026-12-24 |
|---|---|
| I0 | Edit half done; client half done on localhost only; real-network timing unmeasured |
| I1, I2 | Built, suite-tested |
| I3 | Built, suite-tested; single-client check run on localhost (below) |
| I4 | Done; the template is saved to Roblox as place version 654 on 2026-12-24 (a save, not a publish); the two-client check is open |

**Stage I4 and the client check (2026-12-24).** `PvPBotDuel.arenaTemplate =
"BotDuel"`; `Workspace.BotDuelArena` moved to
`ServerStorage.ArenaTemplates.BotDuel` with `ArenaId = Template:BotDuel` on the
model and its 30 parts; `Portal_BotDuel` unchanged; test
`bot_duel_template_is_valid`. The fixed arena `BotDuel1` no longer exists. One
client on localhost: three joins (`BotDuel-11` to `-13`), about 0.07 s each from
request to standing in the arena, all 30 parts present, `GameplayPaused` never
set, 16 letters and a bot in each arena checked; the return pad mid-round had the
player home in 0.05 s and the arena gone in 0.92 s with nothing left.

Built differently from the plan: the grid starts at (-600, 203, -1600) with 8
columns, not at the designer's position with 6; `open` and `enter` are separate
calls; an arena that opens with no letters is torn down; the return-pad defect
(§ Found outside this scope, 1) is fixed.

**About 4 focused days, about 600 lines of code and 300 of tests.** The
September estimate for human pads was 4–5 days; the queue work is gone, the
streaming work and the bot's teardown hook are new. The risk sits in I3
(streaming with a real client) and in the two-client check.

**Where it slots into [[design/bot-duel]] § Stages:**

- I0–I2 need nothing from the bot duel and can run beside its stages 1 to 4.
- I3 needs a mode with one seat; it can use a test mode until stage 2 lands.
- I4 comes after stage 5, which builds the arena as a fixed scene arena
  first. Until I4, the bot duel runs on that one arena exactly as its plan
  says.
- **Stages 1 to 4 are independent of this, as assumed. Stage 6 is independent
  on one condition:** the brain's waypoints, goal clamps and refuge are
  offsets from the arena Model's pivot, read per round, never world
  coordinates and never cached at boot. The bot-duel page gives them as
  offsets from the centre; the code must keep them that way.
- Stage 4's `BotDuelService` must clean up on `ArenaLifecycle.closing` as well
  as on round end.

### I0 measurements (2026-12-24, Edit mode half)

Read from the open place by the director session. The client half (stream
timing from 600 studs, the return pad) waits for a playtest.

| Fact | Value | Consequence |
|---|---|---|
| `Players.MaxPlayers` | **60** | the cap is 64 cells; at stride 500 that is an 8 x 8 grid, 4,000 studs a side |
| `StreamingEnabled` | true; min radius 64, target radius **1024**, `PauseOutsideLoadedArea`, `Opportunistic` stream-out | neighbouring cells at 500 studs do stream in, as the stride decision expected; the pause mode is why the stream wait is needed |
| `CollectionService:GetTagged` on an instance in `ServerStorage` | **returns it** | the `Workspace` filter in `BlockSpawnerService` and the boot scans is required, not optional |
| Clone, stamp `ArenaId`, `PivotTo`, parent, destroy, 60 tagged parts | **1.75 ms** | no warm pool needed |
| `Duel1` / `Duel2` | centres (-1000, 152, -150) and (-1000, 152, 200), bounds 240 x 147 x 240 | from the planned arena centre (-600, 203, -600) the nearest pad edge is about 350 studs away |
| Hub | X -778..-530, Z -42..98 | about 510 studs from the planned arena |
| Other geometry | boss plaza and islands X -141..1144, Z 9..755; art showcase to Z 1704 | everything built lies at Z > -270; the grid should grow into negative Z, away from all of it |
| `ServerStorage` | no `ArenaTemplates` folder yet | created at I4 |

### Found outside this scope (not changed, for the parent session)

1. **A return pad inside a round-running arena appears to do nothing.** Read,
   not run: `onJoin` queues the player, then `flushPortal` calls `pruneQueue`
   (`LobbyService.server.luau:103-114, 177`), which removes any player whose
   session runs rounds before intake. The rule arrived with stage 6
   (`b034b34`); [[systems/Lobby]] records the pad working that day. If I0
   confirms it, human duels and the boss arena are affected today, and the
   bot duel's "leave mid-duel" depends on the fix.
2. `SessionRegistry.transferPlayer` has no stream wait. The same wait this
   plan adds for instanced arenas would help every far transfer.
3. The bot is planned to carry the `NPC` tag; `NPCService` builds a set for
   every arena on `RoundStarted`. Whether it tries to drive the bot is a
   bot-duel stage 4 question.
4. `PvPBotDuel` "delegating to `PvPDuel`" must not inherit the forfeit rule:
   a roster below two ends the round as `Forfeit` at once
   (`Modes/PvPDuel.luau`).
5. A dead player sent home is loaded twice (see § Teardown).

### Decisions (user, 2026-12-24: every recommendation accepted)

Template authored in Studio; one round per arena; stride 500, to judge in
greybox; hold the player in the hub while the arena streams in; the human duel
pads stay fixed.

| # | Question | Decided |
|---|---|---|
| 1 | Template authored in Studio (`ServerStorage`, place file) or built from a layout table in git? | **Studio.** The art pass is Studio work and all other geometry lives there. The boot validation catches a place-file revert |
| 2 | One round per arena, or keep the arena for a rematch? | **One round**, then the hub. A new arena costs milliseconds, and rematch is already listed as later work |
| 3 | Stride 500 (neighbours hidden by walls from a normal camera, visible from a high one) or about 1,300 (never streamed in, but far cells several thousand studs out)? | **500**, and judge it in greybox |
| 4 | While the arena streams in (up to 3 s), hold the player in the hub with "Preparing", or move at once and let the engine pause? | **Hold**, then move even on timeout |
| 5 | Move the human duel pads `Duel1`/`Duel2` onto the instancer too? | **No, not now.** The September decision stands; the instancer is generic, so it stays a small later step with its own queue rule |

## The three Roblox patterns

| | Pattern | Who uses it | Trade |
|---|---|---|---|
| 1 | **Reserved match servers** — hub place + `TeleportService:ReserveServer` on an arena place, one fresh server per match | Bedwars, Arsenal ranked, TDS, most big round-based games | No arena count to manage; loading screen each way, second place to publish, state travels as `TeleportData`, untestable in a Studio local server |
| 2 | **Fixed in-server arenas** — several authored arenas, one server, a queue assigns | Smaller PvP games, 1v1 pits, obby races | Simple, memory-resident state; capacity = arena count × roster |
| 3 | **In-server dynamic instancing** — clone a template arena per match, destroy after | Procedural / private-room games | Unbounded capacity on one server; every arena-scoped system gains a runtime add/remove path |

Brain Fighter is pattern 2 as of stage 6. Hosting is free in every pattern —
Roblox spins up and discards servers at no charge — so this is a design and
code decision only.

## Why pattern 2 is enough for now

A duel is two players and roughly three minutes (`DuelKillLimit` /
`DuelTimeLimitMin`). Servers have a fixed max player count set on the place,
so the worst case is *max players ÷ 2* pads — a small, bounded number. Adding
pads is a Studio task: clone `Workspace.DuelPads/Duel1`, give it a new
`ArenaId`, keep the `ArenaSlot` tag and `Mode = PvPDuel`. Blocks, spawns,
death zone and return portal come with it for free (they are all scene-gated
by tag, refactor chunks 2, 9 and 11). The queue already handles any number of
pads (`candidateSessions`, fullest-first).

**Rule to keep the switch cheap:** nothing anywhere names `Duel1` / `Duel2`
by string. The pad count is data. As long as that holds, "more pads" is
twenty minutes in Studio and "cloned pads" is the plan below.

Revisit when a real playtest shows the hub queue backing up, when duels get
long enough that two pads hold the queue for many minutes, or when a mode
with a larger roster arrives.

## What already tolerates a runtime pad

Verified 2026-09-20 against `src/`:

- **Runtime-safe already:** `DeathZoneService` listens on
  `GetInstanceAddedSignal`; `SpawnManager.getSpawnPoints`, `LobbyService.livePortals`
  and `Hittables` re-scan tags per call; `candidateSessions` reads the
  registry live; `SessionRegistry.destroy` exists (the test suites use it).
- **Boot-time only, would break:** `BlockSpawnerService.collectVolumesByArena`
  (one scan, pools built once) and `GameModeService.createSceneSlots` (one
  scan of `ArenaSlot`).

Everything arena-scoped keys off the `ArenaId` attribute via `Arena.idOf`, so
a cloned pad with a fresh id is indistinguishable from an authored one.

## Switch path A — in-server dynamic instancing

### How it would work

```mermaid
flowchart LR
    subgraph Hub["Hub"]
        Portal["PvP portal"]
        Queue["LobbyService queue"]
    end

    subgraph Storage["ServerStorage"]
        Tmpl["ArenaTemplates.DuelPad<br/>one authored pad, no ArenaId"]
    end

    subgraph Factory["ArenaSlotFactory (new)"]
        Spawn["spawn()<br/>1. Clone template<br/>2. Move to next grid cell<br/>3. Stamp ArenaId on every part<br/>4. SessionRegistry.create"]
        Despawn["despawn()<br/>1. SessionRegistry.destroy<br/>2. Destroy the Model"]
        Pool["pool: warm min, cap,<br/>idle timeout"]
    end

    subgraph World["Workspace.DuelPads (runtime)"]
        P3["Duel-3 (spawned on demand)"]
    end

    subgraph Listeners["Arena-scoped systems"]
        Blocks["BlockSpawnerService<br/>→ listen, pool per ArenaId"]
        Death["DeathZoneService (already listens)"]
        Spawns["SpawnManager (already per call)"]
    end

    Portal --> Queue
    Queue -- "queue ≥ minPlayers and no pad can take them" --> Spawn
    Tmpl -. clone .-> Spawn
    Spawn --> P3
    Spawn --> Pool
    Pool -- "empty + idle, above warm min" --> Despawn
    Despawn --> P3
    P3 -. tagged parts appear .-> Blocks
    P3 -. tagged parts appear .-> Death
    P3 -. read on transfer .-> Spawns
```

```mermaid
sequenceDiagram
    autonumber
    actor P5 as Player 5
    actor P6 as Player 6
    participant L as LobbyService
    participant F as ArenaSlotFactory
    participant R as SessionRegistry
    participant B as BlockSpawnerService
    participant RM as RoundManager (Duel-3)

    Note over L: Duel-1 and Duel-2 mid-round, freeSeats = 0
    P5->>L: Join queue
    P6->>L: Join queue
    L->>L: flushPortal: 2 waiting, no seats
    L->>F: request pad for PvPDuel
    F->>F: clone → grid cell → stamp ArenaId "Duel-3"
    F->>R: create("Duel-3", PvPDuel)
    F-->>B: BlockSpawnVolume appears → start pool
    Note over L: 1 s heartbeat
    L->>R: transferPlayer(P5), transferPlayer(P6)
    RM->>RM: Countdown → Active → PostRound → roster home
    Note over F: idle timer, pool above warm min
    F->>R: destroy("Duel-3")
    F->>B: volume removed → stop pool
    F->>F: Destroy Model
```

### Plan

| Step | Work | Size |
|---|---|---|
| 1 Template | Move one pad to `ServerStorage.ArenaTemplates.DuelPad`; duel pads stop being `ArenaSlot`s and become factory output. Lobby and Default stay code-created. | ½ day, Studio |
| 2 Factory | New `ArenaSlotFactory` in `server/GameMode`: clone, place on a grid stride far from the hub, rewrite `ArenaId` on every descendant carrying the attribute, `SessionRegistry.create`. `despawn` reverses it, registry first. Warm pool of two at boot. | 1 day |
| 3 Blocks | `BlockSpawnerService` → `GetInstanceAddedSignal` / `RemovedSignal` on `BlockSpawnVolume`, lazy pool per arena, `pool:destroy()` on removal clearing in-flight blocks. | ½ day |
| 4 Queue | In `flushPortal`, after the candidate loop: if the queue still holds ≥ the mode's `minPlayers` and the pool is under its cap, request a pad. Heartbeat flushes it next tick. Sign copy: `Capacity` is no longer fixed. | ½ day |
| 5 Teardown | Pad empty and `WaitingForPlayers` longer than the idle timeout, pool above warm minimum → despawn. | ½ day code, most of the risk |
| 6 Tests | Factory spawn/despawn round-trip; lazy block pool; pure "pads needed" rule; `scene_slots_have_sessions` accepts zero duel slots. | ½ day |
| 7 Docs | This page → decision; [[systems/GameMode]], [[systems/Tests]], two-client doc gains spawn/teardown cases. | ½ day |

**Total ≈ 4–5 focused days**, about four stage-6s. New constants: grid
stride, warm minimum, pool cap, idle timeout (a `GameModeConstants` block).
Untouched: `PvPDuel` rules, `RoundManager`, `ScoreTracker`, `RoundOutcomeCopy`,
HUD, round-start heal, portal UI.

### Where the risk sits

```mermaid
flowchart TD
    A["Pad empty + idle"] --> B{"Teardown starts"}
    B --> C["1. SessionRegistry.destroy first<br/>so candidateSessions stops offering it"]
    C --> D["2. Destroy the Model"]

    X["Same second: flushPortal picks this pad"] -. race .-> B
    X --> Y{"transferPlayer returns false"}
    Y -- must --> Z["Player returns to the queue,<br/>PlayerState stays Queued"]
    Y -- bug if --> W["Player dropped from queue,<br/>stuck Queued"]

    style W fill:#f8d7da,stroke:#c00
    style Z fill:#d4edda,stroke:#080
```

Everything keyed by `ArenaId` that can be in flight when the pad vanishes
needs the same care: blocks mid-respawn, a dead player's respawn timer, VFX
anchors, the kill feed's arena filter. This class of bug only shows with real
players, which is the reason not to pay for it before a playtest demands it.

**Ongoing tax:** every future arena-scoped system must handle add *and*
remove, and every suite gains runtime-spawn cases — a few hours per system,
forever.

## Switch path B — reserved match servers

```mermaid
flowchart LR
    subgraph HubServer["Hub place (server A)"]
        Q["Queue fills to minPlayers"]
        RS["TeleportService:ReserveServer(arenaPlaceId)"]
        TP["TeleportAsync(players, code, teleportData)"]
    end

    subgraph ArenaServer["Arena place (fresh server B per match)"]
        One["One session, one RoundManager"]
        Back["Round over → teleport back"]
    end

    Q --> RS --> TP --> One --> Back --> HubServer
```

Shape: a new *destination kind* in `LobbyService` — the queue is already
separate from "where they go" (`candidateSessions` is the only function that
knows) — that teleports instead of `transferPlayer`. A second place holding
one session; `RoundManager` and the modes run unchanged there. Loadout and
score state cross as `TeleportData` or DataStore.

**≈ 2 weeks**, mostly because teleports cannot run in a Studio local server,
so every verification cycle goes through a published place. Worth it only for
cross-server ranked matchmaking, rosters bigger than one server seats, or a
boss raid that should not share a server with the hub. A hybrid is common:
local pads for casual duels, a "ranked" portal that teleports.

## What carries to later games

The reusable asset is the session model — `SessionRegistry`, `RoundManager`,
`ArenaId` scoping, the `ArenaSlot` convention and the `LobbyService` queue —
and it is pattern-agnostic. The instancing *policy* is per-game: it depends
on server size, match length and whether cross-server matchmaking is wanted,
so choose it per game against those numbers rather than building it in.

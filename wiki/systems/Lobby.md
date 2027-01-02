---
type: system
description: The hub and the portals — LobbyService owns who may use a portal, the per-portal queue that fills sessions (one session by TargetArenaId, or every session running a TargetMode), and the Occupancy/Capacity/Waiting counts the signs read; instanced portals (an arena of your own, no queue) and their refusal messages since 2026-12-24; PortalGui draws the signs and the confirm panel client-side and decides nothing. Player state (InLobby/Queued/InArena) is published by SessionRegistry; HUD suppression is HudGate. Written 2026-09-20 as Phase 6 stage 7.
updated: 2027-01-03
---

# Lobby System

> [!NOTE]
> **2027-01-03:** the Boss Fight door gathers a team and sends it into a private arena; nobody joins a
> boss fight in progress any more (§ Team doors, [[design/team-gathering]]).

The hub is a session like any other — `Arena.LOBBY_ID = "Lobby"`, running
`LobbyMode`, `runsRounds = false` — so [[systems/GameMode]] owns *being in*
the lobby. This page owns *leaving* it: the portals, the queue behind them,
and the signs and panel a player sees. Design and the decision record are in
[[design/lobby]]; this is the engineering reference.

## Ownership

| Thing | Owner | Lives in |
|---|---|---|
| Portal vocabulary — tag, attribute names, ranges, cadences | `Lobby` (shared module) | `src/shared/Lobby/init.luau` |
| Who may use a portal, the queues, the published counts | `LobbyService` (Script) | `src/server/Lobby/LobbyService.server.luau` |
| A team door's countdown and its prepared arena | `TeamGathering` (module, one per door) | `src/server/Lobby/TeamGathering.luau` |
| The strip at the top of the hub while a team gathers | `TeamStatusGui`; words in `TeamStatusRules` | `src/client/UI/`, `src/shared/Hud/` |
| The portal and queue decisions, stateless so a test can reach them | `QueueRules` (module) | `src/server/Lobby/QueueRules.luau` |
| Moving a player between sessions; the `ArenaId` / `PlayerState` attributes | `SessionRegistry` — the only writer | `src/server/GameMode/Scripts/SessionRegistry.luau` |
| Whether a session has room (`freeSeats`, `minPlayers`) | `RoundManager`, from its mode config | `Scripts/GameModeService/RoundManager.luau` |
| Signs over portals, the confirm panel, proximity | `PortalGui` (LocalScript) | `src/client/UI/PortalGui.client.luau` |
| Panel and sign construction | `PortalPanelBuilder` + `PortalPanelConfig` | `src/shared/Hud/` |
| Which HUD elements hide in the hub | [[concepts/HudGate]] | `src/shared/Hud/HudGate.luau` |
| The hub geometry, portal pads, return pads | Studio, in the place file; the hub is rebuilt from `tools/levelart/lobby/` | `Workspace.Lobby`, `Workspace.DuelPads/*/LobbyReturnPad`, the arena's `LobbyReturnPad` |

**The client decides nothing.** `PortalGui` sends "this player pressed Join
on that part" over `PortalRequest`; `LobbyService` re-derives that the part is
a portal, that the player is standing at it, and that their state permits the
move. A client-trusted portal would let anyone teleport into a duel pad from
across the hub.

## Portals

A portal is a `BasePart` tagged `ModePortal` (`Lobby.PORTAL_TAG`) carrying an
`ArenaId` (the arena it stands in) and one of two destination attributes:

| Shape | Attribute | Destination | Examples |
|---|---|---|---|
| **One session** | `TargetArenaId` | `SessionRegistry.forArena(id)` | `Portal_PvE` → `Default`; every `LobbyReturnPad` → `Lobby` |
| **A pool** | `TargetMode` (a key from `Modes/init.luau`) | every session whose `getMode()` is that mode | `Portal_PvP` → `PvPDuel` → `Duel1`, `Duel2` |

`ModeLabel` is the player-facing name. `Occupancy`, `Capacity` and `Waiting`
are **written by `LobbyService`** and read by the sign — attributes rather than
a remote, so a late-joining client reads current numbers the moment it asks
and there is no subscription to leak.

Both shapes go through the same queue (stage 6, decision 3). The earlier
"refuse while the arena is in PostRound" behaviour is gone: the player queues
and moves on the next `WaitingForPlayers`.

`Portal_Tutorial` (2027-01-02) has `TargetMode = Tutorial` and works the same way
([[design/tutorial]]); it stands on the south wall at (-680, -27), 50 studs from the
nearest spawn pad.

`Portal_BotDuel` (2026-12-24) has `TargetMode = PvPBotDuel`. That mode names an
arena template, so it is an instanced portal (below): nobody queues for it.

### Instanced portals (2026-12-24)

A `TargetMode` portal whose mode config names an `arenaTemplate` has no queue
and no scene pad. Join asks [[systems/ArenaInstancer]] for an arena of the
player's own; opening one leaves every other queue, and `enter` then moves the
player. The portal publishes `Instanced = true`, `Capacity = 0`, and the button
reads "Start", then "Preparing...". A request that starts nothing is answered
on `PortalRequest` with a `Lobby.Refusal` key that the panel shows for 3 s:
`Preparing`, `StillClosing` or `Unavailable`. Templates are checked at boot.
The modes that do are `PvPBotDuel`, `Tutorial` and `PvEBossSolo`.

**Solo beside Team up (2027-01-02).** A portal to an arena whose mode names a `soloMode` publishes
`OffersSolo`, and its panel gets a second button that sends the action `solo`: the same path as Join on
an instanced portal, for that mode. Today that is the Boss Fight door ([[design/solo-boss]]).

### Team doors (2027-01-03)

A `TargetArenaId` portal to a session whose mode has `teamStart` (today `PvEBoss`) borrows that mode and
nothing else. Whoever presses Join waits in the portal's queue, and `TeamGathering.update(queue, now)`, called on every
change and every 0.25 s, decides the rest: countdown, prepared arena, departure. `LobbyService` then empties the queue,
names the team (`ArenaInstancer.setPlayers`) and runs `enter`.

- **Published on the door:** `TeamMin`, `StartsAt` (server time, while counting) and `Caller` (who waits, while too few).
  `Occupancy` counts everybody in that mode and its solo mode.
- **Published on the player:** `WaitingAt`, the `ModeLabel` of the door they wait at, or `departing` from zero until they
  are in. The panel reads it: `Queued` alone used to make every door offer "Leave queue" while you waited at one.
- **A failed build is told to the player** (`Unavailable`), for Solo as well.

## The queue

A player waits in **one** queue at a time (2027-01-03): joining a door leaves the others.

Queues are keyed by the **portal part**, not by an arena id — a pool portal
has no single arena to key on. `Join` appends the player, sets
`PlayerState = Queued` through `SessionRegistry.setQueued`, and flushes the
portal at once. A 1 s heartbeat (`Lobby.QUEUE_FLUSH_SEC`) flushes every live
queue again and republishes counts, because sessions open on their own clock
(a pad's intermission ends, the boss arena leaves PostRound) and nothing in
`RoundManager` announces it server-side.

```mermaid
flowchart TD
    J["Join on portal P"] --> Q["append to queue[P]<br/>setQueued(player, true)"]
    Q --> F["flushPortal(P)"]
    H["heartbeat, every QUEUE_FLUSH_SEC"] --> F
    F --> PR["pruneQueue: drop players who left,<br/>or are in a round (except at a return pad)"]
    PR --> C["candidateSessions(P)<br/>one session, or every session of TargetMode<br/>sorted fullest-first, then by arena id"]
    C --> I{"for each session:<br/>intake = freeSeats,<br/>but 0 unless queue ≥ seats still needed for minPlayers"}
    I -- "take N" --> T["transferDetached × N, in queue order"]
    T --> P2["publishCounts on every portal"]
    I -- "0" --> P2
```

`flushPortal` does not wait for anyone to arrive (2026-12-30): each transfer
runs on its own thread (`SessionRegistry.transferDetached`), so a dead player's
slow load cannot hold up the other queues, and a failed one re-syncs that
player's `Queued` flag when it answers. Each step of the heartbeat (dropping
dead portals, each portal's flush, publishing counts) is in its own `pcall`.

**`intake(session, waiting)`** is the one rule: the session's free seats, but
only when the queue can bring it up to its minimum. Two duel seats and one
player waiting is zero — that player stays in the hub with the practice
blocks rather than alone on a pad. This is also
what makes "a group taking the portal together lands together" hold for
duels.

**Fullest-first** ordering means a pad someone left during its countdown is
topped up before a fresh pad opens.

**`freeSeats()`** ([[systems/GameMode]] § Mode config): `PostRound` → 0; no
`maxPlayers` → unbounded; capped and `WaitingForPlayers` → the empty seats;
capped and running → 0. A capped round fills before it starts — nobody lands
in a duel already under way.

`Cancel` removes the player from whichever queue they are in and re-derives the
`Queued` flag. It needs no portal, no range and no cooldown (2027-01-03), so it works across the hub. Leaving the server removes the
player from every queue. A player who is transferred into an arena is pruned
from any queue on the next flush. Queues of portals that have left the
workspace (a closed arena's return pad) are dropped by the heartbeat.

**Return pads (fixed 2026-12-24).** The prune used to drop anyone in a
round-running session before acting on their request, so return pads did
nothing in duels and the boss arena. `QueueRules.keepsWaiting` now keeps a
player queued on a portal to the lobby. One consequence: using the return pad
during a human duel ends it as a forfeit.

## Leaving an arena (2026-12-30)

A small Leave button, a door with an arrow out of it, sits top right in every arena (`LeaveGui`, `ArenaOnly`, the
settings gear's slot in the hub). It opens a "Leave the fight?" panel; confirming fires
`LeaveRequest`, and `LobbyService` transfers the player home, alive or dead, sharing the
portals' request cooldown. In a human duel this is a forfeit, like the return pad.

**Going home is never offered unasked** (user: the panel that opened on arrival was
"irritating and forcing a player into an action he probably does not want"). It opened
because the boss ready room's return pad stood 14 studs from its spawn, inside the 22
stud panel range. The room and that pad are gone. The duel arenas keep their return
pads; their spawns are 42 and 59 studs away.

## Lifecycle (2026-12-30)

`LobbyService` has `enable()` / `disable()` / `destroy()`, with `destroy` bound
to `game:BindToClose`. `disable()` drops the portal, Leave and `PlayerRemoving`
listeners, stops the queue heartbeat, calls `ArenaInstancer.stop()` (instanced
arenas close and their players go to the hub) and clears the request cooldowns.
Queues keep their order. `destroy()` also empties the queues and re-syncs each
waiting player's `Queued` flag.

`PortalGui` has the same three, with `destroy` bound to `script.Destroying`;
`disable()` removes the signs and hides the panel.

## Validation

`PortalRequest(player, portal, action)` is refused, with a log line and no
reply, when:

| Check | Why |
|---|---|
| Not a `BasePart`, not tagged, not in `workspace` | Anything else is a forged argument |
| Player has no `HumanoidRootPart` | Dead or loading — nothing to move |
| Farther than `Lobby.SERVER_RANGE_STUDS` (34) | The client offers the panel at 22; the server is looser so a player walking as they tap is not refused for a stud of latency, and still far too tight to use a portal from across the hub |
| `Arena.idOf(portal) ~= player.ArenaId` | Stops a lobby player reaching an arena's return pad and an arena player reaching the hub's portals |
| Under `Lobby.REQUEST_COOLDOWN_SEC` (1) since the last request that started a cooldown | A transfer moves a character and re-picks a spawn; click-speed transfers are a physics problem. `QueueRules.takeRequest` is checked first and stamps before the request is looked at, so an invalid request is throttled too (silently). `LeaveRequest` shares the table but stamps only after its own check |
| Portal has no candidate session (`TargetArenaId` unknown, `TargetMode` not registered) | Logged as a scene error; the player is not queued |
| Unknown `action` | Only `"join"` / `"cancel"` exist (`Lobby.Action`) |

Apart from an instanced portal's replies (§ Instanced portals), refusals are server-log only. The client already declines to *offer* every
one of these cases (range, arena check, dead player), so a refusal reaching
the server is a bug or a forgery, not a UX moment.

## Published counts and sign copy

`publishCounts(portal)` sums the candidate sessions:

- `Occupancy` = roster count across them.
- `Capacity` = sum of `maxPlayers` when **every** candidate is capped, else 0
  meaning "uncapped". Two duel pads read `0/4 playing`; the boss portal reads
  `3 playing`.
- `Waiting` = queue length.

`PortalGui.countsTextFor` renders the `portal.playing_of`, `portal.playing` and
`portal.waiting` lines from `PortalPanelConfig` ("{1:int}/{2:int} playing", "{1:int} playing",
"{1} - {2} waiting") through `Locale.format`, appending the waiting
part when the queue is non-empty. Since 2027-01-01 a pad's `ModeLabel` attribute is
a **key** (`door.boss`, `door.duel`, `door.practice`, `door.back`)
that `Shared/Localization/WorldText` turns into text; `LocalizedSigns.client` does the
same for any label tagged `LocalizedText` with a `LocKey` attribute (the bot-duel signs).
Refusal and duel-note copy in `Lobby/init` are `L(...)` lines ([[design/localization]]). The zero case still prints —
a portal with no numbers reads as broken when nobody else is on.

## The client: PortalGui

- **Signs.** One `BillboardGui` per portal, `Lobby.SIGN_HEIGHT_STUDS` above
  the pad unless the pad carries a `SignHeight` of its own, refreshed from
  `GetAttributeChangedSignal` on the four attributes.
  Since 2026-12-25 the sign is sized in studs (26 x 10) and floats 5 studs
  toward the camera: a pixel-sized sign stays the same size on screen at any
  distance, so the three lobby doors' signs overlapped from the spawn. The
  lobby doors carry `SignHeight = 20`, a banner across the top of the door
  leaves; hung above the wall, the roof trusses hid it. Checked from the spawn
  on a client.
  Since 2026-12-30 the lobby doors' signs hang **flat on the door** (a client-made
  `SurfaceGui` plate, from the pad's `SignMount`): a sign that turns to the camera
  swung its ends into the door frame when seen from the side, and the text was
  cut off (user). They carry a thick outline of their own, because a flat sign's
  outline shrinks with distance. The return pads keep the turning sign.
  Portals are discovered by tag at start, by `GetInstanceAddedSignal`, and by
  a second scan after connecting — tags replicate asynchronously and
  `addSign` is idempotent, so the belt-and-braces scan is free.
- **Panel.** Registered in the `Center` region with policy **`Always`**, not
  `LobbyOnly`: the return pad is a portal standing in the arena and needs the
  same panel. *Proximity* decides whether the panel is on screen; the arena
  check decides which portals are near you. A 0.1 s poll picks the nearest
  portal in the player's own arena within `Lobby.PANEL_RANGE_STUDS` (22).
- **Button copy** from the portal's shape: `TargetArenaId == Lobby` →
  "Back to Lobby"; another arena → "Enter"; no `TargetArenaId` (a pool) →
  "Join queue" / "Leave queue", chosen by the player's own `PlayerState`
  (the client cannot see the queue table, only its state, which is enough to
  label the button; the server re-derives the truth).
- **"Not now"** dismisses only — queue membership is untouched. The dismissed
  portal is remembered until the player walks out of range, otherwise the
  poll would re-show the panel a tenth of a second later and the button would
  read as broken.
- A dead player has no panel (`livingRoot()` is nil).

Two Roblox deferral bugs were found here and are recorded in [[design/lobby]]
§ Stage 4 detail (4c): `GetPropertyChangedSignal` firing after the flag that
guarded it was cleared, and `Tween:Cancel()` re-firing `Completed`.

**Notes (2027-01-01).** A portal whose `TargetMode` is a duel lists `Lobby.DuelNotes`
under the status, and the panel grows to fit. Each line must stay true of the spells
([[design/pvp-spells]]).

## Player state

`SessionRegistry` publishes `ArenaId` and `PlayerState` (`InLobby` /
`Queued` / `InArena`) on the Player. The arena half is derived from the
session's mode (`runsRounds` → `InArena`); `Queued` is pushed in by
`LobbyService`, since a queued player is standing in the hub like everyone
else. Entering an arena clears the flag. Readers: `HudGate` (HUD
suppression) and `PortalGui` (button copy). `BlockTapController` does not
read it.

What hides in the hub and what stays live is the per-element policy table in
[[concepts/HudGate]] § Triage. The short version: round and competition chrome
hides (health bar, kill feed, scoreboard, timer, game state, boss HUD, death
screen, damage feedback); everything the core verb touches stays (letter
tiles, memorize, spell menu, MindFull indicator).

## The hub, in the scene

Reworked 2026-12-25 from the stage-4b test box into a school entrance hall
(user: make it ready for players). Two layers, both rebuilt from files in
[`tools/levelart/lobby/`](../../tools/levelart/lobby/README.md):

- **Gameplay parts, `Workspace.Lobby`**, arranged by `lobby/layout.luau`: a
  174 x 140 hall (x -704..-530, z -42..98, floor top y = 203); three doors in
  a row on the east wall at x -545 (`Portal_PvP` z -14, `Portal_PvE` z 28,
  `Portal_BotDuel` z 70; the boss door has been the middle one since 2027-01-01, user); five `LobbySpawn` pads round (-655, 28) facing the
  doors, sunk flush with the floor; two quota `BlockSpawnVolume`s of 12
  letters each side of a clear middle aisle; two `Damageable` dummies
  (`TargetDummy`, `TargetDummy_2`; since 2026-12-30 the names need not differ,
  because `DeathHandler` keeps one respawn template per rig; since 2027-01-02 each
  wears welded, non-colliding padding from `lobby/dummy.luau`). Every part carries `ArenaId = Lobby`.
- **Art, `Workspace.LobbyArt`**, three passes (`Lobby_Shell`, `Lobby_Doors`,
  `Lobby_Furniture`): non-colliding primitives on the gym palette, plus
  invisible `Collide_*` boxes for furniture and the door bays. The passes hide
  the greybox parts; `layout.luau` shows them again, so the run order is
  layout, shell, doors, furniture. Since 2026-12-29 the spawn stands on a
  basketball centre circle (thin lines on bare boards; the old nested discs and
  rim dots read as a flying saucer) and the training cones are traffic orange,
  palette role `GymCone` (both user). Since 2026-12-30 the arena shares the
  same cone (`ART.cone`, a mesh since 2027-01-02: 2 parts in place of 20), and the rope pile and plants were rebuilt (both are meshes since 2027-01-02; the plants are potted agaves, `potted_plant.py`).
  Since 2027-01-02 the lockers, coats, shoes, bags, trophies, gym apparatus, door bell,
  mortarboard, door pads and lamp shades are Blender meshes too ([[design/build-plan]] Phase 20 stage 4).
  They do not collide; the `Collide_*` boxes still do.
  Since 2027-01-02 the court lines are two flat meshes, white and navy, 0.02 over the
  boards (`tools/meshart/props/lobby_court.py`), in place of 109 raised parts (user).

**`Portal_PvE` leads to the gym island (`TargetArenaId = IslandReview`) since
2026-12-25** (user). The old flat arena (`Default`) is still in the place and
has no door. `TEMP_IslandWalkthrough` is deleted.

Return pads: `LobbyReturnPad` on the old arena's bridge and one per duel arena.
The boss island has none; players use the Leave button.

Geometry is in the place file, not git: Rojo maps no `Workspace`. The same is
true of the portal attributes, so a portal that "stopped working" after a
place-file revert is the first thing to check; re-running `lobby/layout.luau`
puts them back.

Since 2027-01-01 four invisible walls to 50 studs and a ceiling keep players in.
See [[design/boss-arena]] § Containment for Flame Cloak.

## Constants (`src/shared/Lobby/init.luau`)

| Name | Value | Meaning |
|---|---|---|
| `PORTAL_TAG` | `"ModePortal"` | The portal pad tag |
| `Attributes.TargetArenaId` / `TargetMode` / `ModeLabel` | — | Destination and label, authored |
| `Attributes.Occupancy` / `Capacity` / `Waiting` | — | Published by the server |
| `Attributes.SignHeight` | — | Optional per-portal sign height, authored |
| `Attributes.SignScale` | 1 | Optional share of a mounted sign's full size, for a small room (the tutorial's exit: 0.5) |
| `Attributes.SignMount` | — | Optional `Vector3` from the pad centre: hang the sign flat there, facing that way. Lobby doors: `(-3.8, 0, 0)` |
| `PANEL_RANGE_STUDS` | 22 | Client offers the panel |
| `SERVER_RANGE_STUDS` | 34 | Server honours a request |
| `REQUEST_COOLDOWN_SEC` | 1 | Per-player accepted-request spacing |
| `QUEUE_FLUSH_SEC` | 1 | Heartbeat cadence |
| `SIGN_HEIGHT_STUDS` | 16 | Billboard height, when the pad has no `SignHeight` |
| `Action` | `"join" \| "cancel"` | The two remote actions |

## Files

```
src/shared/Lobby/
  init.luau                        — vocabulary + ranges (above)
  Remotes/PortalRequest.model.json — request up; refusal key down
  Remotes/LeaveRequest.model.json  — no payload; take me home
src/server/Lobby/
  LobbyService.server.luau         — queues, validation, flush heartbeat, published counts
  QueueRules.luau                  — prune, instanced-portal detection, arena request, publish, dead-portal drop, request cooldown
src/client/UI/
  PortalGui.client.luau            — signs + panel + proximity
  LeaveGui.client.luau             — the arena's Leave button + confirm
src/shared/Hud/
  PortalPanelBuilder.luau · PortalPanelConfig.luau — also LeaveGui's panel
  LeaveButtonBuilder.luau · LeaveButtonConfig.luau
```

## Verification

- **Stage 4c** (2026-09-07, client-side): hub HUD suppressed and restored
  across a portal; `LobbyService` logged `took Boss Fight -> Default`, `took
  Return to Lobby -> Lobby`, `queued for Duel (position 1)`, `left the
  queue`, `Portal refused ... out of range (80 studs)`.
- **Stage 6** (2026-09-19, client-side): PvP portal `0/4 in` → `0/4 in - 1
  waiting` on Join, back to `0/4 in` on Leave queue; boss portal transferred
  at once; return pad brought the player home with the HUD gated off.
- **Two-client duel** (queue of two lands together, forfeit, countdown
  leaver): user-driven, `nimbalyst-local/stage6-duel-two-client.md`.

## Tests

The queue tables are Script-local in `LobbyService`. The rules around them
moved to `QueueRules` on 2026-12-24, covered in the Arena suite by
`lobby_portal_rules`, `return_pad_keeps_its_user` and `lobby_request_cooldown`. What the Multiplayer suite
pins ([[systems/Tests]]):

- `duel_waits_for_two` — the seat rule the queue relies on (`freeSeats`,
  `minPlayers`, a one-player duel stays waiting).
- `scene_slots_have_sessions` — every pool portal names a registered mode;
  every `ArenaSlot` has a session.
- `transfer_moves_roster_and_attributes`, `registry_views_agree` — the
  transfer the flush performs.

`candidateSessions`, `intake` and `flushPortal` are still in the Script; a
queue that grows rules (priorities, party grouping) should move them out too.

## Cross-references

- Design and decisions → [[design/lobby]] (stages 4, 5, 6 detail)
- Scaling the pad pool, and why it stays fixed for now → [[design/arena-instancing]]
- Sessions, `freeSeats`, `minPlayers`, transfer, player state → [[systems/GameMode]]
- HUD suppression policy table → [[concepts/HudGate]]
- Round-over copy on return (`RIVAL LEFT`, `BOSS DEFEATED`) → [[systems/HUD]] § RoundOutcomeCopy

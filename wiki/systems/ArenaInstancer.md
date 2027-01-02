---
type: system
description: Arenas cloned on demand — ArenaInstancer opens a template on a grid cell for one player, gives it a session, streams it in, moves the player and tears it down when its roster empties; ArenaLifecycle tells block pools, NPCs and the bot. Built 2026-12-24; live for the bot duel (PvPBotDuel, template BotDuel), checked with one client on localhost.
updated: 2027-01-02
---

# ArenaInstancer

`src/server/Arena/`. Design, reasons and stages: [[design/arena-instancing]]
§ Bot duel.

> [!NOTE]
> Since 2027-01-02 the tutorial room uses it too (`Tutorial.arenaTemplate = "Tutorial"`,
> [[design/tutorial]]); `TutorialService` calls `open` and `enter` itself for a first visit.
>
> Live since 2026-12-24 (stage I4) for the bot duel:
> `PvPBotDuel.arenaTemplate = "BotDuel"`. The template
> `ServerStorage.ArenaTemplates.BotDuel` is place-file content and **the place
> had not been saved** when this was written. Without it the portal refuses with
> "Couldn't open an arena. Try again." and `bot_duel_template_is_valid` passes as
> SKIPPED. Checked with one client on localhost; two clients and real-network
> timing are not ([[design/bot-duel]] § Not verified).

## Files

| Module | Owns |
|---|---|
| `ArenaInstancer.luau` | which instanced arenas exist, their state (`Opening` / `Open` / `Closing`), `open`, `enter`, `close`, the sweep (`start` / `stop()` / `isSweeping()`) |
| `ArenaGrid.luau` | pure cell allocation, quarantine, cap |
| `ArenaTemplate.luau` | `validate` and `stamp` over a Model |
| `SceneTemplates.luau` | templates copied at boot from an arena in the scene (`SCENE_TEMPLATES`): the boss island, for the solo fight ([[design/solo-boss]]) |
| `ArenaLifecycle.luau` | `onOpened` / `onClosing` callback lists |
| `ArenaInstancerConstants.luau` | grid, timeouts, names, tag lists |

## Lifecycle

1. `open(mode, player)` does not yield: validates the template, takes the
   lowest free cell, clones, stamps `ArenaId` (`<template>-<n>`, never
   reused), pivots, sets `Atomic`, parents to `Workspace.InstancedArenas`,
   creates and starts the session, then `ArenaLifecycle.opened`. A failed
   listener or an arena with no letters tears it down again. One arena per
   player.
2. `enter(arenaId)` marks the player `Queued`, asks the engine to stream the
   arena (waits at most 3 s, not relying on the engine's own timeout),
   rechecks that the player is still there, alive and in the lobby, then
   transfers them.
3. A 1 s sweep closes an arena that has had its player and has an empty
   roster, waiting up to 3 s while its round is still Active.
4. `close` sends home anyone still mapped, calls `closing` listeners,
   destroys the session, then the Model, and quarantines the cell for 15 s.
   Each step runs even if an earlier one fails. It fires no `RoundEnded`.
5. `stop()` (2026-12-30) undoes `start()`: it cancels the sweep and closes every
   live arena through `close`, so players go home; an `enter` still waiting
   finds its arena gone and gives up. Safe to call twice, and `start()` works
   again afterwards. `isSweeping()` says whether the sweep runs.
   `LobbyService.disable` calls `stop()` ([[systems/Lobby]] § Lifecycle). Test:
   `instancer_stop_closes_everything`.

A template is refused when an arena-tagged part has no `ArenaId`, or it has no
`BlockSpawnVolume`, or no pad with the mode's spawn tag. `LobbyService` checks
templates at boot.

## Grid

| Constant | Value |
|---|---|
| Origin (cell 0) | (-600, 203, -1600) |
| Stride | 500 studs, both axes |
| Columns | 8, alternating around the origin's X; rows toward -Z |
| Cap | `Players.MaxPlayers` + 4 |

A template too big for this grid has its own in `TEMPLATE_GRIDS`. `BossIsland`: origin
(6000, 174.75, -1600), stride 1,700, 5 columns.

## Who listens

| Listener | On opened | On closing |
|---|---|---|
| `BlockSpawnerService` ([[systems/BlockSpawner]]) | builds the arena's pool | destroys it |
| `NPCService` ([[systems/NPC]]) | — | drops the arena's set |
| `BotDuelService` ([[systems/BotDuel]]) | — | ends the duel |

A listener must not yield, so this is not a BindableEvent: a deferred signal
would run after the Model is gone. Word kits and fossil walls work in
templates since 2027-01-02: `BlockSpawnerService` tells both watchers about a new
arena's pool. `ARENA_TAGS` includes the breakable gate-zone tag
(`BreakableWallConstants.ZONE_TAG`).

**Breakable walls** are registered only inside `workspace`: a template's tagged
parts are ignored and each clone's register as it is parented (2026-12-25,
[[systems/BreakableWalls]]).

## Entry from the hub

A portal whose mode names an `arenaTemplate` is instanced: no queue
([[systems/Lobby]] § Instanced portals).

## A round cut short

`RoundManager.disable` calls the mode's `onRoundEnd` when it stops an Active
round (2026-12-30), so `PvPDuel` drops its kill-limit entry for an arena closed
mid-round. No `RoundEnded` is fired. Test: `round_cut_short_tells_mode`.

## Tests

The `arena_*`, `instancer_*`, `boot_scan_*`, `pool_*`, `close_*` and
`sweep_close_rule` tests in `Suites/Arena/`, plus `bot_duel_template_is_valid`
for the authored template ([[systems/Tests]]).

On a client (2026-12-24, one client, localhost): three joins opened `BotDuel-11`,
`-12` and `-13`, each about 0.07 s from request to standing in the arena, with
all 30 parts present and `GameplayPaused` never set. The return pad mid-round had
the player home in 0.05 s and the arena gone in 0.92 s with nothing left.

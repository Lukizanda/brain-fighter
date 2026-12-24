---
type: system
description: Arenas cloned on demand — ArenaInstancer opens a template on a grid cell for one player, gives it a session, streams it in, moves the player and tears it down when its roster empties; ArenaLifecycle tells block pools, NPCs and the bot. Built and suite-tested 2026-12-24; no mode uses it yet.
updated: 2026-12-24
---

# ArenaInstancer

`src/server/Arena/`. Design, reasons and stages: [[design/arena-instancing]]
§ Bot duel.

> [!NOTE]
> Not live. No registered mode sets `arenaTemplate`, and there is no
> `ServerStorage.ArenaTemplates` folder yet (stage I4). It has run only in the
> test suite, against a fixture template and a test mode.

## Files

| Module | Owns |
|---|---|
| `ArenaInstancer.luau` | which instanced arenas exist, their state (`Opening` / `Open` / `Closing`), `open`, `enter`, `close`, the sweep |
| `ArenaGrid.luau` | pure cell allocation, quarantine, cap |
| `ArenaTemplate.luau` | `validate` and `stamp` over a Model |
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

## Who listens

| Listener | On opened | On closing |
|---|---|---|
| `BlockSpawnerService` ([[systems/BlockSpawner]]) | builds the arena's pool | destroys it |
| `NPCService` ([[systems/NPC]]) | — | drops the arena's set |
| `BotDuelService` ([[systems/BotDuel]]) | — | ends the duel |

A listener must not yield, so this is not a BindableEvent: a deferred signal
would run after the Model is gone. Word kits and fossil walls must stay out of
templates, because their watchers only start for boot pools.

## Entry from the hub

A portal whose mode names an `arenaTemplate` is instanced: no queue
([[systems/Lobby]] § Instanced portals).

## Known limit

`PvPDuel` keeps one kill-limit entry for each arena closed mid-round. Ids are
never reused, so it is harmless.

## Tests

The `arena_*`, `instancer_*`, `boot_scan_*`, `pool_*`, `close_*` and
`sweep_close_rule` tests in `Suites/Arena/` ([[systems/Tests]]).

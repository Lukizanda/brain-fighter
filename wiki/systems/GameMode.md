---
type: system
description: Game mode framework — SessionRegistry (the session tables, as a module) over per-session RoundManager instances that each own a ScoreTracker; per-arena SpawnManager scored against the session roster; mode config carries allowsPvP / timeLimit / countdownSec instead of global flags; BroadcastAudience scopes the remaining screen-space remotes. Registered modes are PvEBoss (default), PvPDuel, PvPBotDuel (one human against a scored bot, 2026-12-24), NoOp and Lobby. Rewritten 2026-09-09 (refactor chunk 8, the Phase 6 stage-7 rewrite).
updated: 2027-01-03
---

# GameMode System

The server runs **sessions**. A session is one mode definition bound to one arena slot, with its own roster, its own round state machine and its own scores. The code creates two at boot — the hub (`Lobby`, running `LobbyMode`, never starts a round) and the arena (`Default`, running the mode named by `workspace.ActiveGameMode`; unset or unknown means `PvEBoss`), then one more per `ArenaSlot`-tagged scene instance (the two duel pads and the bot-duel arena, § Modes) — and players move between them by transfer. See [[design/lobby]] § Session model for why this shape.

> The competitive template modes (`FFADeathmatch`, `TeamDeathmatch`, `TeamService`) were deleted in `6610291` (2026-06-22). Refactor chunk 8 (2026-09-09) removed the last of the team plumbing that survived them — `TEAMS_ENABLED`, the friendly-fire branch, nametag team colour, `winnerTeamName`, `getTeamConfig`, `GameModeTypes` — and the three global round flags. Nothing about teams is left to flip.

## Ownership

| Thing | Owner | Lives in |
|---|---|---|
| Which sessions exist, which one a player is in, who is queued | `SessionRegistry` (ModuleScript) | `src/server/GameMode/Scripts/SessionRegistry.luau` |
| One session's roster, round loop and scores | `RoundManager` instance | `Scripts/GameModeService/RoundManager.luau` |
| One session's kills / deaths / assists and their broadcast | `ScoreTracker` instance, constructed by its `RoundManager` | `Scripts/GameModeService/ScoreTracker.luau` |
| The leaderstats mirror and the assist history | `ScoreTracker` module-level (server facts, not session facts) | same file |
| Which pad a player spawns on, per arena | `SpawnManager` | `Scripts/GameModeService/SpawnManager.luau` |
| Boot wiring, the player lifecycle, kill routing | `GameModeService` (Script) | `Scripts/GameModeService/init.server.luau` |
| The `ArenaId` / `PlayerState` Player attributes | `SessionRegistry` — the only writer | — |

## SessionRegistry (2026-09-09)

`GameModeService` used to hold `sessions`, `playerSessions` and `queued` as Script locals and hand them out through three untyped BindableFunctions (`TransferPlayer`, `SetPlayerQueued`, `AllowsPvP`). Those are gone from disk and from Studio. The tables live in a module every consumer requires:

```lua
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

SessionRegistry.initialize({ gameStateChangedRemote, roundStartedEvent, roundEndedEvent, fallbackMode })
SessionRegistry.create(arenaId, modeDefinition)  -- RoundManager.new + SpawnManager.registerArena; does NOT start the loop
SessionRegistry.destroy(arenaId)                 -- unassigns anyone still in it, unregisters the arena, session:destroy()

SessionRegistry.forPlayer(player)   -- Session?
SessionRegistry.forArena(arenaId)   -- Session?
SessionRegistry.rosterOf(arenaId)   -- { Player }? — nil means "no such session", distinct from an empty roster
SessionRegistry.all()
SessionRegistry.combatantsOf(arenaId)          -- roster plus the session's bot opponent; what spawn picks score against
SessionRegistry.opponentForCharacter(model)    -- the session and Combatant embodied by this rig, or nil

SessionRegistry.assign(player)      -- join → the Lobby session, always
SessionRegistry.unassign(player)
SessionRegistry.transferPlayer(player, targetArenaId)  -- roster move + attributes + pivot to a pad; false if not placed; yields only for a dead player
SessionRegistry.transferDetached(player, targetArenaId, onDone?)  -- the same on its own thread, pcall'd; for moving several players
SessionRegistry.loadIntoArena(player)                  -- new character onto a pad of their arena; yields; false if not placed
SessionRegistry.setQueued(player, isQueued)            -- false for a player with no session

SessionRegistry.modeFor(player) · arenaIdFor(player) · isRoundActiveFor(player) · allowsPvPFor(victim)
```

Consumers: `GameModeService` (wiring), `LobbyService` (`transferDetached` from the queue flush, `transferPlayer` from the Leave button, `setQueued` / `all` / `forArena` from the portal queue — a pool portal's candidates are every session whose `getMode()` is the portal's `TargetMode`, sorted fullest-first, and a session takes queued players only when `freeSeats()` allows and the queue can bring it to `minPlayers()`), `HealthService` (`allowsPvPFor` injected into `applyDamage`), and `BroadcastAudience`, whose resolver `initialize()` registers over these tables.

**`allowsPvPFor` before boot is false.** A hit that lands before `GameModeService.initialize()` has assigned the victim gets "no PvP", not a hang — the BindableFunction it replaced would have yielded forever if invoked unbound, which is why the old one had to be bound at file scope.

**A finished round sends its roster home** (stage 5). `create` passes RoundManager an `onIntermissionEnd` that calls the module-local `sendRosterHome(arenaId, roster)`: every roster member the registry maps to that session is sent to `Arena.LOBBY_ID` with `transferDetached`; a roster-only member (the suite's pattern) is just dropped from the roster. Only a session whose round actually ends ever fires it — the lobby never runs one, NoOp's never ends.

**`transferPlayer` pivots, it does not reload.** Reloading resets health, drops the Tool and rebuilds every `ResetOnSpawn` ScreenGui on a path a player crosses several times a session. A dead player is reloaded because there is nothing to pivot. The spawn pick runs *after* the roster move so threat scoring sees the target arena's roster.

**Loading and placing** (2026-12-30) goes through `Scripts/CharacterPlacement`, behind `loadIntoArena`: the one path for a respawn and for a transfer of a dead player. It calls `LoadCharacterAsync`, waits at most `CHARACTER_LOAD_TIMEOUT_SEC` (10), rechecks after every wait that the player is still on the server and in the same session, and picks the pad only once the character has loaded. `transferPlayer` returns false if the player was not placed, though the roster and attributes have already moved. The character source is a `BodySource` table, so `transfer_survives_a_leaver` can stand in a player who leaves mid-load. A real client disconnecting mid-load has not been tested.

## RoundManager — one session

`RoundManager.new(deps)` is the state machine `WaitingForPlayers → Countdown → Active → PostRound → loop`, per session:

- **Roster.** `addPlayer` / `removePlayer` / `getPlayers` / `getPlayerCount`. `_waitForPlayers` gates on the roster count, never on `#Players:GetPlayers()`, so another session's players cannot start this one's round.
- **Scores.** The constructor builds `ScoreTracker.new({}, arenaId)`; roster changes are forwarded to it; `recordKill(killer, victim, cause)` and `getScoreTracker()` expose it. A round start calls `tracker:reset()` on *this* session's members only.
- **Timer and countdown come from the mode config.** `_countdown` runs only if `getConfig().countdownSec` is a positive number; `_activeRound` counts down only if `getConfig().timeLimit` is a number, and asks the mode for a leader when it hits zero. Absent means no countdown / unlimited. A mode with `suddenDeath = true` (only PvEBoss) plays on instead: nobody respawns (`allowsRespawn`, except once for those already waiting), `freeSeats` is 0, `SuddenDeathStarted(arenaId, startedAt)` fires, and the mode is asked for a leader once nobody is left standing ([[design/sudden-death]]).
- **Broadcast is per roster.** `_broadcastState` does `FireClient` per member with `{ roundState, timeRemaining, timeLimit, winnerId, winnerName, outcome, respawnTime, returnsToHub, timeAdded, suddenDeathAt, standing, teamSize, isOut }`; the last four only in sudden death, `isOut` per player. `timeLimit` is the new field: `RoundTimerGui` shows its chrome only when it is present, so an untimed mode never puts "0:00" on screen and two sessions can differ. `winnerTeamName` is gone from the payload and from `GameStateGui`.
- **`RoundStarted` fires with the roster** (chunk 6) — `EconomyService` zeroes each member's energy ledger off it. `RoundEnded` fires `(winnerId, winnerName, arenaId, outcome)`.
- **Start hold** (2026-12-31). In a mode with `holdsUntilStart` (only `PvPBotDuel`) a player placed before the round is Active is anchored on their pad by `StartHold`, the only writer of a player root's `Anchored`. `RoundManager.onPlaced` holds; going Active, leaving the roster or a halted session lets go. The character attribute `StartHoldFacing` tells the client: `StartFacing` turns the camera that way once, and a dash is refused. `StartFacing` also turns it once on arriving in a tutorial room, the way the spawn pad faces, with no hold (2027-01-02).
- **Opening** (2027-01-01). With `holdsThroughOpening` (only `PvEBoss`) the start hold goes on into the Active round until the session's `endOpening()` is called; `BossService` calls it when the boss is awake ([[systems/Boss]] § Entrance). After `OPENING_MAX_SEC` (15) the round ends it itself, so nobody stays held. A waiting round looks for players every `ROSTER_POLL_SEC` (0.1 s), so the boss is there about 0.15 s after the first arrival.
- **Holding mid-round** (2027-01-01). `holdFor(seconds)` keeps everyone alive where they stand, to watch something, and a player who respawns meanwhile joins it. Used by the boss's death ([[systems/Boss]] § Death). It does nothing during an opening, which has its own hold. `endHold()` ends it early.
- **PostRound length per outcome** (2027-01-01). A mode's `intermissionSecByOutcome` overrides `INTERMISSION_DURATION` for the outcomes it lists. Only `PvEBoss` has one: `BossDefeated` gets `PVE_VICTORY_INTERMISSION_SEC` (10), because the death cutscene takes the first 7.6 s. `shortenIntermission(seconds)` caps what is left of this round's wait, also when called just before PostRound begins; used when everyone skips that cutscene ([[systems/Boss]] § Skipping a cutscene).
- **Roster bounds** (stage 6). `minPlayers()` is the mode's `minPlayers` or `MIN_PLAYERS`; `_waitForPlayers` gates on it and the loop re-checks it after the countdown (a duellist who leaves during the 5 s sends the pad back to waiting instead of handing the other a win on the first Active tick). Since 2026-12-24 the countdown also stops as soon as the roster falls under the minimum, so the seats reopen at once. `freeSeats()` is the one rule the portal queue asks: `PostRound` → 0; no `maxPlayers` → unbounded; capped and `WaitingForPlayers` → the empty seats; capped and running → 0.
- **A fault does not end an arena's rounds** (2026-12-30). The mode callbacks (`onRoundStart`, `checkWinCondition`, `getRoundLeader`, `onRoundEnd`) and the session's `onIntermissionEnd` run through `_guarded` (pcall), and each failing callback is logged once a round. If the loop still throws, `_superviseLoop` restarts it after `ROUND_LOOP_RESTART_DELAY_SEC` (5), firing `RoundEnded` first if a round was active. Test: `round_loop_survives_throws`. (The session-level `onRoundEnd` dependency was removed 2026-12-30: nothing passed it. The mode's `onRoundEnd` stays.)
- **`onIntermissionEnd(roster)`** (stage 5) is an optional dependency fired once the PostRound wait runs its course while the session is still live, before the loop re-enters `WaitingForPlayers`. RoundManager still knows nothing about lobbies; `SessionRegistry` supplies the callback.
- **No empty-room waiting (2026-12-24).** The intermission (now 5 s,
  `INTERMISSION_DURATION`) ends early when the roster is empty. `returnsToHub`
  (true when the session has `onIntermissionEnd`) makes the card and timer strip
  say "Back to the lobby in…" instead of "Next round in…".
- **`extendTime(seconds, maxRemainingSec)`** puts time on a running timed round,
  never past the cap, and broadcasts `timeAdded` once ([[systems/Boss]]
  § Scaling with fighters).
- **`PlayerEntered(player, arenaId)`** (2026-12-30): `SessionRegistry` (the private
  `announceEntered`) fires it after every transfer and respawn, once the character
  stands in the arena.
- **A respawn is dropped if the player already has a new body**: they left, or the round
  sent them home, while dead (2026-12-30).
- **`Arena.slotModeOf(arenaId)`** reads a scene slot's `Mode` on either side
  ([[systems/AutoTarget]]).
- `disable()` is a flag, not `task.cancel` — every await point is a `task.wait` inside an `_isLive(generation)` check, and the `_generation` counter covers the stop-then-start overlap cancel used to guard. `destroy()` disables, clears the roster and destroys the tracker. `disable()` during an Active round first calls the mode's `onRoundEnd` (guarded), so per-arena mode state such as `PvPDuel`'s kill limit is dropped; no `RoundEnded` is fired (2026-12-30, test `round_cut_short_tells_mode`).

## The bot opponent: `Combatant` (2026-12-24)

A mode with `botOpponent` gets one `Combatant` per session
(`shared/GameMode/Combatant.luau`): `UserId`, `Name` ("Scribble [BOT]"),
`Character?`, `isBot`. It is made by the `RoundManager`, has a score row and can
win, and is **not on the roster**, so it fills no seat and receives no remote.
`session:getOpponent()` reads it; `getCombatants()` is roster plus opponent.

- `UserId` counts down from `BOT_OPPONENT_FIRST_USER_ID` (-1000001), unique per
  session and never reused, because it keys server-wide state (pop rate limit,
  energy ledger, collect stream).
- The table is the score key. Guard anything needing an Instance with
  `typeof(key) == "Instance"`, ask `Combatant.isBot(key)`, and do not send it
  through a BindableEvent.
- `Character` has one writer, `BotDuelService` ([[systems/BotDuel]]).

## ScoreTracker — one per session (2026-09-09)

Audit F12: the tracker was one server-wide table, so any session's round start zeroed every player on the server and a win check in one arena read the other arena's kills. Now:

- **Instance state** is `scores[key]` for the session's members (Players, and the bot's `Combatant` where the mode has one; `countsForLeaderstats = false` keeps a session off the leaderstats mirror). `recordKill` credits the victim's death, the killer's kill and any assistants *that are members*; a killer in another session earns nothing here (cross-session damage is PvP-gated anyway). `reset()` zeroes members and forgets the assist history on their own characters only.
- **Broadcasts go to members.** `ScoreUpdate` is serialized from the instance's members alone, so the scoreboard a player sees lists exactly their session's roster; `KillFeed` lands only on the session the kill happened in. `ScoreTracker` no longer needs `BroadcastAudience`. Payload shapes are unchanged — `ScoreboardGui` and `KillFeedGui` are untouched.
- **Module-level, deliberately:** the leaderstats mirror (`ensureLeaderstats` / `forgetPlayer`, one folder per Player for the life of their connection — a transfer must not rebuild it) and the assist history (`PlayerDamaged` carries no session, and a victim's Humanoid is the same object whichever tracker later asks). An assist needs damage within `GameModeConstants.ASSIST_WINDOW_SEC` (10 s) of the kill. The history is kept for `GameModeConstants.DEATH_HISTORY_GRACE_SEC` (1 s) after `Humanoid.Died`, so `recordKill` finds it whichever of `Died` and `PlayerEliminated` is delivered first; `Destroying` still drops it at once (2026-12-30, test `assist_survives_died`). The mirror follows whichever session the player is currently scored in: observed Deaths going 1 → 0 on a transfer out of the lobby into a fresh Default round.
- `recordBotKill` is deleted. `victimTeamColor` is therefore never sent; `KillFeedGui` still tolerates its absence.

## SpawnManager — per arena, scored against the roster

`registerArena(arenaId, spawnTag)` binds a slot to the tag its mode authors pads with; a candidate is a `BasePart` carrying that tag whose `Arena.idOf` matches. Nothing tagged → any `SpawnLocation` in the workspace, deliberately unfiltered by arena (the misconfigured-scene path's job is to put the player *somewhere*).

`getBestSpawn(player, arenaId, roster)` scores each candidate by distance to the nearest living enemy **on the roster it is handed** — audit F13: it used to iterate `Players:GetPlayers()`, so a hub player near the arena boundary counted as a threat. Callers pass `session:getCombatants()` / `SessionRegistry.combatantsOf(arenaId)` (since 2026-12-24, so the bot counts as a threat). The team filter (`filterSpawnsForPlayer`, `teamFilter`) is deleted.

**Except for the opening** (2027-01-01): while it lasts, players are placed on the pads tagged `openingSpawnTag` (`BossOpeningSpawn`), facing the boss, the middle one (`_01`) first and skipping any with a teammate within `OPENING_PAD_TAKEN_STUDS`. The island has nine, 60 studs from the boss with a clear view of it, in `Workspace.Arena.IslandReview.BossOpeningPads` (place file only). An arena with none uses `spawnTag`.

**Boss fights hide the spawn** (`spawnsHideFromBoss`, PvEBoss only, 2026-12-30). There the roster are teammates and the boss is the threat. The pick is the best pad by, in order: out of the boss's sight; fewest teammates within `SPAWN_CROWD_RADIUS_STUDS` (a teammate sent to a pad in the last `SPAWN_PICK_HOLD_SEC` counts as on it, so a group landing together spreads out); farthest from the boss. Sight is a ray from where the boss looks and aims (root + `NPCConstants.EYE_HEIGHT`), stopped by any colliding part, invisible cover included. It is not [[systems/LineOfSight]], the rule for player spells. Before the boss appears its `BossPoint` stands in; both lookups are `shared/Boss/BossLocator`. Test: `spawn_hides_from_boss`.

`Arena.SpawnTags` now has a `Default` key for the shipped arena's pad. The tag *name* is still `FFASpawn` — that is what `Workspace.Arena.SpawnZone.SpawnLocation` carries (with `ArenaId = Default`), and retagging the pad is a Studio change, not a code change. The old wiki claim that nothing carried `FFASpawn` was stale: the Default arena registers with 1 spawn point.

## Mode config (Q7, 2026-09-09)

`GameModeDefinition.getConfig()` returns a `ModeConfig`:

| Field | Meaning | Lobby | NoOp | PvEBoss | PvPDuel |
|---|---|---|---|---|---|
| `scoreLimit` | kills that end the round | 0 | `math.huge` | `math.huge` | `workspace.DuelKillLimit`, fallback `DUEL_KILL_LIMIT` (1 since 2026-12-25; the place attribute was 3 and was set to 1, set in Studio 2026-12-25); snapshotted per arena on round start. `PvPBotDuel` uses its own `BOT_DUEL_KILL_LIMIT` (1) |
| `timeLimit?` | seconds of Active before a time-out; **absent = unlimited** | absent | absent | 330 (`PVE_ROUND_TIME_LIMIT_SEC`; 300 until 2027-01-01) | `workspace.DuelTimeLimitMin` × 60, fallback `DUEL_TIME_LIMIT_MIN` (3) |
| `countdownSec?` | pre-round countdown; **absent or 0 = skipped** | absent | absent | 0 (`PVE_COUNTDOWN_SEC`; the boss entrance is the wait, since 2026-12-30) | 5 (`DUEL_COUNTDOWN_SEC`) |
| `respawnTime` | `GameModeConstants.RESPAWN_TIME` | 4 | 4 | 4 | 4 |
| `spawnTag` | one of `Arena.SpawnTags` | `Lobby` | `Default` | `Default` | `PvPArena` |
| `holdsThroughOpening?` | players stay held into the round until `endOpening()` (§ RoundManager) | absent | absent | **true** | absent |
| `openingSpawnTag?` | pads used while that lasts | absent | absent | `BossOpeningSpawn` | absent |
| `spawnsHideFromBoss?` | pads picked by the boss's sight (§ SpawnManager); absent = far from everyone on the roster | absent | absent | **true** | absent |
| `intermissionSecByOutcome?` | PostRound seconds per `RoundOutcome`; absent = `INTERMISSION_DURATION` (5) | absent | absent | `BossDefeated` 8 | absent |
| `runsRounds?` | whether the session's loop is started; absent = true | false | true | true | true |
| `allowsPvP?` | player-on-player damage, resolved through the **victim's** session; absent = false | false | false | false | **true** |
| `holdsUntilStart?` | keep each player on their mark until the round is Active; true only for `PvPBotDuel` | absent | absent | absent | absent |
| `minPlayers?` | roster the round waits for before its countdown; absent = `MIN_PLAYERS` (1) | absent | absent | absent | 2 (`DUEL_PLAYERS`) |
| `teamStart?` | `{ minReady, countdownSec }`: the door to this mode gathers a team, and nobody joins later ([[design/team-gathering]], 2027-01-03) | absent | absent | 2, 10 s | absent |
| `maxPlayers?` | roster cap; absent = unbounded. **A capped round fills before it starts** — `freeSeats()` is 0 once the countdown begins | absent | absent | absent | 2 |

Three fields were added 2026-12-24: `botOpponent?` (absent = false), `countsForLeaderstats?` (absent = true) and `arenaTemplate?` (a `ServerStorage.ArenaTemplates` name; sessions of the mode are then made on demand by [[systems/ArenaInstancer]]). `PvPBotDuel` is `PvPDuel`'s config with `minPlayers = maxPlayers = 1`, `allowsPvP = false`, `botOpponent = true`, `countsForLeaderstats = false` and `arenaTemplate = "BotDuel"`.

**Callbacks carry the arena id** (stage 5): `onRoundStart(arenaId)`, `onRoundEnd(arenaId)`, `checkWinCondition(scores, arenaId)`, `getRoundLeader(scores, arenaId)`. One mode table serves every session running that mode, so per-round state has to be keyed; Lobby and NoOp ignore the argument.

**Rounds say why they ended** (stage 6): `checkWinCondition` returns `(shouldEnd, winnerUserId, outcome)` and `getRoundLeader` returns `(leaderUserId, outcome)`, where `outcome` is a `GameModeConstants.RoundOutcome` id — `BossDefeated`, `BossSurvived`, `ScoreLimit`, `Forfeit`, `TimeUp`, `Draw`, `Abandoned`. `RoundManager` substitutes `TimeUp` for a nil time-out outcome, fires `RoundEnded(winnerId, winnerName, arenaId, outcome)` and puts `outcome` on the PostRound payload; the client turns it into copy in `Hud/RoundOutcomeCopy` ([[systems/HUD]]).

`TEAMS_ENABLED`, `ROUND_TIMER_ENABLED` and `ROUND_COUNTDOWN_ENABLED` are deleted from `GameConfig` (`PLAYER_VS_PLAYER_ENABLED` went in chunk 4). A global flag could only ever be right for one session at a time; a duel mode that wants a timer sets `timeLimit` and `countdownSec = GameModeConstants.COUNTDOWN_DURATION` on its own config. `teamBased` is gone; no team name anywhere in the win-condition returns. `onPlayerKill(killer: Player?, victim, cause)` — the third argument is the kill-feed cause id, not a weapon name.

**NoOp's `timeLimit` is deliberately still unlimited.** Chunk 6 noted that the Default round therefore starts exactly once per session and nothing downstream of `RoundStarted` fires twice in a playtest. A finite limit would fix that at the cost of re-firing `RoundStarted` — and the energy-ledger reset that listens to it — every few minutes in the shipped arena, which is a gameplay decision nobody has taken. Round-start isolation is proven by the suite and by a real transfer instead (§ Verification).

## Modes

| Mode | Status | Notes |
|---|---|---|
| Lobby | Live (hub) | `runsRounds = false`; the session holds a roster and pads but its loop is never started, so `RoundManager` needs no notion of a lobby. |
| PvEBoss | **Live (Default arena, registry default)** — Phase 6 stage 5, 2026-09-19 | Co-op boss fight. No countdown (the boss entrance is the wait), `timeLimit = 330`, then sudden death (players respawn until it starts; until 2027-01-02 the clock itself was the fail state), `scoreLimit = math.huge`. `checkWinCondition(scores, arenaId)` ends the round when `defeated[arenaId]` is set by the Boss domain's `BossDefeated` Bindable, or when the score table is empty (roster left — the stage-4a trap, closed here). No winner is ever credited (`getRoundLeader` → nil). `spawnTag` is `Default`'s pad tag because the PvE arena *is* the shipped slot. |
| NoOp | Live (selectable) | `scoreLimit = math.huge`, no timer, no countdown: the session enters Active once and stays there. Selectable through `ActiveGameMode`; the Multiplayer suite's throwaway sessions run it. |
| PvPDuel | **Live (two scene-authored duel pads)** — Phase 6 stage 6, 2026-09-19 | 1v1. `minPlayers = maxPlayers = 2`, `allowsPvP = true`, kill limit and clock from the `DuelKillLimit` / `DuelTimeLimitMin` Workspace attributes (fallback 1 / 3 min; one defeat ends it since 2026-12-25; both reaching the limit between two win checks is a draw, since 2026-12-25). `isDuel = true`. Ends on the kill limit (`ScoreLimit`), on a roster below two (`Forfeit` — the survivor is credited; a disconnect and the return pad are the same event), on an empty roster (`Abandoned`), or on the clock (`TimeUp` to the kill leader, `Draw` on level kills). Never the arena default — bound to `Duel1`/`Duel2` by their `Mode` attribute. |
| PvEBossSolo ("PvE Boss Solo") | **Live (a copy of the island per player)** — 2027-01-02 | `PvEBoss` with one seat and `arenaTemplate = "BossIsland"`; every other rule is shared, and a test holds them equal. Reached through `PvEBoss`'s `soloMode` ([[design/solo-boss]]) |
| PvPBotDuel ("Bot Duel") | **Live (an arena cloned per player)** — 2026-12-24 | One human against the bot. `PvPDuel`'s clock, countdown and respawn; its own kill limit of 1, with a same-check trade a draw (`PvPDuel.limitReached`); `isDuel = true`. No forfeit rule, since a roster of one is normal: no human in the score table ends it as `Abandoned`. No scene slot: each portal join clones an arena `BotDuel-<n>` ([[systems/ArenaInstancer]], [[design/bot-duel]]). |
| FFA Deathmatch / Team Deathmatch | **Deleted** `6610291` | Not recoverable by a flag flip; the modules and now the team plumbing are gone. |

Mode resolution: `workspace:GetAttribute("ActiveGameMode")` looked up in `Modes/init.luau`; unset or unknown falls back to `DEFAULT_MODE = "PvEBoss"` (was `NoOp` until stage 5). The `.rbxl` said `TeamDeathmatch` from `6610291` until 2026-09-19 — every boot in between fell back silently — and now says `PvEBoss`. `LobbyMode` is required directly by `GameModeService` — whether there is a hub is not a configurable question.

**Scene-authored slots** (stage 6): every `ArenaSlot`-tagged instance in the workspace with `ArenaId` and `Mode` attributes gets a session at boot (`GameModeService.createSceneSlots` → `SessionRegistry.create`), after the code-created Lobby and Default. `Modes.find(key)` is the strict lookup for it — unknown key, no session, one warning — so a mistyped pad cannot silently run the boss fight. `Workspace.DuelPads/{Duel1,Duel2}` are the two today; a third is Studio work.

## Broadcast audience

`shared/GameMode/BroadcastAudience.luau` is the seam for a screen-space sender that does not hold a roster. After chunk 8 that is **`BossService` only** — `RoundManager` and `ScoreTracker` fire at their own members. `SessionRegistry.initialize()` registers the resolver (`forPlayer` → `playerSessions`, `forArena` → `sessions`); callers resolve per fire, never caching. An unresolved lookup falls back to *everyone* plus a throttled warn, never to an empty audience — a blank HUD is the failure that costs a playtest to notice. World-space VFX keep `FireAllClients` by design ([[systems/VisualEffects]]).

## Player state

`SessionRegistry` publishes two attributes on the Player instance — `ArenaId` and `PlayerState` (`InLobby` / `Queued` / `InArena`) — because attributes replicate on their own and a late-starting LocalScript reads them the moment it asks. The arena half is derived from the session's mode (`runsRounds` → `InArena`); `Queued` is pushed in by `LobbyService` through `setQueued`, since a queued player is standing in the lobby like everybody else. Entering an arena clears the queue flag. `HudGate` and `LobbyService`'s occupancy counts read these.

## Respawn (2026-09-08)

**GameModeService is the only thing that gives a player a character** (chunk 5):

- `Players.CharacterAutoLoads = false` is the first statement of `initialize()`.
- `onPlayerAdded` calls `watchCharacters`, which connects `setupCharacter` to `CharacterAdded` **before** the bare `LoadCharacterAsync()` that gives a joiner their first body (the engine's SpawnLocation pick lands in the lobby, which has no threat scoring to do). Adopts an already-loaded character for a player who was in the server before the Script initialized.
- `GameModeService.enable()` (called by `initialize()`) connects `PlayerAdded` / `PlayerRemoving` **before** looping over the players already present, and runs each of those on its own thread; a `welcomed` set stops a player being set up twice (2026-12-30).
- Every later character comes from the `humanoid.Died` handler, `scheduleRespawn`: a cancellable `task.delay` of `SessionRegistry.modeFor(player).getConfig().respawnTime`, then `SessionRegistry.loadIntoArena(player)` (§ SessionRegistry). Gated on "has a session", not "round active", so a player who falls off the hub comes back. A respawn that times out is logged and **not retried** (before 2026-12-30 the wait was unbounded).
- Spawn protection is `Protection.grant` from `HealthService` when the player's own arena has a running round ([[systems/Health]] § Protection). Removed 2026-12-30: the 3 s `ForceField` `GameModeService` also gave (`SPAWN_PROTECTION_DURATION`), which stopped no damage.

Measured (chunk 5): one `CharacterAdded` per death, in the hub and in the arena.

**Lifecycle** (2026-12-30): `GameModeService` has `enable()` / `disable()` /
`destroy()`, with `destroy` bound to `game:BindToClose`. `disable()` drops the
player and kill listeners, cancels pending respawns and disables every session;
rosters stay. `enable()` watches the players still here again, schedules a
respawn for anyone who died meanwhile and starts the round sessions.
`destroy()` also destroys every session. `Players.CharacterAutoLoads` stays
`false`.

## Kill routing

`PlayerEliminated` → `GameModeService.onPlayerEliminated` → `SessionRegistry.forPlayer(victim)` → `session:getMode().onPlayerKill(killer, victim, cause)` then `session:recordKill(killer, victim, cause)`. The **victim's** session, because the victim is by definition in the arena the kill happened in. `cause` is `DamageResult.cause` (a skill name, a `DamageTypes.Cause`), which is what the kill feed prints. NPC/dummy victims are not tracked.

The duel bot is the exception (2026-12-24): a victim with no Player is looked up with `opponentForCharacter`, and a kill with no `sourcePlayer` is credited to the session's opponent when the damage's `sourceModel` is its rig. No source (a fall, the environment) credits nobody. The server's damage log still names a bot's or NPC's source "Environment".

## Files

```
src/shared/GameMode/
  Arena.luau                        — arena slot vocabulary: ArenaId attribute, Default/Lobby ids, SpawnTags (Default, Lobby, PvEArena, PvPArena, BotDuel), idOf(); SLOT_TAG + MODE_ATTRIBUTE for scene-authored slots (stage 6)
  GameModeConstants.luau            — MIN_PLAYERS, INTERMISSION_DURATION, PVE_*, DUEL_* (players, tunable attribute names + fallbacks, countdown), RESPAWN_TIME, spawn offsets, RoundState + RoundOutcome enums
  GameModeDefinition.luau           — the interface each mode implements; exports ModeConfig, PlayerScore, Scores
  Modes/init.luau                   — mode registry (PvEBoss + PvPDuel + NoOp + Lobby; DEFAULT_MODE = "PvEBoss"; get() lenient, find() strict; both return `GameModeDefinition`-typed values since 2026-12-30)
  Modes/PvEBoss.luau                — the shipped arena's mode: co-op boss fight, clock, BossDefeated objective (Phase 6 stage 5)
  Modes/PvPDuel.luau                — 1v1 on a duel pad: exactly two, kill limit + clock from Workspace attributes, forfeit rule (Phase 6 stage 6)
  Modes/PvPBotDuel.luau             — one human against the bot; delegates to PvPDuel
  Combatant.luau                    — the non-Player fighter (bot opponent)
  Modes/NoOpMode.luau               — idle arena mode, selectable via ActiveGameMode; used by the suite's throwaway sessions
  Modes/LobbyMode.luau              — the hub; runsRounds = false
  BroadcastAudience.luau            — who receives a screen-space remote (resolver registered by SessionRegistry)
  Remotes/                          — GameStateChanged, ScoreUpdate, KillFeed (.model.json each)
src/server/GameMode/
  Events/                           — RoundStarted, RoundEnded BindableEvents (.model.json each). No BindableFunctions.
  Scripts/SessionRegistry.luau      — the session tables (module)
  Scripts/CharacterPlacement.luau   — load a character, then stand it on a pad; knows nothing about sessions
  Scripts/GameModeService/
    init.server.luau                — boot wiring (incl. createSceneSlots for ArenaSlot-tagged pads), player lifecycle, kill routing
    RoundManager.luau               — per-session state machine + roster + its ScoreTracker
    ScoreTracker.luau               — per-session scores; module-level leaderstats mirror + assist history
    SpawnManager.luau               — pad pick per arena, scored against a roster
src/tests/Suites/Multiplayer/
  sessions_isolate_scores · transfer_moves_roster_and_attributes · registry_views_agree · multiplayer_invariants
  pve_round_ends_on_boss_defeated · pve_round_ends_on_empty_roster · pve_intermission_returns_roster_to_lobby (stage 5)
  duel_win_condition · duel_waits_for_two · scene_slots_have_sessions (stage 6)
  transfer_survives_a_leaver · transfer_places_dead_player · round_loop_survives_throws (2026-12-30)
```

## Verification (2026-09-09, chunk 8)

- **Suite** (`RunTests = all`): 33 tests. `sessions_isolate_scores` seeds a death on the lobby tracker, starts a round in a second session whose roster also holds the one harness player, and asserts the lobby's deaths survive and `RoundStarted` carried exactly the test roster. `transfer_moves_roster_and_attributes` and `registry_views_agree` round-trip the real `transferPlayer` into a throwaway arena and back.
- **Single-client playtest, real portal path:** death-zone kill while in the lobby → client received `KillFeed` + a **1-row** `ScoreUpdate` (`d1`, `ArenaId=Lobby`). `PortalRequest(join)` on the PvE pad → `Transferred Lobby → Default`, attributes flipped to `Default` / `InArena`, `[Default] Scores reset` + `Round started! Timer: none`, client received a **1-row** `ScoreUpdate` (`d0`, `ArenaId=Default`) and `GameStateChanged Active timeLimit=nil`; **no** `[Lobby] Scores reset` or `[Lobby] Round started` followed; `RoundTimerGui`'s container stayed `Visible = false` on the client; leaderstats mirror went Deaths 1 → 0 with the session.
- **Two-client half** (each scoreboard lists only its own session's roster; a Default round start leaves the *other* player's lobby scores alone) is user-driven with `nimbalyst-local/chunk8-client-scoreboard.lua` — see the chunk's divergence note in [[design/refactor-plan-2026-09]] for whether it ran.

## Duel switch (2026-12-25)

`isDuel` in the mode config (true for `PvPDuel` and `PvPBotDuel`) makes casts
use each spell's duel version. It is not `allowsPvP`, which is false in the bot
duel. `Modes.isDuelArena(arenaId)` reads the arena slot's `Mode`, so client and
server answer alike; the hub and Default are never duels.

## Cross-references

- Phase 6 session/lobby plan → [[design/lobby]], [[design/build-plan]] § Phase 6; the audit findings this page closes → [[design/system-audit-2026-09]] F12, F13, F16, F34, Q6, Q7
- PvP gate mechanism → [[systems/Health]] § PvP gate
- Death zone wiring → `src/server/Arena/DeathZoneService.server.luau`
- Boss HUD remotes use the broadcast seam → [[systems/Boss]] § Broadcast audience

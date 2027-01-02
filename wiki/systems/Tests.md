---
type: system
description: In-Studio test harness — TestRunner module + server Suites/{NPC,Multiplayer,Phase3,Skills,Hardening,Economy,Unit,Analytics,Arena,BotDuel} + client suites Hud and Camera (TestClientRunner), one Suites/Unit wrapper per pure-Luau __tests module. MCP-driven via test-runner subagent.
updated: 2027-01-03
---

# Test System

Lightweight in-Studio test harness for gameplay systems. Tests run inside Studio (not as unit tests outside the engine) so they can exercise real Humanoid / Tool / Animation behavior — including the pure-Luau modules, which could run standalone but are wired in here anyway so one `RunTests="all"` catches everything.

## Pipeline at a glance

```mermaid
flowchart TB
  classDef driver fill:#1e3a5f,stroke:#5a9fd4,color:#fff
  classDef boot fill:#3a2f1e,stroke:#d4a05a,color:#fff
  classDef run fill:#1e3a1e,stroke:#5fd45a,color:#fff
  classDef out fill:#3a1e3a,stroke:#d45ad4,color:#fff
  classDef warn fill:#3a1e1e,stroke:#d45a5a,color:#fff

  subgraph DRV["1 · Drive — agent, edit-time MCP"]
    direction LR
    CMD["/run-tests<br/>test-runner subagent"]:::driver
    SET["execute_luau<br/>workspace.RunTests = &quot;NPC&quot; or &quot;all&quot;"]:::driver
    PLAY["start_stop_play(true)"]:::driver
    CMD --> SET --> PLAY
  end

  subgraph BOOT["2 · Boot — TestAutoRunner.server.luau on the server VM"]
    direction LR
    READ{"RunTests<br/>set?"}:::boot
    NOOP["return<br/>no suites run"]:::boot
    WAIT["wait ≤10s for a player<br/>then 3s startup delay"]:::boot
    PICK["resolve Suites/&lt;name&gt;<br/>or every Folder for &quot;all&quot;"]:::boot
    CLIENT["client suites first<br/>TestClientRunner runs them and reports back<br/>wait ≤90s"]:::boot
    COLLECT["SuiteLoader.collect<br/>require each ModuleScript"]:::boot
    BROKEN["failed test under the file name<br/>require error, or no .name"]:::warn
    READ -- no --> NOOP
    READ -- yes --> WAIT --> PICK --> CLIENT --> COLLECT
    COLLECT -. broken file .-> BROKEN
  end

  subgraph RUN["3 · Run — TestRunner.runSuite, then TestRunner.run per module (pcall'd, time-limited)"]
    direction LR
    SETUP["setup(ctx)"]:::run
    DO["run(ctx)"]:::run
    VERIFY["verify(ctx)<br/>→ true / false / SKIP, message"]:::run
    TEAR["teardown(ctx)<br/>always runs"]:::run
    WRAP["Unit/Skills wrappers call<br/>&lt;Module&gt;/__tests.run() or .runAll()"]:::run
    SETUP --> DO --> VERIFY --> TEAR
    DO -. thin wrapper .-> WRAP
  end

  subgraph OUT["4 · Report"]
    direction LR
    CON["console markers<br/>[TEST PASS] / [TEST FAIL] / [TEST SKIP] · [SUITE DONE] · [AUTORUN DONE]<br/>truncates on long runs — don't rely on it"]:::warn
    ATTR["workspace attributes — the source of truth<br/>TestResult_&lt;Suite&gt;_&lt;name&gt; = PASS / FAIL: msg / SKIP: reason<br/>TestRunSummary = X/Y passed, F failed, K skipped"]:::out
  end

  subgraph BACK["5 · Read back — agent"]
    direction LR
    GET["execute_luau reads<br/>TestRunSummary + TestResult_*"]:::driver
    STOP["start_stop_play(false)"]:::driver
    CLR["RunTests = nil<br/>it persists in the .rbxl otherwise"]:::warn
    GET --> STOP --> CLR
  end

  DRV --> BOOT
  BOOT --> RUN
  RUN --> OUT
  OUT ==> BACK
```

Read the diagram top to bottom. The agent side (blue) only touches one attribute and the play button; everything in the middle runs on the server VM, except the client suites (§ Client suites). That is why a server suite can `require` server modules directly but can never see `Players.LocalPlayer`. The result path to trust is the thick edge: attributes, not the console. Unfamiliar terms (workspace attribute, VM, `ctx`, wrapper…) are defined in § Glossary at the bottom of the page.

## Files

```
src/testharness/           — syncs to ReplicatedStorage.TestHarness; used by server and client
  TestRunner.luau        — runs a test or a suite, tallies, names the result attributes
  SuiteLoader.luau       — picks the suite folders for a run and loads their tests; a broken file comes back as a failure
  TestConstants.luau     — RunTests and result attribute names, SKIP, TEST_TIMEOUT_SEC (30), CLIENT_REPORT_TIMEOUT_SEC (90)
  ClientReport.luau      — the shape of a client's report, and the server's check of it
  Remotes/ClientTestResults — server → client: start; client → server: one report per test, then "suite done"

src/tests_client/Suites/   — syncs to ReplicatedStorage.ClientTests.Suites; 3 test files
    Hud 1
    Aim 1
    Camera 2

src/tests/                 — syncs to ServerStorage.Tests
  ClientSuites.luau      — starts the client run, collects the reports, fails a client that does not report
  Helpers/               — shared fixtures, plus deliberatelyBrokenSuite/ (input for runner_reports_load_failure)
  Suites/                — 10 folders; 227 test files on 2026-12-30 (after audit item T4)
    Analytics 2 · Arena 87 · BotDuel 20 · Economy 5 · Hardening 13
    Multiplayer 25 · NPC 3 · Phase3 31 · Skills 20 · Unit 21

src/server/Tests/
  TestAutoRunner.server.luau — Studio only; at boot, runs the suite named by workspace.RunTests

src/client/Tests/
  TestClientRunner.client.luau — Studio only; runs the client suites when the server says so
```

**Why `ServerStorage`:** until 2026-12-30 the tree was `src/shared/Tests` under `ReplicatedStorage.Shared`, so every client downloaded about 945 KB of tests and could read the server contracts in them (audit T6/C7). `default.project.json` now maps `src/tests` to `ServerStorage.Tests`, which never replicates. The harness modules and the client suites do replicate, because a client has to load them; keep both small and free of server contracts. The fight simulator moved the same way, from `src/shared/Playtest/Sim` to `src/playtest/Sim` (`ServerStorage.Playtest.Sim`). The modules' own `__tests.luau` files stay beside their modules in `src/shared/` and still replicate.

Tests require helpers and the harness by full path: `require(ServerStorage.Tests.Helpers.<name>)`, `require(ReplicatedStorage.TestHarness.<name>)`.

`Suites/Melee/` was deleted in the 2026-09 refactor (chunk 1) — the melee chain is dead code (chunk 11 removes the modules it exercised). `Helpers/restoreToSafeSpawn.luau` was deleted alongside it in the same pass (its only callers at the time were the Multiplayer suite files removed with it), then **recovered verbatim** during chunk 1's parent-review follow-up once the NPC suites needed the exact same "put the player back on solid ground" fixture it already implemented — see `combat_disengages` in Fixture requirements below.

## Discovery rules

`TestAutoRunner.server.luau` is a server-only Script. It returns at once outside Studio (the `RunTests` attribute is saved in the place, and a live server must never run a suite). In Studio, at boot it reads `workspace:GetAttribute("RunTests")`:

- unset / empty string → the script returns immediately, no suites run.
- a suite folder name (e.g. `"NPC"`) → requires every `ModuleScript` directly under `ServerStorage.Tests.Suites.<name>` and runs them as one suite.
- a client suite folder name (`"Hud"`) → runs `ReplicatedStorage.ClientTests.Suites.<name>` on a client (§ Client suites).
- `"all"` → every `Folder` directly under both `Suites` folders, client suites first.
- a name neither side has → `[AUTORUN ERROR]`, then `[AUTORUN DONE]` with no summary.

`SuiteLoader.select` holds this rule for both sides. Don't give a client suite the name of a server suite: both would run and share a result prefix.

`SuiteLoader.collect` `require`s every `ModuleScript` in the folder. One that fails to load, or returns something that is not a table with `.name`, becomes a **failed test under its file name**, counted in the totals (since 2026-12-30; before that it logged `[AUTORUN WARN] Skipped` and was left out, so a broken file read as all green). Other instance classes are ignored. A folder with no tests logs `[AUTORUN WARN] Suite <name> has no tests`. Unit test `runner_reports_load_failure` collects `Helpers/deliberatelyBrokenSuite` and prints one deliberate red error while doing so.

A test that needs `Players.LocalPlayer` belongs in a client suite.

Timing: the autorunner waits up to `PLAYER_WAIT_TIMEOUT` (10s) for a player, then `STARTUP_DELAY_SECONDS` (3s) for world + NPC boot, then runs. Budget ~25s from play-start before reading results.

## Client suites

Added 2026-12-30 (audit T4). Client code needs a runner on the client VM; the server still owns the results.

1. `TestAutoRunner` calls `ClientSuites.run` for the client folders the run asks for, **before** any server suite. The server suites transfer the player and rewrite `PlayerState`, which the Hud tests also write (on the client only), so the two must not overlap.
2. `ClientSuites` fires `ClientTestResults` at the first player. `TestClientRunner` reads `RunTests` itself, runs the matching suites with the same `TestRunner`, and fires one report per test and a final one per suite. The other players' clients stay idle.
3. The server waits until every suite is done, the player leaves, or `CLIENT_REPORT_TIMEOUT_SEC` (90) has passed. It then writes the `TestResult_*` attributes and counts the results into `TestRunSummary`.

- **A silent client is a failure, not a skip.** The server counts the files in each client suite itself. If the reports fall short, or no player joined, it adds a failed `client_reported_every_test` (`TestResult_Hud_client_reported_every_test`).
- **Reports are checked.** `ClientReport.parse` checks types, status, and the 100-character attribute name limit. `ClientSuites` takes reports only from the client it started and only for suites it asked for, so a client cannot write a server suite's result. A refused report logs `[CLIENT SUITE] refused a report from <player>`. Unit test `runner_checks_client_reports` covers this.
- **Console.** The client prints `[TEST PASS]` / `[TEST FAIL]` / `[SUITE DONE]` for its suites. The server adds one `[CLIENT SUITE] <name> — <totals>` line, without those markers, so nothing is counted twice.

To add one, put a normal test module in `src/tests_client/Suites/<Suite>/`. It replicates to every player, so keep it small and never `require` server code. On a client `ctx.player` is the local player, and the runner does not heal the character first.

## Test module shape

`TestRunner.run` executes one module as `setup → run → verify → teardown`, sharing a `ctx` table (`ctx.player` is the first player). Every phase is optional: a module with only `verify` is a structural-invariant check; a module with only `run` passes unless `run` throws. `verify` returns `true`, `false` or `TestConstants.SKIP`, with a message.

- **Result.** `TestResult.status` is `PASS`, `FAIL` or `SKIP` (it replaced the boolean `passed`). A skip is neither a pass nor a failure.
- **Time limit.** `setup`, `run` and `verify` together get `TestConstants.TEST_TIMEOUT_SEC` (30), and `teardown` gets the same again. A module that needs longer sets `timeoutSec` (`bot_hunts_for_sight` 65, `bot_state_is_forgotten_on_removal` 75). A timeout or throw fails the test and names the phase.
- **Teardown always runs**, even after `setup` threw or the test timed out, so it must cope with a half-filled `ctx`. An error inside it is logged and does not change the result.

`TestRunner.runSuite` prints `[TEST PASS]` / `[TEST FAIL]` / `[TEST SKIP]` per test and `[SUITE DONE]` per suite; the autorunner adds `[AUTORUN START]` / `[AUTORUN DONE]` around the whole run.

**Read results from attributes, not the console.** After each suite the autorunner writes `workspace.TestResult_<Suite>_<sanitised name>` (`"PASS"` or `"FAIL: <message>"` or `"SKIP: <reason>"`, names reduced to `[A-Za-z0-9_]`) and, at the end, `workspace.TestRunSummary` (`"X/Y passed, F failed, K skipped"`; a skip counts in Y, not in X). The `[AUTORUN DONE]` line carries the same text. Studio's console truncates the tail of long playtests; the attributes survive until play-stop.

## `__tests.luau` wiring — two idioms

Every gameplay module with its own `src/shared/<Module>/__tests.luau` gets a thin wrapper ModuleScript under `Suites/Skills/` or `Suites/Unit/` with this shape:

```lua
return {
	name = "some_tests",
	run = function(_ctx) require(ReplicatedStorage.Shared.<Module>:FindFirstChild("__tests")).run() end,
}
```

`TestRunner.run` treats a wrapper with no `verify` as "passed unless `run` throws" — so the `__tests` module itself must throw (via `error`/`assert`) on any failed case, and simply return normally on success. This is the idiom `CastAction`, `Dictionary`, `EnergyEconomy`, `EnergyReservoirs`, `MemorizeAction`, `MindFullManager`, `Skills` and `WordBuffer`'s `__tests.luau` all use — exposing `M.run()` (or, for `WordBuffer`, `{ run = runTests }`).

`SpellExecutor` and `SpellRegistry` use the other idiom: their `__tests.luau` exposes `.runAll()` returning `(passed, failed)` counts instead of throwing, because their case tables run every case even after one fails (so one bad case doesn't hide the rest). Their wrappers (`spellexecutor_tests.luau`, `spellregistry_tests.luau`) capture the tuple into `ctx` in `run` and check `failed == 0` in `verify`. **Don't force these into the throw-on-fail idiom** — the tuple form is deliberate (see `SpellExecutor.__tests.luau`'s own header comment).

Requiring any `__tests.luau` must be side-effect-free — the assertions only run inside `.run()`/`.runAll()`. Two modules got this wrong before the 2026-09 refactor (chunk 1): `Dictionary` and `EnergyEconomy` executed their asserts at the top level, so merely `require`ing them (e.g. from another script, or Rojo's own instantiation) would throw. Both are now wrapped. `WordBuffer.__tests` returned a bare function instead of a table — also fixed, since the autorunner only accepts a table with `.name`.

## Fixture requirements

- **NPC suites** need a live, ticking `workspace.Patroller_1` with a real `NPCController` behind it — not just the raw rig Model. `NPCService.server.luau` boot-spawns one from `ServerStorage.AIWorldData` spawn points before `TestAutoRunner`'s startup delay elapses, which is the fixture in the common case. `Helpers/ensurePatroller.luau` is the fallback: if no `Patroller_1` exists, it clones `ServerStorage.AIWorldData.Rigs.Patroller`, constructs an `NPCController` directly (the same module `NPCService` uses — it's a requireable ModuleScript, not locked inside the Script), and ticks it on `Heartbeat` for the test's duration. `teardown` only tears down what it created; a boot-spawned `Patroller_1` is never touched, since it's shared state other systems (and other tests in the same `"all"` run) depend on.
- **`combat_disengages` teardown restores the player to solid ground.** It deliberately teleports the player 80 studs from the NPC (`FAR_OFFSET`) to exercise the disengage transition, which can land them over open air and into `Workspace.Arena.DeathZone`. `teardown` calls `Helpers/restoreToSafeSpawn.luau` unconditionally so a following test doesn't inherit a mid-fall or mid-DeathZone-relocation character. `npc_deals_damage`'s `setup` additionally polls (bounded to 8s) for the player's Humanoid to hold `Health >= MaxHealth` for a continuous 1s window before doing anything else — belt-and-braces against any other test in the suite leaving the player unsettled, restarting the window on a mid-wait respawn (Humanoid identity change) and failing `setup` with a clear reason if it never stabilises.
- **Hardening suite** drives `BlockShootValidation` / `SpellCastValidation` directly rather than firing the remotes, because the most important input — a table wearing a Model's property names — cannot be sent from a test that already runs on the server. These modules live under `ServerStorage.Tests` but reach into `ServerScriptService.Server.*`, which is valid because `TestAutoRunner` is a server Script. `blockshoot_arena_match` (chunk 9) additionally needs a live `BlockSpawner` pool to confirm spawned blocks carry their `ArenaId` attribute.
- **Economy suite** drives `EnergyLedger` directly for the same reason — the payloads under test are ones a well-behaved client cannot send — and keys by UserId so a test can stand in for a player with no `Players` entry. `ledger_resets_on_round_start` is the exception: it fires the real round-start `BindableEvent`, because the missing wiring was the bug it guards.
- **Multiplayer session tests** (chunk 8) work with exactly one real Player. `sessions_isolate_scores` and `transfer_moves_roster_and_attributes` create a throwaway session/arena, move the harness player through `SessionRegistry.transferPlayer`, and move them back in `teardown`. The transfer really pivots the character — that is the behaviour under test, so don't expect the player to stay put during an `"all"` run.
- **`hud_tests` (client suite Hud)** needs `Players.LocalPlayer`, so it runs only on a client (§ Client suites). It writes `PlayerState` on the client and puts it back. Until 2026-12-30 it was a server-side wrapper in Unit that always reported `SKIP`, so a clean `all` run read N−1/N; a clean run is now N/N.

## Suite table

| Suite | Status | Covers |
|---|---|---|
| NPC | LIVE (fixture-gated via `ensurePatroller`) | Combat engage/disengage state transitions, NPC-deals-damage — [[systems/NPC]] |
| Multiplayer | LIVE (`boss_scale_mid_round_join` became `boss_scale_first_pop` 2027-01-03; 25 tests before the later batches; `round_cut_short_tells_mode` 2026-12-30 (batch 4); `transfer_survives_a_leaver`, `transfer_places_dead_player`, `round_loop_survives_throws` added 2026-12-30; since 2026-12-24 also `round_waits_only_for_a_roster`, `boss_hud_syncs_late_joiner`, four `boss_scale_*`; 4 `bot_duel_*` added 2026-12-24: rules, two score rows, unique bot ids, kill credit — [[systems/GameMode]] § The bot opponent) | `multiplayer_invariants` — boot-time structure: GameMode remotes, PlayerDamaged/PlayerEliminated events; `registry_views_agree`, `sessions_isolate_scores`, `transfer_moves_roster_and_attributes` — [[systems/GameMode]] SessionRegistry views, per-session ScoreTracker, roster + attribute transfer (chunk 8); `pve_round_ends_on_boss_defeated`, `pve_round_ends_on_empty_roster`, `pve_intermission_returns_roster_to_lobby` — Phase 6 stage 5: the `BossDefeated` objective, the emptied-roster end, and the intermission → lobby hook, all through the real round loop (the last one waits out the real 10 s intermission, ~16 s); `duel_win_condition` (pure: kill limit / forfeit / abandoned / leader / draw and their outcome ids), `duel_waits_for_two` (a PvPDuel session with one member stays in WaitingForPlayers past its countdown and reports one free seat), `scene_slots_have_sessions` (every `ArenaSlot` in the scene has a session running its `Mode`, PvP pads come in twos, pool portals name a known mode) — Phase 6 stage 6 |
| Phase3 | LIVE (31 tests) | BlockSpawner pool/refill/bounds/respawn-delay, letter zones (premium table, colour-only, quota refill, quota/density split, no-attributes unchanged — added 2026-11-13), word kits (10 `wordkit_*` tests on `Helpers/wordKitFixture`: row and word, zig-zag, no letter refill, whole re-roll, ungated refill, list validity, bad attributes, target counts, gate watcher, lifecycle — added 2026-11-13), fossil letters (7 `fossil_*` tests on `Helpers/fossilFixture`: publish and roll, break frees one, expiry, round re-roll, bad authoring, timed pool blocks, another arena's watcher — added 2026-11-13), BlockShoot helpers/remote — [[systems/BlockShoot]], [[systems/BlockSpawner]] |
| Skills | LIVE (25 tests; four Pootunia tests ([[systems/SkillPipeline]] § Pootunia) and `blizzard` 2026-12-31; `cosmetic_shot_ends_on_cue` 2026-12-30; `charging_wall` added 2026-12-26, `shield_stops_slow` and `impact_effect_choice` 2026-12-29) | SkillInterrupt lifecycle, SpellExecutor case table, CastAction scenarios, cast-rejection, predicted-vs-authoritative; since 2026-12-24 `damage_carries_source_model`, `castaction_refund`, `sight_blocks_only_cover`, `sight_refuses_hidden_instant_cast` ([[systems/LineOfSight]]), `castpipeline_aim_point` ([[systems/SpellCastService]]), `autotarget_picks_only_opponents`, `damage_uses_damage_basis`, `rescale_keeps_health_fraction`, `chill_and_melt`, `duel_damage`, `duel_spell_choice` |
| Hardening | LIVE (13 tests) | [[systems/BlockShoot]] § Trust model (payload, range/rate, arena match), [[systems/SpellCastService]] § Trust model; since 2026-12-24 `blockconsume_server_actor`, `castpipeline_server_actor`, `chargestate_clear_order`, `spellcast_player_target_arena`, `stored_template_is_not_hittable`; since 2026-12-30 `cast_refusals_reach_client`, `chargestate_tier_validation`, `spellcast_target_arena` |
| Economy | LIVE (5 tests) | [[systems/EnergyEconomy]] ledger: prices a cast, refuses over-cap memorize, resets on round start (ENFORCE=true since chunk 6), bomb-word grant, `ledger_refuses_keyed_tiles` (2026-12-30) |
| Unit | LIVE (21 tests; `runner_checks_client_reports` 2026-12-30 (batch 5) replaced the `hud_tests` skip wrapper; `rejection_log`, `character_refs`, `spell_colors_agree` 2026-12-30 (batch 4); `spell_press_rules` added 2026-12-29; `music_tests`, `tap_rules`, `buffer_drag_rules`, `dash_refused_while_frozen` and four `runner_*` tests 2026-12-30; `hud_tests` moved to the client suite Hud the same day) | WordBuffer, EnergyEconomy, EnergyReservoirs, Dictionary, SpellRegistry, MemorizeAction, MindFullManager, Settings, Music (all real runs), `dictionary_blocklist`, the runner's own behaviour, tap and buffer-drag rules, no dash while frozen |
| Hud (client) | LIVE (1 test; first run 2026-12-30, 229/229) | `hud_tests`: the `HudGate` ownership rule and visibility policies — [[concepts/HudGate]]. Runs on a client |
| Character (client) | LIVE (1 test, 2027-01-02) | `dash_into_a_wall_stays_low`: dashes and rolls into a wall and a corner — [[systems/Character]] |
| Camera (client) | LIVE (2 tests, 2026-12-30) | `camera_boom_limits`: floor, wall, cover, characters, debris and first person against invisible colliders; `see_through_box`: which parts are in the way — [[systems/Camera]] |
| Analytics | LIVE (2 tests) | `analytics_wires_domain_events` (the domain BindableEvents reach `AnalyticsReporter`), `onboarding_funnel_rules` (steps log once, strictly in order) — [[systems/Analytics]] |
| Arena | LIVE (`team_gathering_rules`, `instancer_team_enter`, `arena_copy_matches_a_clone`, `boss_island_opens_over_frames` added 2027-01-03; 88 tests before the later batches; `instancer_stop_closes_everything` 2026-12-30 (batch 5); `death_handler_keeps_namesakes_apart` 2026-12-30 (batch 4); spore tests removed 2026-12-30; before that 90 test files, with `lobby_request_cooldown`; 93 from 2026-12-25, seven cover tests added ([[systems/BreakableWalls]] § Spell damage); earlier 86/86 on 2026-12-24 after the gap below was closed; added 2026-11-13; `bot_duel_template_is_valid` checks the authored template and reports SKIP without it, as `bot_duel_cover_blocks_sight` and `bot_duel_cover_is_authored` do without a `Cover` folder; 16 for [[systems/ArenaInstancer]], runtime block pools and the portal rules added 2026-12-24; 7 `gate_*` tests for gate hold zones and 13 `hunger_*` tests for [[systems/Boss]] § Hunger on `Helpers/hungerFixture`) | `wall_*` ×7 — [[systems/BreakableWalls]]: break count, default health outlasts a volley, non-boss sources ignored, slam radius, regen only with `RegenSec`, regen waits for a character, round-start reset. `entry_*` ×5 (deleted 2026-12-30) — [[systems/ArenaEntry]]: matching by arena id, no-arrival warning, touch moves the character, `entry_fires_event`, `entry_link_routes` (the `EntryLink` attribute, added 2026-11-14). Stage 6: `protect_blocks_in_window`, `protect_on_entry` — [[systems/Health]] § Protection; `boss_holds_for_arrival`, `boss_instant_without_pad`, `boss_round_end_cancels` — [[systems/Boss]] § Entrance |
| BotDuel | LIVE (25 tests; `bot_sidesteps_around_clouds`, `bot_waits_and_both_are_held`, `bot_opens_by_running_for_cover` and, in Arena, `bot_duel_layout_fits_the_bot` 2026-12-31; `bot_and_plants` and `bot_and_blizzards` 2026-12-31; added 2026-12-24, `bot_casts_and_dodges_walls` 2026-12-26) | [[systems/BotDuel]]: rig lifecycle, hittable and freezable, removal leaves nothing, build retry, pop, memorize, cast, fairness with the human's blocks, cover, freeze and round end; aim error, hunting for sight, standing still while popping, analytics and the loss tip. `BindToClose` is not covered |
| Melee | **deleted** (chunk 1, 2026-09-08) | Was: MeleeHitDetector sweep. Dead code — [[systems/Weapon]] melee path is unused; chunk 11 removes the modules |

**2026-12-24, bot duel:** the gate run of `RunTests="all"` passed **174/175**, with BotDuel 11/11. The one failure, `NPC deals damage to player in Combat`, passed on an immediate re-run of the NPC suite alone (3/3), so all 175 have passed, though not in a single run. The suite folders hold **176** test files at the time of writing (NPC 3, Multiplayer 14, Phase3 31, Skills 9, Hardening 8, Economy 4, Unit 9, Analytics 2, Arena 85, BotDuel 11); the second gate (below) placed the one-test difference in Arena. **Known intermittents:** that NPC test, and four `gate_*` Arena tests, which failed once earlier the same day with "the player has no character" and then passed.

**2026-12-24, second gate** (stage I4, bot brain, aim point, stage 7): **180/181**. NPC 3/3, Multiplayer 14/14, Phase3 31/31, Skills 9/10, Hardening 8/8, Economy 4/4, Unit 9/9, Analytics 2/2, Arena 85/85, BotDuel 15/15. The failure, `castpipeline_aim_point`, was a fault in the test: tagging a rig `Damageable` resets its health on a deferred signal, which wiped an instant hit dealt in the same frame. The test now waits 0.1 s after tagging, and Skills re-ran 10/10. The folders hold **182** test files against 181 results. **Closed the same day:** the gap was `arena_template_stamps_every_tagged_part`, which had never loaded (`Ambiguous syntax`: three lines starting with `(` after a call), so `ArenaTemplate`'s stamp and reject cases had not been tested until then. Fixed, and Arena re-ran **86/86**. So all 182 tests have passed, though not in one run. **Runner weakness, open:** `TestAutoRunner` leaves a module that fails to load out of both the passed and the total counts (it logs `[AUTORUN WARN] Skipped`), so a broken test file still reads as all green; compare file counts with result counts until that is changed. **Closed 2026-12-30:** such a file is now a failed test (§ Discovery rules).

**2026-12-24, third gate** (no-wait 1–2, boss scaling 1–2, bot tuning): **194/196**, 196 results for 196 files. NPC 2/3, Multiplayer 19/20, Phase3 31/31, Skills 13/13, Hardening 10/10, Economy 4/4, Unit 9/9, Analytics 2/2, Arena 86/86, BotDuel 18/18.

- `NPC deals damage to player in Combat`: failed in 3 of the last 5 full runs and passes when NPC runs alone. **Untraced**; one lead in [[design/refactor-plan-2026-09]] is an earlier test leaving the player over the death zone.
- `pve_round_ends_on_boss_defeated`: a race in the test between `PostRound` and the deferred `RoundEnded`, reproduced 5/5 in isolation; the test is fixed. A live boss killed in one write still ends the round. This was the intermittent failure noted below for earlier dates.

The arena art pass ran 182/182 in one run with the dressing in place. 
**2026-12-24, final gate** (fourth full run, final tree): **197/197** in one run, 197 results for 197 files. BotDuel 18/18, Unit 10/10, Hardening 10/10, Skills 13/13, Analytics 2/2, NPC 3/3, Multiplayer 20/20, Economy 4/4, Arena 86/86, Phase3 31/31. The edited `pve_round_ends_on_boss_defeated` passed on its first run. The NPC test passed this time; **it stays intermittent** (3 failures in the last 6 full runs).

**2026-12-25, chill and melt:** gate **199/199**, 199 files; new `Skills/chill_and_melt` and `BotDuel/bot_spaces_frost_nips`.

**2026-12-25, duel spells stage 1:** gate **201/201**, 201 files; new `Skills/duel_damage` and `Skills/duel_spell_choice`.

**2026-12-25, destructible cover and the sight fix:** **208/208** in the builder's run, 208 files. NPC 3/3, Multiplayer 20/20, Phase3 31/31, Skills 16/16, Hardening 10/10, Economy 4/4, Unit 10/10, Analytics 2/2, Arena 93/93, BotDuel 19/19.

**Second full run, 2026-12-25 (stage 1 session):** **208/208**, 208 results for 208 files. Arena 93/93, Phase3 31/31, Multiplayer 20/20, BotDuel 19/19, Skills 16/16, Hardening 10/10, Unit 10/10, Economy 4/4, NPC 3/3, Analytics 2/2. The extended `duel_win_condition` passed its first run.

**2026-12-31, Blizzard:** **233/233**, 233 files, two of them the camera session's.

**2026-12-31, Pootunia and tap to target:** **239/239**, 239 files, two of them the camera session's; new client suite `Aim` (`tap_to_target`: a letter wins the tap; plant, rival and empty taps; a hidden plant).

**2026-12-31, stink clouds:** **239/239**, 239 files. Two runs before it failed `bot_and_plants`: the bot walked back into a cloud it had just left; fixed in `BotMovement`.

**2026-12-31, placing Pootunia:** **241/241**, 241 files; new `pootunia_placed` (ten spots through the real cast) and client `placing_a_plant` (the marker). A run before it failed `bot_and_plants`: with 0.2 s more flight the bot strolled back under the bomb it had left; it now stays out. The bulb's clearance went from 2 to 2.5 studs after that run; Skills alone re-run.

**2026-12-31, placing Stone Wall:** **242/242**, one file of them the bot arena session's; `charging_wall` gained two lanes with a spot, `placing_a_plant` the wall's marker.

**2026-12-31, the bigger bot arena and its opening:** full run **248/249**: the failure was the new `bot_waits_and_both_are_held` counting the bot settling half a stud onto its pad as movement. It now measures level movement only; the BotDuel suite then ran **25/25**. The run includes other sessions' uncommitted work.

**2026-12-29, shield and cancel:** first run 208/212, the four `gate_*` Arena tests failing with "the player has no character" (the known intermittent, untraced); second run of the same code **212/212**, 212 files. With the impact fix the same evening: **213/213**, 213 files.

**2026-12-30, boss-safe spawns:** **209/209**, 209 files; new `spawn_hides_from_boss` ([[systems/GameMode]] § SpawnManager).

**2026-12-30, ready room removed:** **208/208**, 208 files. The five `entry_*` tests went with [[systems/ArenaEntry]]; `boss_holds_for_arrival` became `boss_entrance_counts_down`, `boss_instant_without_pad` became `boss_instant_without_delay`, and `protect_on_entry` now drives a real transfer into a running round.

**2027-01-02, gate ridges:** **285/286**. Both failures of the run below passed. `hud_kit_tests` failed on fonts in HUD files another session was editing. `dash_into_a_wall_stays_low` was extended afterwards (slow frames, 32 studs/s, a 2-stud step) and passes; only the Character suite was re-run.

**2027-01-02, dash into walls:** **283/285**. `bot_duel_reports_analytics_and_tip` (the end event did not say loss) and the NPC "enters Combat" test failed; cause not found. The NPC one also failed once on 2027-01-01 and passed on the next run.

**2026-12-30, audit batches 1–2:** **224/225**, 0 failed, 1 skipped (`hud_tests`, client-only), 225 files.

**2026-12-30, audit batch 3:** full run **220/222**, 1 failed, 1 skipped, 222 files (NPC 3, Multiplayer 24, Phase3 31, Skills 20, Hardening 13, Economy 5, Unit 18, Analytics 2, Arena 86, BotDuel 20). The six `spore_*` tests and `sporeFixture` went with the spores; new `assist_survives_died` (Multiplayer), `death_handler_respawns_damageable` and `death_zone_kills_on_touch` (Arena). The failure was the new death-handler test expecting the clone's health to equal the stand-in's 50 where HealthService re-initialises every Damageable to its own max; the test now asks for a living copy at full health, and Arena re-ran **86/86**. Rojo serve died when `default.project.json` lost its Packages mapping; the restart and the plugin's Connect were driven through Studio MCP.

**2026-12-30, audit batch 4:** three full runs. First **226/227** (Analytics 2, Arena 87, BotDuel 20, Economy 5, Hardening 13, Multiplayer 25, NPC 3, Phase3 31, Skills 20, Unit 21; the one skip is `hud_tests`). After the tree moved to `ServerStorage.Tests`: 225/227, `bot_visibility_ignores_occluded_blocks` failing because the previous test's bot still stood on the shared fixture origin until the watchdog (the fixture skipped `ArenaLifecycle.closing`, which production runs before destroying a session; `botDuelFixture.close` now mirrors that order). Then 225/227 with `combat_engages` tripping in setup on a character still reloading (`ensurePatroller.ensure` now waits for the character and its root part). Final **226/227**, 0 failed, 1 skipped, 227 files.

**2026-12-30, client runner (audit T4):** 228 files, 227 on the server and 1 on the client; a clean `all` run should read **228/228**, 0 skipped. First run 2026-12-30: see the batch 5 entry below.

**138 tests total** on 2026-11-25: 18 `bomb_*` Arena suites on `Helpers/bombFixture` and `ledger_grants_bomb_word` in Economy came with the scramble puzzle ([[systems/Boss]] § Scramble puzzle), beside the exposure and hunger tests of the same commit. `RunTests="all"` ran **137/138**; the failure was `ledger_grants_bomb_word` expecting the boss type's energy share where its own event carried a half, fixed, and Economy then ran 4/4 and Arena 69/69. The fixture forces the puzzle's newer options off (arming pause, turn limit, final dash, launch stagger, arc, the two switches), so none of those is covered. A test that reads a BindableEvent's effect in the frame it fired fails: events are deferred, wait a step first. On 2026-11-21 `NPC deals damage` and four `gate_*` tests failed once with "the player has no character" and have not failed since; cause not found. Before that: **116 tests total** since the four key-letter tests were added on 2026-11-18 (`keykit_words_valid` and `keykit_pool_announces` in Phase3, `keygate_opens_and_reseals` in Arena, `keyreach_range_check` in Hardening; [[systems/BlockSpawner]] § Key kits and pop reach). `RunTests="all"` ran **116/116**. Earlier that day: **112 tests total** since `ward_holds_then_breaks`, `ward_ends_with_boss` and `phase_only_goes_forward` were added to Arena on 2026-11-18 with [[systems/Boss]] § Word ward. `RunTests="all"` ran **111/112**: `ward_holds_then_breaks` failed ("the ward came back after being broken") because `getWardLetters` still listed a letter in the frame it was popped; confirmed in the live session (1 in the same frame, 0 a frame later), fixed in the pool, and the next run that day was **112/112**. Before that: **109 tests total** since the six `spore_*` Arena tests (on `Helpers/sporeFixture`) were added 2026-11-17 with [[systems/Boss]] § Spore letters; `RunTests="all"` then ran **109/109**. Earlier the same day: **103 tests total** (`boss_cooldown_closes_in` added with the boss range split; the word-floor and boss freeze-immunity cases live inside the existing EnergyEconomy and Skills wrappers). `RunTests="all"` ran **101/103** that day after the three tuning fixes, failing only the two intermittent tests named below. Before that: 102 tests total. `RunTests="all"` ran twice on 2026-11-17 after the seven clean-up fixes (dead NPC weapon plumbing removed, `minRange` renamed `maxSelectRange`, comment corrections): **102/102**, then **101/102** with only the intermittent `Multiplayer_pve_round_ends_on_boss_defeated` failing ("RoundEnded fired 0 times"). That test stops listening the moment it sees `PostRound`, but `RoundManager:_postRound` sets the state three lines before it fires `RoundEnded` and calls the mode's `onRoundEnd` in between, so the listener can be disconnected before the event reaches it; that reading comes from the code and has not been confirmed with logs. Before that, `RunTests="all"` ran **101/102 on 2026-11-14**; the one failure, `hunger_tow_poppable`, was a real one-step bookkeeping lag, fixed, and the Arena suite then ran 37/37. Neither intermittent test failed in that run. `RunTests="all"` last ran **89/90 on 2026-11-13** with only the intermittent `NPC_deals_damage` failing (it failed in two of that day's four full runs, so it is worth a proper look). Earlier the same day it ran **79/80** (before the 81st test, `fossil_other_arena`, was added; Phase3 alone then ran 29/29) with only the intermittent `NPC_deals_damage` failing; the last fully clean runs were 80/80 (before the island carried fossils) and 74/74 the same day (Phase 8: +22 Phase3, +25 Arena). **A test that starts its own watcher shares the scene with the game's**: see [[systems/BlockSpawner]] § Fossil letters for the interference that caused. Two runs earlier that day each ended 72/73 with a different unrelated failure (`Multiplayer_pve_round_ends_on_boss_defeated`: "RoundEnded fired 0 times"; `NPC_NPC_deals_damage_to_player_in_Combat`: "no damage"); both passed in the next run, so treat them as intermittent and re-run before investigating. **Test names must be short:** the result is written to a `TestResult_<Suite>_<name>` attribute, attribute names cap at 100 characters, and a longer one crashes the autorunner. Before Phase 8 the total was 43, last verified **43/43 on 2026-09-23** — twice that day: the T4-park playtest and the post-refactor sanity check (see [[log]]), the latter with the Health event folders collapsed to their Rojo-versioned copies. Any other total means a suite folder lost or gained a module — check for `[AUTORUN WARN] Skipped` lines first.

Deleted alongside Melee: `Suites/Multiplayer/{drop_request_zone_gated,respawnzone_tracks_hrp_presence,applydamage_credits_bot_kill}.luau` (their C1/C2 deliverables and the bot-spawner they exercised are gone — see `wiki/design/refactor-plan-2026-09.md` Chunk 0/1). `Helpers/restoreToSafeSpawn.luau` was deleted in the same pass (its only caller at the time was `respawnzone_tracks_hrp_presence`) but recovered days later — see § Files above.

## Stale-assertion pitfall: check a test's claims against the code, not just its name

A `RunTests="all"` failure is not automatically a live regression — a test's own assertion can go stale when the thing it checks for is deliberately deleted or extended elsewhere. Chunk 1 hit this three times, all resolved 2026-09-08 (28/28 at the time; chunks 6, 8 and 9 have since added six tests):

- **`multiplayer_invariants`** asserted `ShotReplication.client.luau` exists in `StarterPlayerScripts`. That file was deleted on purpose in `6610291` (confirmed via `git show --stat 6610291`) along with the Weapon.Remotes files this suite had already stopped checking — the assertion just hadn't been trimmed with it. Deleted the check rather than "fixing" a placement bug that didn't exist.
- **`npc_deals_damage`** intermittently read "no damage dealt" — not a stale assertion, but cross-test interference: see Fixture requirements above (`combat_disengages`'s DeathZone fall + the `waitForStableFullHealth` fix).
- **`blockspawner_fills_to_target`** hardcoded `color ~= "red" and color ~= "green" and color ~= "blue"`, predating the wildcard tile system — a block randomly rolling the shipped `"wild"` color intermittently failed a passing suite. Fixed by deriving the accepted set from `Core/Colors.SPELL_COLORS` + `Wildcard.COLOR` (both single sources of truth) instead of a hardcoded list — the same pattern to reach for whenever a test enumerates "the" valid colors.

Before treating a `RunTests="all"` failure as a live bug: grep for the thing the assertion names, and check whether it was deliberately removed or extended by a later commit before assuming a regression.

## Running tests

User-facing entry: `/run-tests` slash command, which dispatches the `test-runner` subagent. Default suite is `NPC`.

**Clear `workspace:SetAttribute("RunTests", nil)` as soon as a run reports `[AUTORUN DONE]`** — the attribute persists in the `.rbxl` and silently re-fires the autorunner on every later playtest, contaminating non-test sessions with test fixtures. `TestResult_*` and `TestRunSummary` attributes are runtime-only and clear on play-stop; only `RunTests` needs the explicit nil.

The subagent drives a real playtest via MCP, parses TestRunner output, reports pass/fail.

## Test design conventions

- **No mocks** for in-engine behavior. Tests spawn real Humanoids, Tools, etc. (see [[reference/roblox-engine]] § `os.clock()` is per-VM.)
- Tests that require player input (e.g. firearm fire) cannot be MCP-driven — those are documented as "manual playtest" in their respective status pages.
- Cross-VM time uses `workspace:GetServerTimeNow()`, not `os.clock()` (different per VM). See [[reference/roblox-engine]].
- `__tests.luau` files may change their **return shape** freely (wrap in a function, expose `.run`/`.runAll`) without it counting as touching "the module under test" — the assertions inside are still off-limits unless they're demonstrably stale against documented behavior (see the MemorizeAction case in `wiki/design/refactor-plan-2026-09.md` Chunk 1).

## Glossary

Terms used on this page and in the diagram, for readers who don't live in Roblox Studio every day.

**Studio vocabulary**

- **Instance** — any object in the Roblox scene tree (a Part, a Script, a Folder, the Workspace itself). Everything the harness touches is an instance.
- **Attribute** — a small named value (string, number, bool, Vector3…) stored *on* an instance, separate from its built-in properties. Set with `instance:SetAttribute("Name", value)`, read with `GetAttribute("Name")`. Any script, and any MCP probe, can read or write them.
- **Workspace attribute** — an attribute stored on the `Workspace` instance specifically. The harness uses Workspace because it is one well-known object that both the server-side autorunner and the agent's MCP probe can reach without searching. They act as a mailbox: the agent leaves `RunTests` before play starts; the autorunner leaves `TestResult_*` and `TestRunSummary` when it finishes. **Attributes are saved into the place file** (`.rbxl`), so anything left set persists into the next session — that is why `RunTests` has to be cleared after every run, while the result attributes vanish on their own when play stops (they were only ever written on the playtest copy of the DataModel).
- **DataModel** — the whole scene tree rooted at `game`. Studio holds one at edit time; pressing Play spins up a *copy* (the server DataModel) plus a client DataModel per player. Edits to the play copies are discarded when play stops.
- **Edit time vs playtest** — edit time is Studio with nothing running; a playtest is what Play/F5 starts. The agent sets `RunTests` at edit time so the value is present in the copy that the playtest boots from.
- **Server VM / client VM** — the two Luau virtual machines a playtest runs. Server `Script`s run in the server VM (no screen, no `Players.LocalPlayer`, full access to `ServerScriptService`); `LocalScript`s run in each client VM (has the local player, cannot see server-only services). `ModuleScript`s run in whichever VM `require`s them. The autorunner is a server Script, so its suites run in the server VM; client suites run in a client VM through `TestClientRunner`.
- **Script / LocalScript / ModuleScript** — the three script classes. On disk: `.server.luau` → Script, `.client.luau` → LocalScript, no suffix → ModuleScript (a library that returns a value when required).
- **`require`** — loads a ModuleScript and returns whatever it returns (usually a table). The autorunner `require`s each suite file to get its test table.
- **`pcall`** — "protected call": runs a function and returns `ok, resultOrError` instead of crashing. `TestRunner` runs each test's phases inside `pcall` so one throwing test can't take the suite down.
- **BindableEvent / RemoteEvent** — server-internal signal / client↔server signal. Invariants tests check the important ones exist; the Economy suite fires a real BindableEvent to prove wiring.
- **`.rbxl`** — the saved place file. Rojo keeps *scripts* in sync from disk, but attributes and other non-script state live only in the `.rbxl`.
- **Rojo** — syncs `src/` on disk into Studio. A test file you write on disk appears in Studio only after Rojo syncs it.

**Harness vocabulary**

- **MCP** — the Model Context Protocol bridge the agent uses to talk to Studio: `execute_luau` (run a snippet in Studio's edit-time context), `start_stop_play`, `get_console_output`, screenshots.
- **`execute_luau`** — runs a Luau snippet inside Studio at edit time (plugin/client context). It can set and read Workspace attributes, but it cannot `require` server-only modules — which is the whole reason server logic is tested through the autorunner rather than probed directly.
- **`/run-tests` / test-runner subagent** — the user-facing entry point and the agent that drives the five steps in the diagram.
- **`RunTests`** — the Workspace attribute that names which suite to run (`"NPC"`, `"Economy"`, … or `"all"`). Unset or empty means the autorunner does nothing.
- **`TestAutoRunner`** — `src/server/Tests/TestAutoRunner.server.luau`, the server Script that reads `RunTests` at boot, discovers suite modules, runs them through `TestRunner`, and writes results out.
- **`TestRunner`** — `src/testharness/TestRunner.luau`, the generic runner: `run(module)` executes one test through its four phases; `runSuite(name, modules)` runs a list and prints the summary markers.
- **`TestClientRunner`** — `src/client/Tests/TestClientRunner.client.luau`, the LocalScript that runs the client suites and reports to the server. See § Client suites.
- **Suite** — one folder under `src/tests/Suites/` (or `src/tests_client/Suites/` for a client suite), run as a unit. The folder name is what `RunTests` refers to.
- **Test module** — one ModuleScript in a suite folder returning `{ name = "...", setup?, run?, verify?, teardown? }`. Anything else in a ModuleScript is reported as a failed test.
- **Phases: `setup` → `run` → `verify` → `teardown`** — optional functions on a test module. `setup` stages fixtures, `run` performs the action, `verify` returns `true` / `false` / `SKIP` and a message, `teardown` cleans up and always runs. A module with only `verify` is a structural-invariant check; one with only `run` passes unless `run` throws.
- **`ctx`** — the table passed to every phase of one test, for handing state from `setup` to `verify`. `ctx.player` is pre-filled with the first player.
- **Fixture** — the world state a test needs to exist before it runs (a live Patroller, a BlockSpawner pool, a throwaway session). See § Fixture requirements.
- **Structural invariant** — a `verify`-only test asserting the boot-time DataModel is shaped correctly (remotes exist, events exist, scripts are where they belong). Catches placement bugs in milliseconds.
- **`__tests.luau`** — a module's own self-test file living next to it (`src/shared/<Module>/__tests.luau`). Not a test module by itself; a thin **wrapper** in `Suites/Unit/` or `Suites/Skills/` adapts it so the autorunner can run it. See § `__tests.luau` wiring.
- **Wrapper** — that thin adapter: a test module whose `run` just calls the `__tests` file's `.run()` (throw-on-fail idiom) or whose `run`+`verify` handle a `.runAll()` `(passed, failed)` tuple.
- **Console markers** — the bracketed prefixes the runner prints: `[AUTORUN START]`, `[TEST PASS]`, `[TEST FAIL]`, `[TEST SKIP]`, `[SUITE DONE]`, `[AUTORUN DONE]`, `[AUTORUN WARN]`. Useful for a quick read of the Output window, but the console truncates long playtests, so they are not the result of record.
- **`TestResult_<Suite>_<name>`** — one Workspace attribute per test, written by the autorunner: `"PASS"`, `"FAIL: <message>"` or `"SKIP: <reason>"`. The test name is sanitised to `[A-Za-z0-9_]` because attribute names allow nothing else.
- **`TestRunSummary`** — one Workspace attribute for the whole run: `"X/Y passed, F failed, K skipped"`.
- **Stale assertion** — a test that fails because the thing it checks for was deliberately removed or changed, not because of a regression. See § Stale-assertion pitfall.
- **Playtest lock** — `nimbalyst-local/playtest.lock.json`, taken before any playtest so two agent sessions don't start Play on the same Studio at once. See `CLAUDE.md` § Playtest Lock.

## Cross-references

- [[concepts/MultiplayerTestPattern]] — the test shapes this harness supports (structural invariants, server-module drivers, single-player session tests) and what still needs a real second client
- [[concepts/ServerLogicTestHarness]] — the older gated-`.server.luau` driver pattern; mostly superseded by writing a suite here
- Hardening suite covers [[systems/BlockShoot]] § Trust model and [[systems/SpellCastService]] § Trust model
- Economy suite covers [[systems/EnergyEconomy]] § ledger
- Multiplayer session tests cover [[systems/GameMode]] § SessionRegistry
- NPC suites cover [[systems/NPC]]
- [[systems/MemorizeAction]] — the invalid-word-clears-the-buffer behavior the Unit suite's `memorizeaction_tests` now asserts correctly
- `wiki/design/refactor-plan-2026-09.md` Chunk 1 — the 2026-09-08 harness rewrite this page describes

**2026-12-30, camera:** full run **231/231**, 0 failed, 0 skipped, with the new client suite Camera.

**2026-12-30, audit batch 5:** one full run after the strict, lifecycle and client-runner work: **229/229**, 0 failed, 0 skipped (Analytics 2, Arena 88, BotDuel 20, Economy 5, Hardening 13, Multiplayer 25, NPC 3, Phase3 31, Skills 20, Unit 21, Hud 1 on the client). The first run with no skip: `hud_tests` ran on the client through `TestClientRunner` and reported over `ClientTestResults`. Then a plain playtest: join, a bot duel through the portal, death and respawn in 4.7 s, Leave, and server close with every service tearing down; no errors.

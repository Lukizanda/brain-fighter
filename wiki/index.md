---
type: index
description: Catalog of every Brain Fighter wiki page, grouped by category. Updated on every ingest.
updated: 2027-01-02
---

# Wiki Index

Start here. See [[WIKI]] for conventions and operations.

## Design

- [[design/gameplay-loop]] — canonical core loop: aim → shoot letter blocks → buffer/arrange → cast color-typed spells; tuning, spell roster, worked examples
- [[design/build-plan]] — phased build plan with parallel/sequential dependencies, current focus and plan changelog; one tracker per system
- [[design/ArtDirection]] — lowpoly / chunky / oversized sci-fi proportions; greybox-first level building; **the school gym is the level theme since 2026-12-24**; level art from Roblox primitives plus Blender-made meshes for small props, on a fixed palette, including the POI kit ([[design/boss-arena]] § Points of interest)
- [[design/texture-review]] — review of every uploaded mesh (2027-01-02): which would gain from an image texture, how tinting works on a MeshPart, what a texture costs; four props fixed with built-in materials, the Inferno flames got a colour image, the bell stays flat
- [[design/AudioDirection]] — the sound theme: a 16-bit console RPG heard as a physical world. World sounds are noise-led, only the player's own progress is musical, sparse beats clever; each rule cites the user's words; holds the chosen elements and open questions
- [[design/ui-visual-direction]] — the UI style guide (**decided and built 2027-01-02**): Toy Box with the scoreboard accent for the timer and duel score, the audit that led to it, what the top Roblox games do, the two directions not taken
- [[design/ui-architecture-review]] — Phase 4.8 audit of `src/client/UI/` + `src/shared/Hud/` (re-audited 2026-06-05); R-1..R-4 cleanup landed + verified, no High open; 2 Medium / 3 Low deferred; Phase 5 gate = GO
- [[design/system-audit-2026-06]] — whole-repo architecture/tech-debt audit (2026-06-05); **superseded by [[design/system-audit-2026-09]]**, kept as the baseline it was audited against
- [[design/system-audit-2026-12]] — whole-repo tech-debt audit (2026-12-30, pre-launch): September debt mostly paid; live risk is the safety net (ungated dev tooling, a test runner that can drop tests, unsupervised yields in transfer and round loops, refusals the client never hears). Five-batch plan with the user's decisions recorded; **batches 1–5 built 2026-12-30** (spores, ForceField, dead code and the wiki drift gone; tests and the simulator out of ReplicatedStorage, LevelArt under `tools/`, selene and luau-lsp in the toolchain, shared helpers, strict everywhere, a teardown for every controller, a client test runner; 229/229 with no skip); the big splits wait for a dedicated pre-launch session
- [[design/tech-debt-ledger]] — living list of tech debt found since the 2026-12-30 audit, re-measured by the recurring spring-clean session (type errors, selene, strict, file growth, place-file strays) with a trigger rule for when to run the next clean; first review 2027-01-01 found one short session of small rows
- [[design/system-audit-2026-09]] — whole-`src/` design audit (2026-09-07): 45 findings, led by the damage path. Its findings were closed by the Phase 7 refactor and later docs (cross-checked 2026-09-20)
- [[design/refactor-plan-2026-09]] — **tickable** 12-chunk refactor plan (Phase 7), each chunk with owns / done condition / risk / playtest and a `Status:` line; all chunks done 2026-09-15, loose ends listed on the page
- [[design/client-server-boundary]] — audit of gameplay code running on both VMs (2026-08-04), root cause of the four VFX replication bugs; recommends an authority / prediction / presentation split (6-stage plan = Phase 5.6)
- [[design/tap-to-pop]] — Phase 5.7 plan (2026-08-10, shipped): click or tap blocks to pop them in place of the Spelling Staff; hover outline for reach, and a collect stream as the PvP attribution cue
- [[design/lobby]] — Phase 6 plan (2026-08-20, **closed**): hub with in-place arena zones, co-op queued PvE, 1v1 duels on a pad pool, diegetic portals. All stages shipped; duels, forfeit rule and real queue landed 2026-09-19
- [[design/arena-instancing]] — **Reopened 2026-12-24 for the bot duel only:** the user chose an arena cloned for each player so nobody waits; a new dated section plans it, now built and live for the bot duel, two-client check open (template in `ServerStorage`, an `ArenaInstancer` on a 500-stud grid, a stream wait before the move, a 1 s sweep for teardown, five stages, about 4 days). Below it, the September record: future-work plan (2026-09-20) for scaling the duel pad pool: **decision = stay single-server with scene-authored pads**, author more pads before writing code (nothing names `Duel1`/`Duel2`). Records the two switch paths with diagrams: in-server dynamic instancing (~4–5 days, one factory + two boot scans become listeners, risk = teardown race) and reserved match servers (~2 weeks, second place + teleports). Not scheduled.
- [[design/boss-arena]] — Phase 8 plan and history (2026-11-13 on): island layout, value rings, breakable cover, gates, the cave, fall containment (the teleporter entry and ready room were removed 2026-12-30). Built on `IslandReview`; **re-themed 2026-12-24 as a school sports hall** to match the bot duel arena (§ School-gym re-theme: on the island, almost all unseen); the swap into the live arena is still to do (§ Pick up here)
- [[design/boss-movement]] — Phase 8 stage 11 plan (2026-11-18): the server owns the Brain's root, clients animate its body from intent attributes; one tell per attack and two vulnerability windows. The stages are in code (045a575); see [[systems/Boss]]
- [[design/scramble-bomb]] — Phase 8 stage 12: the scramble puzzle that replaces the spore lob (lob, tap letters in order, or they hatch into chasing fireballs). Committed 2026-11-25; § As committed is current, with two trial switches off; spores not yet retired
- [[design/ai-playtest]] — Phase 9: bot-driven playtest of the boss arena. Fun metrics, personas, a Monte-Carlo fight simulator (`src/playtest/Sim/`) and a real in-Studio bot and recorder; tuning, spores, word ward and key letters came out of it
- [[design/audio-sfx-synthesis]] — Phase 10 plan and history (**in progress**): sound effects synthesized offline (`tools/sfx/`) and uploaded. 49 sounds wired, then colour-coded casts and hits (2026-12-17); next is the user's listening playtest. Style: [[design/AudioDirection]]
- [[design/bot-duel]] — Phase 11 (2026-12-24, **built, tuned once, shell dressed; two-client check and the user's playtest open**): a bot duel so one player can try versus mode without a second human. New `PvPBotDuel` mode with one human seat and a scored bot opponent (the roster stays human-only), a server-owned R15 bot that pops, memorizes and casts through the real pipeline via one seam per system, one moderate bot from a playtest persona, a dedicated arena with its own portal. Holds the team's findings (a Novice cannot score in a 3-minute duel; 5 blocks a pad; four cues drawn for players only), eight stages and the user's decisions (start now, one bot, kills off leaderstats)
- [[design/no-wait]] — Phase 12 (2026-12-24, **stages 1–2 built, unplayed with two clients**): the "start playing without waiting" criterion, a file:line audit of every wait, a seven-stage plan and the user's decisions (wait in the hub, 20-seat servers; its shared boss was replaced by [[design/team-gathering]])
- [[design/boss-scaling]] — Phase 13 (2026-12-24, **stages 1–2 built; the join vote was cut 2026-12-25 and badges became four; rewards not built**): boss health and time scale as players join (damage first measured against a fixed 1,500), a join vote, team-size badges, and the user's six decisions
- [[design/pvp-spells]] — Phase 14 (2026-12-25, **stages 0–2 built; Blizzard and Pootunia since 2026-12-31, unplayed**): how spells differ in duels, the Charging Wall included. One spell set, higher duel damage with Inferno held to 50, one defeat wins (target 60–90 s), variants for Shield (with a shockwave) and Frost Nip, new top spells Blizzard and Pootunia, tap to target; an on-screen warning for Inferno; the rule, the code seam and seven stages
- [[design/flame-cloak]] — plan (2027-01-01, **stage 1 and the duel ram built**): Flame Cloak replaces Fireball. The caster catches fire, runs at double speed, jumps higher and hurts the boss by running through it, or rams a duel rival once; numbers, owners, five stages, risks
- [[design/spell-vfx]] — Phase 15 (2026-12-25, **first pass of all three schools built; seen on the capture stage only**): the spell VFX overhaul. Audit in the gym (effects wash out, green and blue share one sparkle, impacts are specks), the "chunky toy magic" direction with a target per spell, the capture stage, solid pieces in the effect engine, one effects file per school, the five new sounds it needs, team and stages
- [[design/music]] — Phase 16 (2026-12-29, **in the game since 2026-12-30, accepted for now 2026-12-31**): background music for the lobby, boss fight and versus from the effects' chip model. Direction per mode, one shared set of notes, how a loop is proved seamless, the uploads, Roblox limits, stages
- [[design/game-page]] — the Roblox game page (2026-12-26): name, genre Puzzle > Word, description, icon, three thumbnails and four badge icons in `marketing/game-page/`; the polished Brain model the images show, worn by the boss in the game since 2026-12-29; upload checklist. Nothing uploaded yet
- [[design/localization]] — Phase 18 (built 2027-01-01): every player-facing line is an `L(...)` line, 162 keys with a Spanish draft, guards in the hook and the client suite; the reader is the game-agnostic `packages/localization`. Inventory of about 170 lines and how each is built, the Roblox facts checked, the `Localization` system (repo CSV synced by Rojo, client `Locale` reader), the never-translate list, the coverage guards, stages, and how to add a line or a language
- [[design/tutorial]] — Phase 21 (built 2027-01-02): a private tutorial room per player (spell FIRE, absorb, hit a dummy), first-visit auto-entry, a fourth hub door to replay it, the saved flag; contract, owners, rules, stages
- [[design/leaderboards]] — Phase 22 (2027-01-02, **built, live check left**): weekly and all-time top tens in the lobby, champions on the trophy cups and a ribbon; the Brain score, what counts, storage, owners, stages
- [[design/sudden-death]] — Phase 23 (built 2027-01-02, playtest owed): meteors instead of a hard time limit in the boss fight; no respawn once they start
- [[design/team-gathering]] — Phase 25 (2027-01-03, **built, two-player check left**): a boss team readies at the door, a 10 s countdown from two players, a private island per team, no joining in progress, and arenas built over frames without a freeze
- [[design/solo-boss]] — Phase 24 (2027-01-02, **built, two-player check left**): a private copy of the boss arena per solo player, so the solo ranking is fair
- [[design/persistence-progression]] — persistence and progression strategy (2026-07-27): mastery-first, ProfileStore-backed PlayerData; implementation = Phase 5.5
- [[design/monetization]] — how the game may earn money (2027-01-02): never sell power, randomness or pressure; nothing for sale at launch, one optional supporter pass may follow

## Systems

- [[systems/Weapon]] — **REMOVED (commit 6610291)**; historical record of the deleted TPS firearm/melee stack. No Luau left under src/shared/Weapon as of chunk 11 (melee deleted, laserBeamEffect moved to shared/Vfx)
- [[systems/Health]] — damage types, hit zones, modifiers, HealthService, DeathHandler
- [[systems/Character]] — **mostly REMOVED (commit 6610291)**; Camera/Locomotion controllers deleted, only DashController + HumanoidStates (no tripping) + CharacterSystemsLoader survive
- [[systems/NPC]] — Perception → StateMachine → Actions, Patroller archetype, WorldDataManager; **Patrollers kept dark since 2026-12-30** (the `Test Area` marker is gone; `server/AI` stays live for the boss)
- [[systems/HUD]] — Builder + Config + LayoutManager pattern, attribute bars, gameplay widgets and the own-ScreenGui elements; round-over copy via `RoundOutcomeCopy`
- [[systems/Camera]] — the stock camera with its occlusion step replaced (2026-12-30): never through a floor, 10 studs at the closest for a wall, see-through level art, taps through what is faded
- [[systems/Settings]] — client-side preferences: SFX and music volume, Reduced effects, letter palette (default / Okabe–Ito high-contrast), with a `LobbyOnly` gear panel. Not persisted until Phase 5.5
- [[systems/Analytics]] — Phase 5.4 analytics: onboarding funnel (joined → boss_kill) and loop-health events on `AnalyticsService`; domains fire BindableEvents, `AnalyticsReporter` only listens
- [[systems/Loadout]] — **REMOVED (commit 6610291)**; pedestal pickup / RespawnPedestalManager / drop remote all deleted
- [[systems/GameMode]] — sessions: `SessionRegistry`, one `RoundManager` per arena with its own roster and `ScoreTracker`, per-arena spawns, mode config. Registered: PvEBoss (default, co-op, 300 s), PvPDuel (two pads), PvPBotDuel (an arena cloned per player), Lobby, NoOp
- [[systems/Lobby]] — the hub's portals and the arenas' Leave button: `LobbyService` owns the per-portal queue and `Occupancy` / `Capacity` / `Waiting` counts; `PortalGui` draws signs and the confirm panel and decides nothing
- [[systems/Tests]] — in-Studio harness: TestRunner + `TestAutoRunner` (`workspace.RunTests`), 10 server suites and 2 client suites / 231 test files, results in `TestResult_*` attributes; MCP-driven via `/run-tests`
- [[systems/EnergyEconomy]] — Phase 1 pure-Luau module: word → per-color mana (Scrabble values × length tiers, floor-reconciled color splits)
- [[systems/EnergyReservoirs]] — Phase 1 pure-Luau state container: three per-color energy bars, cap 60, `.changed(color)` BindableEvent signal
- [[systems/Dictionary]] — Phase 1 word lookup: case-insensitive `isWord` plus wildcard-aware `resolve`/`isSpellable`, ~79.9k words; per-letter sub-modules preloaded at game start; young-audience blocklist (2026-12-24, list awaiting review)
- [[systems/WordBuffer]] — Phase 1 pure-Luau 12-slot color-tagged buffer for the word being spelled; append-on-shot, reorder, double-tap-destroy; drains on Memorize
- [[systems/MemorizeAction]] — Phase 2 action: validate buffered word → split per-color energy into reservoirs + clear buffer; fizzle on empty (no mutation) or invalid (buffer cleared, letters consumed)
- [[systems/SpellRegistry]] — config for the spell roster (R/G/B × T1–T3; **T4 parked**, `MAX_ENABLED_TIER = 3`); tier costs, name/color/targeting/`SkillSpec`, consumed by SpellExecutor and the SpellMenu HUD
- [[systems/SpellExecutor]] — Phase 2 effect runner; dispatches `damage`/`heal`/`freeze`/`chill`/`knockup`/`shield`/`buff` against caster/target (all real as of 5.2)
- [[systems/MindFullManager]] — Phase 2 transition watcher over WordBuffer: rising-edge `mindFull` / falling-edge `mindFreed` signals for the shoot gate + HUD indicator
- [[systems/CastAction]] — Phase 2 cast pipeline: `castSpecific` (the production path since 5.8) + `resolveSpecAtCharge` (hold duration → tier); `tapReservoir` is gone from the module. Checks `canCast`, then drains the reservoir, fires `spellResolved`
- [[systems/ChargeCast]] — Phase 5.8: press-hold-release on a colour panel picks the spell tier; mana flows at 5/sec, nothing drains until release, and a shroud of fire, ice or leaves round the caster shows the windup to rivals
- [[systems/LetterBlock]] — floating letter prefab (`Block.Letter` + `Block.Color`): since 2026-12-30 a small orb with a glowing core and one camera-facing letter, with the HUD's ink rim and font since 2027-01-02; the tumbling cube is still there behind `BLOCK_STYLE`. CollectionService tag drives the client animator
- [[systems/BlockSpawner]] — server populator: Scrabble-weighted letters plus wildcards, colour weights, auto-refill, `BlockSpawnVolume` arena bounds, letter zones, word kits, fossil letters and tows
- [[systems/ArenaEntry]] — **REMOVED 2026-12-30**; was the teleporter from the boss ready room onto the island. Players now land on the island
- [[systems/BreakableWalls]] — walls tagged `BreakableWall` that boss fireballs and Ground Slams wear down; server owns health and collision, client the look. Not yet verified under real boss fire
- [[systems/LooseProps]] — cones and dumbbells that players kick over and spells throw; each client simulates its own, the server sees scenery. Not yet seen in a boss fight
- [[systems/Wildcard]] — the gold ★ block that stands in for any letter (`D★G` → DOG); ASCII `*` internally / `★` on screen, uncapped per word, length-indexed dictionary matcher, energy spread across all three reservoirs
- [[systems/BotDuel]] — the duel bot: `BotDuelService` + `DuelBot`, an R15 rig that pops, memorizes and casts through the real pipeline under a negative combatant id
- [[systems/ArenaInstancer]] — arenas cloned on demand on a 500-stud grid, with `ArenaLifecycle` callbacks; used by the bot duel, the tutorial and both boss fights; big ones are built over frames
- [[systems/LineOfSight]] — instant spells need line of sight, one test for server, client prediction and bot; a refused cast costs nothing and shows "Can't see them!"
- [[systems/AutoTarget]] — which enemy a spell locks; players only in the caster's own PvP arena, enforced on the server too
- [[systems/BlockShoot]] — shared helpers and server handler for block consumption; input is `BlockTapController` (click or tap) with a hover glow and sticky aim; payload, range and rate validation
- [[systems/SpellCastService]] — server relay for client-initiated casts; validates spell, caster, target and rate, and **enforces affordability** from the validated-memorize ledger
- [[systems/Boss]] — the Brain: custom rig, AI state machine, eye laser (replaced FireballVolley 2026-12-31) and Ground Slam, hunger (pulls letters and heals), word ward, scramble puzzle (the lob is `BombLob`; spores removed 2026-12-30), BossHudGui
- [[systems/BossAdapter]] — Phase 3 MVP (**REMOVED commit 6610291**, previously superseded by Boss): static Humanoid-bearing Model; module + Phase 3 tests now deleted
- [[systems/SkillPipeline]] — Unified `SkillSpec` + `SkillEffects` + `SkillDelivery` shared by player spells and boss attacks; pure data-driven dispatch, multi-effect `onImpact` arrays, reserved hooks for VFX/SFX/status-effects
- [[systems/LetterBlaster]] — **REMOVED (Phase 5.7, commit 14881d9)**; historical record of the Spelling Staff Tool and its controller, which owned block input from 4.6 until tap-to-pop replaced it
- [[systems/Music]] — background music: which track plays when, crossfades, the dip under the word ward, the Music slider, asset ids (`MusicController`, `MusicConstants`)
- [[systems/AudioSFX]] — sound inventory and `Sound`-based wiring: synthesized sounds (`VfxConfig.SFX`, one entry per upload), loops, timed sounds, preloader, still-silent events
- [[systems/Tutorial]] — **superseded 2026-12-25** and never built; the tutorial in the game is [[design/tutorial]]. The page keeps the Phase 5 six-step overlay design for the record
- [[systems/VisualEffects]] — world spell particles: the caster predicts the cast cue, the server broadcasts cast and impact over the one `VfxBroadcast` → `WorldVfxEvent` lane; per-colour theming; PERF guardrails partly built

## Concepts (recurring patterns)

- [[concepts/SingleOwnership]] — one system owns each Motor6D / property
- [[concepts/BuilderConfigLayout]] — HUD architecture: Builder constructs, Config tunes, LayoutManager places
- [[concepts/ClientServerPredictionParity]] — client prediction must use identical math to server validation; otherwise silent rejects produce desyncs
- [[concepts/LocalScriptPlacement]] — `.client.luau` only auto-runs from `src/client/` (or inside Tool templates); shared/ LocalScripts are dead code
- [[concepts/RojoJsonValidator]] — pre-commit linter that hard-blocks the silent-fail traps in `.meta.json` / `.model.json` files
- [[concepts/MultiplayerTestPattern]] — how to write integration tests for server-authoritative multiplayer paths against a synthetic enemy
- [[concepts/ServerLogicTestHarness]] — gated `.server.luau` drivers for testing server-only logic when MCP only gives client-side execute_luau
- [[concepts/ValidateBeforeShip]] — a fix is not done until you've observed it working; build a deterministic repro before pushing
- [[concepts/RemoteVisualDebugging]] — 5-layer diagnostic checklist for "works for me, not for other clients" multiplayer visual bugs
- [[concepts/HeavyArcs]] — anything lobbed, thrown or leaping: launch fast, hang briefly, drop straight down (`SlamPath`); why even arcs float, and how to tune one
- [[concepts/HudGate]] — HUD suppression by player state; a required policy argument, because a leaked element fails silently
- [[concepts/DevDebugHotkeys]] — `[ ] \ 1–4 M` hotkeys in DevDebug.client.luau for word buffer, energy tier fills, and mobile-input simulation

## Reference (external platforms, as tested here)

Platform behaviour we verified ourselves: what the docs don't say, or got wrong. Check here before working around Rojo, Studio MCP, Open Cloud or engine edge cases.

- [[reference/rojo]] — Rojo 7.7: `.model.json` creates instances, `.meta.json` only modifies; a lone `.meta.json` silently creates nothing
- [[reference/studio-mcp]] — `execute_luau` gets its own module copies (drive via attributes), `datamodel_type` Client/Server/Edit, MCP-cloned instances arrive nil over remotes, `start_stop_play` wedge, the edit camera can stick on `Scriptable` when `screen_capture` and `execute_luau` overlap (reset to `Fixed` from a delayed task)
- [[reference/roblox-engine]] — server `Emit()` doesn't replicate, `os.clock()` is per-VM, Studio fps is paced (measure with RenderBreakdown counts), third-party images don't load
- [[reference/open-cloud]] — "Invalid API Key" 401 → regenerate the key; Open Cloud Decals need `rbxthumb://`; name every upload, and rename the meshes inside a model

## Decisions

- [[decisions/HybridMeleeHitDetection]] — client detects, server sanity-validates (2026-04-17)

## Ideas Scrapbook

- [[ideas]] — raw ideas and playtest observations; not committed to build

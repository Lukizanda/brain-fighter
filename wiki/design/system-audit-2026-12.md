---
type: design
description: Whole-repo tech-debt audit (2026-12-30) run before the soft launch. Headline = the code is structurally sound and the September debt is mostly paid; the live risk is the safety net around it — ungated dev tooling, a test runner that can report green while dropping tests, transfer/round loops that yield or run with no supervision, and small parity gaps where the client is not told what the server refused. Five-batch plan at the bottom; nothing executed yet.
updated: 2026-12-30
---

# System Audit — 2026-12-30

Tech-debt audit of everything under `src/`, run against [[design/system-audit-2026-09]] as the baseline. Method: five read-only area sweeps in parallel (gameplay chain + Skills/VFX; server world + sessions; client + HUD + dev tooling; tests + tooling + mechanical conventions; wiki drift + loose ends), each citing `file:line`, then the headline findings re-read in the parent session before they went in. **No code was changed. No playtest was run.** Anything that needs one is tagged **[UNVERIFIED]**.

State of the tree at audit time: `8610fcd` plus uncommitted work from another session (the letter-orb change and the ready-room removal). Findings cite today's disk.

Scale: 593 Luau files, ~191k lines (84k outside Dictionary and Tests). 113 commits since the last audit (Phases 8–16).

## Headline

**The September debt is mostly paid.** The damage path goes through `applyDamage`, affordability is enforced (`EconomyConstants.ENFORCE = true`), sessions/scores/spawns/block pools/boss cycles are keyed by arena, every `__tests.luau` has a suite wrapper, duel spell variants resolve in one place (`SpellRegistry.forCaster`), and mechanical hygiene is excellent: one raw `warn` in production, zero `_G`, zero deprecated globals, zero `--!nocheck`, zero TODO markers, valid Rojo JSON.

**The debt has moved to the safety net.** Four things would bite in a published build or during a real two-player session, and all four are small fixes:

1. **Dev tooling ships ungated** — `DevDebug` hotkeys, the `;` boss label, and `TestAutoRunner` have no `IsStudio()` check. A publish with `RunTests` left set would run tests that move players on a live server.
2. **The test runner can lie** — a test that fails to `require` is warned and dropped from the totals; "SKIPPED" returns `true`; a `setup` error skips `teardown`; there is no per-test timeout. 209/209 green is weaker evidence than it looks.
3. **Unsupervised yields in session code** — `transferPlayer` yields on `LoadCharacter` / `CharacterAdded:Wait()` with no recheck that the player is still connected and no pcall at either call site; the round loop has zero pcalls. One leaving player or one thrown error can stick an arena or every portal queue.
4. **Client not told what the server refused** — only SIGHT and FROZEN refusals are sent back, so rate-limit, dead-caster, unaffordable and bad-target refusals leave the predicted drain in place and the reservoirs drift.

Behind those: ~50k lines of dev/test code replicate to every client (`shared/Tests`, `shared/Playtest`), five shipped files over 1,100 lines, 80 production files without `--!strict` (concentrated in the session and damage code that most needs it), 640+ lines of spore code no shipped boss can use, and a wiki whose phase pages and build-plan have drifted in four places.

## Since 2026-09

| Sept finding | Status | Evidence |
|---|---|---|
| F1 damage path bypasses HealthService | **CLOSED** | live code writes `Humanoid.Health` only in `applyDamage` and spawn init |
| F8/F9 ledger not enforced | **CLOSED** | `EconomyConstants.ENFORCE = true` since 09-08; build-plan 5.4 table still says open (drift D1) |
| ScoreTracker / spawns / targeting server-wide | **CLOSED** for score, spawns, pools, boss; **PARTIAL** for targeting (G5) | `AutoTarget.luau:82-93` arena-checks players only |
| 7 of 10 unit suites unwired | **CLOSED** | all 12 `__tests.luau` wrapped; Hud wrapper never executes (T4) |
| F18 lobby cooldown stamps after validation | **OPEN** | `LobbyService.server.luau:389-400` |
| F27 colour lists duplicated | **OPEN, regressed** | 6+ sites (G19, S20, T14) despite `Colors.SPELL_COLORS` |
| F31/F39 magic numbers | **PARTIAL** | G18, S19 |
| F38 DevDebug `;` header | **OPEN** | `BossHudGui.client.luau:64-71` |
| F44 test gaps | **PARTIAL** | T5, S12, G7, C10 |
| F45 controllers without disable/destroy | **CLOSED** (batch 5) | every listed controller and service has `enable`/`disable`/`destroy`; `ArenaInstancer.stop()` |
| `:: any` in boss AI | **REDUCED** | BossStates 17→6, BossController 5→4 |
| UI R-5 overlap, R-9 `_G` | **CLOSED** | |
| UI R-6 inline geometry, R-8 untracked tweens | R-6 **OPEN**, R-8 **CLOSED** (batch 4) | SpellMenu Z constants; `vfxTweens` now drops each tween on `Completed` (C6) |

## Findings

Severity: H = would hurt a published build or a real session; M = latent bug or structural cost that grows; L = cleanup. Size: S <1h, M half-day, L 1–2 days. IDs keep the auditor prefix (G gameplay, S server, C client, T tests/tooling, W wiki).

### A. Ship-safety gates (H, all S)

| ID | file:line | Problem | Fix |
|---|---|---|---|
| C1/T3 | `client/DevDebug.client.luau:105-172` | No Studio gate; players can press `[ ] \ 1-4 M` and desync their own reservoirs/buffer | `IsStudio()` early return; correct [[concepts/DevDebugHotkeys]] which says "not shipped" |
| T2 | `server/Tests/TestAutoRunner.server.luau:24-27` | No Studio gate; `RunTests` persists in the .rbxl | `IsStudio()` gate |
| C12 | `client/UI/BossHudGui.client.luau:64-71` | `;` phase-label hotkey live for players | gate |
| C22 | `Core/GameConfig.luau` `DEV_*` flags | `DevSmokeTestKillFeed`, `DevPopVfxCounter` gated by flags only | also require `IsStudio()` |

### B. Test harness trust (H/M)

| ID | Sev | file:line | Problem | Fix |
|---|---|---|---|---|
| T1 | H | `TestAutoRunner.server.luau:34-47` | Module that fails `require` or lacks `.name` is warned and excluded from totals | record as failed with a `TestResult_*` attribute (S) |
| T8 | M | `Suites/Arena/bot_duel_*`, `Economy/ledger_grants_bomb_word:212`, `Unit/hud_tests:36` | "SKIPPED" returns `true`, indistinguishable from pass | SKIP status in runner (S) |
| T7 | M | `shared/Tests/TestRunner.luau:63-90` | `setup` error skips `teardown`; no per-test timeout | always teardown; timeout (S) |
| T4 | M | `Unit/hud_tests.luau:26-38` | No client runner; `Hud/__tests` always "PASS (skipped)"; ~8k client lines untested | minimal client autorunner (M) — **done, batch 5 (`TestClientRunner`, `ReplicatedStorage.TestHarness` + `ClientTests`; runs read N/N with no skip)** |
| T9 | M | `.githooks/pre-commit`, `selene.toml` | No static analysis anywhere; selene not installed, disabled in VS Code | add selene to rokit + hook (M) — **done, batch 4 (53 warnings left in `src/`, listed in the batch 4 status)** |

### C. Session and round robustness (H/M)

| ID | Sev | file:line | Problem | Fix |
|---|---|---|---|---|
| S1 | H | `SessionRegistry.luau:414-418`; callers `:129-131`, `LobbyService:201` | `transferPlayer` yields on `LoadCharacter`/`CharacterAdded:Wait()` with no recheck of `player.Parent`, no bound, no pcall; a leaver mid-load can stick the arena or every portal queue | recheck after yields, bound the wait, spawn+pcall per player as `ArenaInstancer.sendHome` does (S) **[UNVERIFIED]** kill a client then disconnect as intermission ends |
| S3 | M | `SessionRegistry.luau:408-420`; `GameModeService/init.server.luau:169-177` | Spawn CFrame picked before `LoadCharacter` yields; session not rechecked before `PivotTo` | one "load and place" helper that rechecks and re-picks after load (S, with S1) |
| S2 | M | `RoundManager.luau:384-429, 521` | Round loop and `onIntermissionEnd` run with zero pcalls | supervise, log, restart (S) |
| W-gate | M | `GameModeService/init.server.luau:304-307` | existing players spawned before `PlayerAdded` connected (release-plan item) | connect first (S) |
| S17 | L | `BossService.server.luau:176-181, 206-211, 478-486` | failed controller aborts cycle with no retry; `disable()` leaves spawn threads | abort helper + cancel threads (S) |
| S6 | M | `ScoreTracker.luau:114-166, 402`; `applyDamage.luau:83, 150` | assist history erased on `Humanoid.Died`, which may fire before `PlayerEliminated` under deferred signals, so assists may always be 0 | clear after `recordKill`; assist test (S) **[UNVERIFIED]** log both handlers on one kill |
| S12 | M | `shared/Tests/Suites` | no tests for transfer with dead/leaving players, respawn, DeathHandler, DeathZone, assists, round-loop recovery | write these with S1–S6 (M) |

### D. Authority and prediction parity (M)

| ID | file:line | Problem | Fix |
|---|---|---|---|
| G1 | `SpellCastService.server.luau:79-98`; `CastPipeline.luau:99-142`; client filter `SpellCastController/init.client.luau:144-150` | only SIGHT/FROZEN refusals reach the client; rate-limit, dead caster, unaffordable, bad target leave the predicted drain | send every refusal with a `debited` flag; refund when false (S-M) |
| G12 | `CastPipeline.luau:153-166` | `SpellExecutor.cast` result discarded; always returns true and fires the analytics event | check, log, skip event on failure (S) |
| G4 | `ChargeStateService.server.luau:100-104` | `"end"` phase skips `validTier`; `math.huge` reaches a replicated attribute; `ChargeOrbVfx.luau:580-588` loops `while moteBudget >= 1` | clamp to `NUM_TIERS`, reject NaN, cap motes (S) **[UNVERIFIED]** fire `("end", _, math.huge)` from one client |
| G5/C14 | `AutoTarget.luau:82-93`; `SpellCastValidation.luau:49-58, 131-160` | NPC, Damageable and `FindFirstChild("Boss")` targets not arena-checked; `mayTarget` accepts any non-player pair; self-only spell accepts a target (release-plan item) | filter via the same arena lookup `Hittables` uses; find bosses by tag (S) |
| S4 | `LobbyService.server.luau:389-400` | cooldown stamped after `validate`, so invalid requests are never throttled | stamp first or use `RateLimiter` (S) |
| S13 | `EnergyLedger.luau:204, 221` | tile cap uses `#tiles` but loop walks every key; string-keyed table counts as 0 | iterate `1..#tiles`, reject non-array (S) |
| G2 | `SkillDelivery.luau:880-903` vs `VfxBroadcast.luau:75-90` | server detonates splash at closest approach ("fuze") but the drawn projectile carries no end signal; near-miss explodes while the fireball flies on | shot id + "ended" cue (M) |
| G3 | `FreezeVfx.luau:107-133, 166` | ice parts set `CanCollide=false` only; `ShieldVfx:304-311` documents `CanQuery=false` as load-bearing; ice can block `BlockAim` taps | set `CanQuery`, `CanTouch`, `Massless` (S) **[UNVERIFIED]** tap through ice while chilled |
| C2 | `Hud/BufferDisplayBuilder.luau:273-320` | drag accepts any Touch `InputChanged`/`InputEnded`, not the originating finger | store the `InputObject` as `SpellPressRules.endsPress` does (S) |
| C3 | `BlockTapController.client.luau:370-381`; `BombTapController:320-328` | pop on `InputBegan`, so a camera swipe starting on a block pops it | pop on release under a move threshold (M) |
| C4 | `Character/DashController.luau:195-203` | `trigger()` ignores `_frozen`; freeze only zeroes WalkSpeed while dash uses `BodyVelocity` | refuse dash while frozen; also C20 replace `BodyVelocity` (S) **[UNVERIFIED]** design intent |
| G6 | `Vfx/laserBeamEffect.luau:7` required by `WorldVfxController:43` | indexes `Shared.Weapon.Objects.LaserBeam` at require time; template lives only in the .rbxl | check in `LaserBeam.model.json` or build in code; lazy resolve (S) |

### E. Dev and test code in the shipped place (M)

| ID | Problem | Fix |
|---|---|---|
| T6/C7 | `shared/Tests` (~945 KB, 235 files) and `shared/Playtest` (~153 KB incl. `FightSim` 2781 lines) replicate to every client via `ReplicatedStorage.Shared`. Extra join payload; test and server-contract source readable by exploiters. `PlaytestPersonas` and `BotVocabulary` are production deps of BotDuel despite the folder name | move Tests to a server container, Sim to server/Studio-only; move the two production modules out of `Playtest/` (M) |
| C8 | `server/Dev/LevelArt/` ~17k lines of run-once build scripts; loader hand-installed in `ServerStorage`, untracked | move to `tools/levelart/` with a tracked loader (M); needs the place cleaned of `LevelArtShowcase`/`IslandGreybox` (release plan) — **done, batch 4** |
| C9 | `LevelArt/kits/`, `dress/` rock-art pipeline superseded by the gym re-theme | **user decision**: delete or archive (S) — **archived under `tools/levelart/`, batch 4** |
| T11 | `wally.toml` Promise required nowhere; `wally.lock` names a `test` registry | remove dependency + Packages mapping (S) |
| T12 | `aftman.toml` stale beside `rokit.toml` | delete (S) |
| T17 | `BrainFighter.rbxl` tracked via LFS since May; `docs/loadout-system-plan.md` describes deleted system; `DevSmokeTestKillFeed` superseded | confirm, delete/ignore (S) |

### F. Dead or decision-pending code (M/L)

| ID | Problem | Fix |
|---|---|---|
| S7 | `BossSpores.luau` (471), `SporeLetterVisuals.client.luau` (169), `BlockSpawner:1134-1193`, 4 suites: states use `bombs or spores`, Brain configures both so bombs always win; Wizard configures neither | **user decision**: delete (scramble-bomb 12f "retire spores") or stop building in the live controller (M) |
| S11 | `server/NPC/*` (~875 lines) Patrollers run only where `NPCSpawn` markers exist; wiki lists one in `Workspace.Test Area` | **user decision + Studio check**: remove marker or retire layer (M) |
| S21 | `RoundManager:53,365` `onRoundEnd` never passed; `COUNTDOWN_DURATION` no reader; blackboard fields `destroyedParts/minionCount/lastAttackTime`; `WorldDataManager.getMarkersByTag/isInitialized`, `Actions.MoveTo`; Wizard boss **[UNVERIFIED]**; `SimLevel.luau:32,178` still seeks removed `ArenaArrivalPoint` | delete; repoint SimLevel (S) |
| G14 | `BombVisuals.client.luau:743-765` every `hatched` branch after the early return is unreachable | delete (S) |
| G15 | `projectile_blue_t2` (Frost Nip shot) unreferenced; pvp-spells stage 4 still plans it | **user decision**: keep or delete |
| G17 | `cued` write-only; PERF keys `maxEmitters…fpsMeasureDurSec` read by nothing (limits unenforced); `SkillBuffs.purge`, `SkillEffects.isBurning`, `ChargeOrbVfx.debugCounts` no callers; `beam` sound params unused | delete or enforce (S-M) |
| C15 | `BuffTrayGui` + `BuffTrayBuilder` + `BuffIconConfig` ~300 lines, nothing feeds it | delete until buffs exist (S) |
| S14 | `GameModeService/init.server.luau:134-143` ForceField comment claims it blocks damage; `applyDamage` ignores it; real protection is `Protection.grant` | delete ForceField + `SPAWN_PROTECTION_DURATION` (S) |
| G20 | stale comments contradicting the trust model: `VfxBroadcast:190` "UNCALLED", `SpellCastConstants:36` / `SpellCastValidation:13-16` "server can't price a cast", `SkillTypes:36`, `BlockTapController:381` | fix (S) |

### G. Duplication and scattered constants (L, M in total)

| ID | Problem | Fix |
|---|---|---|
| G19/S20/T14 | red/green/blue list retyped at `SpellRegistry:176`, `WordBuffer:30`, `EnergyLedger:56`, `BossConfig:176`, `SettingsBuilder:53`, `SpellMenuBuilder:117`, `FightSim:192`, `DuelBot:49`, `BotConstants:64`; `Colors.SPELL_COLORS` exists | require `Colors` (S) — **done, batch 4** |
| S20/T14 | `REJECTION_LOG_THROTTLE_SEC` + budget pattern copied in 5 services; `BOSS_TAG` ×3 | shared helper (S) — **done, batch 4** |
| T13 | `PlaytestBot`/`PlaytestArena` attribute contract defined in `client/Playtest/BotConstants` and `server/Playtest/RecorderConstants`; bot tuning mirrored into FightSim and BotDuelConstants by hand | move contract to shared (S) — **contract half done, batch 4 (`PlaytestContract`); bot-tuning mirror still open** |
| G10 | `resolveHumanoid` ×3, reduced-effects check ×4 + inline, `resolveRoot` ×2 + inline, Died/Destroying hook ×4, inert cosmetic Part builder ×8 (G3 is this failure in practice) | `CharacterRefs`, `Settings.isReducedVfx()`, `makeInertPart` (M) — **done, batch 4 (`CharacterRefs`, `makeInert`, `Settings.isReducedVfx`)** |
| C16 | fizzle `Sound` built 5 times, one copy quieter | `FizzleSound` helper (S) — **done, batch 4** |
| G18/S19/C17 | magic numbers: `SkillDelivery:652,909,78`, `SpellRegistry:308`, ScreenImpact ratios, ~40 tunables in SkillVisuals; `BossSpawner:99-123`, `DeathHandler:20-85`, `NPCController:165-179`, `ScoreTracker:43`; health colours `GameplayHudGui:46-48`; `BotDuelTipGui` ~15 constants | move to owning `*Constants` (M) — **done for every named site, batch 4; the ~40 SkillVisuals tunables stay open** |
| S18 | two `AnalyticsSink` instances, split send budget | share one (S) — **done, batch 4** |
| S22 | `EconomyService:106-109` `bombEnergyScaleFor(_arenaId)` ignores arena | require scale on event (S) — **done, batch 4** |
| S15/S16/S24 | DeathHandler templates keyed by model name; kit/gate watchers bound at boot, `ARENA_TAGS` omits gate zone; `killLimits` leak on mid-round close | per-instance snapshot; subscribe via `ArenaLifecycle` or reject in `validate`; clear on close (S each) — **done, batch 4** |

### H. Size and strictness (L, L in total)

| ID | Problem | Fix |
|---|---|---|
| G8 | `SkillDelivery.luau` 1183; projectile handler ~560 lines of nested closures | split `Deliveries/{Projectile,Aoe,WorldSpawn}`; "should this shot detonate" as a pure function, after G2 + tests (L) |
| G9 | `VfxConfig.luau` 1463; schools split out, boss/scramble/pop/wall/projectile/SFX/PERF still inline | continue split by domain (M) |
| S8 | `BlockSpawner/init.luau` 1599: box parsing, density pool, kits, specials, tow | `BoxDefs`, `Kits`, `SpecialBlocks`, `Tow` (L) |
| S9 | `BossBombs.luau` 1248 | `BombConfig`, `BombLanding`, `BombSeeker` (L) |
| S10 | `DuelBot.luau` 810; eye lookup ×3 | `BotCasting`, `BotReactions`, `eyeOf` (M) |
| G13 | `BarrierCrumbleController` 1004, `ChargeOrbVfx` 973, `BombVisuals` 956 (HUD strip bypasses Builder/Config) | extract when next touched (M each) |
| C11 | `BotDuelTipGui` built inline, no Builder/Config; HUD pattern drift restarting | Builder/Config pair (S) — **done, batch 4** |
| T10/S25/C18/G23 | 80 production files lack `--!strict`: all `server/AI`, `server/NPC`, DeathHandler, HealthService + `applyDamage`, SessionRegistry, RoundManager, ScoreTracker, SpawnManager, LobbyService, 31 Hud files, 7 UI scripts | convert session + damage core first, then as touched (M-L) — **done, batch 5: no production file under `src/` lacks `--!strict`; `tools/typecheck.sh` (luau-lsp) added, 490 pre-existing type errors tracked for burn-down** |
| G11/S23/C-F45 | controllers without `script.Destroying` / `disable` / `destroy`: BlockTapController, LetterBlockAnimator, PortalGui, BombVisuals, BarrierCrumble, KeyLetterVisuals, LetterTowTether, WorldVfxController, VfxController, BossPuppet; server: LobbyService, GameModeService, EconomyService, HealthService, DeathHandler, DeathZoneService, BlockSpawnerService, BossFights; ArenaInstancer has no stop | apply the existing pattern as touched (M) — **done, batch 5 (`instancer_stop_closes_everything`; ScoreTracker listener, the broadcast resolver and the pool boot scan stay one-way)** |
| C6 | `SpellMenuBuilder.luau:556` `vfxTweens` append-only, cleared only in `destroy()` which nothing calls | one slot per target+property or remove on `Completed` (S) — **done, batch 4** |
| C5 | Mind Full banner (y 66–96) sits inside boss bar (y 64–132) with lower DisplayOrder | offset TopCenter below boss bar (S) **[UNVERIFIED]** visually — **done, batch 4 (banner offset below the boss bar; still unseen in play)** |
| C13 | `BossHudGui:114-134` `tryInitFromExistingBoss` ignores arena; server already resends on entry | delete (S) — **done, batch 4** |
| C21 | `BreakableWallVisuals:246-268` fossil glyphs ignore `paletteChanged` | subscribe (S) — **done, batch 4** |
| G21/G22 | `WorldVfxController:90-121` rebuilds shielded-roots table per shot across all arenas; `BombVisuals:936-954` refreshes per frame with no puzzle | reuse `Hittables`; skip when `views` empty (S) — **done, batch 4** |
| S5 | `VfxBroadcast.luau:157-346` `FireAllClients` for world VFX; documented decision predating per-player arenas | **measure first** with several bot duels; optional arena audience (M) — **measured, batch 5: one bot duel sends a client 0.47 world-VFX remotes/s (~30 B/s); no change before launch, see [[design/lobby]] § Broadcast audience** |
| T16 | no `eol` rule in `.gitattributes`; working copy mixed CRLF/LF (64/529 in src), `.githooks/pre-commit` CRLF | `* text=auto eol=lf` + binary exceptions (S) |

### I. Documentation drift (W)

| ID | Where | Drift | Fix |
|---|---|---|---|
| W1 | `build-plan.md` 5.4 table + milestone note | says server affordability not delivered; `ENFORCE = true` since 09-08 | correct (S) |
| W2 | `build-plan.md` Phase 13 table, § Pick up 4-5 | still lists join vote and five badges; release plan cut the vote, chose four | correct |
| W3 | `build-plan.md` Phase 16 table, Release plan | music "after launch" vs Phase 16 in progress; boss "three sketches" vs full track uploaded | correct |
| W4 | `build-plan.md` § Current focus 1a | walk-through + swap remain; portal already targets `IslandReview` | correct |
| W5 | `systems/VisualEffects.md` | frontmatter "PERF guardrails all shipped" vs `:662` "mostly unimplemented" (G17 confirms unenforced); Spelling Staff Tip, ReservoirBars, `VfxBroadcastService` marked Done | rewrite status lines |
| W6 | `systems/Tests.md:76-125` | hand-kept tree: Arena 93 (89), Unit/Skills/Economy/Hardening lists stale | folder names only |
| W7 | `systems/Tutorial.md`, `design/boss-scaling.md`, `design/pvp-spells.md`, `design/no-wait.md`, `design/boss-arena.md:366,1305` + index entry, `gameplay-loop.md:224` | frontmatter "nothing built" on pages whose stages 1–2 shipped; tutorial design superseded by contextual prompts; swap instructions for the removed ready room; link to removed [[systems/Weapon]] as live | refresh |
| W8 | `docs/agents/project-structure.md`, `.claude/agents/test-runner.md:62`, build-plan "all 8 suites" | tree omits `client/Arena`, `client/Playtest`, `client/Vfx/BossPoses`, `server/BotDuel`, `server/Playtest`, `server/Utility`, `shared/Arena`, `shared/BotDuel`, `shared/Playtest`, `shared/LocomotionAnimations`, `PvPBotDuel` mode; suites list says 8 (10) | refresh |
| W9 | tracker | 24 items, all done; none of the release-gate work or Phases 6–16 is tracked though build-plan says "one tracker per system" | file trackers for the release gate |
| W10 | `BlockSpawner.md:397-428`, `LetterBlock.md:24` | spacing/hitbox from the cube era; orb change uncommitted | update when the orb lands |

## Open work the records already list (not new debt)

Consolidated from the phase pages by the drift sweep; code status checked. These are feature gaps, not audit findings, and belong in [[design/build-plan]] § Release plan where they already sit. Listed here only so the plan below does not double-schedule them.

- Release gate "before anyone else plays": DevDebug/`;`/TestAutoRunner gates (**→ batch 1**), `PlayerAdded` order (**→ batch 1**), arena-scoped target + self-spell takes no target (**→ batch 2**), pcall round loop / queue flush / bot watchdog (**→ batch 1**), failed-to-load test counts as failure (**→ batch 1**), blocklist review (user), kit/bomb shuffles reject blocked words, touch second-finger drag (**→ batch 2**), camera-swipe pop (**→ batch 2**), place-side items (BlocksSight, delete `Default`/`IslandGreybox`/`LevelArtShowcase`, MaxPlayers 20, age check).
- Release gate "before listing": player-facing failure messages, ABSORB rename, MIND FULL copy, compact phone HUD, reduced effects default on touch, result card, Play again, badges, PlayerData, Logger level, `PortalRequest` rate limit (**S4 → batch 2**), analytics on Presence, audio id replacement, game page.
- Phase loose ends: two-client checks (stage 6 duel, chunk 9, no-wait, boss-scaling second joiner, arena-instancing I0, two bot duels); pvp-spells stages 2–7 (stage 2 on hold 12-30); spell-vfx real-cast check and user review; music `MusicController`; scramble-bomb 12f retire spores (**S7**); boss-scaling stage 3/5/7; no-wait stages 3–7; ai-playtest pick-ups; audio listening pass.

## Decisions (user, 2026-12-30)

1. **Scope:** all five batches execute, in order.
2. **Spores (S7): delete.** `BossSpores`, `SporeLetterVisuals`, the spawner hooks and the four spore suites go in batch 3; scramble-bomb stage 12f closes with it.
3. **Patrollers (S11): keep the code, remove the `Test Area` marker** so nothing spawns in boss rounds. `server/NPC` stays for a future NPC.
4. **Rock-art pipeline (C9): archive under `tools/`** with the rest of LevelArt in batch 4, not deleted.
5. **Frost Nip projectile data (G15): keep** for pvp-spells stage 4.
6. **Tests/Playtest out of ReplicatedStorage (T6):** proceed in batch 4.
7. **Big splits (G8, S8, S9, S10, G13): before launch**, as a dedicated session after batch 3 (batch 5 moves up; strict-mode conversion rides along with each split).

## The plan

Five batches, each one session, each ending in a commit with its tests green and the wiki touched. Batches 1–3 are the pre-launch set (about two days). 4–5 can wait for post-launch or ride along with feature work. Two-client checks stay user-driven and are not scheduled here.

**Status 2026-12-30:** batches 1 and 2 are built and ran 224/225 (0 failed, 1 honest skip: `hud_tests` is client-only). One refinement to G1 made in review: an *unaffordable* refusal does not refund, because the client was already ahead of the ledger and a refund would keep it there; the server sends the ledger's balance for that colour and the client resyncs to it (`EnergyReservoirs:set`, `CastAction.settleRefusal` → "resynced"). Left from the two batches: tests for the boss abort/retry, `PlayerAdded` order and the Studio gates; S12's DeathHandler/DeathZone/assist tests (moved to batch 3 with S6); the bot watchdog `pcall`; `mode.onPlayerKill` not in pcall (found by batch 1, out of scope); the leaveRequest cooldown still stamps after its check; `LaserBeam` still only in the place file; `GameConfig.luau` still not strict. Nothing has been played: the near-miss fireball ending, dash feel on `LinearVelocity`, tapping through ice, the refusal sound and resync, and phone tap-vs-swipe all await a playtest.

**Status 2026-12-30, batch 3:** built. Spores deleted (S7), ForceField (S14), S21/G14/G17/C15/G20 dead code and comments, S6 assists kept for `DEATH_HISTORY_GRACE_SEC` past `Died` so `recordKill` reads them in either signal order (the order itself is still unconfirmed in play), S12's DeathHandler and DeathZone tests, T11/T12/T17 tooling, T16 line endings (renormalising touched zero blobs), W1–W10 and the spore/ForceField/BuffTray mentions across the wiki, the `Test Area` marker removed from the place, 14 trackers filed (W9). Full run 220/222 with one new test wrong about HealthService's re-initialisation, then Arena 86/86; one honest skip. Left: `DevSmokeTestKillFeed` kept as the documented harness example; `CLAUDE.md` still says "packages via `wally install`" though no package remains; Rojo serve dies when `default.project.json` changes (restart it, then Connect in the plugin).

**Status 2026-12-30, batch 4:** built. T6/C7 the test tree is `src/tests` → `ServerStorage.Tests` and the simulator `src/playtest/Sim` → `ServerStorage.Playtest.Sim` (`PlaytestPersonas`, `BotVocabulary`, `PlaytestMetrics` and the new `PlaytestContract` stay replicated, BotDuel needs them); the attribute contract and `/run-tests` are unchanged. C8/C9 LevelArt, rock art included, is archived under `tools/levelart/` with its own `levelart.project.json` (port 34873) and a tracked `run.luau`; the hand-installed loader left `ServerStorage` and the place is saved. T9 selene 0.33.0 in `rokit.toml`, `selene.toml` + `brainfighter.yml`, the pre-commit hook lints staged `.luau`; the baseline leaves 53 warnings in `src/` (26 `multiple_statements`, 15 `unused_variable`, 4 `if_same_then_else`, 4 `shadowing`, 3 `deprecated`, 1 `manual_table_clone`), errors block. Shared helpers: `Colors` is the one colour list (`WordBuffer.VALID_COLORS` gone, `BOSS_TAG` only in `SkillConstants`), `RejectionLog`, `CharacterRefs`, `makeInert` everywhere, `Settings.isReducedVfx`, `FizzleSound`, `AnalyticsSink.shared`, `PlaytestContract`; constants moved into their owners; S15/S16/S18/S22/S24 and C5/C6/C13/C21/G21/G22 fixed; `BotDuelTip` is a Builder/Config pair. Six tests added. Full run **226/227**, one honest skip, after two test-fixture races were found and fixed on the way (see [[systems/Tests]] § 2026-12-30 batch 4). Left: the bot-tuning half of T13, the ~40 SkillVisuals tunables of G18, the 53 selene warnings, `.claude/settings.json` still allows `wally`, the Mind Full banner offset unseen in play, and `rojo serve` still has to be restarted by hand when a project file changes.

**Status 2026-12-30, batch 5:** built, except the splits, which the batch itself scopes to "as files are touched" (and the user wants before launch: a dedicated session, see below). T10/S25/C18/G23: every production file under `src/` is `--!strict` (about 70 converted; three new `:: any` casts on the mode requires in `Modes/init`, attribute reads now `type()`-checked so a wrongly typed attribute counts as absent). luau-lsp joined rokit with `tools/typecheck.sh`; the whole tree still carries 490 pre-existing type errors (253 in production files, 236 in tests), down from 554 before the batch, no file regressed; the burn-down and the hook step are tracked. G11/S23/C-F45: `enable`/`disable`/`destroy` on all ten client controllers and nine server services named in the finding, `ArenaInstancer.stop()`, one new test; nothing but each file's own `destroy` calls `disable` yet. T4: client suites run from `ReplicatedStorage.ClientTests` through a Studio-only `TestClientRunner`, the harness lives in `ReplicatedStorage.TestHarness`, the server collects and validates the reports, so a full run is N/N with no skip. S5 measured (one bot duel, 99 s: 46 world-VFX remotes, 0.47/s, ~30 B/s; no distance cull on the client) and decided: no change before launch. Full run **229/229**; a playtest of join, bot duel, death, respawn, Leave and server close ran clean. **Left for a dedicated pre-launch session (user decision):** the splits G8 (after G2, now done), G9, S8, S9, S10, G13, under the rule below; also the bot-tuning half of T13 and the type-error burn-down.

### Batch 1 — Ship-safety and harness trust (S items, ~half day)
C1/T3, T2, C12, C22 gates · T1, T8, T7 runner fixes · S1 + S3 transfer helper · S2 round-loop supervision · `PlayerAdded` order · S17 boss abort · S12 tests for transfer/respawn/round-recovery.
Done when: every dev hook is behind `IsStudio()`, a deliberately broken test file turns the run red, a client that leaves mid-transfer does not stick the arena (test), the round loop survives a thrown callback (test), 209+ green.

### Batch 2 — Parity and authority edges (S/M items, ~1 day)
G1 refusal + refund · G12 · G4 clamp · G5/C14 arena-scoped targeting + self-spell · S4 · S13 · G3 inert ice · C2 drag finger · C3 pop on release · C4/C20 dash while frozen · G6 LaserBeam on disk · G2 projectile end cue (last; M).
Done when: a refused cast of every reason refunds the predicted drain (test per reason); `("end", _, math.huge)` is rejected (test); NPC/boss targeting rejects cross-arena (test); phone drag ignores a second finger (pure-rule test as `SpellPressRules`); near-miss fireball ends with the explosion (**playtest**).

### Batch 3 — Dead code, decisions, docs (S items + your answers, ~half day)
Your decisions on S7, S11, C9, G15 · S21, G14, G17, C15, S14, G20 deletions · T11, T12, T17 tooling cleanup · T16 line endings · W1–W10 wiki refresh · W9 release-gate trackers · S6 assists (log first, then fix).
Done when: nothing references a deleted module, `/run-tests` all green, build-plan matches code on the four mismatches, release-gate items tracked.

### Batch 4 — Shipped-tree hygiene (M items, ~1 day, post-launch acceptable)
T6/C7 move Tests and Sim out of ReplicatedStorage; relocate `PlaytestPersonas`/`BotVocabulary` · C8 LevelArt to `tools/` · T9 selene in rokit + pre-commit · G19/S20/T14/T13/C16/G10 shared helpers and the one colour list · G18/S19/C17 constants · S18, S22, S15, S16, S24 · C5, C6, C13, C21, G21, G22 · C11 Builder/Config.
Done when: client payload measured smaller, selene passes on `src/` with an agreed rule set, one definition of each duplicated constant.

### Batch 5 — Strictness and splits (L items, only as files are touched)
T10/S25/C18 `--!strict` on SessionRegistry, `applyDamage`, RoundManager, ScoreTracker, LobbyService first · G11/S23 teardown pattern · G8, G9, S8, S9, S10, G13 splits · S5 measure VFX audience · T4 client test runner.
Rule: no split without the pure core extracted and tested first (G8 after G2).

## Out of scope / not examined
- No playtest; every **[UNVERIFIED]** tag names what confirms it.
- `Dictionary/words/` data, `tools/`, `evals/`, `marketing/`.
- Place-file state (Studio): `NPCSpawn` markers, `BossType` values, dummy names, LaserBeam template presence, `LevelArtShowcase`/`IslandGreybox` — five Studio checks folded into batch 3.
- Auditor coverage gaps: `Vfx/Effects/*` data, `BossPoses`, most Builder bodies, PatrollerStates, BrainBody, BombRules, config halves of BossHunger/BossSpores/BossWard were sampled, not read.

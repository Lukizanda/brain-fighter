---
type: design
description: Living list of tech debt found since the 2026-12-30 audit, with the measured baselines each review re-takes. Reviews append; a clean-up session empties rows and re-baselines. Trigger a clean when the "ready" column has about a session's worth of work.
updated: 2027-01-01
---

# Tech-debt ledger

The recurring spring-clean session keeps this page. Every review re-takes the measurements below, then walks the code committed since the last review for rule breaks, growth and drift. **A review changes no code**; it adds rows here. A clean-up session works the rows, then re-baselines the table and records itself in [[log]].

Baseline reference: [[design/system-audit-2026-12]] (batches 1–5 built 2026-12-30, commit `6859458`). Deferred from that audit and still open: the big splits ([[design/system-audit-2026-12]] § Status batch 5) and the type-error burn-down.

## Measurements

2027-01-02: 493 type errors in all, 18 of them inside the vendored `src/server/PlayerData/ProfileStore.luau`. Leave those: the file is third-party and kept byte for byte.

| Measure | How | 2026-12-30 (after batch 5) | 2027-01-01 |
|---|---|---|---|
| luau-lsp type errors, total | `bash tools/typecheck.sh` | 490 | 491 |
| of which production (not `src/tests*`, `src/playtest`, `__tests.luau`) | same, filtered | 253 | 250 |
| selene warnings | `selene src tools/levelart` | 53 | 51 |
| `src/*.luau` files without `--!strict` | head-3 scan | 17 (all tests) | 17 (same files) |
| Raw `print`/`warn` in `src/shared` outside `__tests.luau` | grep | 2 | 2 (`InputCategorizer:94`, `EnergyReservoirs/init:18`) |
| Server files calling `spawnEffect` directly | grep `src/server` | 0 | 0 (`BossEyeLaser:408` goes through `SkillVisuals.spawnEffectAtPoint`, which broadcasts; allowed) |
| Test files (server + client suites) | `git ls-files` | 228 | 263 |
| Last full suite run | [[systems/Tests]] | 229/229 | 268/268 (2027-01-01, other session, with uncommitted work) |
| Workspace descendants in the saved place | Studio, Edit | — | 8,181 (IslandReviewArt 4,575; LobbyArt 1,713) |

Lines since the last clean: 31 commits, 256 files, about 23,700 lines added, 1,260 removed. Work in flight at review time: another session ("Destructible cover damage feedback") held the playtest lock with 91 uncommitted files; nothing below cites its diff.

## Ready to clean

Rows a clean-up session can take as they stand. Effort: S under an hour, M a few hours, L a session.

| # | Where | What | Effort |
|---|---|---|---|
| R-1 | `src/client/Vfx/PootuniaVfxController.client.luau`, `StormVfxController.client.luau`, `HealSignVfxController.client.luau`, `src/client/Arena/StartFacing.client.luau` | New client scripts connect `RenderStepped` / `CollectionService` / `CharacterAdded` with no `script.Destroying` teardown. Batch 5 gave every older controller one (`enable`/`disable`/`destroy`); these four arrived after it. | S |
| R-2 | — | Withdrawn the same day: the BossEyeLaser call goes through the `SkillVisuals` wrapper, which vfx-sfx.md allows. Not debt. | — |
| R-3 | selene, 19 warnings in files touched since the clean | `if_same_then_else` in `LetterBlockAnimator:237,575` and `Ceremony:493`; unused `LetterBlocks` in `BlockTapController:32`; unused `self` in `DashController:118` and `BossBombs:424`; shadowed `connections` in `PortalGui:128`, `held` twice in `FightSim`; three unused locals in `bot_never_takes_home_or_nearest_block`; one-line multi-statements in six files. | S |
| R-4 | `src/shared/Skills/SkillDelivery.luau:684-685` | `Instance.new(class, parent)` two-argument form, flagged deprecated by selene. Set `.Parent` last. | S |
| R-5 | `src/shared/Skills/PlaceSpot.luau`, `Pootunia.luau`, `SkillVisuals.luau` | Resolved by decision 2027-01-01: module-private named constants are allowed (CLAUDE.md, luau-conventions). Nothing to move. | — |
| R-6 | `.claude/settings.json` | Done 2027-01-01: the `Bash(wally:*)` permission is gone. | — |
| R-7 | `src/shared/*/__tests.luau` (13 files) | Still under `ReplicatedStorage.Shared`, so every client downloads them, and 11 still `print` (only `Hud` uses Logger). Batch 4 moved `src/tests` out of ReplicatedStorage but left these beside their modules. Decided 2027-01-01: move them under `src/tests/Suites/Unit` (the wrappers already require them) and delete the beside-module files; luau-conventions now states the rule. | M |
| R-8 | 17 test files without `--!strict` (`Phase3/blockspawner_*`, `NPC/*`, `Helpers/restoreToSafeSpawn`, `multiplayer_invariants`, `phase3_invariants`) | Left out of the batch 5 strict pass. | S–M |

## Growing

Not broken, but the numbers say where the next split or structure decision lands. The audit's split list (BRA.38) covers the first five; this table tracks whether they are still growing.

| File | 2026-12-30 | 2027-01-01 | Note |
|---|---|---|---|
| `src/playtest/Sim/FightSim.luau` | 2,608 | 2,945 | dev-only, but the biggest file in the repo by far |
| `src/shared/Vfx/VfxConfig.luau` | 1,463 | 1,583 | 41 effect tables; 24 type errors, the most in production |
| `src/shared/BlockSpawner/init.luau` | 1,516 | 1,522 | flat |
| `src/shared/Skills/SkillDelivery.luau` | 1,168 | 1,272 | |
| `src/server/Boss/Scripts/BossBombs.luau` | 1,249 | 1,262 | flat |
| `src/server/BotDuel/DuelBot.luau` | 808 | 1,118 | +38 %, the fastest grower (plants, clouds, cover, face-to-face opening) |
| `src/client/Vfx/BossPoses/EyeLaser.luau` | new | 861 | new, already the 13th-largest file |
| `src/client/Vfx/BossPoses/Ceremony.luau` | 516 | 650 | |
| `src/client/Vfx/BossPuppet.client.luau` | 559 | 657 | |
| `src/client/Vfx/PootuniaVfx.luau` | new | 638 | |
| `src/client/UI/BossDialogueGui.client.luau` | new | 548 | |

Ground-finding helpers now number sixteen (`groundUnder`, `settleOnGround`, `findGround`, `groundAt`, `groundBelow`, `groundPoint`, `standOnGround`, `hasGroundBelow`, …) across shared, server, client and the simulator. Most differ in what they ignore and how far they probe, so this is not yet a duplicate to merge; it is a candidate for one `Ground` module with named probe profiles once a split session is open anyway.

## Place file

Read from the saved place in Edit mode on 2027-01-01; no change made.

| # | What | Note |
|---|---|---|
| P-1 | `Workspace.Test Area` (`PatrolPoints` folder + `ArenaFloor`, 6 descendants) | The `NPCSpawn` marker went 2026-12-30; the folder and patrol points stayed. Dead content players download. Belongs in `ServerStorage.DevContent` or gone ([[systems/NPC]]). |
| P-2 | `Workspace.Decal` (top-level Decal, `rbxassetid://91490889289946`) | Not referenced by any script, wiki page or tool. Likely a stray drop from an art session. Confirm with the user, then remove. |
| P-3 | `Workspace.Lobby.TargetDummy`, `TargetDummy_2` | Known lobby fixtures; listed only so the dev-name scan stays explainable. Not debt. |
| P-4 | `IslandReviewArt` 4,575 descendants | The [[design/performance-plan]] already owns the shadow-caster work; nothing new. |

## Wiki

Coverage of the new systems is good: Pootunia, Blizzard, eye laser, boss intro and death, placing, ward letters, view cone each have a systems or design page. Gaps found: none that block. Items to sweep at the next clean: `HealSignVfxController` has no wiki mention; `BossDialogue`, `BossWarning`, `StartHold`, `CutsceneStage`, `TargetAim` appear only inside larger pages, which is fine while they stay small.

## Trigger rule

Run a clean when **Ready to clean** holds roughly a session's worth (about six S rows plus one M, or any L), or when a **Growing** file passes 1,500 lines, or when production type errors rise above the baseline by more than about 30. As of 2027-01-01 the ready column is one short session (R-1, R-3, R-4 are each S, R-7 and R-8 together an M); the big splits in BRA.38 remain the larger pre-launch session.

## Review history

| Date | Range reviewed | Added | Cleaned |
|---|---|---|---|
| 2027-01-01 | `6859458..8991493` (31 commits) | R-1 to R-8, P-1 to P-2, growth table | R-2 withdrawn, R-5 resolved by decision, R-6 done during the CLAUDE.md refactor |

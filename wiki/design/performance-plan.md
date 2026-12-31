---
type: design
description: Frame-rate audit of 2026-12-31 and the optimization plan — the boss's breathing rebuilds its whole mesh every frame (about 5 ms), 47% of letter blocks sit in unused arenas, per-letter scripts and draws; what was not measured
updated: 2026-12-31
---

# Performance plan

**Status:** measured 2026-12-31. Step 1 is done, tested in Studio on a desktop PC only. Step 2 is done: the unused arenas and the development content are out of `Workspace`. Step 3 is done, in a different form: letters out of view are no longer moved. Steps 4 to 6 are not started.

## Verdict

- **Desktop:** mostly 60 fps, but the boss fight has little headroom. On a Ryzen 5800X with an RTX 3070, a fight ran at 55 to 61 fps, with up to 7 frames a second over 20 ms.
- **Phone:** not measured. The boss fight is a likely problem, because its cost is CPU time on the main thread and phone CPUs are slower.
- **The scene itself is not the problem.** Triangles and draws are within Roblox's rough guide for 60 fps on most devices (800k triangles, 600 draws, shadows excluded).

## How it was measured

One Studio playtest with the playtest bot (persona Strong) on `IslandReview`, in a 934x631 viewport, one player. The working tree included another session's uncommitted `client/Camera` and `BlockAim` work. Sources: `Stats.FrameRateManager`, `SceneAnalysisService` and MicroProfiler captures through LibMP.

| View | Triangles | Draws | Shadow pass |
|---|---|---|---|
| Hub, at spawn | 91k | 353 | 190k to 200k triangles, 93 draws |
| Hub, worst sampled | 122k | 507 (358 UI) | 267k, 102 |
| Arena, before the boss | 119k to 121k | 343 to 350 | 423k to 447k, 105 |
| Arena, boss in view, worst clean sample | 360k | 442 | 207k, 109 |

## Findings

### 1. The boss's breathing rebuilds its mesh every frame (about 5 ms)

`BossPuppet` writes the two lobes' `SpecialMesh.Scale` every frame. The boss is a Humanoid rig of 228 parts, which the engine batches as one character mesh (`FastCluster`). Changing a mesh's scale makes it rebuild that batch: `FastCluster::updateGeometry` took 5.6 ms a frame on the main thread, even with the boss off screen.

Scene prepare time (`PrepareAverage`), changing one thing at a time on a live boss:

| Condition | Prepare, ms | Render thread, ms |
|---|---|---|
| Puppet on | 4.3 to 6.9 | 9.2 to 13.4 |
| Puppet off | 0.7 to 1.5 | 5.3 to 7.1 |
| Only the 2 lobe scales, every frame | 6.4 | 12.8 |
| Only the 29 joints, every frame | 0.8 | 5.5 |
| Joints every frame, lobes and folds at 12 Hz | 2.0 | 6.7 |
| **Puppet on, `Brain` parented outside the Humanoid** | **1.6** | **7.4** |

An earlier run of "only the lobe scales" read 1.5 ms. The retest and the lobes-plus-joints run (5.8 ms) both contradict it, so it is treated as an outlier.

Turning the `Highlight`s off saved no CPU time. [[systems/Boss]] used to say to cut the outlines first if a phone struggles; for CPU that is the wrong lever. Their GPU cost was not isolated.

### 2. About half the letter blocks are in arenas nobody plays

Of 207 blocks, 98 belong to `Default` (40) and `IslandStaging` (58, the `IslandGreybox` arena). Removing those arenas is already on the release list ([[design/build-plan]] § Release plan). Clients animate, hover-test and can draw these blocks.

### 3. Per-letter client work

In one 45-frame capture:

- `LetterBlockAnimator`: 1.5 ms a frame, the most expensive script. `faceGlyphs` writes `StudsOffset` for every block every frame, with no distance or on-screen check.
- `BlockTapController`: 0.7 ms a frame. The hover search projects every block each frame. Mouse only, so phones do not pay it.
- Each letter in view costs about one UI draw, because each is its own `BillboardGui` with no `MaxDistance`. UI was 167 to 204 of the draws in the later fights. The hub's 200 to 358 UI draws probably include letters from other arenas; that was not traced.

### 4. Shadows of small parts

The shadow pass often drew more triangles than the visible scene. `IslandReviewArt` has 2,598 shadow casters, of which 1,007 are smaller than 4 studs corner to corner. `LobbyArt` has 1,300, of which 804 are small. GPU cost here was 0.7 ms on an RTX 3070; weaker GPUs were not tested.

### 5. Development content in the place

`LevelArtShowcase` (4,415 instances, 330 SurfaceGuis), `IslandGreybox`, `GREYBOX_BotArenaOptions`, `PREVIEW_BotDuel` and loose animation clips are in `Workspace`. `StreamingTargetRadius` is 1024, so parts of them stream to players.

## Plan

Ordered by gain against risk. Measure again after each step.

| # | Change | Expected gain | Risk |
|---|---|---|---|
| 1 | Draw the boss's breathing parts outside the Humanoid rig | about 5 ms a frame in every boss fight (prototyped) | Medium |
| 2 | Remove the unused arenas and development content, after a backup save | 47% fewer blocks, smaller download | Low, but the user must confirm each item |
| 3 | `faceGlyphs`: skip blocks that are off screen or far away. Add a `MaxDistance` to the glyph | part of 1.5 ms, fewer UI draws | Low |
| 4 | Hover: search 15 to 20 times a second instead of every frame | most of 0.7 ms on desktop | Low |
| 5 | `CastShadow = false` on small decoration, set in the level-art scripts | fewer shadow triangles | Low; needs a look at the art |
| 6 | Test on a real low-end phone | decides whether more is needed | None |

**Step 1 in detail.** The prototype moved the whole `Brain` model to `Workspace` on the client. That is not shippable as it stands: `BrainBody.find`, the freeze and burn visuals and client targeting look for body parts under the boss. The proposed version keeps the server's skeleton in the rig, hides its lobes on the client, and has `BrainDress` draw lobes and folds in a client-only Model with no Humanoid. Check outline, hit flash, freeze, burn, tap-to-target and the death ceremony. That split was not itself measured. The fallback is to write the lobe scale in steps, at about 12 Hz (2.0 ms measured), which leaves a smaller periodic hitch.

**Target after steps 1 to 4:** scene prepare under 2 ms in a boss fight on the same machine, and no regular frames over 20 ms.

## Step 1 result (2026-12-31)

`BrainDress` now draws the lobes, folds, core, stem and cap in a client-only `BrainShell` model in `Workspace`, welded to the skeleton. The face stays in the rig. `Shared/Vfx/BodyShell` links the two, and effects that look for the boss's visible parts call `BodyShell.partsOf`.

Measured on one live boss by moving `BrainShell` into the boss and out again, 2 seconds per reading:

| Shell | Readings | Prepare, ms | Render thread, ms |
|---|---|---|---|
| Outside the boss (new) | 3 | 0.87 to 0.95 | 5.4 to 6.0 |
| Inside the boss (old cost) | 2 | 4.85 to 4.89 | 9.7 to 10.5 |

Frames over 20 ms were rare in both (at most 1 in about 130), so on this PC the gain is headroom.

- **Seen working:** outline, folds, cap, eye laser, ice and flames; the shell goes at the death burst and leaves nothing behind. The hit flash was checked on a still brain in Edit mode.
- **Test:** client suite `Boss`, `brain_shell`. It covers where the parts sit, not the frame cost.
- **Not checked:** a phone, two players, a boss streaming out and back, and the look at long range.

## Step 2, first half (2026-12-31): spawners off

The user chose to switch the letter spawners off before deleting anything. In the place file, 24 volumes (8 `Workspace.BlockSpawnVolume` of `Default`, 16 `Zone_*` in `IslandGreybox`) had the tag `BlockSpawnVolume` swapped for `BlockSpawnVolumeDisabled`, and were made invisible with `CanQuery` off, as the boot does for live volumes.

- **Result:** 106 letters in a playtest with a boss fight running, where the audit counted 207. Pools: Lobby 24, IslandReview 76, Duel1 and Duel2 5 each. No frame time was measured.
- **To undo:** the volumes are now in `ServerStorage.DevContent` (see the order of work below); after moving them back, give them the tag `BlockSpawnVolume`. For editing, the old transparency was 0.95 (`Default`) and 0.8 (`IslandGreybox`).

## Step 3 result (2026-12-31): letters out of view hold still

The user asked whether baking the letters into the orbs would help. Measured first, in a boss fight, about 60 frames per reading, frame time without `Present`:

| What | Cost, ms per frame |
|---|---|
| Drawing the letters, about 40 in view, wide fixed camera (all on against all off) | 0.2 to 0.3 on the main thread, and about 100 draws |
| `LetterBlockAnimator`, normal play, 1 to 3 letters in view | 1.01 to 1.07 |
| Same, after this change, 2 or 3 in view | 0.28 to 0.37 |
| Main thread, normal play, before and after | 4.98 to 5.33, then 4.32 to 4.59 |

- **Why:** the script moved nearly every orb and turned every letter, behind the camera too. Moving is the dear part: `PivotTo` on all 98 took 1.9 ms, turning the letters 0.37, the view check 0.02 (timed on their own).
- **Change:** `Shared/Vfx/ViewCone` answers "could the camera see this point", and the animator skips what it cannot. Spawning and towed blocks still move everywhere. No letter in view is hidden, so there is no distance cutoff and no `MaxDistance`.
- **Baking was not built.** It could save at most the first row, and would need 27 uploaded symbols and palette recolouring. Reconsider it if a phone is short on draws.
- **Checked:** camera spun at 150 degrees a second next to the player. No letter off its ball in 787 readings, no orb within 57 studs standing still in 563. Client suite `Vfx`, `view_cone`; full run 251/251.
- **Not measured:** a phone, and many letters in view within 60 studs, where every orb still moves each frame.

## Checked against Roblox's guidance (2026-12-31, after steps 1 and 2a)

Criteria from the Creator docs (performance-optimization: design, identify, improve, test-on-hardware; workspace/streaming) and Roblox's scene-analysis skill. One 24 s boss fight and 9 s in the hub, desktop Studio, 934x631, one player.

| Guidance | Here | |
|---|---|---|
| 60 fps, frames within 16.67 ms | hub 59.8, boss fight 60.0 average; 4 of 1,442 frames over 20 ms in the fight | met on this PC |
| About 800k triangles and 600 draws for 60 fps on most devices, shadows excluded | worst seen in the audit 360k and 507; this run looked at the boss little, so its lower numbers are not the worst case | met |
| `updateInvalidatedFastClusters` under 4 ms | not re-captured; whole scene prepare is 0.95 ms in the fight | met |
| Server heartbeat 60 per second | 59.6 with one player, one 108 ms spike | met for one player |
| Streaming on, min radius 64, target 1024, opportunistic stream-out, pause outside the loaded area | all as recommended | met |
| `ModelStreamingBehavior` = Improved | a script cannot read it | check in Properties |
| Lean ReplicatedStorage and ReplicatedFirst | 409 and 0 instances | met |
| No server-side tweens, lights without shadows, box collision on meshes | none, 0 of 41, all 30 | met |
| Only send players what they need | about 5,900 of 14,330 Workspace instances are development content, and the client had 14,054 loaded in the fight | **gap**, closed the same day (order of work, 1) |
| No shadows from small parts | 2,670 of 8,576 casters are under 4 studs | **gap** |
| Event-driven code rather than per-frame | `BlockTapController` runs over the letters every frame, mouse only; `LetterBlockAnimator` skips letters out of view since step 3 | **gap**, smaller |
| Test on a low-end baseline device, 10 to 15 minutes for heat | never done. Android is about 65% of a typical player base, and about 60% of those have 2 to 4 GB of RAM | **gap, the largest** |
| Client memory, load time, crash rate under 2 to 3% | not known; Studio's memory figures include Studio itself | **not measured** |

### Order of work

1. ✅ **Done 2026-12-31: development content moved out of `Workspace`.** `LevelArtShowcase` (4,416 instances), `AnimationDummy` (540), `PREVIEW_BotDuel` (470) and five loose animation clips (440) are now in `ServerStorage.DevContent`, which players never receive. `Workspace` went from 14,330 to 8,464 instances; the client had 10,291 loaded in a boss fight, down from 14,054. To see an item, drag it into `Workspace` and back before saving. `tools/levelart` finds the showcase in either place.
   The two unused arenas followed the same day: `DevContent.IslandGreybox`, and `DevContent.DefaultArena` (its floor, spawn pad, return pad, death zone, `BossPoint` and eight spawn volumes). `Workspace` is now 8,171 instances. Their CollectionService tags are removed, because some systems read a tag wherever the part is; each part keeps them in a `StoredTags` attribute (comma-separated), and each moved item its old parent in `StoredFrom`. To restore one, move it back and re-add those tags. The `Default` session is still created at boot and waits for players who never come: no portal leads there, and its spawn fallback is the lobby's `SpawnLocation`. Full run 250/250.
2. **Test on a phone:** a 2 to 4 GB Android, on a private published build. Hub, a boss fight and a duel for 10 to 15 minutes, recording fps, memory, join time and any crash. Take a MicroProfiler dump of the fight.
3. **Fix what the phone shows.** Ready candidates: hover search rate (step 4), small shadows (step 5). Roblox turns shadows off below quality level 4, so step 5 helps mid-range devices, not the weakest.
4. **Load test** with several players, watching server heartbeat.
5. **After launch:** watch frame rate, memory and crashes on the Performance Dashboard.

**Proposed targets, for the user to confirm:** 30 fps or better on the baseline phone in a boss fight and 60 on a mid-range one, no crash in 15 minutes, playable within 10 seconds of joining. Roblox publishes no figures for these.

SLIM level-of-detail models are recommended for large worlds. The feature is in beta and triangles are well under the guide, so it waits for the phone result.

## Not measured

- Any phone or low-end PC, and any full-screen resolution.
- The bot duel and human duels. The audit was stopped before the duel started.
- More than one player, and server load with 20 players.
- Memory growth over a long session. A snapshot in the hub showed 16 MB of Luau memory (8 MB of it the dictionary) and nothing unusual.
- Average frame rate over a whole clean fight. The one long recording was spoiled: toggling `BossPuppet` had dressed that boss twice. The fight figures above come from the next, normal boss.

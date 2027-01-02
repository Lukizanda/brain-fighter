---
type: log
description: Append-only chronological record of wiki ingests and lints. Newest entries at the bottom.
---

# Wiki Log

Format: `## [YYYY-MM-DD] <ingest|lint|init> | <one-line topic>` followed by a 2–4 line summary.

## [2026-05-08] init | wiki reset for Brain Fighter

Forked from a prior TPS template. Game-specific design + status content stripped; concepts and systems pages retained as engineering reference. Brain Fighter's own design pages will be authored as the project takes shape.

## [2026-05-13] ingest | Team/PvP combat gated off

Two new GameConfig flags added: TEAMS_ENABLED (default false) and PLAYER_VS_PLAYER_ENABLED (default false). All team-aware and PvP-damaging code paths now check these flags. Files preserved on disk; reversal is a config flip. See systems/GameMode, systems/Health, systems/Loadout, systems/HUD for per-system notes.

## [2026-05-13] ingest | SpawnLocation set Neutral for team-off build

Follow-up to the Team/PvP gate. `Workspace.Arena.SpawnZone.SpawnLocation` was `Neutral = false` with `TeamColor = Bright red`; with no Team instances created (TeamService gated off), the engine rejected the pad for every player and spawned them at the world fallback → sky → fall death. Flipped to `Neutral = true` via MCP+ChangeHistoryService and verified with a playtest (HumanoidStateType.Running on the pad, Health = 100, XZ offset = 0.004 from pad centre). Studio in-memory change; user saves the .rbxl to persist. See systems/GameMode "SpawnLocation must be Neutral while teams are off".

## [2026-05-13] ingest | Canonical gameplay-loop design doc

New `wiki/design/gameplay-loop.md` written as the authoritative source for Brain Fighter's core loop — captures the 10-step loop, all 12 resolved decisions with rationale (grouped by buffer/input, spell typing, economy, targeting, spawner, dictionary, win condition), letter/length/tier tuning tables, the nine-spell prototype roster, ten worked formula examples (CAT through CHARACTERIZE), and the three open questions (tier-cast UX, spawn density, color distribution). Cross-links to the sibling `gameplay-loop.excalidraw` diagram and the in-progress `hud.mockup.html`. Added to `index.md` under Design.

## [2026-05-13] ingest | Resolved spawner + cast-menu open questions

Three previously-open design questions resolved and folded into the canonical doc. **Spawn density**: ~24 blocks at any time in a moderate arena (~8 per color), framed as density-per-area in code so it scales with level size; letter selection within a color is Scrabble-frequency-weighted. **Color distribution**: equal-weight (33/33/33) default with per-level `colorWeights` override; no adaptive spawning. **Placement-spell marker**: crosshair glyph (⌖) at the right edge of the menu entry + dashed outline around the entry (auto-target entries use solid outline); first-time use triggers a one-shot tutorial flash. The doc's Open Questions section has been replaced with a Playtest Verification list — all major decisions are now resolved; what remains is tuning. Mockup updated to use ⌖ + dashed border on the Stone Wall entry.

## [2026-05-13] ingest | TPS character stack gated behind GameConfig flag

Brain Fighter switches from TPS camera-locked body orientation to default Roblox platformer-style controls (free-look camera, `Humanoid.AutoRotate = true`, default R15 animations). New `GameConfig.TPS_CHARACTER_ENABLED` flag (default `false`) gates `CameraManager` + `LocomotionManager` initialization in `CharacterSystemsLoader`; when off, both controllers are skipped and the default Roblox PlayerModule handles camera and locomotion. Verified via MCP playtest: `AutoRotate=true`, no `AlignOrientation` on HumanoidRootPart, `CameraType=Custom` with the player Humanoid as subject. Files preserved; flip the flag to restore the TPS feel. See systems/Character "TPS character stack is gated off by default."

## [2026-05-14] ingest | Phased build plan + 18 trackers

New `wiki/design/build-plan.md` lays out the four-phase construction order for Brain Fighter's gameplay systems with explicit parallel/sequential dependencies. Phase 1 (foundations — Dictionary, EnergyEconomy, SpellRegistry, WordBuffer, EnergyReservoirs) is fully parallel-safe and was kicked off as five sibling Nimbalyst sessions. Phase 2 (action systems) is partially parallel; Phase 3 (world instances — LetterBlock, BlockShoot, BossAdapter) needs design coordination on asset look; Phase 4 (HUD) is parallel once backing modules ship. Eighteen `task` trackers created (NIM-1 through NIM-18), one per system, tagged by phase with dependencies in each description. Added under Design in `index.md`.

## [2026-05-14] ingest | EnergyEconomy module landed (NIM-2, Phase 1)

Pure-Luau formula module at `src/shared/EnergyEconomy/init.luau` with sibling `__tests.luau` smoke suite. Exposes `letterValue`, `lengthMultiplier`, `computeWordEnergy`, `splitByColor`. All 10 pinned worked-example energies (CAT=5 through CHARACTERIZE=84) and 3 pinned color-split examples (FLAME, FROZEN, ROCK) assert-match in MCP playtest, plus inline checks for case-insensitivity and tier boundaries. Color-split rounding reconciles via "floor each in canonical RGB order; last present color absorbs the integer shortfall" so per-color totals always sum exactly to whole-word energy. New `wiki/systems/EnergyEconomy.md` and an entry under Systems in `index.md`.

## [2026-05-14] ingest | EnergyReservoirs module landed (NIM-5, Phase 1)

Pure-Luau state container at `src/shared/EnergyReservoirs/init.luau` with sibling `__tests.luau` smoke suite. Holds three per-color energy bars (red/green/blue) with cap **160 per color** (= 2×T3, sourced from `design/gameplay-loop.md` "Spell economy"). API: `new`, `:get`, `:add` (caps, non-positive no-op), `:canAfford`, `:drain` (false if can't afford, value untouched on failure), `:snapshot` (defensive copy), `:destroy`, and a `.changed` BindableEvent that fires with the changed color on **net** changes only (capped adds and failed drains don't fire). 10/10 smoke scenarios pass in MCP playtest. Noted in the wiki page: BindableEvent runs in Deferred mode by default in this place, so handlers fire on the next resumption cycle — consumers (HUD: ReservoirBars) and tests must re-read state via `:get(color)` and `task.wait()` respectively. New `wiki/systems/EnergyReservoirs.md` and an entry under Systems in `index.md`.

## [2026-05-14] ingest | Dictionary module landed (NIM-1, Phase 1)

Pure-Luau word lookup at `src/shared/Dictionary/init.luau` with sibling `WordList.luau` (lowercase `{[word]=true}` hashtable) and `__tests.luau` smoke suite. API: `Dictionary.isWord(s) -> boolean` (case-insensitive — lowercases input before lookup; rejects non-string and empty input) and `Dictionary.getStats() -> { wordCount, byLength }` (cached). Logs `Dictionary loaded N words` on require via `Logger.new("Dictionary")`. Bootstrap word list landed at ~4159 entries (overshot the build-plan's 500–1000 guideline — flagged in `wiki/systems/Dictionary.md` "Bootstrap scope" with the trade-off rationale; SCOWL replacement will reset both size and quality). All required smoke assertions pass in MCP playtest (FIRE/fire/Fire, FLAME, LIGHTNING, DRAGON, ROCK, XYZQQ false, empty false, wordCount > 500); pinned `gameplay-loop.md` worked-example words (CAT, FROZEN, FIREBALL, EARTHQUAKES, CHARACTERIZE) all recognized after a missed-singular `fireball` was added on first verification. New `wiki/systems/Dictionary.md` and an entry under Systems in `index.md`.

## [2026-05-14] ingest | MemorizeAction module landed (NIM-6, Phase 2)

Pure-Luau action module at `src/shared/MemorizeAction/init.luau` with sibling `__tests.luau`. Single function `MemorizeAction.tryMemorize(buffer, reservoirs) -> Result` — the seam between the four Phase 1 foundation modules (Dictionary + EnergyEconomy + WordBuffer + EnergyReservoirs). Empty buffer → `{ok=false, reason="empty"}` no mutation; invalid word → `{ok=false, reason="invalid"}` buffer preserved (so the player can correct typos without retyping); valid word → splits via `EnergyEconomy.splitByColor`, adds each `(color, amount)` to the reservoirs, clears the buffer, returns `{ok=true, energyByColor=split, word=word}`. All 4 smoke scenarios from the brief (empty, invalid "XYZ", mono-color "FIRE" → red=7, mixed-color "FLAME" → red=12 green=3 on top of pre-existing red) pass in MCP playtest. Log breadcrumbs observed: `memorize fizzle — empty buffer`, `memorize fizzle — invalid word XYZ`, `memorize ok — FIRE`, `memorize ok — FLAME`. New `wiki/systems/MemorizeAction.md` and an entry under Systems in `index.md`.

## [2026-05-14] ingest | SpellExecutor module landed (NIM-7, Phase 2)

Effect runner at `src/shared/SpellExecutor/init.luau` with sibling `__tests.luau` smoke suite. `SpellExecutor.cast(spec, caster, target) -> CastResult` dispatches on `spec.effectSpec.kind`. **Real:** `damage` (`Health -= fraction × MaxHealth`, clamp 0), `heal` (clamp MaxHealth; nil target falls back to caster), `freeze` (save WalkSpeed → 0 → `task.delay` restore). **Stubs** returning `ok=true`: `shield`, `wall`, `buff` — every prototype spell in the registry is callable end-to-end before placement/buff systems land. Re-freeze on an already-frozen target *extends* the existing entry's expiry (`max(current, now+dur)`) and preserves the originally-saved WalkSpeed; documented in the wiki page (richer than the build-plan's allowed last-write-wins shortcut, ~6 extra lines). All 11 smoke cases (Fireball drops 100→80, damage-on-dead clamps, Mend 50→65, heal cap, nil-target heal fallback, Frost Nip → 0 → restore after 1.15s, three stub kinds, unknown kind, nil-target damage) pass in MCP playtest. New `wiki/systems/SpellExecutor.md` and an entry under Systems in `index.md`.

## [2026-05-14] ingest | MindFullManager module landed (NIM-8, Phase 2)

Transition watcher at `src/shared/MindFullManager/init.luau` with sibling `__tests.luau` smoke suite. `MindFullManager.new(buffer)` hooks `WordBuffer.changed`, tracks `_wasFull`, and emits two no-arg signals on edges only: `.mindFull` (rising) and `.mindFreed` (falling). Reorders and interior remove/append churn produce zero fires; 13th-append rejection silently drops because `WordBuffer:append` returns false without firing `.changed`. Construction over an already-full buffer seeds `_wasFull = true` to suppress phantom rising-edge fires. Both signals are `BindableEvent.Event` in Deferred mode, so smoke tests `task.wait()` between mutation and assertion (consistent with WordBuffer + EnergyReservoirs). 4 scenarios pass in MCP playtest: brief-pinned end-to-end (fill→full→reject→free→refill→destroy), non-cap churn (zero transitions), `clear()` from full (one falling edge), born-full construction (no phantom rising edge). New `wiki/systems/MindFullManager.md` and an entry under Systems in `index.md`.

## [2026-05-14] ingest | CastAction module landed (NIM-10, Phase 2)

Cast pipeline at `src/shared/CastAction/init.luau` with sibling `__tests.luau`. Two entry points map to the dual cast gestures from `gameplay-loop.md` § "Cast (reservoir-driven)": `tapReservoir(color, reservoirs, caster, target)` fires the **highest currently-affordable** tier (casual fast path), and `castSpecific(color, tier, reservoirs, caster, target)` fires the deliberately-picked tier (strategic "save big, fire small" path via the drag-tier menu). Both resolve through the same internal pipeline — SpellRegistry lookup → affordability check → `reservoirs:drain` → `SpellExecutor.cast` → **refund-on-executor-failure** (`reservoirs:add` the cost back so a downstream rejection like `damage requires a Humanoid target` doesn't cost the player mana). `castSpecific` pcall-wraps `SpellRegistry.getSpell` so callers get a uniform `{ok=false, reason="invalid color/tier: ..."}` instead of a raised error. All 9 smoke scenarios pass in MCP playtest (energy=0 fizzle, T1/T2/T3 tap thresholds with HP drops 95/80/50, save-big castSpecific(red,1) at 80, unaffordable castSpecific(red,3) at 50, invalid-color fizzle, refund on damage-with-nil-target, heal-fallback Mend on caster). New `wiki/systems/CastAction.md` and an entry under Systems in `index.md`.

## [2026-05-14] ingest | LetterBlock template populated (NIM-11, Phase 3)

MCP-side children landed on `ReplicatedStorage.Shared.LetterBlocks.Template`: the **Cube** Part (4×4×4, anchored, non-colliding, Plastic, smooth surfaces, `CanQuery=true` so raycasts hit), six **SurfaceGuis** (`Face_Front/Back/Top/Bottom/Left/Right`) each with a TextScaled white-stroke `Letter` TextLabel, and a **Mana** ParticleEmitter (rate 8/s, sparkle texture, fades to transparency). `Template.PrimaryPart = Cube` so `PivotTo` from the `spawn` helper targets the visible body. The Template's `init.meta.json` has `ignoreUnknownInstances=true`, so the children survive Rojo sync. Persisted by saving `BrainFighter.rbxl`. Visual edit-mode verification confirmed white-stroked letter readable from every angle across red/green/blue tints; playtest verification (block spawned at (0,12,0) sampled at t=0/0.5/1.0s) confirmed the animator drives yaw at exactly 6°/s and Y bobs sinusoidally from the spawn baseline. `wiki/systems/LetterBlock.md` rewritten with the full Template tree and the verification table; `index.md` entry updated. Unblocks NIM-9 (BlockSpawner), NIM-12 (BlockShoot), NIM-13 (BossAdapter).

## [2026-05-14] ingest | Memory audit — Loadout gotchas + RemoteVisualDebugging page

Memory audit migrated 19 entries out of Claude auto-memory into durable locations. Four Roblox engine gotchas (Backpack.ChildAdded idempotence, pedestal auto-equip bypass, Backpack lifecycle on respawn, client-side AncestryChanged nil-intermediate) consolidated into `wiki/systems/Loadout.md` under new "Inventory tracking gotchas" section. Weapon template rename ordering (Studio-first, then disk) added to `wiki/systems/Weapon.md` as its own section before "Important gotchas". New `wiki/concepts/RemoteVisualDebugging.md` captures the 5-layer multiplayer visual debugging checklist. CLAUDE.md extended with Code Style (type annotations, destroy/disable pattern), Test Suite Hygiene (clear RunTests after autorun), Studio DataModel Mutations (ChangeHistoryService discipline), Naming Conventions (script suffixes, casing by role, meta file distinction), and Wiki Maintenance sections. Memory reduced from 35 to 15 behavioral entries.

## [2026-05-14] ingest | Phase 3 world systems — BlockSpawner, BlockShoot, BossAdapter

Three Phase 3 modules landed in one session. **BlockSpawner** (`src/shared/BlockSpawner/init.luau` + `src/server/BlockSpawner/BlockSpawnerService.server.luau`): server-side populator maintaining ~24 LetterBlocks in a 40×8×40 arena. Scrabble-frequency-weighted letter picks, configurable color weights (default uniform 33/33/33), auto-refill via CollectionService removed signal when blocks are consumed. **BlockShoot** (`src/shared/BlockShoot/init.luau` + `src/client/BlockShootBoot.client.luau` + `src/server/BlockShoot/BlockShootService.server.luau` + ConsumeBlock RemoteEvent): client left-click → camera raycast → hit LetterBlock → read (letter, color) → append to local WordBuffer → fire remote → server validates + destroys block. MindFullManager gates input at 12/12 buffer. New `PlayerSession.luau` client ModuleScript lazy-creates and caches per-player WordBuffer + MindFullManager + EnergyReservoirs — shared across BlockShoot boot and future Phase 4 HUD scripts. **BossAdapter** (`src/shared/BossAdapter/init.luau` + `src/server/BossAdapter/BossService.server.luau`): Phase 3 MVP Boss target — static Humanoid-bearing Model (6×8×6 neon purple Part, 500 HP). SpellExecutor.cast works against it with no additional wiring (resolveHumanoid finds the Humanoid). `defeated` BindableEvent fires on Humanoid.Died; BossService auto-respawns after 5s. Three new wiki pages under Systems; `index.md` updated.

## [2026-05-14] ingest | Phase 4 HUD — 5 gameplay widgets landed

Five new Builder+Config+client-script triples under `src/shared/Hud/` and `src/client/UI/`. All read through `PlayerSession.get()` and subscribe to signals from the session state objects:

- **MindFullIndicator** (TopCenter) — fades in/out on `mindFull`/`mindFreed`; warns "can't shoot"
- **BufferDisplay** (BottomCenter) — 12-slot letter-tile row; updates on `wordBuffer.changed`
- **ReservoirBars** (BottomLeft) — R/G/B energy bars reusing AttributeBarBuilder; updates on `energyReservoirs.changed`
- **MemorizeButton** (BottomCenter) — enabled when buffer non-empty; calls `MemorizeAction.tryMemorize`, flashes green/red on result
- **SpellMenu** (BottomRight) — three color panels showing affordable spell + energy; tap → `CastAction.tapReservoir`

`wiki/systems/HUD.md` updated with Phase 4 section and file table.

## [2026-05-14] lint | Wiki cleanup + LetterBlock / BlockShoot pages

Full wiki lint per `WIKI.md` § Lint contract. Mechanical pass (grep-driven, in Claude): inventoried `updated:` dates across 33 pages, extracted every `[[wikilink]]` target, diffed against on-disk pages — three dead wikilink targets found (`concepts/CombatFeatureGates`, `systems/Logger`, `systems/BlockShoot`). Semantic pass (delegated to Ollama via `ask_ollama.py`): per-page `src/` path extraction for the eight oldest pages — three path drifts surfaced, two real (`src/server/Spawner/WeaponSpawnerManager.server.luau` removed and replaced by `src/server/Loadout/RespawnPedestalManager.server.luau`; `RoundStarted/RoundEnded.model.json` moved from `Scripts/RoundManager/` to `Events/`) and one false-positive (the `src/shared/...ShotReplication` reference in `LocalScriptPlacement` is intentionally a past-tense case study). Fixes: `Weapon.md` legacy-spawner line rewritten, `ModelJsonInstances.md` Round event paths corrected, `EnergyReservoirs.md` Logger wikilink demoted to plain code-path reference, `GameMode.md` dropped the `(if added)` CombatFeatureGates link. New pages: `systems/LetterBlock.md` (NIM-11 disk skeleton from `606bd5c` — spawn API, color tints, CollectionService tag, status box flagging the pending MCP-side Cube + SurfaceGui + ParticleEmitter children) and `systems/BlockShoot.md` (forward-declared Phase 3 status page so its three existing wikilinks resolve). `index.md` extended with both. Five `updated:` dates bumped to 2026-05-14. No orphans found; folder structure unchanged.

## [2026-05-15] ingest | Dictionary SCOWL 60 upgrade

Replaced the 4.1k hand-curated bootstrap word list with SCOWL size-60 (~79.5k words). Root cause: "tout" rejected during gameplay; gap audit found ~90 missing common words. New architecture: 26 per-letter sub-modules (`src/shared/Dictionary/words/{a..z}.luau`) each returning a packed newline-delimited string, background-preloaded via `task.defer` at game start. `init.luau` rewritten with `ensureLoaded(letter)` for O(1) hashtable lookups; `WordList.luau` deleted. Offline parser `tools/generate_wordlist.py` generates the word files from SCOWL source (gitignored); includes American + British spellings (`color`/`colour`, `organize`/`organise`), offensive word filter. Tests updated: MIN_WORD_COUNT raised to 70k, "tout" and "colour" pinned. Playtest-verified: `[TEST PASS]`, wordCount=79504, `isWord("tout")=true`. `wiki/systems/Dictionary.md` fully rewritten.

## [2026-05-16] ingest | Audio SFX — fizzle wiring + inventory wiki

Added fizzle sound playback to three action-failure paths: LetterBlaster mind-full and buffer-rejected (new `FizzleSound` Tool child + `FIZZLE_SOUND_NAME` config constant), SpellMenuGui cast fizzle (SoundService Sound, placeholder `rbxassetid://0`), GameplayHudGui memorize fizzle (same). Created `wiki/systems/AudioSFX.md`: full inventory of wired/silent events across all systems, two-backend explainer (old Sound vs new AudioPlayer+Wire), placeholder locations, gap priority list, and patterns for adding new sounds. Placeholder SoundIds still need to be filled in for all three fizzle sites (see AudioSFX.md Placeholder Locations section).

## [2026-05-15] ingest | Phase 4.6 — LetterBlaster Tool

Replaced the bare `BlockShootBoot` click handler with a dedicated weapon Tool. Three new files: `src/shared/LetterBlaster/init.luau` (controller: mount/fire/reticle/sound), `src/shared/LetterBlaster/LetterBlasterConfig.luau` (COOLDOWN=0.25s, sound names), `src/client/LetterBlasterBoot.client.luau` (Backpack watcher — Equipped → mount, Unequipped → destroy). `src/client/BlockShootBoot.client.luau` deleted. StarterPack Tool added to Rojo project (`src/StarterPack/LetterBlaster/` with Handle MeshPart + FireSound + HitSound model.json files; `default.project.json` updated with `StarterPack.$path`). Key changes from Phase 3: input moves from `UserInputService.InputBegan` to `Tool.Activated`; 0.25s cooldown gate via `os.clock`; reticle (`ReticleBuilder.build()`) created in a dedicated `LetterBlasterReticle` ScreenGui on equip, destroyed on unequip; `FireSound` plays on every activation, `HitSound` + `showHitmarker()` on confirmed consume. `BlockShootService.server.luau` unchanged. Playtest-verified: Tool clones to Backpack on spawn, equip fires `Equipped` → controller mounts, LetterBlasterReticle ScreenGui appears in PlayerGui. New `wiki/systems/LetterBlaster.md`; `wiki/systems/BlockShoot.md` updated to note the client-handler migration.

## [2026-05-20] ingest | HUD BottomCenter coordinator refactor

`PlayerHud/init.client.luau` (LocalScript) converted to `PlayerHud/init.luau` (ModuleScript) exporting `build()`, `attachAdapters(char)`, `teardownAdapters()`. `GameplayHudGui.client.luau` promoted to single BottomCenter coordinator with a `LAYOUT = { TILES=1, HEALTH=2, ABSORB=3 }` table as the only place to touch for reordering. `HudLayoutManager:register` and `CharacterAdded` wiring moved out of PlayerHud and into GameplayHudGui. Rojo did not auto-convert the LocalScript class on disk change; stale instance removed and ModuleScript created manually via MCP; note added for future class-rename gotcha. `wiki/systems/HUD.md` updated: init.luau path, stale `BufferDisplayGui`/`MemorizeButtonGui` entries removed (consolidated into `GameplayHudGui`), coordinator role documented.

## [2026-05-18] ingest | VFX plan sanity-check corrections + Phase A/D foundation

Implemented all corrections identified in the `sanity-check-this-vfx-clever-wozniak` plan. **Critical fix (R2 two-event flow)**: replaced the broken single-`VfxService` server hook (CastAction only runs client-side) with a client→server→client broadcast pipeline: `CastAction.spellResolved` (client-local BindableEvent, fires frame-perfect local VFX) → `BroadcastSpellVfx` RemoteEvent → `VfxBroadcastService.server.luau` (rate ≤ 4/s, type + target validation) → `SpellVfxEvent:FireAllClients`. New files: `src/shared/Vfx/VfxConfig.luau` (Phase A config stub with COLORS + PERF), `src/shared/Vfx/Remotes/BroadcastSpellVfx.model.json`, `src/shared/Vfx/Remotes/SpellVfxEvent.model.json`, `src/server/Vfx/VfxBroadcastService.server.luau`. **Handle layout fix**: converted `Handle.model.json` → `Handle/init.model.json` + `Handle/Tip.model.json` (folder-with-init pattern per [[concepts/ModelJsonInstances]]; Tip CFrame placeholder at (0,2.877,0) pending Studio capture). **LetterBlock fix**: `onRemoved` now reads cached `state.basePosition` before clearing; stale pivot read after destroy eliminated. **Phase D UI VFX complete**: all four HUD builders updated — `BufferDisplayBuilder` (popTile, setMindFullPulse, playMemorizeOk, playMemorizeFail), `AttributeBarBuilder` (playGainSweep, playDrainRipple, setCapGlow with lastFraction tracking), `ReservoirBarsBuilder` (per-color delta tracking + cap glow routing), `SpellMenuBuilder` (playAffordBounce, playFiredFlash, wasAffordable map). All constants in matching `*Config.luau` files. `wiki/systems/VisualEffects.md` updated with all 5 corrections; Phase B/C/D task list updated to mark done items.

## [2026-05-18] ingest | Unified skill/effect/delivery pipeline (boss + spells)

New `src/shared/Skills/` layer: `SkillTypes.luau` (pure types), `EffectRegistry.luau` (effect handlers: damage/heal/freeze/stubs), `DeliveryRegistry.luau` (delivery handlers: instant/projectile/aoe/world_spawn). `SpellExecutor.cast` is now a thin origin-resolver that delegates to `DeliveryRegistry.deliver`; all effect and delivery logic removed from the executor. `SpellRegistry` spells migrated from `effectSpec` to `skill: SkillSpec` shape (3 colors × up to 4 tiers — Volley red T4 added as projectile proof-of-concept). Boss attacks (`FireballVolley` 3-projectile 15 HP, `GroundSlam` 12-stud AOE 25 HP + knockup) ported from the retired `BossAttacks.luau` into `DeliveryRegistry` handlers; `BossStates.AttackState` now calls `DeliveryRegistry.deliver(skill, ctx)` with an `onComplete` callback that sets `attackComplete = true`. `BossConfig` rewritten as a `BOSS_TYPES` registry with typed `SkillSpec` under `skills`; `Wizard` type added (800 HP, 5-shot freeze projectile). `BossAttacks.luau` and `DummyBoss.server.luau` deleted. 11/11 `SpellExecutor.__tests` pass; boss attack cycle (Idle→Patrol→AttackPrep→Attack→Cooldown) verified in playtest (commit `03b6080`). `wiki/systems/SpellExecutor.md`, `wiki/systems/SpellRegistry.md`, `wiki/systems/Boss.md` updated to reflect new architecture.

## [2026-05-18] ingest | Full boss system landed (replaces BossAdapter)

Twelve files across shared/server/client implement a complete boss lifecycle. **Architecture**: `BossService.server.luau` owns spawn → tick → death → respawn; `BossController` wires `Perception` + `StateMachine` + `BossPhaseManager` per boss instance, reusing shared NPC modules verbatim. **Model**: 3× scaled Patroller R15 rig (1500 HP, BodyScale=3); ShieldPart (Neon blue) and LeftArmCore (Neon orange) welded to HRP as visual scaffold for the future destructible-parts system. **Phases**: data-driven `PhaseSpec` array in `BossConfig.luau`; ships with one entry (always phase 1); add more entries to `PHASES` to activate multi-phase behavior without structural changes. **State machine**: Idle → Patrol → AttackPrep → Attack → Cooldown with `BossStates.luau` passed to `StateMachine.new()`. **Attacks**: `FireballVolley` (3 CanCollide=false projectiles, LinearVelocity + Heartbeat proximity hit-detection, 15 HP) and `GroundSlam` (AOE 12-stud radius, Cylinder shockwave visual, upward ApplyImpulse, 25 HP). **HUD**: `BossHudGui.client.luau` registered to TopCenter; health bar tweens on `BossHealthChanged`, phase label updates on `BossPhaseChanged`, hidden when no boss. **Damage integration**: `applyDamage.process(sourcePlayer=nil)` bypasses PvP gate; SpellExecutor targets boss via workspace name lookup unchanged. Old `BossAdapter/BossService.server.luau` renamed to `.disabled`; `Dev/DummyBoss.server.luau` deleted. New `wiki/systems/Boss.md`; `index.md` updated to reference Boss instead of BossAdapter.

## [2026-05-18] ingest | BossBrain custom rig + per-type rig system

Boss rig is now non-humanoid. `BossTypeSpec` gains `rigName: string?` (template name in ServerStorage.AIWorldData.Rigs) and `hipHeight: number?` (post-scale HipHeight override). `BossSpawner` resolves the template by `rigName` (default: Patroller), skips ShieldPart/LeftArmCore for custom rigs, guards the coloring loop with a `KeepColor` part attribute, and falls back to HRP for the BOSS billboard when no Head part exists. **BossBrain rig** (Studio-only, not on disk): invisible Patroller R15 skeleton (provides Humanoid physics) + 9-stud red sphere body + brain stem + glowing yellow Neon eyes (KeepColor=true). Brain boss config updated: `bodyScale=1` (sphere pre-sized), `rigName="BossBrain"`, `detectionRange=160`, `attackRange=100`. `wiki/systems/Boss.md` and `index.md` updated.

## [2026-05-18] fix | Spell damage now actually hits the boss (client→server relay)

Root cause: `SpellExecutor.cast` ran entirely on the client (LocalScript). `Humanoid.Health` writes from a LocalScript do not replicate to the server for server-owned characters — the boss's real HP never changed. Fix: `SpellMenuGui` now fires `SpellCastServer` RemoteEvent (`ReplicatedStorage.Shared.SpellCast.Remotes.SpellCastServer`) after every successful non-self cast. New `SpellCastService.server.luau` receives it, validates spell color/tier and target Humanoid, then calls `SpellExecutor.cast` server-side where the write actually sticks. Green (self-heal) spells skip the relay since players own their own characters. Verified: Spark applies exactly 75 HP damage (5% × 1500) to boss per cast. `wiki/systems/SpellExecutor.md` updated with client/server boundary section.

## [2026-05-18] fix | Boss smooth facing + continuousFacing toggle

Replaced the instant CFrame snap in `BossStates.faceTaret` with a frame-rate-independent CFrame lerp (180 °/s default, tunable via `FACE_TURN_RATE`). `_faceLastTime` stored on the blackboard via `:: any`; reset to nil on `AttackPrep.onEnter` to avoid a stale-dt jump on re-entry. New `BossTypeSpec.continuousFacing: boolean?` field controls whether smooth rotation runs in Idle, Attack, and Cooldown (Patrol excluded — Humanoid pathfinding owns facing during movement). AttackPrep always faces regardless of the flag. `continuousFacing = true` set on Brain; Wizard defaults off. `wiki/systems/Boss.md` updated: Facing behavior paragraph added to State Machine section; `continuousFacing` row added to Key Tuning table.

## [2026-05-18] ingest | Spell buttons embed mana fill; separate reservoir bars removed

`SpellMenuBuilder` rewritten: each 90×80 button now layers a dim `FillBase` (always visible, the "empty" look) and an animated `FillBar` (solid gradient, anchored to bottom, grows upward as mana accumulates). `UIGradient` Rotation=270 gives solid color at bottom → lighter at top. Tapping a button shows a `"128 / 160"` popup above it for 1.8 s then fades. `playAffordBounce` keeps the scale-bounce; `playFiredFlash` now dims `FillBase.BackgroundTransparency` instead of the old `BackgroundColor3` tween. `ReservoirBarsGui.client.luau` deleted — its role is absorbed. `SpellMenuConfig` gains `FILL_TWEEN`, `FILL_MAX`, `FILL_BASE_TRANSPARENCY`, popup constants; removes `ACTIVE/DISABLED_TRANSPARENCY`, `COST_*`, `FIRED_DIM_COLOR`. `wiki/systems/HUD.md` updated.


## [2026-05-19] ingest | BossHudGui moved to absolute top of screen

Removed BossHudGui from HudLayoutManager's TopCenter region. It now owns its own ScreenGui (IgnoreGuiInset=true, DisplayOrder=15) and positions itself at UDim2(0.5,0,0,8) — flush at the top where the round timer used to sit. Container width changed from 100% of TopCenter region to 0.4× screen to maintain the same visual size.

## [2026-05-19] ingest | Round timer + pre-round countdown disabled via config

Added `ROUND_TIMER_ENABLED` and `ROUND_COUNTDOWN_ENABLED` flags to `GameConfig.luau` (both `false`). `RoundManager` now skips `countdown()` and runs an unbounded active-round loop when the flags are off — rounds end on score limit only. `RoundTimerGui` (previously Studio-only, now on disk at `src/client/UI/`) exits early when `ROUND_TIMER_ENABLED = false`, removing the "0:00" overlay. Flip either flag `true` to restore the corresponding behaviour without any other code changes. Updated `wiki/systems/GameMode.md` and `wiki/systems/HUD.md`.

## [2026-05-19] ingest | Dash/roll mechanic added

New `DashController` + `DashManager.client` add LeftShift dash/roll on top of the default Roblox PlayerModule (works regardless of TPS_CHARACTER_ENABLED). Grounded: roll burst 60 studs/sec Quart/In decel over 0.35 s, 0.55 s cooldown. Airborne: forward dash 60 studs/sec for 0.2 s, once per airtime. Two non-obvious findings: (1) `BodyVelocity.MaxForce` must be `math.huge` in XZ — the default PlayerModule actively decelerates at rest and overwhelms smaller forces. (2) `RelativeTo.Attachment0` with `PlaneVelocity` sent the character upward because the attachment Y axis is world-up; fixed by computing world-space forward from `LookVector` directly. Animation/sound/VFX assets live only in the .rbxl (re-create via MCP after fresh place open). Constants in `GameConfig.DASH`. `wiki/systems/Character.md` updated.

## [2026-05-19] ingest | Geographic proper-names supplement added to Dictionary

Added `tools/wordlists/proper-names.txt` — ~400 curated single-word geographic names (countries, capitals, major cities). `generate_wordlist.py` now merges this supplement after SCOWL filtering via a new `--supplement` flag. Word count increased from 79,504 → 79,896. Multi-word names (New York, Buenos Aires) intentionally excluded — can't be played as a single word. `wiki/systems/Dictionary.md` updated: supplement paragraph in Offline parser section, refreshed word count table, new gap-log entry.

## [2026-05-19] feat | Phase C VFX — Spark and Fireball particle effects (local-player path)

`VfxController.client.luau` created: connects to `CastAction.spellResolved`, resolves cast anchor (`Handle.Tip` Attachment, fallback HRP), clones emitters from `ReplicatedStorage.VfxTemplates`, calls `:Emit(count)`, and cleans up via `Debris:AddItem`. Impact emitters spawn at `target.HumanoidRootPart`. `VfxConfig.EFFECTS` populated with `cast_red_t1` (BurstSmall, 14 particles), `cast_red_t2` (BurstMedium, 30 particles), and `impact_damage` (ImpactBurst, 22 particles). Fixed a pre-existing Luau parse error in `VfxConfig.luau` (inline type annotations on table field assignments are not valid Luau syntax). `Tip.model.json` added to `src/StarterPack/Spelling Staff/Handle/` (CFrame Y=2.877). VfxTemplates (`BurstSmall`, `BurstMedium`, `ImpactBurst`) exist in Studio edit-mode DataModel (Studio-only, not Rojo-tracked). Remote-player path (`SpellVfxEvent` relay) deferred. `wiki/systems/VisualEffects.md` updated: Phase C steps 6–8 marked done/partial, status → `partial`.

## [2026-05-20] ingest | Phase 4.8 UI Architecture Review — Phase 5 gate = GO

New `wiki/design/ui-architecture-review.md` documents the Phase 4.8 audit of `src/client/UI/`, `src/client/PlayerHud/`, `src/shared/Hud/` (39 files, ~6.1k Luau lines). Findings: **1 High** (`SettingsMenuBuilder` reads `Players.LocalPlayer` — tracker NIM-19), **6 Medium** (ReservoirBars dead code, BufferDisplay inline interaction constants, 8 inline LocalScripts vs Builder pattern, WeaponRolodex placement under `src/client/`, region-ID literal vs `HudConstants` inconsistency, stale `LayoutOrder = 2` in SpellMenuGui), **4 Low** (LoadoutDrop second-BottomCenter exception, `_G.PlayerHud` debug registry, duplicate `VALID_WORD_STROKE_NAME` constant, placeholder fizzle-sound TODOs). Single ownership and lifecycle dimensions came back clean — all 11 Builders define `:destroy()` and no double-writes on Frames/LayoutOrder. `wiki/index.md` updated to list the new page.

## [2026-05-20] refactor | Strip PlayerHud indirection — inline health bar into GameplayHudGui

Deleted `src/client/PlayerHud/` (5 files: `init.luau`, `PlayerHudConfig.luau`, `Adapters/HealthAdapter.luau`, `ShieldAdapter.luau`, `StaminaAdapter.luau`). BrainFighter has no shield or stamina, making the multi-bar coordinator pure overhead. Health bar is now built directly in `GameplayHudGui.client.luau` via `AttributeBarBuilder.build({name="Health", ...})` with inline `healthConnections` tracking for respawn teardown. `HUD.md` diagram updated: `PH` subgraph removed, `ABB` node added to Builders, `HUM→GHUD` replaces `HUM→AD→AB` wiring.

## [2026-05-20] refactor | Converge red/blue/green spell FX onto the unified pipeline

Audit found the dispatch layer (`SpellRegistry → SpellExecutor → SkillDelivery → SkillEffects`) was already unified, but `VfxConfig.EFFECTS` was sparsely populated (only `cast_red_t{1,2}` + `impact_damage`/`impact_heal`), `VfxController` played only `onImpact[1]`, the cross-client relay never played cast bursts, and `FreezeVfx` was a parallel module in `src/shared/Skills/`. Changes: (1) filled `EFFECTS` — cast bursts for all 3 colors × 4 tiers and impacts for freeze/shield/knockup/wall/buff via a tier-keyed `castEntry` helper so colors differ only in hue; (2) `VfxController` loops every unique `onImpact` kind so Sanctuary now renders `heal + shield` layered; (3) extracted `Shared/Vfx/spawnEffect.luau` so `SkillDelivery` can attach cosmetics; (4) wire format changed from `impactEffectId: string?` → `impactEffectIds: { string }`, plus `MAX_TIER 3→4` and an `impactEffectIds` array validator in `VfxBroadcastService`; (5) `FreezeVfx` moved to `src/shared/Vfx/StatusVisuals/FreezeVfx.luau`, color pulled from `VfxConfig.COLORS.blue.glow` (#80C0FF — identical to the old hardcoded ICE_COLOR); (6) new `deliveryParams.cosmeticEffectId` hook in `SkillDelivery.{projectile,aoe}`, with `projectile_red_t4` authored as a trail for Volley. `SkillPipeline.md` gained a "VFX Layers" section documenting the three lanes (burst / status / delivery) and the color-via-`VfxConfig` invariant.

## [2026-05-20] ingest | Stasis: rig-agnostic ice + freeze interrupts in-progress casts

Two Stasis bugs fixed together. **Issue 1 — ice too small / boss un-encased.** `FreezeVfx` was iterating a hardcoded R15 limb list (`Head, UpperTorso, …`) — on the BossBrain rig (no `Head`, custom mesh parts) this produced few/zero shards. Replaced with an adaptive scan: every `BasePart` of the character except `HumanoidRootPart` and Accessory descendants, filtered by a 0.5 stud³ volume floor, with `OVERSIZE` bumped 1.5 → 1.7. Playtest: 15 shards on BossBrain (including a 15.3³ chunk welded to `BrainBody`) fully encase the boss; 16 spiky shards on the R15 player. **Issue 2 — freeze didn't stop in-progress volleys.** Boss `FireballVolley` (count=30, staggerSec=0.15) schedules each shot via `task.delay`; under a 5s Stasis the task.delays kept firing and the boss state machine started a new volley while frozen. New module `src/shared/Skills/SkillInterrupt.luau` owns a per-Humanoid cast-token registry (`begin/finish/cancelCastsBy`) plus a `silence/unsilence` window. `SkillDelivery.{projectile, aoe}` register a token and gate each scheduled callback on `token.cancelled`; `SkillEffects.handlers.freeze`, on the fresh-freeze branch only, calls `cancelCastsBy(target)` and `silence(target)`, paired with `unsilence(target)` in the restore closure. In-flight projectiles on `Heartbeat` are deliberately not tracked — they keep flying; only future scheduled work is blocked. Wiki: `SpellExecutor.md` gained a "Freeze interrupts in-progress casts" section; `SkillPipeline.md` lists `SkillInterrupt` as a fourth Module Reference row and adds it to Single-write ownership.

## [2026-05-21] tweak | Mana reservoir (SpellMenu) sized up ~2× for legibility

`SpellMenuConfig` pixel constants doubled: `BUTTON_WIDTH/HEIGHT` 100→200, `BUTTON_GAP` 6→12, `CORNER_RADIUS` 5→10, `LABEL_SIZE` 13→26, `SPELL_SIZE` 12→24, `POPUP_SIZE` 13→26. `HudConstants.REGIONS.BottomRight.Size` widened from `(0, 320, 0, 0)` to `(0, 640, 0, 0)` so the now ~624-px-wide menu doesn't clip on the right. Transparencies, tween durations, and the relative `AFFORD_BOUNCE_SCALE` left untouched. `HudLayoutManager`'s viewport-based UIScale keeps everything responsive at non-1080 viewport heights. Verified in-game: RED/GREEN/BLUE panels with embedded mana fill render at ~2× the previous footprint, still pinned bottom-right.

## [2026-05-22] tweak | CLAUDE.md "Rojo JSON Hard Rules" block — eval +10pts

Added a "Rojo JSON Hard Rules" section to `CLAUDE.md` (after `Pre-Sync Safety Checks`) with explicit DO-NOT rules for the four hard-blockable validator traps and exhaustive allowed-top-level-keys lists for both `.meta.json` and `.model.json`. Re-ran `evals/rojo_schema/` against the patched harness: **47/50 (94%), up from 42/50 (84%) at baseline.** Per-category: filename-fixed went 24/27 → 27/27 (every trap with an explicit filename is now resisted); `meta-with-name`, `invalid-json`, `unknown-keys` all 5/5; `model-missing-classname` still 5/5. The 3 remaining failures (T1b, T1d, P2d) are all open-ended kind-selection cases where the model picks `.model.json` over the conventional `init.meta.json` + sibling-`.model.json`-per-child — house-style ambiguity rather than a single CLAUDE.md rule away from being fixed. This validates the eval-driven CLAUDE.md iteration loop: measure → patch → re-measure.

## [2026-05-22] ingest | Rojo-schema generation eval landed

New eval suite at `evals/rojo_schema/`. 50 generation prompts targeting the five hard-blocked patterns in `tools/validate_rojo_json.py` (children-in-meta, name-in-meta, model-missing-className, invalid-JSON, unknown-keys) plus 25 positive cases. Runs through `claude -p` against the live BrainFighter harness (CLAUDE.md + global memory + skills loaded) by default; `--raw-model` mode bypasses the harness via `claude -p --bare` for diagnosing harness-vs-model regressions. Grader shells out to the existing validator and writes `report.{csv,md}` with per-trap, per-style, per-kind breakdowns. `run.py` parses Claude Code's `--output-format json` `modelUsage` field to record the resolved model name and reported cost in the manifest; a `harness_fingerprint` block hashes the project + global `CLAUDE.md` and every auto-memory file so a future re-run isn't silently compared against a moved harness. **Baseline:** Claude Sonnet 4.6 scored 42/50 (84%) on 2026-05-22 at git `592736c`. Failure pattern: model preferentially picks `.model.json` over `init.meta.json` for folder+children prompts (architecturally wrong for this codebase), and complies with explicit style baits like trailing-commas. One case invented a `$comment`/`$className` schema that doesn't exist in Rojo. The eval is the upstream-of-the-validator measurement — validator catches the bug at commit, eval catches it at generation. `wiki/concepts/RojoJsonValidator.md` now cross-links the eval as its prevention counterpart.

## [2026-06-05] lint | Full wiki + comment + CLAUDE.md drift sweep

Audited all ~46 wiki pages against current `src/` (3 parallel domain auditors) and fixed the drift. **Biggest finding: an unrecorded spell-economy rebalance.** Tier costs moved `{10,30,80,75}` → `{5,10,20,40}` and the per-color cap `160` → `60`; Red T1 was renamed Spark → Firebolt and Red T1/T2 became `projectile` delivery; MemorizeAction now **clears** the buffer on an invalid word (was "preserved"). Reconciled `SpellRegistry.md`, `EnergyReservoirs.md`, `CastAction.md` (rewrote the 9-row verification table from the live `__tests`, documented the previously-undocumented `CastAction.spellResolved` signal), and `MemorizeAction.md`. Fixed stale source comments in `EnergyReservoirs/init.luau` (cap rationale), `CastAction/init.luau` ("cost 10"→5), `BlockShoot/init.luau` (boot-script ref), and `SpellMenuGui.client.luau` ("BossAdapter boss"→Boss-system).

Other reconciliations: `LetterBlaster.md` rewritten (it described a fictional reticle/boot/Tool — reality is a laser-blast controller on the **Spelling Staff** Tool with a FizzleSound); `VisualEffects.md` gained an implementation-status banner (core shipped as `VfxController`+`spawnEffect`+`VfxBroadcastService`; `UiVfxController`/`Vfx/init.luau`/`Templates/` are fictional; payload is `impactEffectIds` plural; `MAX_TIER=4`; PERF guardrails unbuilt); `SpellExecutor.md` + `SkillPipeline.md` added the real `knockup` handler; `BlockShoot.md` flow stopped narrating the deleted `BlockShootBoot`; `BossAdapter.md` got a SUPERSEDED-by-Boss banner; `HUD.md` added the mobile DashButton (diagram + files + widget table, 11/11→12/12 builders); `Loadout.md` marked `RespawnZoneService` shipped; `BuilderConfigLayout.md` dropped the deleted `PlayerHud/Adapters` example. `index.md` gained the orphaned `WordBuffer` + `SpellRegistry` entries, fixed the cap-160 line, and de-"planning"-ed VisualEffects. `CLAUDE.md` "Project Structure" tree rewritten to include the Brain Fighter gameplay chain (was template-era only).

**Flagged, not fixed (out of doc/comment scope):** `src/shared/EnergyReservoirs/__tests.luau:186–203` still asserts against the old cap (`==160`, `==130`) and will fail at cap 60 — needs the test author's intended values.

## [2026-06-05] ingest | Phase 4.8 UI review re-audited + cleanup landed

Re-ran the Phase 4.8 UI architecture audit (the 2026-05-20 version was stale after the PlayerHud removal, mobile DASH column, VFX convergence, and Phase 4.7 reorder). Three parallel read-only sweeps over the 6 review dimensions; destructive item + contested Highs hand-verified. Result: GO stands; F-5/F-7 already resolved; corrected two agent over-flags (HudLayoutManager's `LocalPlayer` is the sanctioned ScreenGui-parent, not a violation; tween `Completed` "leaks" downgraded to Low). Then executed the recommended cleanup: **R-1** decoupled `SettingsMenuBuilder` from `Players.LocalPlayer` (caller parents `handle.gui`; closes NIM-19), **R-2** deleted dead `ReservoirBars` Builder+Config, **R-3** moved BufferDisplay interaction constants into `BufferDisplayConfig` (+ killed the `VALID_WORD_STROKE_NAME` dup), **R-4** moved the BottomRight column geometry (−260 margin, 36 gap) from a post-registration `DashButtonGui` mutation into `HudConstants.REGIONS.BottomRight`. Verified in a boot playtest (no console errors; runtime assertions on SettingsMenuGui presence, BottomRight Position/Padding, BufferDisplay load, ReservoirBars absence). Remaining open: R-6/R-7 (Medium magic-number extraction in SpellMenu/BuffTray), R-5/R-8/R-9 (Low). See design/ui-architecture-review.

## [2026-06-05] ingest | Whole-repo architecture & tech-debt audit

New [[design/system-audit-2026-06]] — full-repo audit (template-era + active gameplay, architecture lens) via 3 parallel domain auditors; deletion-recommending + High claims hand-verified. **Headline: active Brain Fighter code is healthy; ~half the repo is dormant TPS-template code** behind GameConfig flags (firearm stack, Camera/Locomotion controllers, FFA/TDM + TeamService, Loadout machine — all VESTIGIAL in the Spelling-Staff build). Tier 1 liabilities: (H) per-Humanoid state leak in `SkillEffects._freezeState` + `SkillInterrupt._active/_silenced` (no despawn cleanup); (H) BossAdapter half-retired (shared module still synced + in Phase3 tests while `server/Boss/` is the real system); (M) split-brain damage path (SkillEffects writes Health directly, bypassing applyDamage modifiers/hit-zones/PlayerDamaged); (M) server trust gaps on ConsumeBlock/SpellCast. Tier 2 quick wins: doc-as-code `CameraWeaponIntegrationGuide.luau`, duplicate Spelling Staff script, missing/malformed `--!strict` pragmas. Tier 3: color/`Color` type dup ×4, magic numbers in Skills/SpellRegistry-T4/Vfx, Skills layer untested. Strategic call flagged: **commit to template or cut it** (currently in limbo). No code changed — assessment only. Forward trap noted: re-enabling `TPS_CHARACTER_ENABLED` makes LocomotionController WalkSpeed fight SkillEffects freeze.

## [2026-07-14] fix | Client-side health-regen suppression + StarterCharacterScripts Rojo placement bug

New `src/StarterCharacterScripts/Health.client.luau` — a no-op LocalScript that occupies the name "Health" so Roblox never auto-inserts its own default health-regen script into characters (health is server-authoritative via `HealthService`, which has no regen loop). Initial `default.project.json` wiring placed `StarterCharacterScripts` as a **root-level sibling of `StarterPlayer`**, which silently failed to sync — `StarterCharacterScripts` is not a root DataModel service, it only exists nested at `StarterPlayer.StarterCharacterScripts`. No error, no red-delete warning; the path was simply never created, and a live playtest check caught it (character's `Health` object was still Roblox's own default `Script`, not our `LocalScript`). Fixed by nesting the block inside `"StarterPlayer"`. A stale Rojo-plugin connection (left over from a Studio restart) also required a manual Disconnect/Connect before the corrected tree actually synced — plain re-reads of the Rojo server's `/api/read` endpoint confirmed the source-of-truth tree was correct throughout, isolating the problem to the Studio-side connection rather than the JSON. Re-verified via playtest: character spawns with the `LocalScript` override in place, damaged health held flat (no regen) over an 7s wait, clean console. `wiki/systems/Health.md` gained a "Client-side regen suppression" section; `wiki/concepts/RojoJsonValidator.md` notes the new trap class (root-vs-nested service placement) as an open gap the validator doesn't yet cover.

Also fixed this session, environment-only (not app code): the local Roblox Studio MCP launcher (`%LOCALAPPDATA%\Roblox\mcp.bat`) had two stale hardcoded paths (a dead pinned version folder, and a stale `HKCU\Software\Roblox\RobloxStudio\ContentFolder` registry value) left over from a Studio auto-update, plus a genuine `if/else` syntax bug in the script's own fallback branch. Project's local (gitignored) `.mcp.json` now resolves `StudioMCP.exe` dynamically via a PowerShell one-liner instead of routing through `mcp.bat`, so future Studio updates don't re-break the connection.

## [2026-07-15] backfill | Ingest entries for three un-logged commits (Jun 11–22)

Backfilling `log.md` for three commits that shipped without an ingest entry. Dated today (append-only); the commits themselves are `f900e14` (Jun 11), `70aabb0` and `6610291` (Jun 22).

**`f900e14` — fix(SpellRegistry): strip alignment padding and fix Luau strict type errors.** `src/shared/SpellRegistry/init.luau` (116/116, pure formatting + typing). Removed column-alignment whitespace throughout, and added `:: { Spec }` casts on each color's spell array so Luau checks elements against the declared `Spec` type instead of inferring the array type from the first entry's exact `deliveryParams` shape (which made later entries with differently-shaped params fail strict-mode). No behavior change — roster values, tiers, and skills untouched.

**`70aabb0` — feat(dev): add semicolon hotkey to toggle boss phase label.** The boss phase label is hidden by default in normal gameplay; pressing `;` during a playtest reveals/hides it. Wired in `src/client/UI/BossHudGui.client.luau` (+13) with the keybind dispatched from `src/client/DevDebug.client.luau`; documented in `wiki/concepts/DevDebugHotkeys.md`. A dev-only affordance alongside the existing `[ ] \ 1–4 M` DevDebug hotkeys — not shipped to players.

**`6610291` — chore: cut dormant TPS-template code (~95 files, −9542 lines).** Brain Fighter is a spelling-combat game; the inherited shooter template had been gated off behind `GameConfig` flags since Phase 1 and was confirmed not returning (see [[design/system-audit-2026-06]]'s "commit to template or cut it" call). **Deleted:** the firearm stack (FirearmController, WeaponController, Ammo, CameraRecoiler, Blaster server scripts, ray-cast utilities), AimAssistController, all weapon templates (Pistol/Rifle/Sword/LaserPistol + the redundant Spelling Staff template copy), WeaponStateMachine, WeaponAnimation/Gui/TouchInput controllers, the Loadout/pedestal machine (LoadoutService, RespawnPedestalManager, RespawnZoneService), FFA + TDM game modes, TeamService, Camera + Locomotion controllers, WeaponRolodex (Builder+Config+client), player-melee swing (MeleeSwingController/Service, DevAutoEquipSword, PickupStacker), BossAdapter (shared module + `.disabled` server bootstrap), `CameraWeaponIntegrationGuide` doc-as-code, and every associated test (Multiplayer firearm/reload/rolodex/pickup suites, Phase3 `bossadapter_*` suites). **Kept (load-bearing):** `MeleeHitDetector` + `MeleeConstants` (NPC attacks still use them), `laserBeamEffect` (LetterBlaster + NPC ranged), the NPC + StateMachine stack, Health, DashController, `NoOpMode` + `GameModeService`, and Core. **Wiring fixes so the trimmed tree still boots:** `CharacterSystemsLoader` simplified to CoreGui config only; `GameModeService` TeamService require removed; `GameMode/Modes/init` stripped to NoOp-only; `Patroller.weaponTemplateName = nil`; `laserBeamEffect` inlined its one former Constants literal; `phase3_invariants` dropped its BossAdapter check. This resolves the Tier-1 BossAdapter-retirement liability and roughly halves the repo. Wiki reconciled in the same pass (this session): removal banners on the now-deleted system pages ([[systems/Weapon]], [[systems/Character]], [[systems/Loadout]], [[systems/BossAdapter]]), NoOp-only note on [[systems/GameMode]], WeaponRolodex dropped from [[systems/HUD]], and [[index]] entries updated.

## [2026-07-15] ingest | Phase 5 split into 5.1/5.2/5.3 sub-phases

Project catch-up session after ~3 weeks away. Re-verified the [[design/system-audit-2026-06]] Tier 1 items against current `src/`: the Skills Humanoid state leak (no `Died`/`Destroying` cleanup in `SkillEffects`/`SkillInterrupt`), the silent `ok=true` shield/wall/buff stubs (mana drained, no refund), and the `rbxassetid://0` placeholder sounds are all still live; BossAdapter retirement and the template keep-or-cut call were resolved by commit `6610291`. [[design/build-plan]] Phase 5 rewritten as three sequenced sub-phases: **5.1 correctness sprint** (leak fix, stub refund, damage-path unification, SkillInterrupt tests), **5.2 content completion** (implement shield/wall/buff, real SFX, green-cast VFX + PERF guardrails), **5.3 polish & tutorial** (tuning, UI review R-5..R-9, Tier 3 debt opportunistically, Tutorial sequence). Server trust hardening on `ConsumeBlock`/`SpellCastServer` explicitly deferred until a public/multiplayer release approaches. Plan-only session — no code changed.

## [2026-07-27] ingest | Dictionary playtest-gap workflow + supplement plumbing

Standing thread for adding words found missing during playtesting. First gap: **`zen`** — same root cause class as the 2026-05-19 `cairo` gap (SCOWL files proper nouns capitalized and the generator only reads the `english`/`american`/`british`/`british_z` locale families), but the non-geographic slice, which `proper-names.txt` doesn't cover. `zenith`/`zeniths` were present; bare `zen` was not.

Rather than extend the geographic list with unrelated words, added a second supplement `tools/wordlists/playtest-additions.txt` and generalized `generate_wordlist.py`'s `--supplement` to `nargs="+"` with a module-level `SUPPLEMENT_PATHS` default listing both files. Hand-editing `words/*.luau` is the trap here — it works until the next regen, then silently reverts; the supplement is the durable path.

Two pre-existing defects found and fixed while documenting:

- **`.gitignore`** — `tools/wordlists/*` is ignored with a single `!` exception for `proper-names.txt`, so the new supplement was untracked and would have been lost on the next clone (regenerating a dictionary quietly missing every playtest addition). Added a matching exception; noted the requirement in [[systems/Dictionary]] so future supplements don't repeat it.
- **[[systems/Dictionary]] per-letter word-count table** — every letter row was overcounted by exactly 1 (rows summed to 79,922 against the page's own stated total of 79,896), from counting `.luau` file lines rather than words. Table rewritten from the generator's stderr report and now sums to the stated total exactly.

Verified regeneration is deterministic: same SCOWL + same supplements + same `--size` reproduces the committed files byte-for-byte, so a post-regen `git diff` should show exactly one added line per new word. Total 79,896 → 79,897. Dictionary page gained an "Adding a missing word" runbook (grep-confirm → append → regen → diff-verify) for manual use without an agent, plus a gap-log row.

## [2026-07-27] ingest | Wildcard letter blocks (gold ★, stands in for any letter)

New gameplay feature: a fourth kind of letter block that substitutes for any letter, so `D★G` is a valid buffer resolving to DOG. New system page [[systems/Wildcard]] holds the full contract; this entry records the decisions and the one non-obvious implementation trap.

**Design calls** (all chosen deliberately over a cheaper alternative): energy equals the letter the star *resolves to*, picking the **highest-scoring** match; **no cap** on wildcards per word; **gold** rather than one of the three reservoir colors; wild energy **split evenly across all three** reservoirs; **~4%** spawn rate (`WILDCARD_FREQUENCY = 4` against the 98-tile Scrabble bag) rather than Scrabble's own ~2%, since blocks recycle continuously.

The uncapped-wildcards call is what drove the architecture. Letter expansion (26^k dictionary probes) dies past k≈2 — `***` alone is 17,576 and a full 12-slot buffer is astronomical. Instead [[systems/Dictionary]] now indexes each per-letter module by word length at load (`byLength[letter][len]`, ~1 MB of extra string references) and matches a compiled Lua pattern against only the candidates that could fit: one bucket for a concrete first letter, all 26 for a leading star. Measured worst cases — HUD `isSpellable` 0.77 ms (and it early-exits on any match), scored `resolve` 6.9 ms once per Memorize press. Input is validated to `[a-z*]` **before** the pattern is built, so a literal `.` can't be injected to match everything (pinned in `Dictionary/__tests.luau`).

`Dictionary` gained `resolve(s, scoreFn?)` and `isSpellable(s)`; `isWord` deliberately stays wildcard-blind. [[systems/MemorizeAction]] now resolves the pattern, then **stamps the resolved letter onto each tile while leaving `color = "wild"` alone** — that split is the hinge of the whole feature, letting a star score as a real letter *and* still spread three ways. `Result` gained `pattern` alongside `word`.

**The trap worth remembering:** in `EnergyEconomy.splitByColor`, computing `wildSum / 3` up front and adding it to each color's share introduces a repeating binary fraction whose rounding straddles an integer boundary — `(1 + 1/3) × 1.5` lands a hair under 2 and floors to 1. Fixed by scaling into thirds *before* dividing: `floor((ownSum × 3 + wildSum) × multiplier / 3)`. The `FL*ME` case in `EnergyEconomy/__tests.luau` exists solely to catch that regression. All three pinned pre-wildcard splits (FLAME, FROZEN, ROCK) verified byte-identical after the change, and the `Σ split == computeWordEnergy` invariant is preserved.

The wildcard char lives in a new dependency-free `src/shared/Wildcard/init.luau` rather than in `LetterBlocks` or `GameConfig`, so the pure-Luau modules (`Dictionary`, `EnergyEconomy`, `WordBuffer`) and the HUD builders can all require it without pulling in Roblox-instance code. `CHAR = "*"` is what's stored in attributes, buffers, logs and patterns; `GLYPH = "★"` is presentation-only and never round-trips back into logic, with `toDisplay()` the single one-way door both the block face and the HUD tile call.

Playtest-verified: gold block with a white ★ on all six faces (GothamBold carries the glyph — `TextBounds` 68×100, not a missing-glyph box), HUD tile ★ on `RGB(225,180,60)`, `FL*ME` → FLAME splitting `{red=12, green=2, blue=1}`, `XQ*ZJ` fizzling like any invalid word. Dictionary / EnergyEconomy / WordBuffer suites all pass.

Two accepted consequences, both documented on the system page rather than silently absorbed: an all-wildcard buffer pays out the best word of its length (`★★★` → KHZ, 19 energy; twelve stars → SQUEEZEBOXES, 117), which the 4% spawn rate makes impractical to exploit; and a lone `★` is **not** spellable, because SCOWL-60 carries no single-letter entries, not even "a" or "i".

## [2026-07-27] ingest | Release bar decided: public soft launch (Phase 5.4)

Release-readiness discussion set the target at a public soft launch, not a friends-only playtest. New Phase 5.4 in [[design/build-plan]] defines the gate: all of 5.1-5.3 player-facing work, plus server trust hardening (un-deferred from the 2026-07-15 deferral) and game page assets (new scope). UI R-5..R-9 and Tier 3 debt stay out of the bar. Sequencing: 5.1 correctness sprint first, then an unlisted friends checkpoint to feed tuning and the shield/wall/buff design pass, then 5.2 + hardening in parallel, then tutorial/tuning, then listing. Milestone framing: a cold player completes the full loop unaided with no placeholder audio and no client-trusted remotes.

## [2026-07-27] ingest | Persistence & progression strategy decided (Phase 5.5)

Dedicated design session (spun off from the release-readiness discussion) settled the post-launch persistence plan; new canonical page [[design/persistence-progression]]. Decisions: mastery-first progression (no session-to-session content gating — spell/tier meta unlocks rejected); first persistence wave = settings + word stats/personal bests + a reserved cosmetics schema (content later, mastery-milestone-earned only, no Robux); architecture = ProfileStore session-locking wrapped in a single server-side PlayerData module with schema versioning. Added as Phase 5.5 in [[design/build-plan]], first post-launch phase. One amendment to the 5.4 soft-launch bar: AnalyticsService onboarding funnel + custom loop-health events pulled INTO the release gate, since the soft launch exists to observe retention. Leaderboards, streaks, and cosmetics content recorded as explicit follow-ons.

## [2026-07-27] ingest | Phase 5.1 correctness sprint complete

All four 5.1 items landed and playtest-verified (Skills suite 4/4). Leak fix: `SkillEffects._freezeState` and `SkillInterrupt._active`/`_silenced` now purge via one-shot `Died` + `HealthChanged<=0` + `Destroying` hooks (HealthChanged backs up Died — the Dead state transition never fires on partial/synthetic rigs, verified empirically; the place runs deferred signals, so observers must poll). Stub spells refund: `shield`/`wall`/`buff` effect stubs and the `world_spawn` delivery stub return `ok=false, reason="unimplemented"`; Sanctuary is heal-only until 5.2 (its stub shield entry would have made a full heal free via the refund). Damage-path split documented as out-of-scope for spells until 5.4 moves casting server-side ([[systems/SkillPipeline]] § Damage paths). New tests: `Skills/__tests.luau` smoke suite + `Tests/Suites/Skills/` autorunner suite; two stale SpellExecutor tests modernized (Frost Nip 3s from registry, Fireball as a real two-rig projectile test). Pages touched: [[systems/SkillPipeline]], [[design/build-plan]].

## [2026-08-03] ingest | Fireball near-miss fix — projectile detonation model

Bug report: "sometimes the fireball spell doesn't cause damage." Root cause was that `SkillDelivery.handlers.projectile` had exactly one way to deal damage — an HRP-centred 3-stud proximity shell sampled once per Heartbeat at the projectile's current position. Fireball's 7-stud `impactRadius` splash was gated *behind* that shell, so a shot that passed a few studs wide of an enemy dealt nothing at all despite the blast radius covering them. Projectiles fly straight (`trackTarget` only re-resolves the aim point at launch), so a target strafing during the ~1 s flight missed routinely.

The projectile now has four detonation causes, all routed through one `detonate()` closure: `expiry`, `impact` (swept ray over the frame's step), `proximity` (the original shell), and `fuze`. Full table on [[systems/SkillPipeline]] § Projectile detonation model.

**The `fuze` is what actually fixes the reported bug** — detonate at closest approach to `ctx.target` while inside `impactRadius`. Worth recording why the obvious-looking fixes don't do it on their own: detonate-on-expiry sounds sufficient but isn't, because a Fireball (55 studs/s × 2.0 s = 110 studs) outruns a target at ~30 studs by another ~80 before the timer fires — it expires nowhere near anyone. Detonate-on-wall only helps when there happens to be geometry behind the target. Closest-approach fuzing is the only one that covers open ground. It is restricted to `ctx.target` rather than all hittables so a bystander near the muzzle can't detonate the shot as it leaves the staff.

The swept ray is a secondary win: it closes the tunnelling gap (at 55 studs/s any frame over ~54 ms steps clean over a 3-stud shell) and lets a limb clip count as a hit, which the HRP-centre-only shell misses on tall or wide rigs. `RespectCanCollide = true` keeps shockwaves and decorative parts from eating shots; caster and projectile are excluded from the ray.

**Accepted behaviour change**: cover now blocks projectiles, boss FireballVolleys included (both boss volleys run `impactRadius = 0`, so for them a wall hit deals nothing and just stops the Part). This is a gameplay change, not just a bug fix — flagged rather than absorbed silently.

Playtest-verified on synthetic rigs: 5-stud miss → 20 damage (impossible via the 3-stud shell, so the fuze is provably the trigger), 10-stud miss → 0, rig 3 studs behind a wall → 20 via splash, rig 29 studs behind → 0. One test-harness gotcha found along the way: `HealthService` clones any `Damageable`-tagged rig into a respawn template, and that clone sits on the aim line — the first run's `struck=2 cause=proximity` was the clone, not the fuze. Purge duplicates before asserting.

Not addressed (still open): the client executes the full spell locally and the server re-executes it from its own copy of caster/target positions, so under latency the two shots diverge; and `SpellCastService` silently drops a cast whose target died in flight, after the client already spent the mana. Both belong to Phase 5.4's server-trust hardening.

## [2026-08-03] ingest | Phase 5.2 — shield / wall / buff design pass + implementation

The last three `unimplemented` stubs from Phase 5.1 resolved into **two real effects and one deletion**. The headline finding from the design pass is that the stub names were misleading about what the roster actually needed:

- **`wall` had no consumer at all.** Stone Wall is a `world_spawn` *delivery* with an empty `onImpact` — the Part is the effect. The `wall` effect handler was a decoy; deleted.
- **`buff` had no consumer either** — until Stasis. The registry had been declaring `freeze.damageAmpMultiplier = 2.0` while the freeze handler silently ignored it, so the roster's advertised "2× damage amp" did nothing. Stasis is now a composed `{ freeze, buff }` and `buff` is a real timed-modifier handler.
- **`shield` was 15 lines away the whole time.** `DamageModifierRegistry.shieldModifier` in shared/Health already read and drained a `_shield` character attribute inside `applyDamage.process` — the exact path boss attacks take. The effect handler just grants the pool.

Ownership therefore splits deliberately: **Skills grants the pool, Health drains it**, nothing else writes the attribute. That's the one sanctioned cross-system split, and the new shield-absorb test exists specifically to catch the two ends drifting apart — if they stop agreeing on where the pool lives, the shield silently stops working and nothing else notices.

Design calls taken with the user: absorb pool of 40 (≈ two boss hits) with **no expiry** — it lasts until damage eats it or the holder dies; Stone Wall blocks *everything including the caster*; Sanctuary restored to full heal + shield. The indefinite shield is why `SkillBuffs` installs the same Died/HealthChanged/Destroying purge hooks 5.1 built for freeze — with no timer, death cleanup is the only thing between the pool and an indefinite leak.

**A latent bug surfaced on the way**: self-vs-enemy targeting was inferred from spell *colour* ("green means self"), which broke the moment a self-buff shipped outside green — blue Shield demanded an enemy in range and passed *that enemy* as the target, so a naive shield would have shielded the boss. Replaced with an explicit `SpellRegistry.selfTarget` flag behind a single `needsEnemyTarget(spec)` predicate; `CastAction.resolveTapSpec` lets the HUD see which spell a tap will fire before committing. The relay now carries target-less casts, which self-buffs need (a client-set attribute never replicates upward) and Stone Wall needs (a client-spawned Part can't block the server-owned boss, so `world_spawn` is server-only).

Playtest-caught: the wall's ground probe stopped on `SpawnZoneBox`, a non-collidable trigger volume, leaving the wall hovering ~9 studs up with a gap the boss walks under. `RespectCanCollide = true` on the probe fixed it — the same flag the projectile work landed for the same class of reason on the same day.

Verified: Skills suite 11/11, SpellExecutor 11/11, CastAction + `cast_refund_on_failure` pass. Shield absorbs 25 with zero HP loss, then bleeds 10 through on the second 25. `cast_refund_on_failure` replaces `stub_cast_refunds`, which drove the refund guarantee through a stub that no longer exists; it now drives the same drain → refuse → refund path through a genuine rejection.

**Still open in 5.2**: real SFX assets and the VFX gaps. **Deferred to 5.3**: the placement reticle (Stone Wall currently drops 12 studs ahead of the caster's facing) and a shield HUD — `BuffTray` already boots as an empty tray "awaiting adapter wiring", and this is its adapter.

## [2026-08-03] ingest | Spell polish — audio path, green cast VFX, tiered impacts

Picked up the "still open in 5.2" line above: real SFX and the VFX gaps.

**Spells were silent because nothing played the sound.** `VfxConfig` has
carried a `SoundSpec` on every cast/impact entry since Phase C, but
`spawnEffect` only ever consumed `emitters` — `sound`, `light` and `beam`
were declared in `EffectSpec` and never read. So the placeholder
`rbxassetid://0` ids weren't the whole problem; even correct ids would have
played nothing. `sound` is now implemented (`light`/`beam` still aren't).
Two details worth keeping: the `if not effectSpec.emitters then return end`
guard sat *above* where audio belongs, so particle-less effects would have
stayed silent regardless; and the Sound is parented to the anchor rather
than the emitter attachment, which Debris destroys at `totalDurationSec` —
routinely shorter than the sound it would have cut off.

**Green spells had no cast VFX at all.** `EFFECTS` defined `cast_red_t1..t4`
and `cast_blue_t1..t3` but no green entries, so `resolveCastId("green", N)`
returned an id with no match and `VfxController` silently skipped the burst.
Mend, Stone Wall and Sanctuary cast with no muzzle effect and no sound since
the day green shipped — a miss that reads as "no feedback", not as an error,
which is why it survived this long. All 10 spells now resolve.

**`resolveImpactId` takes an optional tier.** A tiered `impact_<kind>_t<N>`
entry wins when authored, else the shared per-kind entry is used — opt-in,
so most kinds keep one entry. Inferno (T3, 50% of max HP, the biggest single
hit a player has) was landing the same 22-particle pop as a T1 Firebolt; it
now gets `impact_damage_t3`, a two-layer upward eruption with the explosion
SFX. Fireball points at `impact_damage_t2` through the registry instead,
because projectile spells fire their own impact burst from `SkillDelivery`
at the real hit position rather than through the client resolver.

**Two bugs found while verifying, both fixed.** The `Failed to load sound
rbxassetid://0` pair at every startup traced to `fizzleSound` in
`SpellMenuGui` and `GameplayHudGui`; both now use `VfxConfig.SFX.fizzle`
(the cast swoosh, pitched to 0.55 — a deflated cast is the clearest "that
didn't happen"). Separately, `SpellMenuBuilder` and `AttributeBarBuilder`
compared against `Enum.TweenStatus.Cancelled` in `Tween.Completed` handlers.
`Completed` passes `Enum.PlaybackState`; `TweenStatus` is the legacy
`:TweenSize` enum and spells its member `Canceled`, one L. Indexing the
missing member threw *inside* the handler, so the tween back to the resting
state never ran and the spell panel stayed stuck at its bounced/dimmed
scale. Startup errors went 3 → 0.

**All SFX ids are interim placeholders**, each verified to load
(`PreloadAsync`, `IsLoaded` true, `TimeLength > 0`) but none purpose-made:
the universe owns only the LaserTag template's gun sounds, and Creator Store
audio search returns ripped music and meme clips. They live in one public
`VfxConfig.SFX` table so a real pack is a one-line swap per entry. Sourcing
that pack is now the top gap on [[systems/AudioSFX]].

**Not verified end-to-end**: a real in-game cast producing burst + sound.
`execute_luau` gets its own module instances (a third `[SpellRegistry]
Loaded` appears when it requires one), so driving `CastAction` from it fires
a different bindable than `VfxController` listens on; and the DevDebug
mana-fill keys 1–4 are permanently bound to CoreGui, which VirtualInput
refuses to send. Verified instead by resolving cast + impact ids for all 10
spells against the live config, and by calling `spawnEffect` on real entries
and confirming playing `Sound` instances with the right volume and per-play
pitch jitter. Pages touched: [[systems/AudioSFX]], [[systems/VisualEffects]].

## [2026-08-03] ingest | Shield spell gets a persistent bubble visual

New `Vfx/StatusVisuals/ShieldVfx` — a ForceField-material ball welded to the
holder's HumanoidRootPart, matching the spawn-protection ForceField the game
already grants on respawn, tinted from `VfxConfig.COLORS.blue.glow` so it
agrees with the existing `impact_shield` shimmer. Opacity tracks the remaining
pool against its own high-water mark (the absorb pool has no declared maximum
— Sanctuary layers on Shield), with a short opaque flare on each absorb.
Driven by a new `client/Vfx/ShieldVfxController` watching the `_shield`
character attribute rather than by `SkillEffects.handlers.shield`: the grant
and the drain live in different systems (Skills vs Health), so a start-on-cast
hook would have had no matching stop-on-absorb hook. Side benefit — the
attribute already replicates, so the bubble reaches every client with no
`BroadcastSpellVfx` round trip. Not yet playtest-verified: the playtest lock
was held by another session. Pages touched: [[systems/SkillPipeline]],
[[systems/VisualEffects]].

## [2026-08-03] ingest | DevFillMana attribute — closing the cast-path verification gap

The spell-polish entry above shipped with one link unverified: a real
in-game cast producing burst + sound. Two walls blocked it. Injected
`execute_luau` code gets its own module instances, so driving `CastAction`
from it fires a bindable `VfxController` isn't listening on (a third
`[SpellRegistry] Loaded` in the log is the tell). And DevDebug's 1-4
mana-fill keys are permanently bound to CoreGui hotbar actions — Studio's
VirtualInput refuses to send them, and still refuses after the Backpack
CoreGui is disabled.

Tried the zero-code route first — shoot letter blocks for real energy, by
moving blocks onto the camera's look vector and clicking screen centre. It
doesn't hold: the camera drifts between tool calls (once by ~100 studs), so
the stack walks off the ray, and `BlockSpawner` respawns blocks underneath
you mid-run. Abandoned.

`DevDebug` now also accepts `workspace:SetAttribute("DevFillMana", 1-4)`,
same effect as the keys. Attributes are DataModel state rather than per-VM
Luau state, so they cross *both* boundaries at once. Same pattern the test
autorunner already uses with `RunTests`, but **self-clearing** — `RunTests`
has to be nil'd by hand and silently re-fires on the next playtest if you
forget, which is a trap worth not reproducing.

With that, the full path verified by clicking the actual HUD panel (mouse
targeted by `instance_path`, so it doesn't care where the camera is
pointing): `[VfxController] cast vfx: cast_green_t2 @ Tip` and
`impact vfx: impact_heal @ HumanoidRootPart`, each cast creating 2 Sounds
and 2 ParticleEmitters, with ids/volumes matching the authored specs
(`4612374036 vol=0.75` heal chime, `131133470069125 speed=0.572` wall thud).
Green casts, the sound path, and the impact resolver are all confirmed live.

One diagnostic gotcha: a cast can look like it produced nothing when it
didn't. `log:infoThrottled("cast_vfx", 2, ...)` suppresses the line for 2 s,
so a second cast inside that window logs nothing while still playing fully —
and the effects self-destruct fast (a 0.24 s sound is gone before a 0.9 s
sample). Count instances from a `DescendantAdded` observer armed *before*
the cast; don't infer absence from a poll after it.

## [2026-08-03] ingest | Phase 5.4 server trust hardening — both gameplay remotes

`ConsumeBlock` and `SpellCastServer` were the two client→server gameplay
remotes and both accepted whatever arrived. `ConsumeBlock` destroyed any Model
the client named at whatever rate it asked, so one loop could clear the arena
of every other player's blocks. `SpellCastServer` took the client's word on
spell, target and affordability alike.

Both now validate cheapest-check-first and drop invalidly — log and return,
never throw, so a malformed payload can't take the handler down for everyone
else. `ConsumeBlock`: rate → `validateInstance` → in-workspace → LetterBlock
tag → range. `SpellCastServer`: rate → registry spec → living caster → target
shape and range, with target *liveness* dropped silently because a target
dying mid-flight is ordinary play. The in-workspace check pays for itself
twice — it rejects the ReplicatedStorage template and makes a double-consume
race a no-op for free, since the first `Destroy` unparents the block.

Thresholds are derived rather than picked, so tuning stays in step: consume
range is `MAX_RAYCAST_DISTANCE` plus a camera-behind allowance (the client
raycasts from the camera, the server can only measure from the character), and
the sustained fire rate is exactly `1 / LetterBlasterConfig.COOLDOWN`. The
limiter is a token bucket, not a flat interval — jitter routinely bunches two
legitimately-spaced fires into one frame, and a flat interval would reject
real play. New shared `server/Utility/RateLimiter`.

Two bugs surfaced on the way. `SpellRegistry.getSpell` accepts any tier in
1–4 but only red defines a T4, so `green/4` returned nil and the old handler
errored indexing it — `resolveSpec` nil-checks the lookup instead of trusting
the tier range. And `Logger:warnThrottled`'s second argument is a **call
count**, not seconds (`count % interval == 0`) — passing 10 meant the first
nine rejections logged nothing at all, so a single exploit probe was silent.
Rejection logging now runs on a capacity-1 `RateLimiter` per (player, reason):
first hit always reported, then one per window. Worth knowing repo-wide — the
spell-VFX entry above reads the same argument as seconds.

**Not delivered: server-side affordability.** `EnergyReservoirs` is
instantiated in exactly one place, `client/PlayerSession`, and nothing under
`src/server/` touches the energy, buffer or memorize chain — there is no
server-side number to price a cast against. Closing it means either an
energy-ceiling ledger off the blocks the server already sees, or a
server-authoritative economy; the trade-off is written up rather than decided.
The cast rate limit is a flood guard standing in for the price check, floored
at one block per cast so it can never reject real play.

Verified by the new `Hardening` suite (3/3) plus a live playtest: 5/5 blocks
consumed at the weapon's real cadence, targeted Firebolt and Frost Nip landing
on the boss, self-buff and placement casts taking the target-less path from
5f42ab6 — and exactly 7 rejection logs across the session, all from deliberate
probes, none from legitimate play. Pages touched: [[systems/BlockShoot]],
[[systems/SpellCastService]] (new), [[systems/Tests]], [[design/build-plan]].

## [2026-08-03] ingest | Shield shell blocks projectiles; alpha reads as its health bar

The absorb pool now has geometry. `SkillBuffs.SHELL_RADIUS_STUDS` (4.2, centred
on HumanoidRootPart) is the single source of truth for a spherical shell that
`SkillDelivery.projectile` sweeps each frame's step against — nearer of
{shell, world raycast} wins, so a shot that would clip a limb is still stopped
at the bubble it had to cross. The test is analytic (`segmentSphereEntry`),
not a Part, because the bubble is a per-client cosmetic and the server that
owns boss fire can't see it; `ShieldVfx` reads the same constant for its
diameter so what you see is what blocks. A blocked shot is fully consumed —
pool pays `impactDamageAgainst` (mirrors `SkillEffects.damage` arithmetic
including damage amp), Part destroyed, no splash and no effect handlers. That
adds a second, deliberate drain site (`SkillBuffs.consumeShield`) alongside
`DamageModifierRegistry.shieldModifier`: player spells write Health directly
and never enter `applyDamage`, and a projectile stopped at the shell never
runs an effect handler at all. Absorption at the shell is all-or-nothing by
design call. Bubble alpha widened to 0.35→0.90 with a sub-1 curve exponent so
it holds body early and thins hard near breaking; new `shield_block` VfxConfig
entry (spark-off-glass, pitched above `impact_shield`) plays at the contact
point via new `SkillVisuals.spawnEffectAtPoint`. Playtest-verified: 12 dmg
into a 40 pool → absorbed=12 left=28, health untouched; 20 dmg into a 5 pool →
shield 0, health untouched; unshielded → normal 12 dmg body impact. Known
consequence logged: the shell doesn't ask who fired, so friendly projectiles
are blocked and charged to the ally's pool. Pages touched:
[[systems/SkillPipeline]], [[systems/VisualEffects]].

## [2026-08-03] ingest | Shield break burst + SFX hook

`ShieldVfx` now has two teardowns instead of one. `shatter` runs when the pool
is drained to zero while the holder is alive: the shell flares outward ×1.15
and vanishes (a pop, not a deflate — that alone separates "it broke" from "it
was switched off" before the particles register), leaving a new `shield_break`
burst at the root. Two emitter layers so it reads as glass rather than a puff:
a fast 180° fragment spray that clears the body, plus slower glitter that
hangs after the shell is gone. `stop` keeps the old quiet collapse for death,
despawn and respawn — the controller picks between them on an `isAlive` check,
because popping a bubble over a corpse reads as a reward the player didn't
earn. Burst anchors to the root, not the bubble, since `spawnEffect` parents
emitters and sound to its anchor and the bubble is destroyed a moment later.
SFX hook is `VfxConfig.SFX.shieldBreak` — its own named entry even though it
currently points at the same asset as `impactFreeze` (the only crack in the
inventory), played pitched down 0.80–0.92 so the two read as different events;
swapping in real glass-shatter audio is a one-line change. Playtest-verified:
draining 40→0 alive popped the shell outward (8.4→9.42 studs mid-tween),
spawned both emitter layers and played the break sound; dying with a full
shield produced zero break sounds and a silent teardown. Pages touched:
[[systems/SkillPipeline]], [[systems/VisualEffects]].

## [2026-08-03] ingest | Shield shell: surface contact + flat deflection cost

Reported as "boss projectiles aren't blocked". They were — the log showed
three blocks per volley — but two things made it read as a failure. First a
real defect: the shell was measured to the projectile's *centre*, so Brain's
2-stud fireballs whose bodies visibly clipped the bubble while their centres
passed outside flew straight through. The test now inflates the shell by the
projectile's half-extent, making contact surface-to-surface the way it looks
on screen. Second, the cost model was wrong for what a shield is: charging the
shot's full damage per deflection made a 40 pool worth 2.6 fireballs, which
inside a 30-shot 450-damage volley is indistinguishable from no shield.
Replaced with a flat `SkillBuffs.SHELL_BLOCK_COST` (5), so a shield is worth 8
deflections and the constant is the only tuning knob. `impactDamageAgainst`
deleted with it. Damage that actually reaches the body still drains the pool
at full value through `shieldModifier` — deflection is cheap, absorption is
not, and that asymmetry is deliberate. Playtest-verified against the live
boss: with a pool too large to run dry, 60 consecutive FireballVolley
projectiles were destroyed on the shell with health untouched at 100/100, so
the shell does not leak; health only moves once the pool is spent. Pages
touched: [[systems/SkillPipeline]].

## [2026-08-03] ingest | Projectiles server-simulated — the shield "pass through" was a rendering bug

"Boss projectiles pass through the shield" persisted after the shell fixes, and
server logs flatly contradicted it: every shot blocked, zero damage taken. The
bug was only visible by instrumenting what the *client* rendered. Roblox hands
network ownership of a free-moving part to the nearest player, so each shot
aimed at the player was being simulated by that player's own client, running
ahead of the server — the server destroyed it on the shell while the client
kept drawing it forward. Measured on one boss engagement: 69 of 80 projectiles
rendered inside the 4.2-stud bubble, 20 rendered through the body, closest
approach 0.50 studs, all with health untouched at 100/100. Fixed with
`SetNetworkOwner(nil)` on spawn (server only, pcall-guarded), which is also the
right trust boundary — the client being shot at should not own the bullet.
After: 0 of 90 inside the bubble, 0 through the body, closest rendered approach
17.5 studs. Residual accepted and documented: the client renders server-owned
parts behind the server, so a blocked shot now vanishes ~12 studs short of the
bubble instead of at it; the shield_block spark still plays at the true contact
point. Closing that gap means client-local projectile visuals over an invisible
authoritative server copy, which is a refactor rather than a tweak. Lesson
worth keeping: for anything cosmetic-critical involving replicated physics,
server-side logs are not sufficient evidence — measure the client.
Pages touched: [[systems/SkillPipeline]].

## [2026-08-03] ingest | Projectile visuals split from projectile authority

Server simulation had fixed shots penetrating the shield bubble but introduced
the mirror problem — clients render server-owned parts behind the server, so a
blocked shot vanished ~12 studs short of the bubble instead of on it. Split the
two roles. The authoritative shot stays server-only and is now invisible
(`Transparency = 1`, no trail); every client draws its own
`Vfx/CosmeticProjectile` from launch parameters broadcast over the new
`ProjectileVfxEvent`. Safe to predict because a shot is a straight line at
constant velocity: the client reproduces the exact path from the launch
parameters with no correction traffic, and evaluates the same geometry against
state it already has. Divergence is bounded — disagree and the client loses a
cosmetic while the server still decides damage. `SkillBuffs.shellEntry` is now
shared by both paths so the intersection maths exists once.

This also closed a latent duplicate: `projectile` delivery runs on both VMs
(unlike `world_spawn`, which guards for exactly this), so a player cast always
made a server Part *and* a client Part. It was invisible only because the
caster's client owned and simulated both in lockstep; `SetNetworkOwner(nil)`
broke that lockstep and would have shown two fireballs. Caster now sees one,
and skips its own broadcast via `casterUserId`.

Measured client-side, original → server-simulated → now: rendered inside the
bubble 69/80 → 0/90 → 0/78; through the body 20 → 0 → 0; closest rendered
approach 0.50 → 17.5 → 5.21 studs, where 5.21 *is* the shell surface (4.2
radius + 1.0 half-extent); 60 of 78 died on that surface, the rest missed and
died on walls or expiry. Caster-visible duplicates 1 (masked) → 2 → 1.

Bug worth remembering, caught in playtest: with `shellDist` and `rayDist` both
defaulting to `math.huge`, "nearest shell is no further than nearest wall" is
true when there is neither, so every cosmetic deleted itself on its first
frame. SkillDelivery is saved from the same shape only by its `shellVictim`
nil-check. Sentinel distances need a companion nil flag. Pages touched:
[[systems/SkillPipeline]], [[systems/VisualEffects]].

## [2026-08-04] ingest | Boss FireballVolley launch SFX hook stubbed

`deliveryParams.cosmeticEffectId` was never wired into `BossConfig`'s
`FireballVolley` for either boss type, so boss fireballs carried no trail and
no sound — silent gap not previously called out anywhere. Added
`projectile_boss_fireball` to `VfxConfig.EFFECTS` (sound-only stub, no
emitters yet) and `SFX.bossProjectileLaunch = UNSET`, then set
`cosmeticEffectId = "projectile_boss_fireball"` on both Brain's and Wizard's
`FireballVolley`. Placeholder only — `spawnEffect` skips playback while the
id is `UNSET`; needs a real launch/whoosh asset before it's audible. Also
corrected Boss.md's stale Brain tuning numbers (`count=3`/`speed=40` →
actual `count=30`/`speed=90`) while touching that section. Pages touched:
[[systems/Boss]], [[systems/AudioSFX]], [[systems/VisualEffects]].

## [2026-08-04] ingest | Every VfxConfig SFX entry now audible (no more UNSET stubs)

Follow-up to the boss-launch stub: swept the whole `VfxConfig.EFFECTS` table
for silent hooks. Found four more — `impact_knockup` (`UNSET`, despite
`knockup` having a real handler in `SkillEffects.luau`, correcting a stale
"no gameplay handler yet" claim), and `projectile_red_t1/t2/t4` (no `sound`
field at all, so player Firebolt/Fireball/Volley trails were silent in
flight). All four now play a quiet reused-asset placeholder instead of
nothing. Also found two boss hooks that exist in `SkillDelivery`/`BossConfig`
but were never pointed at anything: `GroundSlam`'s `deliveryParams` had no
`cosmeticEffectId` (shockwave was silent) and neither boss type's
`FireballVolley` set `impactEffectId` (a landed hit was silent — only the
launch had been wired). Added `aoe_boss_groundslam` (reuses `SFX.impactHeavy`
pitched down) and wired `impactEffectId = "impact_damage"` on both Brain's
and Wizard's `FireballVolley`. Removed the now-dead `local UNSET` in
`VfxConfig.luau` — nothing references the silent sentinel by name anymore,
though the literal `"rbxassetid://0"` is still honoured by `spawnEffect` if a
future entry needs it.

Known remaining gap, not fixed here (a logic change, not just data):
`SkillDelivery.projectile`'s `detonate()` only plays `impactEffectId` when a
projectile lands on a victim — a single-target shot (Firebolt, boss
`FireballVolley`) that hits a wall or expires mid-air still plays nothing,
even with an id set. Splash projectiles (`impactRadius > 0`, e.g. Fireball)
don't have this gap — their shockwave already fires regardless of a direct
hit. Pages touched: [[systems/AudioSFX]], [[systems/VisualEffects]],
[[systems/Boss]].

## [2026-08-04] ingest | Every projectile death is now audible

Closes the gap logged in the entry above. Rationale is audio readability,
stated by the user: a player in cover with no line of sight to the boss
needs to hear the volley land — and stop landing — to know when to break
out. The silent case was exactly the informative one, since `detonate()`
only cued a *direct hit* and a shot stopping on the wall you are hiding
behind cued nothing.

New `projectile_destroy` entry in `VfxConfig.EFFECTS`, wired as a default
(`DEFAULT_DESTROY_EFFECT_ID` in `SkillDelivery`) so it covers the roster
with no per-spell config; `deliveryParams.destroyEffectId` overrides.

The design work here was all in *not double-playing it*. `projectile`
delivery runs on both VMs for a player cast (server via SpellCastService →
SpellExecutor), and three different things can already cue a death, so the
cue is suppressed for splash shots (`spawnShockwave` fires on every
detonation cause anyway) and for direct rig hits that have an
`impactEffectId`. `detonate()` plays it client-VM-only — covering the caster,
who is the one client that skips the broadcast — while every other client
reproduces it from `destroyEffectId` / `hasImpactCue` on the launch payload
via `CosmeticProjectile`. Boss fire is server-only and so never reaches the
`detonate` branch at all, making the cosmetic its sole source, which is what
makes the boss audible through a wall. `CosmeticProjectile.hitARig` walks
Humanoid ancestors to tell a body hit from a wall hit.

Side effect worth noting: player Volley (T4) had no `impactEffectId`, so its
*direct hits* were silent too — the fallback covers those now.

Not addressed, observed while tracing the VMs: both server and client run
`detonate` for a player cast, so a direct hit appears to spawn the impact
burst twice for the caster (server copy replicates, client copy is local);
`shield_block` looks doubled the same way. Pre-existing, unverified in
playtest, and untouched here. Pages touched: [[systems/AudioSFX]],
[[systems/SkillPipeline]], [[systems/VisualEffects]].

## [2026-08-04] ingest | Two playtest bugs: silent boss fire, shots passing through players

Both reported from play, both real, both fixed.

**Boss fire was silent** despite `projectile_boss_fireball` being correctly
wired. Two compounding causes, neither about the asset id. First, the cue
was hung on `cosmeticEffectId`, which parents its Sound to the moving
projectile Part — a Sound is a *child* of its anchor, so destroying the shot
destroyed the sound mid-play. Second, and the reason it was inaudible even
when it survived: Roblox's default `EmitterSize` of 10 with Inverse rolloff
scales a sound by roughly `EmitterSize / distance`, and Brain engages from
up to 100 studs, so the cue arrived at about a tenth volume. Fixed with a
new `launchEffectId` param — fired once at the muzzle on its own throwaway
anchor, which is where a firing cue belongs anyway — plus `emitterSize` /
`rollOffMaxDistance` on `SoundSpec`, left at engine defaults unless a spec
opts in so long-range tuning can't re-balance close-range spells.

**Projectiles were not destroyed on impact with a player.** The
authoritative shot dies on four rules; `CosmeticProjectile` implemented
three. The missing one was the `proximityRadius` check against HRP, and it
is the rule that matters most here: a boss fireball is 2 studs wide against
a 3-stud radius, so a shot whose centre line passed *beside* a player
detonated and dealt damage server-side while the copy everyone could see
sailed on through them. `proximityRadius` now crosses on the launch payload
and is checked at the same point in the frame. Mirrored
`collectHittables` as `collectRigs`, frame-cached for the same reason the
server caches: a Brain volley is 30 cosmetics in the air at once and an
uncached `CollectionService:GetTagged` per shot per Heartbeat is 30× the
query load.

The general lesson, now recorded on [[systems/SkillPipeline]]: with the
visual/authority split, every termination rule has to exist on both sides or
damage and visuals desync. Pages touched: [[systems/AudioSFX]],
[[systems/SkillPipeline]], [[systems/Boss]].

## [2026-08-04] ingest | consumeOnHit option on projectile delivery

`deliveryParams.consumeOnHit`, default `true`. The default is exactly what
the code already did implicitly — the first rig a shot reaches detonates it
— so nothing in the roster changes behaviour. Naming it is what makes a
piercing shot possible without inventing a second delivery kind.

`false` pierces: `onImpact` lands once per rig and the shot carries on.
Walls, shield shells and expiry still end it — a bubble is a barrier, not a
body, so it stops a piercing shot too. Forced `true` when `impactRadius > 0`,
since a blast re-detonating on every rig it passes through would stack its
own damage and the radius already reaches past whatever triggered it.

Two non-obvious requirements, both now on [[systems/SkillPipeline]]. A
per-shot `pierced` set, because a rig inside `proximityRadius` is otherwise
re-damaged every frame the shot overlaps it — several free hits at a 3-stud
radius. And the pierced rig has to be added to the ray filter, which is what
physically lets the shot through; `FilterDescendantsInstances` returns a
copy, so it must be reassigned rather than appended in place. Implemented on
both VMs, since a piercing shot drawn as consumed contradicts the damage.
Refactored `CosmeticProjectile.hitARig` into `rigFromPart` while wiring
this: it now returns the Model carrying the Humanoid rather than the nearest
Model ancestor, because filtering a nested accessory model would leave the
rest of the body blocking the shot. Pages touched: [[systems/SkillPipeline]].

## [2026-08-04] ingest | Server-side cosmetics made structurally impossible

Three consecutive fixes (eb0e579, a6b94b3, b14a8c2) each ended up being the
same mistake wearing a different hat: player-facing visuals and audio raised
on the server, where no player can perceive them. `wiki/systems/VisualEffects`
had said "Server creates NO Parts/Emitters" since the design landed, so this
was never a knowledge gap — it was a structural one, and it got closed rather
than restated.

Root cause was a missing affordance, not a forgotten rule. `spawnEffect` and
`SkillVisuals` sit in `shared/` and `SkillDelivery` runs on both VMs, so
correctness rested on remembering an `IsServer()` guard at every call site —
present at four, missing at six. And the server had no legal way to say "play
this for everyone": `VfxBroadcastService` only relays client→server→clients
for spell casts, so server-owned code (boss fire, Stone Wall) had nothing to
reach for but the wrong thing.

What made it survive three rounds is that the engine fails at this only
partially. `ParticleEmitter:Emit()` does not replicate from the server, which
is most of `VfxConfig.EFFECTS` — but the anchor Part, the emitter instance,
`Sound:Play()`, and any rate-based `Enabled = true` emitter all do. A
server-spawned effect therefore delivers the ring and the audio but not the
burst: ~80% right in a playtest, 100% right in Studio's server view, and the
server logs clean. a6b94b3's own note — "the bug was only visible by measuring
what the client renders" — is the tell.

Three changes. `VfxBroadcast` (`playAt` / `playOn` / `shockwave`) plus
`WorldVfxEvent` and a receiving `WorldVfxController` give the server the
affordance it lacked. `spawnEffect` now refuses outright on the server with a
throttled traceback, so the next occurrence is a five-second fix instead of a
playtest bisect. And the VM branch moved *into* `SkillVisuals` — handlers now
call `spawnEffectAtPoint` / `spawnEffectOn` / `spawnShockwave` without caring
which VM they're on, leaving `drawnLocallyBy` as the single remaining
decision (set it from dual-VM handlers so the caster doesn't draw twice; omit
it for server-only paths).

Six live sites fixed: the shield-block spark (boss fire is server-only, so
that burst had been rendering for nobody — the bubble looked inert while it
was working), the boss ground-slam shockwave, the Stone Wall overlay, and the
splash / direct-hit / pierce impacts. `spawnBarrier` is deliberately split
rather than moved: the slab is collidable gameplay and must stay one
server-owned object, while its overlay broadcasts. That broadcast goes by
position, not Instance reference — an Instance the server created on the same
frame arrives `nil` on clients that haven't replicated it yet.

Also added to `CLAUDE.md`: the replication table above, and a verification
standard — a VFX/SFX change is not verified by server logs or Studio's server
view, only by what a client renders. Known gap left open: `FreezeVfx` is the
other visual lane (welded geometry, no `Emit`) and still runs on whichever VM
applies the effect, so a player-cast freeze likely builds shards twice.
Pages touched: [[systems/VisualEffects]], [[systems/SkillPipeline]].

## [2026-08-04] ingest | Freeze shards moved onto attribute replication

Closes the gap the previous entry left open, and confirms it was real: the
freeze handler runs on both VMs and called `FreezeVfx.start` directly, so a
player cast built one set of shards on the server — replicating down — and a
second locally on the caster, welded to the same limbs. Never invisible, the
way an `Emit()` burst is; just doubled, which reads as slightly-too-opaque ice
and is why nobody caught it.

Converted to the shape `ShieldVfx` already used. `SkillEffects` writes
`SkillConstants.FROZEN_ATTRIBUTE` (`_frozen`) on the character Model and draws
nothing; the new `client/Vfx/FreezeVfxController` watches that flag and owns
every Instance. `FreezeVfx.start` now refuses on the server with a traceback,
matching `spawnEffect`. Both VMs still deliberately *write* the flag — the
server's write replicates so everyone sees it, the caster's local write paints
on the cast frame instead of after the round trip, and the values match so no
second signal fires.

`FreezeVfxController` watches more than its shield sibling does. A shield only
ever sits on a player, but freeze is aimed at the boss more often than at
anything else, so it binds player characters *and* every rig carrying a
damageable tag — including the case where a rig is tagged before its Humanoid
is parented, which would otherwise drop it. That tag list moved into a new
`SkillConstants` module: it had been three hand-maintained copies across
`SkillDelivery`, `CosmeticProjectile` and now the controller, two of them
carrying comments warning that the lists had to agree.

Measured on a live boss: 15 shards drawn on the client (one set; the old path
gave 30), 0 on the server, and expiry through `purgeFreeze` clears flag,
shards and WalkSpeed together. A direct server-side `FreezeVfx.start` draws
nothing on either VM.

One sharp edge found while testing and now documented: `_freezeState` is
per-VM gameplay state and the attribute is the replicated render signal, with
`setFrozenFlag` the only writer of the latter. Clearing the attribute by hand
desyncs them — the next freeze takes the extend branch and correctly declines
to rewrite a flag it believes is already set. Drive freeze through
`SkillEffects.apply`. Pages touched: [[systems/VisualEffects]],
[[systems/SkillPipeline]].

## [2026-08-04] ingest | Client/server boundary audit — root cause of the VFX bug streak

Follow-up to `a7d4638`, in answer to "are we trying to work around the problem?" — partly yes.
New [[design/client-server-boundary]] audits every system for dual-VM gameplay execution from the
`require` graph plus per-file guard inspection. **Finding:** the caster's client runs the whole
spell simulation (`CastAction/init.luau:112`) and the server runs it again
(`SpellCastService.server.luau:102,120`); both reach the same `SkillDelivery`, spawn projectiles,
raycast, damage and write status, with nothing marking which run is which. That is implicit client
prediction with authoritative re-simulation, never designed as one — `drawnLocallyBy`, the
`IsServer()` branches in `SkillVisuals`, the invisible-server-shot split and `world_spawn`'s fake
success are all accidental complexity leaking from it. Duplication is confined to the Skills chain:
`BlockShoot` (pure read-only helpers), `LetterBlaster` (client → remote → server destroy) and
`BlockSpawner` (server-only) all audited clean. **Recommendation:** explicit
authority / prediction / presentation split, server-only delivery as the destination, an explicit
`mode: "authoritative" | "predicted"` field as the scaffold that gets there in revertable steps —
viable because the game has no hitscan. Refund-on-failure becomes validate-before-drain, which
deletes code rather than adding it. Recorded as Phase 5.6 in [[design/build-plan]] (six stages,
1–2 pre-launch safe, 4 the one that can regress feel). Pages touched:
[[design/client-server-boundary]] (new), [[design/build-plan]], [[index]]. No code changed.

## [2026-08-04] ingest | Phase 5.6 Stage 1 landed — `mode` on DeliveryCtx

First stage of the client/server boundary refactor ([[design/client-server-boundary]]). `SkillTypes`
gains `DeliveryMode = "authoritative" | "predicted"` and a required `mode` field on `DeliveryCtx`;
`SpellExecutor.cast` takes it as a required 4th argument. Deliberately no default — a default would
let a new call site silently pick a side, which is the ad-hoc inference the field exists to remove.
Set once per entry point: `CastAction/init.luau:112` → `"predicted"` (it is the client cast path by
construction, draining the client-owned reservoir), `SpellCastService.server.luau:102,120` and
`BossStates.luau:231` → `"authoritative"`. Audit confirmed only those two `DeliveryCtx` construction
sites exist, so making the field required is total. **No behaviour change** — nothing reads `mode`
yet and all four `RunService:IsServer()` guards in `SkillDelivery` (`:419`, `:529`, `:556`, `:855`)
are untouched. Verified in playtest: Skills suite 4/4, SpellExecutor 11/11, CastAction refund suite
pass, clean boot with all systems initialising. Pages touched: [[design/build-plan]] (Stage 1 marked
done), [[design/client-server-boundary]].

## [2026-08-04] ingest | Phase 5.6 Stage 2 landed — the exclusion is a fact, not a guess

Second stage of the client/server boundary refactor ([[design/client-server-boundary]]).
`casterUserIdFrom` is deleted. It inferred "did a client already draw this?" from "is the source a
player character" — a proxy that breaks as soon as an NPC casts a player spell or a spell is
triggered server-side. `DeliveryCtx` now carries `predictedBy: number?`, set at the entry point:
`SpellCastService.server.luau` supplies `player.UserId` because it knows — that handler only runs
because that client fired the relay, and `SpellMenuGui.client.luau:136` only relays a cast its own
predicted run already accepted. Boss and NPC fire leave it nil. `SpellExecutor.cast`'s 4th argument
became a `RunContext` table (`{ mode, predictedBy }`) rather than a second positional, since the two
fields constrain each other. Two deviations from the planned stage, both recorded on the design
page: **(1)** `SkillVisuals` does *not* take `mode` and keeps its `IsServer()` branch until Stage 4 —
`WorldVfxController` and `CosmeticProjectile` call it as pure presentation and have no run context,
so that is a real domain seam rather than an oversight; **(2)** the `ProjectileVfxEvent` payload key
`casterUserId` was renamed `predictedBy` (`VfxBroadcast`'s own wire is unchanged as planned).
Verified: Skills suite 4/4, SpellExecutor 11/11, plus a live client-side wire check showing a player
cast broadcasting `predictedBy = <that UserId>` while the boss's 30-projectile Volley in the same
playtest broadcast `predictedBy = nil`, with the retired key absent throughout. Two-client visual
confirmation still outstanding. Pages touched: [[design/client-server-boundary]],
[[design/build-plan]].

## [2026-08-04] ingest | Phase 5.6 Stage 5 landed + hitscan folded into the plan

Two things. **(1) Hitscan.** The user flagged that hitscan spells are likely later, which directly
undercut the stated rationale for server-only delivery ("Brain Fighter has no hitscan, so prediction
buys ~nothing"). It changes the cost of Stage 4 for zero-travel skills but not the architecture:
authority/prediction/presentation is exactly what hitscan needs. Consequence recorded in
[[design/client-server-boundary]] § Zero-travel skills — Stage 6 is promoted from optional to
**required** and becomes the prerequisite for shipping any zero-travel skill, its interface must
carry a predicted endpoint from the start, and a contract table for a future `hitscan` delivery kind
is pinned (prediction raycasts for a Vector3 only; never resolves a victim, never writes, never
emits a damage number). General rule: the shorter a skill's time-to-effect, the more of its feel
depends on predicted presentation.

**(2) Stage 5 landed, ahead of Stage 3.** `SkillEffects.canApply` and `SkillDelivery.canDeliver` are
pure precondition predicates mirroring each handler's guards; `SpellExecutor.canCast` composes them;
`CastAction` now validates before it drains instead of draining and refunding.
`cast_refund_on_failure` is superseded by `cast_rejected_before_drain`, which watches
`EnergyReservoirs.changed` and asserts zero fires — the old suite compared before/after totals and
could not distinguish "never drained" from "drained then refunded". `canDeliver` checks `onImpact`
only for `instant` and `world_spawn`, since `projectile`/`aoe` resolve effect targets at impact and
pre-checking them against `ctx.target` would refuse a Fireball aimed at open ground. The refund path
survives as a warning backstop rather than being deleted, so a precondition that drifts from its
handler is loud instead of silent. **Ordering correction:** Stage 5 had to precede Stage 3 — Stage 3
makes predicted effects return `ok = true`, which is exactly what the refund read, so the original
order would have silently eaten mana on unresolvable casts. Found while implementing, not by
playtest; a single-player Studio session cannot see it, because the cast still looks refused.
Verified: Skills suite 4/4, plus `canCast` exercised against the live registry (targeted spells
refused with real reasons on nil target; Mend's self-fallback and Stone Wall's placement still
allowed). Pages touched: [[design/client-server-boundary]], [[design/build-plan]].

## [2026-08-04] ingest | Phase 5.6 Stage 3 landed — effects stop running twice

Damage, heal, freeze, knockup, shield and buff now apply only on the authoritative run.
`SkillDelivery.applyImpactEffects` takes the mode and returns `{ok = true}` without doing anything
when it is `predicted`. Both VMs used to apply all of it; that appeared to work only because a
client's writes to a server-owned rig are local and get corrected by replication a moment later —
which is not agreement, it is the server overwriting a second unrelated simulation.

The gate deliberately sits in `SkillDelivery`, not inside `SkillEffects` as the plan had it.
`SkillEffects` is the layer performing the writes; whether a write should happen at all belongs to
its caller, which is the one holding the run context. It also keeps `SkillEffects` directly testable
— the Skills suite calls `SkillEffects.apply` straight through and is untouched by this stage. The
predicted path does not validate either: Stage 5 already asked `canCast` before draining.

Verified by a direct A/B on one VM, same spells and rigs, mode the only variable — predicted wrote
nothing (health 100, WalkSpeed 16, `_frozen` nil, freeze registry empty, `_shield` nil);
authoritative wrote everything (health 45, WalkSpeed 0, `_frozen` true, registry true, `_shield`
40). Skills suite 4/4.

Knock-on: `CastAction/__tests` could no longer assert damage or healing, because CastAction *is* the
predicted run. Those two assertions were inverted to "the predicted run must not touch Health" —
strictly stronger than what they replaced, since a regression reinstating double-application now
fails them. Effect application stays covered by the SpellExecutor suite, which casts
authoritatively. Pages touched: [[design/client-server-boundary]], [[design/build-plan]].

## [2026-08-04] ingest | Phase 5.6 Stage 4 landed — one shot, owned by the server

`projectile` and `aoe` now early-return on a predicted run, as `world_spawn` already did, and
`world_spawn`'s own guard moved from `RunService:IsServer()` to `ctx.mode` so all four handlers say
the same thing the same way. The client-side Part, its swept ray and its parallel hit detection are
deleted. **`SkillDelivery` no longer calls `RunService:IsServer()` anywhere** — it runs on the server
or it does nothing; the `spawnEffect` require went with the deleted client branch.

The trap in this stage was the four-shipped-bugs trap again: once prediction draws nothing,
`predictedBy` must stop excluding the caster from broadcasts or the caster sees no shot at all. Every
`drawnLocallyBy` argument in delivery is removed and the `ProjectileVfxEvent` payload no longer
carries `predictedBy`. Verified client-side: the predicted run spawned 0 `SkillProjectile` parts
(it used to spawn one) while still returning ok and draining, and the casting client received its own
shot's payload where it had previously been excluded and got nothing. Skills suite 4/4.

**Two corrections to earlier claims on [[design/client-server-boundary]], both now recorded there.**
(1) Stage 4 does *not* delete `SkillVisuals`' `IsServer()` branch and nothing later will — that
module has two permanent kinds of caller, the server *describing* an effect and a client *drawing*
one, so routing on VM is the honest question there. It was only a workaround inside `SkillDelivery`,
where it stood in for "which of two simultaneous runs is this". (2) Stage 4 causes no cast-feel
regression, and the stated justification for Stage 6 was wrong: no player spell configures
`launchEffectId` (boss-only), and the caster's cast burst comes from `VfxController.client.luau:89`
listening to `CastAction.spellResolved`, a client-side bindable the predicted run still fires —
measured at 0.39 ms with no round trip after Stage 4.

That second correction reshapes Stage 6: **the prediction layer already exists, unnamed.**
`VfxController` ← `spellResolved` meets every criterion the design sets for one. Stage 6 becomes
naming it as the sanctioned prediction path, pinning the rule it must obey, and giving it a
predicted endpoint for a future hitscan tracer — not building one. Pages touched:
[[design/client-server-boundary]], [[design/build-plan]].

## [2026-08-04] ingest | Phase 5.6 Stage 6 landed — the prediction layer, named and pinned

Last stage of the client/server boundary refactor. It turned out far smaller than planned, because
**the prediction layer already existed and nobody had named it**: `VfxController.client.luau:89`
listens to `CastAction.spellResolved` and draws the caster's cast burst and SFX ~0.39 ms after the
tap, with no round trip. That meets every criterion this design sets for prediction — fires on the
predicted run, local, cosmetic-only, writes nothing but its own effects — and it survived Stage 4
untouched.

So the stage became: document the contract on the signal itself (a listener MAY draw, play sound and
update the caster's own HUD; MUST NOT write another entity's state, resolve a victim, apply damage
or show a hit marker — a mispredicted spark expires unnoticed, a mispredicted hit marker lies to the
player), and mark `VfxController` as the sanctioned implementation. The planned predicted-endpoint
argument was **deliberately not added** — no skill consumes one, and the hitscan contract is already
pinned in [[design/client-server-boundary]] § Zero-travel skills. Dead API is not planning.

The substantive gap was a fourth item nobody had listed: **nothing automated pinned the invariant.**
Stages 3 and 4 rested on checks run by hand. New suite
`Tests/Suites/Skills/predicted_run_writes_nothing` casts four spells (instant damage, freeze, shield,
projectile) twice against fresh rigs and asserts in both directions — predicted wrote nothing
(health 100, WalkSpeed 16, `_frozen` false, `_shield` 0, 0 projectile Parts); authoritative wrote
everything (45, 0, true, 40, 1). The positive control is the load-bearing half: without it the suite
passes against inert spells or an unconditionally early-returning `SkillEffects`. It earned its keep
on the first run — the initial draft placed both rigs at the origin, making the projectile direction
NaN, and the control caught what the negative assertions cheerfully missed.

Skills suite now 5/5. Pages touched: [[design/client-server-boundary]], [[design/build-plan]].

## [2026-08-05] ingest | The LetterBlaster's laser finally leaves the shooter's screen

Reported plainly: "the player's letter blaster effect does not replicate properly." It didn't, and
it never had. `LetterBlaster:_onActivated` called `laserBeamEffect` directly, which clones a Part
into `Workspace` — on the client. Client-created instances never replicate upward, so the shot
existed only for the person who fired it. Every other player watched letter blocks silently vanish
with nothing connecting them to the shooter. The sounds are the same story: `Sound:Play()` on a
client plays on that client alone.

This is the same failure the four bugs behind [[design/client-server-boundary]] were, arriving from
the opposite direction. Those were *server* code drawing where no player could see. This is *client*
code drawing where only one player could see. The blaster predates the Skills pipeline and simply
never got the split, so nobody had asked the question for it.

The fix is the shape Phase 5.6 settled on, applied to a weapon instead of a spell:

| Layer | Who | What |
|---|---|---|
| Prediction | shooter's client | draws its own beam on the frame it clicks — cosmetic, no round trip |
| Authority | `BlockShootService` | validates, destroys the block, then *describes* the shot |
| Presentation | every other client | `WorldVfxController`'s new `beam` handler draws it |

New: `VfxBroadcast.beam(origin, endPoint, drawnLocallyBy)` and its `WorldVfxController` handler;
`BlockShoot.muzzlePosition(tool)`, shared so both VMs get the same answer and cannot disagree.

**The server derives the muzzle itself rather than accepting one in the payload.** `ConsumeBlock`'s
signature is unchanged, `BlockShootValidation` is untouched, and the Hardening suite still describes
reality. A cosmetic fix that widened a remote hardened in 5.4 would have been a bad trade.

Two smaller corrections rode along. The local draw moved **below** the `WordBuffer:append` check —
it used to fire on any block hit, so a shot the buffer rejected drew a beam for the shooter that no
other player could ever have a matching beam for. And `VfxBroadcast`'s header still described
`drawnLocallyBy` as being for "the dual-VM delivery handlers", which Phase 5.6 deleted; it now
describes the one situation that actually earns it, which this change is the first instance of.

**Verification.** A screenshot could not adjudicate this — the beam is thin, dark and lives
`distance/200` seconds, and a control that drew it *locally* (the unchanged shooter path) was
equally invisible in a capture, while a magenta neon marker placed the same way showed up fine. So
the instrument was the client-side count CLAUDE.md sanctions, plus a wire capture:

- Real shot through the real remote: one `kind = "beam"` payload, `origin` (255.3, 209.1, 24.5) at
  the equipped staff's muzzle, `endPoint` matching the block's pivot to 4 decimal places,
  `drawnLocallyBy` = the shooter and nobody else. Block destroyed.
- A/B on a live client, exclusion the only variable: 5 unexcluded broadcasts → **5** `LaserBeam`
  parts drawn; 5 broadcasts excluding that player → **0**.

**Not done, deliberately.** The sounds still don't reach other players. Fixing that needs a design
call, not a patch: the Sounds are parented to the Tool rather than a BasePart, so they are
non-positional, and replaying one verbatim would put another player's blaster at full volume across
the map. `FireSound` also fires on misses the server never hears about. Both options — move the
Sounds onto the Handle, or clone them onto the shooter's Handle at playback — change something the
player already feels, so it goes to the user. Recorded in [[systems/LetterBlaster]] § Sounds, along
with the incidental find that `FizzleSound` has an empty `SoundId` and is silent for everyone today.

Pages touched: [[systems/LetterBlaster]], [[systems/BlockShoot]].

## [2026-08-05] ingest | The blaster's fire sound follows the beam across the wire

Follow-up to the beam fix earlier the same day, taking the option the user picked from the two that
were flagged there: **move the Sounds onto the Handle**, and give `FizzleSound` a real asset.

Moving them is the whole fix, not a preliminary. A Sound parented to something that is not a
BasePart is non-positional — it plays at full volume wherever the listener stands. That is why the
sounds were left alone in the beam commit: replaying one verbatim on a bystander's client would have
made another player's blaster as loud from across the arena as from arm's length. On the Handle
(a `MeshPart`) they are 3D, and `BlockShootService` can now name one in the beam broadcast for every
client to play its own replicated copy at the right distance.

`VfxBroadcast.beam` grew an opts table carrying `soundParent` + `soundName`. **The sound is named,
not shipped** — no `SoundId` crosses the wire. Every client already has that Sound replicated on the
shooter's Handle with its authored volume, pitch and rolloff; playing the instance keeps the tuning
where a designer can see it, and a Sound rebuilt from an id on the receiving end would drift from it
silently. Same already-replicated requirement as `playOn`.

Rolloff is `20 → 200`, both derived rather than picked. **20** is the floor because the default audio
listener is the *camera*, which in this TPS sits ~12–15 studs behind the character — a smaller floor
would have quietly made every player's own weapon duller than it was before the move, which is the
kind of regression a "purely additive" change is not allowed to have. **200** is
`BlockShoot.MAX_RAYCAST_DISTANCE`: a listener further away than the weapon can reach has no reason
to hear it.

`HitSound` and `FizzleSound` stay local, and that is a decision rather than an omission. Hit
confirmation is the audio hit marker — whether a shot connected is the shooter's business, the same
line `CastAction.spellResolved`'s contract draws. A fizzle is a refusal for an input the server
never saw. Misses stay local too: closing that would mean a second remote on every trigger pull for
cosmetics alone.

`FizzleSound` had an empty `SoundId` and was silent for everyone. It now carries the same asset and
the same 0.55 playback speed as `VfxConfig.SFX.fizzle`, matching the two existing refusal cues so a
refused action sounds identical wherever it came from. That id is now **duplicated** outside
`VfxConfig` — Rojo JSON cannot reference a Luau constant, and a runtime assignment would not work
either, because every client needs the id on its own replicated copy rather than just the wielder's.
Noted at both ends so a real asset swap updates both.

One trap avoided: the three Sounds' `SoundId` and `Volume` had only ever existed in the `.rbxl`; the
`.model.json` files declared nothing but `className`. Moving the files without declaring the
properties would have deleted three configured Sounds and created three empty ones. They are now
versioned on disk.

**Verification is incomplete and this is not verified in-engine.** The Studio MCP server dropped
partway through and did not come back, so there was no playtest. What was checked: `rojo build` to
XML confirms all three Sounds materialise under the Handle with the right ids, volumes, pitch and
rolloff (`SoundId` serialises as `AudioContent`, `RollOffMin/MaxDistance` as `EmitterSize` /
`MaxDistance` — an earlier probe read them as missing purely because it searched the API names). The
Luau was not run at all.

**Owed before trusting this:** a playtest confirming the sounds still play for the wielder, and a
check for **stale duplicate Sounds under the Tool** — the Tool's `init.meta.json` sets
`ignoreUnknownInstances: true`, so on a fresh connect Rojo will leave the old Tool-level Sounds in
place rather than deleting them, and the staff would end up with two of each.

Pages touched: [[systems/LetterBlaster]], [[systems/BlockShoot]].

## [2026-08-08] ingest | Rojo toolchain pinned to 7.7.0 to match the auto-updated plugin

The Studio plugin auto-updated itself to Rojo 7.7.0 and connects started failing with
`ApiContext:28: attempt to index number with 'protocolVersion'`. Not a project-config fault: 7.7.0
moved the web API from JSON to **MessagePack**, so `connect()` calls `Http.Response.msgpack` where
7.6.1 called `Http.Response.json`. Msgpack-decoding the 7.6.1 server's JSON reads the leading `{`
(`0x7B`) as a fixint and hands `123` to the protocol check — which is why the failure surfaces as an
index-a-number error rather than the friendly version-mismatch message that code exists to print.

`rokit.toml` bumped `7.6.1` → `7.7.0`; `aftman.toml` was separately stale at `7.7.0-rc.1` and now
matches. Rokit reads `rokit.toml`, so `aftman.toml` is dead weight that will drift again — a
candidate for deletion. Verified after `rokit install` and a server restart: `/api/rojo` answers
`200 application/msgpack`, first byte `0x89` (9-entry fixmap) instead of `0x7B`.

**Rule of thumb this establishes:** the Studio plugin updates itself on Roblox's schedule and the
CLI does not. A connect error that appears out of nowhere without a repo change is a version skew
until proven otherwise — check `rojo --version` against the plugin build date before reading code.

## [2026-08-08] ingest | letter block spawn-in intro

Blocks refilled instantly at full size when consumed, so a replacement snapped into existence next to the one the player just shot. `LetterBlockAnimator` now plays a ~0.35 s intro on arrival: `Model:ScaleTo` on a Back/Out curve (8 % of final → ~9 % overshoot → settle), transparency on Quad/Out across the Cube and every face TextLabel's text + stroke, and the Mana emitter silenced until settle. Duration jitters ±15 % so a joining player's whole arena doesn't inflate in unison; blocks already tagged at script start skip the intro entirely.

Placed inside the animator rather than a sibling controller: it already writes each block's transform every frame, and a second writer to scale/transparency would fight it ([[concepts/SingleOwnership]]). Verified by sampling the **client** VM (`execute_luau` with `datamodel_type = "Client"`) while destroying blocks server-side — scale 0.459 → 1.636 → 1.500, all three transparency channels in lockstep, emitter re-enabled on the settle frame. Corrected two stale claims on [[systems/LetterBlock]]: the phase offset is a plain `math.random`, not derived from the block's address, and "add a second animator" is only safe for read-only observers.

## [2026-08-08] ingest | letter block pop-in made springy

Follow-up to the spawn-in intro landed earlier today. `Enum.EasingStyle.Back` overshot by a fixed ~10% and crossed the settle point once — neither figure tunable. Replaced with an explicit damped harmonic, `y(t) = 1 - e^(-decay*t)*cos(omega*t)`, exposing `INTRO_SPRING_OVERSHOOT` (how hard it pops) and `INTRO_SPRING_HALF_CYCLES` (how much it rings); `decay` is derived so the first peak lands on the requested overshoot rather than wherever the math falls. Duration 0.35 s → 0.45 s to give the ring-down room to read.

Measured on the client VM: peak +20.9% at t=0.132, dip −4.1% at t=0.299, settle exactly 1.500 — within a fifth of a percent of the offline prediction. Opacity resolves at t≈0.215, just past the peak, so the block is solid at its biggest. [[systems/LetterBlock]] gains a "spring curve" subsection; its verification table is replaced with the new numbers.

## [2026-08-08] ingest | block respawn cooldown

Consumed blocks were replaced on the next frame, so a fresh block materialised in the player's face the instant they shot one. Added `GameConfig.BLOCK_RESPAWN_DELAY` (default 3 s), threaded through `BlockSpawnerService` as a new `Opts.respawnDelay`. Resolves with `~= nil` rather than `or` so an explicit `0` still means "next frame".

The delay could not just wrap the existing call. The old refill was `task.defer(maintainCount)`, and `maintainCount` fills every missing slot — with three blocks shot a second apart, the first expiring timer would have refilled all three at once, two of them a cooldown early. The delayed path now calls `spawnOneIfBelowTarget`, replacing exactly one block per destroy, so each replacement rides the clock its own destruction started. `maintainCount` survives only for `start()`'s initial fill.

Verified live at `BLOCK_RESPAWN_DELAY = 3`: destroys at t = 0.00/1.02/2.02 refilled at t = 3.08/4.05/5.06, staggered, ending at exactly target. New Phase 3 suite `blockspawner_respawn_delay` asserts both halves (short during cooldown, exactly target after — equality, so a refill-to-target regression fails it); existing `blockspawner_autorefills` pinned to `respawnDelay = 0` since it tests replacement, not timing. Phase3 suite 7/7 green. [[systems/BlockSpawner]] updated; also recorded there that `rerollAll` still has no callers.

## [2026-08-08] ingest | Stone Wall rises out of the ground instead of popping in

`SkillVisuals.spawnBarrier` now parents the slab buried by its own full height, holds it still for `BARRIER_TELL_SEC` (0.18 s) while dust kicks up, then climbs over `riseSec` (default 0.55 s, per-spec via `deliveryParams.riseSec`).

One Part, moved — no cosmetic riser over an already-placed slab, so collision can never disagree with what the wall looks like. Driven per-frame on the server rather than by a `TweenService` tween (no `EasingStyle` exposes ring-down as a dial); anchored-Part `CFrame` writes replicate as ordinary property changes, so this is the rare player-facing thing the server may legitimately own.

New `wall_rise_rumble` (dust + rumble audio) and `wall_rise_dust` (silent twin) broadcast at three points across the base: a single emitter under a 16-stud slab centres the whole plume and leaves both ends rising out of nothing, and three copies of one rumble sample phase against each other rather than getting louder. New `SFX.stoneRumble` reuses `impactDamage` at ~0.3 playback speed. `impact_wall` retimed from "on creation, at the wall's mid-air centre" to "on landing, at the foot".

**Two earlier versions of this shipped and were rejected.** Both corrections are now general rules rather than wall trivia:

1. **A new Part cannot move on the frame it is created** (recorded in [[systems/VisualEffects]]). *Initial* instance replication is slower than the property updates that follow it. The wall was created at Y=197.5 and settles at 207.5; a Client-VM trace measured **202.8 on the client's first frame of it** — every client's first sight was a half-height slab hanging mid-climb, which is exactly what "it pops in mid-air" looks like. Fixed by the tell: hold still until everyone has the Part. Worth naming that the same trace was initially read as *proving* the rise worked, because it did show motion — the tell-tale was the starting value, not the movement.
2. **The curve was the damped *impulse* response**, `1 - e^(-da)cos(ωa)`, whose slope at a=0 is `decay` — it starts at maximum velocity and front-loads travel regardless of tuning. 72% of the wall's height in the first 50 ms, past full height by t=0.09 s, then 350 ms of invisible ±1-stud ringing. Replaced by the **step** response (zero initial velocity): 16% in the first 50 ms.
3. **Then the step response was underdamped, and the 10% overshoot lifted the slab off the floor** — a 1-stud gap of daylight, reading as the wall leaping into the air at the end of its own entrance. Now **critically damped**, `y(a) = 1 - e^(-rate·a)(1 + rate·a)`: monotonic, bounded above by 1, the fastest arrival that never crosses the target. The general rule: *nothing that rests on the floor may overshoot upward — the floor is the thing it is arriving at.* Springy entrances for free-floating objects (the letter blocks) and grounded ones are not the same problem.

Verified client-side per the VFX standard, through the real `SpellExecutor` green-T2 cast path: `FIRST=197.50` (fully buried — the number that was 202.81 before the tell), held flat through 0.15 s, then 198.9 → 203.0 → 205.6 → 206.7 → 207.50 settled at 0.70 s, with `MAX == SETTLED == 207.50` and `DAYLIGHT = 0.000`. 4 anchors / 7 emitters counted on the client VM. Client screenshot shows the slab mid-emergence with dust at the ground line. See [[systems/SkillPipeline]] § Stone Wall, [[systems/VisualEffects]].

## [2026-08-08] ingest | Inferno rebuilt across three VFX lanes

Inferno (red T3) read as a firework rather than the game's heaviest spell. Root cause was **not** particle count — `impact_damage_t3` was already the biggest entry in `EFFECTS` at 86 particles — but that all four `VfxTemplates` emitters shared one soft round-blob texture. Fixed with three new flipbook templates (`FireFlame`, `FireSmoke`, `FireEmber`) and a rebuild spanning three of the four VFX lanes: the burst eruption, a new `_burning` status visual that puts flames on every limb, and a new screen-space lane.

New: `SkillEffects.handlers.burn` + `SkillConstants.BURNING_ATTRIBUTE` (render flag only — no damage, no debuff; the seam for a future fire DoT), `StatusVisuals/InfernoVfx` + `client/Vfx/InfernoVfxController`, `Shared/Vfx/ScreenImpact`, `VfxConfig.FIRE` (shared gradients + screen profile), `EmitterSpec.colorSequence`, and `EffectSpec.light` — declared in the type since Phase A and ignored by `spawnEffect` until now.

**Third-party Creator Store images do not load in this universe.** All sixteen "free" fire/smoke flipbook decals found via `search_asset` failed; `17703243127` works only because it is already in the universe inventory. `PreloadAsync` must be called with its *callback* form to see this, and the probe needs a known-good control id — a `Decal`-on-Part screenshot test is unreliable (our own good texture rendered blank, and one "fire flipbook" rendered a shirt template). Recorded in [[systems/VisualEffects]] § "VfxTemplates and the third-party texture trap".

Two defects caught in playtest, both from measuring rather than eyeballing: the Spelling Staff's `Handle` qualified as a limb (5.75 studs tall → largest girth on the rig → pinned to the rate cap), so a burning player was a torch rather than a bonfire — `collectLimbs` now skips `Tool` descendants as well as `Accessory`. And the burn's `PointLight` at brightness 6 / range 34 lit the whole arena orange; now 2.2 / 22.

Verified client-side per the VFX standard: 12 flame limbs + smoke + embers = 14 emitters, none on a Tool; `ScreenImpact` on the rising edge measured brightness 0.0765 / blur 6.80 / `CameraOffset` 0.378 (= profile x 0.85 distance falloff, matching the formula), settling to exactly 0; teardown leaves 0 emitters, no Highlight, no light. Skills suite 5/5, with `predicted_run_writes_nothing` extended to pin `_burning` on both sides (`authoritative wrote ... burning=true`). See [[systems/SkillPipeline]] § VFX Layers, [[systems/VisualEffects]], [[systems/SpellRegistry]].

## [2026-08-08] ingest | Stone Wall crumbles instead of blinking out

New `client/Vfx/BarrierCrumbleController`: when a Stone Wall's duration expires it breaks into a 5×4 grid of falling chunks with the same ground plume it rose out of, instead of the slab simply vanishing.

**No remote, no payload — destroying a replicated object is itself the broadcast.** `SkillVisuals.spawnBarrier` tags each slab with the new `SkillConstants.BARRIER_TAG`; `Debris` reclaims it on the server, every client's replicated copy dies with it, and `CollectionService:GetInstanceRemovedSignal` hands the controller the Part on the way out with CFrame, Size and Color still readable on the destroyed Instance. The collapse needs no description because the thing it describes was already replicated. Recorded in [[systems/VisualEffects]] as a general move: it is the attribute-driven `ShieldVfx`/`FreezeVfx` pattern with "gone" as the state.

Gameplay contract unchanged — rubble is `CanCollide = false`, so collision ends on the exact frame the slab dies and `durationSec` still means "how long the wall blocks".

Chunks are animated by hand rather than by the physics engine. Unanchored parts would need a collision group to stop twenty tumbling boxes shoving players around, and Roblox's 196 studs/s² drops them 24 studs in the first half second — the rubble would be through the floor before the break registered. Anchored parts on a chosen 105 studs/s² disturb nobody and can be told where the floor is, so the pile rests half-buried at the base. Topple speed and spin scale with starting height; release staggers bottom-up.

`SkillVisuals.barrierGroundDust` extracted so the rise and the crumble share one definition of the three-point plume rather than the controller re-deriving the span and the which-point-is-sounded rule.

Verified client-side: the removal signal does fire on the client for a server-destroyed replicated tagged Part (`slab=16, 10, 2 @ 245, 207.5, 26` read at removal), 20 chunks built, all resting at Y=203.31 — the computed rest plane — and the folder gone on schedule. That same trace caught the rubble sitting motionless for ~0.5 s before the fade began, reading as the effect having stuck, so lifetime/fade retuned 1.8/0.7 → 1.6/0.9 to start dissolving just as the last chunk lands. Client screenshots show early fracture with visible seams and chunks tumbling clear. `[BarrierCrumble] ready`, no warnings. See [[systems/SkillPipeline]] § Stone Wall — cracks and the crumble.

## [2026-08-08] ingest | Stone Wall telegraphs its collapse with cracks

`BarrierCrumbleController` now also owns the wall's warning: fracture lines spread across both broad faces through the last 2.5 s of its life, so the collapse is something a player can see coming and plan around. Same controller as the crumble rather than a second one — both write the same object's appearance on the same frames ([[concepts/SingleOwnership]]) and they are one effect told in order.

New `SkillConstants.BARRIER_EXPIRES_AT`, a `workspace:GetServerTimeNow()` stamp written before the slab is parented so it replicates with the Instance. It has to be that clock and not `os.clock()`/`tick()`: this is a deadline crossing the wire, and a per-VM clock would crack the wall on a schedule that looked plausible on the machine it was tested from and was minutes off on everyone else's — silently. Absolute rather than a countdown, so a client joining mid-life computes the right amount of cracking instead of starting its own timer at zero.

**Cracks snap in; they do not draw on.** The first version grew each segment's length over ~0.15 s and read as a pen stroke — stone does not tear slowly, a fracture is an instant event. Now each crack appears complete on one frame and what is gradual is the *count*: six fractures per face at spread-out moments with a mild ease-in, so the cadence tightens as the wall runs out of time. Geometry is fixed at build; the step function only toggles `Visible`.

Two Roblox specifics worth keeping. `GuiObject.Rotation` pivots about the element's **centre**, not its `AnchorPoint` — segments anchored at their left edge swung off their start points as they were sized, and the first cracks rendered as disconnected dashes; centre-anchoring and placing each segment at the midpoint of its run makes the pivot and the anchor the same point. And these are SurfaceGui line segments rather than a crack decal because third-party Creator Store textures here are a coin flip on loading, and one that never resolves leaves the wall with no telegraph and no error.

Verified client-side, sampling every frame: `steps=7 partialWidths=0`, the visible-segment count jumping 0 → 4 → 8 → 12 → 16 → 20 → 24 — exactly one four-segment fracture at a time, with no segment ever observed at a partial width. Fired at t-2.44, 1.89, 1.47, 1.27, 0.89, 0.59 against a 2.5 s lead. `_barrierExpiresAt` confirmed present on the client. See [[systems/SkillPipeline]] § Stone Wall — cracks and the crumble.

## [2026-08-08] ingest | Stone Wall cracks baked into an atlas instead of generated

Fixes cracks rendering off the side of the wall. The generator walked each fracture from a random base point with random headings and segment lengths, and nothing stopped that walk leaving the face — a crack starting near an edge and turning outward drew lines hanging in the air beside the slab.

Clamping a random walk was the wrong repair: steering it back straightens cracks against the edge, which is exactly where they most need to look natural, and reject-and-retry puts unbounded work on a frame. Replaced with `CRACK_PATTERNS`, ten authored fracture patterns in normalised face coordinates (x 0→1 left to right, y 0→1 top to base). Each is a list of strokes so a pattern can carry a trunk plus branches that join it. Points scaled to the slab cannot leave it, need no per-wall generation, and can be read and tuned.

Variety without risk: each face shuffles the atlas, reveals six, and mirrors each pattern at random — `1 - x` stays in range whenever `x` does, so two walls side by side don't fracture identically and no mirrored point can escape the face.

Two layers enforce the invariant rather than trusting it. A startup pass warns on any atlas point outside `[0, 1]`, so a future authoring slip fails loudly at load instead of silently in a match. And the segments sit under a `ClipsDescendants` container: segments have *thickness*, so one lying along an edge would still put half its width past it, and clipping makes staying on the slab something the engine guarantees rather than something the author remembered.

Verified client-side: canvas 640×400 for the 16×10 slab, 2 crack canvases both clipping, 40 segments, **worst overhang 2.3 px = 0.06 studs** — under half a segment's thickness, and clipped. No validator warnings, so every authored point is in range. Screenshots show fractures well inside the face at both one-crack and multi-crack stages. See [[systems/SkillPipeline]] § Stone Wall — cracks and the crumble.

## [2026-08-08] ingest | Cracks moved onto the crumble's seam lattice

The crack telegraph and the collapse it telegraphs disagreed. Cracks were authored freehand in normalised face coordinates while the slab breaks into a 5×4 grid of boxes, so every fracture line promised a break the crumble then ignored, and the crumble opened straight seams the cracks had said nothing about. Fine on a still wall, wrong the moment it came apart.

`CRACK_PATTERNS` re-authored in **seam-lattice coordinates**: a node is `Vector2.new(column, row)` on the crumble's own grid, column 0→`COLUMNS` left to right, row 0→`ROWS` base to top, and consecutive nodes must be neighbours — so every run lies along a line the wall actually parts on. `COLUMNS`/`ROWS` are now shared by both halves, and that coupling is the point rather than an accident.

The lattice also subsumes the bug the freehand atlas was itself written to fix: a node is in bounds by construction, so there is nothing left to steer or reject. Only the jag can leave the face, and it is clamped before it is applied.

Jag, not curvature: each seam run is cut into three sub-segments whose interior joints are shoved perpendicular by up to 0.35 studs, so the pattern doesn't read as a drawn-on grid — but run *endpoints* stay on the node, which is what keeps runs meeting, branches landing on their trunk, and cracks arriving at the corners the chunks part at. Segments are drawn overlong by their own thickness (half each end) because two rotated rectangles meeting at an angle leave a wedge of daylight on the outside of the turn, and the jag puts a turn at every joint.

Validation upgraded from "point in `[0, 1]`" to "whole-number node inside the grid, and each step a Manhattan distance of exactly 1" — a diagonal step cuts across the middle of a chunk, which is precisely what the lattice rules out.

Verified by measurement against a drawn wall: **every segment endpoint within 13.85 px of a seam on a 14.0 px jag budget, zero strays**, where the freehand atlas put **41 of 78 endpoints off-seam, worst 48.9 px** — most of a chunk away from any line the wall breaks on. Screenshot against a seam-grid overlay confirms the cracks ride the grid. See [[systems/SkillPipeline]] § Stone Wall — cracks and the crumble.

## [2026-08-08] ingest | Crack reveals made non-overlapping

Follow-up to the seam-lattice move. Six cracks are revealed per face, and two laid along the same seam don't read as two cracks — the second to appear lands on the first and mostly thickens it, so a fracture that should have been its own event is spent for nothing.

Fixed at both ends. `chooseCracks` picks greedily against the runs already claimed, considering both orientations so mirroring becomes a way out of a clash rather than another source of them, and taking the *first* candidate that collides with nothing rather than the best of all of them — which keeps the pick random while the lattice has room and only compromises once it doesn't.

That alone wasn't enough: a plain shuffle retraced **29%** of the runs it drew, the greedy picker got it to **13%**, and neither ever produced a clean wall, because ten base-rooted paths over six base runs cannot be disjoint. So the atlas was re-authored to be **pairwise edge-disjoint**, checked at startup rather than trusted — a shared run is invisible in the source and only shows up as a fracture that appears and changes nothing.

The first disjoint set then exposed a second rule. Four of its patterns lived on the outer columns, and *because* they were disjoint they stacked end to end into unbroken lines up both sides, framing the slab like a picture. Those seams are the wall's own silhouette, so a crack drawn on one reads as an outline, not a fracture. **Nothing may travel along an outer edge** — reaching one is fine — and the validator now warns on it. Final set: four cracks climbing from the base, two low bed joints crossing them, four rooted higher on a joint or reaching in from an edge.

Verified over 2000 generated walls: **zero retraced runs, 100% clean, mirroring still applied to 51% of cracks**; validator reports no off-grid node, non-adjacent step, outer-edge run or shared run. Screenshots of three independent draws show cracks spread across the whole face with no outline effect. See [[systems/SkillPipeline]] § Stone Wall — cracks and the crumble.

## [2026-08-08] ingest | Stone Wall cracks got a sound

Each fracture now snaps audibly as it appears, gated by `CRACK_SOUND_ENABLED` in `client/Vfx/BarrierCrumbleController`. Off is a supported state rather than a broken one — the cracks are the telegraph and the audio only makes it harder to miss for a player facing away. The switch is there because six snaps suits one wall and might get busy with several standing at once, which is a judgement for a real match.

Counted per stagger slot, not per crack. Both faces draw their own fracture for each slot, so keying on the crack would hit twice for every one a player perceives; the controller fires at the earlier of the pair, so a crack is always on screen when it sounds. `cracking[barrier]` grew from a segment list to a `CrackState` carrying `moments` (sorted, one per slot) and `played`.

The catch-up case has its own rule: a client joining a wall partway through its lead window draws every crack due by then on its first frame, so however many moments land in one frame only one sound plays. Otherwise that player's arrival is announced by a burst of noise describing a wall that, to them, merely already looks cracked.

`SFX.stoneCrack` + a sound-only `wall_crack` EffectSpec, played via `spawnEffectAtPoint` so the audio config sits in VfxConfig with the rest instead of a hand-built Sound in the controller. spawnEffect already plays audio outside its emitters guard, so an emitter-less spec works as-is. Shares an asset with `impactFreeze`/`shieldBreak` — the only sample in the inventory that snaps rather than thuds — at 0.55–0.70 against their 0.90–1.05 and 0.80–0.92, since ice cracks bright and stone cracks dull. Default attenuation, deliberately: a crack matters to whoever is behind the wall.

Verified on the client with the lead window driven open by a local rewrite of the expiry attribute: **6 snaps for 11 crack reveals** (the pairing working), **6/6 coinciding with a reveal, worst gap 0.016 s**, pitch spread 0.56–0.68 across one wall, volume 0.45, anchor `SkillEffectAnchor`, default EmitterSize 10. Asset preloads (`IsLoaded=true`, 0.39 s → 0.70 s at 0.55 speed against a 0.75 s anchor, so no clipped tail) and the console is free of sound-load errors. See [[systems/SkillPipeline]] § Stone Wall — cracks and the crumble.

## [2026-08-09] ingest | Fireball's impact rebuilt on Inferno's fire

`impact_damage_t2` now draws the same three flipbook layers as `impact_damage_t3` — `FireFlame` / `FireEmber` / `FireSmoke` over the shared `VfxConfig.FIRE` gradients — replacing the single 38-particle `ImpactBurst` splash. Same reason the T3 rebuild gave on 2026-08-08: the round-blob texture reads as a firework at any particle count, and a fire school whose tiers use unrelated effects doesn't read as a ladder.

**Scale and duration are what separate the tiers, not the templates.** T3 is a detonation that hands off to a 3 s burn (`StatusVisuals/InfernoVfx`); T2 has no burn lane at all, so its flames must be gone almost as soon as they arrive or the hit reads as a status that never applied. Every lifetime is roughly half its T3 counterpart, the smoke tail is cut hardest, and `totalDurationSec` is 1.2 against 2.5. Fireball also lands far more often than Inferno — a 2.5 s plume per cast would leave the arena permanently hazed. The flame peaks at 5 studs (under the 7-stud impact radius) and spreads at 110° rather than T3's 70° column, because a projectile bursting on contact should spread more than it rises. Added the `light` flash at brightness 3.5 / 0.28 s against T3's 6 / 0.45 s.

**The audio ladder is deliberately not shared.** T2 keeps the pitched-down `impactDamage` hit rather than adopting T3's `impactHeavy` boom — the visual vocabulary is shared, the *weight* is not, and a Fireball that booms like the 50%-max-HP nuke would flatten the ladder the tiers climb. `ScreenImpact` likewise stays T3-only; it hangs off the `_burning` attribute in `InfernoVfxController`, not off the impact spec, so it needed no guard.

Verified client-side in a playtest by calling `spawnEffect` on the local HRP from the Client VM and capturing the render — flame, embers and smoke all present, visibly a smaller and briefer version of the T3 eruption captured back-to-back for comparison. Both captures show the same tan square sprites from the ember/smoke templates; that artifact predates this change and is Inferno's too. See [[systems/VisualEffects]] § "The red school's impacts share one vocabulary".

## [2026-08-09] ingest | Fireball's blast scaled up, ground disc removed

Follow-up to the entry above, and the two halves are causally linked. `impactRing` is a new `projectile` delivery param in `SkillDelivery` — default true (every existing splash spell is untouched), false skips `SkillVisuals.spawnShockwave` while keeping the splash damage and the impact burst. The burst then anchors to a throwaway `spawnEffectAtPoint` anchor rather than to the ring, which is also the path that survives a client not having replicated a Part created this frame. Fireball is the only spell setting it: once its impact drew Inferno's fire, the neon disc under it read as a flat decal laid on the floor rather than part of the same event. `impactColor` went with it — that param only ever tinted the ring.

**The disc was the only thing drawing the blast's exact reach**, so removing it is a real loss of radius legibility, and `impact_damage_t2` grew to cover for it. Growth is as much in spread as in size: `spreadAngle` 130°/160°/140° across flame/ember/smoke against T3's 70° column, flame `emitCount` 24 → 36 and peak size 5.0 → 7.0, embers 30 → 44, smoke 10 → 14, light 3.5 → 5.0. Flame lifetime went 0.28–0.50 → 0.32–0.58 because particles that large hitting full transparency in a quarter second read as switched off rather than burnt out; `totalDurationSec` 1.2 → 1.25.

**Tier headroom is the thing to watch.** T2's flame now peaks at 7.0 against T3's 7.5, so footprint barely separates them and the ladder rests on duration, ember/smoke volume and the light instead. Noted on both pages: if Fireball starts reading as interchangeable with Inferno, scale T3 up rather than pulling T2 back down.

Verified on a client, both branches. A real `SkillDelivery.deliver` of the registry's Fireball produced **0 `SkillShockwave` and 1 `SkillEffectAnchor`**; an otherwise-identical probe spec with `impactRing` left unset still produced **1 ring**, so the default path is intact. Captured a live detonation on open floor from an elevated three-quarter angle where a ground disc would be unmistakable — none present, and the fire bloom covers the impact area. See [[systems/VisualEffects]] and [[systems/SkillPipeline]] § `impactRing`.

## [2026-08-10] ingest | Phase 5.7 stages 1–2 — the Spelling Staff is gone, blocks are tapped

Block input moved off `Tool.Activated` onto an always-mounted `UserInputService` handler (`src/client/BlockTapController.client.luau`), then the staff, `LetterBlaster`, `BlockShoot.muzzlePosition`/`resolveHandle`, `broadcastShot` and the whole `src/StarterPack` tree were deleted (commits `be2b1a2`, `14881d9`; net −337 lines). The server contract is untouched — `ConsumeBlock` still takes one argument and `BlockShootValidation` still runs the same three checks.

Two findings worth carrying forward. **`gameProcessedEvent` is load-bearing**: `Tool.Activated` suppressed clicks over GUI for free, a raw `InputBegan` handler does not, and without the guard every spell-button press also pops the block behind it — proven by A/B with the GUI as the only variable. **The `WordBuffer` append is optimistic and unacknowledged**, so in PvP the loser of a same-frame race for a block keeps a phantom letter all round; latent in the staff build too, unreachable in solo play, scheduled as stage 4.

Also emptied `GameConfig.DEV_AUTO_EQUIP_TOOL` (core input no longer depends on a dev helper firing), removed the now-pathless `StarterPack` mapping from `default.project.json`, resolved the duplicated fizzle `SoundId` (`VfxConfig.SFX.fizzle` is now the only copy), and simplified `VfxController.resolveStaffTip` → `resolveCastAnchor` — its Tool walk could never succeed again, so casts now visibly originate at the caster's chest rather than a staff tip.

Pages updated: systems/LetterBlaster (→ REMOVED record), systems/BlockShoot, systems/AudioSFX, systems/Tutorial ("shoot"→"pop", dropped the equip step), systems/VisualEffects §2.1, systems/HUD, systems/SpellCastService, systems/Tests, design/tap-to-pop, design/build-plan, index. Dated audit entries in design/client-server-boundary and design/system-audit-2026-06 left as-is — they are history, not description.

## [2026-08-10] ingest | Phase 5.7 stage 3 — block pop + collect stream

A consume is visible again, and says more than the beam it replaces. `block_pop_{red,green,blue,wild}` bursts (resolved by `VfxConfig.resolveBlockPopId`) plus a new `VfxBroadcast.collect` kind that streams the block's mana onto the player who took it — the PvP attribution cue. Drawn by the popper on the frame they click and by every other client from the broadcast, out of one shared `collectStream` module so the two can't drift.

**The destination is a `collectorUserId`, not a Vector3.** A frozen endpoint funnels into the ground the collector already left; an Instance hits the nil-arrival race and breaks on respawn. Re-resolved per client per frame instead, and failing to resolve mid-flight just ends the stream. Verified against a **moving** collector — endpoint-to-HumanoidRootPart gap 0.00 studs across 25 frames while the character travelled 19.2 studs. A stationary test passes with the bug present, so this one has to be driven moving.

Flight (0.4 s) is deliberately **longer** than the 0.25 s tap cooldown. The first instinct was to fit it inside the cooldown to avoid overlap, but overlap is the correct read: several streams converging says "that player is banking letters fast", which is the tell the cue exists to give. `VfxConfig.PERF.maxBlockPops` — which already existed as a reserved knob — bounds cost instead of duration. No anchors or attachments leaked after the flight.

**Still owed: the two-client check.** Only the predicted local draw has been exercised; the broadcast receive path (`WorldVfxController`'s `collect` handler) has not been seen by a second client. Same outstanding item as Phase 5.6 Stage 4.

## [2026-08-10] ingest | Phase 5.7 stage 4 — contested blocks, phantom letters closed

The `WordBuffer` append has always been optimistic and unacknowledged. The server half of a same-frame race for one block already worked for free (the first `Destroy` unparents it, so the second request fails validation); the client half did not, so the loser kept a **phantom letter** all round — one they never got, holding a slot and eventually paying out energy on Memorize. Latent since the staff build, unreachable in solo play, routine in PvP.

**The reply carries a client-minted request id, not the block.** Echoing the block was the first implementation and it is wrong in exactly the case that matters: losing a race means the winner has already destroyed that block, and an Instance reference to a destroyed object hits the same nil-arrival trap `playOn` documents — so the rollback would have no-opped in the one situation it exists for. Caught before shipping by asking what the block reference actually is at rejection time. A number always survives the trip; the id is type-checked, echoed, never used for a lookup.

Rollback is `WordBuffer:removeLastMatching`, not "pop the last slot" — the round trip is long enough to have tapped two more blocks, and a remembered index goes stale as soon as `reorder`/`remove` runs. No match is a deliberate no-op (the player may have destroyed the tile themselves). Six unit cases added; verified live end-to-end at `[N,Y,W,T]` → reject the older W → `[N,Y,T]`, so a letter appended *after* the rejected one survives.

**Cosmetics split rather than both gated behind confirmation.** The burst stays predicted — it remains true even when you lose the race, because the block popped either way — while the stream is drawn only from the server's confirmed branch, since attribution is a hit-marker-class claim `CastAction`'s prediction contract forbids this layer from asserting. A stream you did not earn is never drawn, with no cancellation logic.

Two harness lessons worth keeping: Rojo syncs into the **Edit** DataModel, so edits made during a running playtest never reach it (stop and restart, or you test stale code); and deferred `BindableEvent` delivery does not flush on a bare `task.wait()` inside an injected `execute_luau` chunk — `RunService.Heartbeat:Wait()` does. The latter also fixed latent flakiness in the pre-existing WordBuffer change-count assertion.

## [2026-08-10] ingest | Phase 5.7 — collect stream motes (third layer)

The sparkle cloud: 8 block-coloured points pulled off a shell around the block and drawn into the collector, on top of the ribbon and the arrival taper. Completes the layered cue the stage-3 design set up.

Each mote rides a quadratic Bézier whose endpoint is **re-read every frame** from the collector's HumanoidRootPart — same reason the payload carries a userId rather than a position. A curve baked at spawn arcs gracefully into empty ground while the player runs out from under it. Per-mote flight is jittered **shorter only**: the stream is torn down when the ribbon lands, so a mote granted a longer flight would be destroyed mid-air short of its target. That also orders the events correctly — sparks land, then the connection winks out.

One `Heartbeat` connection drives the ribbon and all its motes. Per-mote tweens or connections would mean ~100 independent schedules for a 0.4 s effect at a dozen concurrent streams; this is the single-driver shape `LetterBlockAnimator` already uses for the whole block field.

Degradation is ordered by what it costs: motes thin proportionally 8 → 3 as concurrent streams approach `PERF.maxBlockPops` and drop entirely past `MOTE_VISIBLE_DISTANCE`, while the ribbon is never dropped short of the whole-stream cap. Losing motes costs flavour; losing the ribbon costs attribution. Thinning is proportional rather than a threshold, because streams that randomly do or don't have motes reads as a bug where a uniformly sparser fight does not. The local player's own stream is exempt from both — one stream, and it is the feedback for their own input.

Measured against a moving collector: 8 motes peak, alive across 24 frames, 34 distinct sizes in flight (stagger and shrink both live), 0.27-stud closest approach to the HumanoidRootPart, 0 instances left behind.

## [2026-08-10] ingest | fire projectiles — bodies, trails, and a dead `rate`

Asked to make the fire projectiles "look better than a square block". They were a square block: an axis-aligned neon cube with **no trail at all**. `projectile_red_t1/t2/t4` were authored with `durationSec` and no `rate`, and every template in `VfxTemplates` ships `Rate = 0` — so `spawnEffect` set `Enabled = true` on an emitter that could never emit. Silent, unlogged, months old. See systems/VisualEffects § "A rate-based entry must state its `rate`"; that trap will catch the next rate-based entry too.

Rebuilt on the `FireFlame`/`FireEmber`/`FireSmoke` flipbook layers the impacts moved to in August, so the red school reads as one thing from muzzle to blast. New **`VfxConfig.PROJECTILE_BODIES`** table, keyed by the same `cosmeticEffectId`, owns the *solid* — shape, stretch, core colour, Trail, light — while `EFFECTS` under that key owns the particles. Kept out of `EffectSpec` because `spawnEffect` has no business knowing a shot has a shape. Per the design call: Fireball is an orb, Firebolt / Volley / both bosses are comet heads. The Brain and Wizard volleys had no in-flight cosmetic at all before this.

Four things only a screenshot could find. **`Shape = Ball` with non-uniform `Size` renders a round sphere**, not an ellipsoid — the first pass set `Size.Z` to 3.4× and every bolt was still a circle; elongation needs a `SpecialMesh`/`Sphere`, and it was only visible after stripping the flame off to see the bare silhouette. **Neon clips near-white to white**, so cores set to `FIRE.flame`'s white-hot birth colour rendered as flat white discs — the core has to carry the orange and the particles the white. **A Trail's gradient runs along its length**, not over a lifetime, so reusing `FIRE.flame` dragged a pale band behind every shot. And **density must be judged at the real speed** — a probe at 2.5 studs/s piles every particle on one spot and reports a correct entry as broken.

Also fixed: a dying shot used to erase its own trail back to the muzzle, because destroying the Part destroys the Attachment and an Attachment's death kills every particle already emitted from it. `CosmeticProjectile.retire()` now hides the core, disables the sources and lets `Debris` collect the shell ~1.6 s later. Rendered size stays strictly cosmetic — shield-contact padding still reads the gameplay `params.size`, never the drawn body.

Verified end-to-end on a real Brain volley (server-fired → `ProjectileVfxEvent` → client-drawn), 16 concurrent cosmetics each with the bolt mesh, trail and live emitters. Client-rendered proof, not server logs.

Pages updated: systems/VisualEffects (two new sections + banner), systems/SkillPipeline (delivery-visuals row).

## [2026-08-10] ingest | Tap reach raised, then the real cause found: a screen/viewport aim mismatch

`MAX_RAYCAST_DISTANCE` went 200 → 1400 after measuring the arena at 240 × 259 studs (diagonal ~353) with the farthest block 320 studs out — genuinely past the old raycast *and* the old 300-stud server bound. The complaint survived the raise, which was the real signal: `BlockTapController` had inherited LetterBlaster's `ViewportPointToRay` while switching the point to `input.Position`, mismatching the two mouse coordinate spaces by one GUI inset (58 px = 7.7° = 0.135 studs of miss per stud of range). Effective reach was ~30 studs regardless of the constant. Fixed to `ScreenPointToRay`; verified against `Mouse.Hit` (0.00 studs error), by sweep (buggy pairing hit 0/40 on-screen blocks, fixed 18/40, rest occluded) and by a live click at 303 studs. See systems/BlockShoot § Aiming.

## [2026-08-10] ingest | Tap reach back to 200

Reverted the same-day 200 → 1400 raise now that the aim bug it was chasing is fixed. 200 is LetterBlaster's original value and is deliberately under the ~353-stud arena diagonal: the far edge of the field stays out of reach by design, and the derived 300-stud server bound stays a real anti-grief limit rather than a formality. See systems/BlockShoot § Reach.

## [2026-08-10] ingest | Energy-ceiling ledger redesigned into validated memorize

Phase 5.4's last undelivered item was re-examined before any of it was built, and the decided design was replaced. The ledger would have credited each consumed block `letterValue x 3` and rejected casts exceeding the running bound. Worked against the real constants — `LetterBlasterConfig.COOLDOWN` 0.25 s, Scrabble-weighted mean letter value ~1.9, uniform colour split — the ceiling accrues ~7.6 per colour per second and pins at `CAP_PER_COLOR` (60) within about eight seconds, which is at or above every entry in `TIER_COSTS`. For any actively-shooting client the check passes unconditionally.

**The failure is informational, not numerical, and that is the whole argument.** The x3 is `LENGTH_MULTIPLIER_EPIC`, the smallest multiplier that cannot reject a player who genuinely spells a 9-letter word — so the bound is already as tight as its inputs permit and cannot be tuned into usefulness. It catches a cast-spam bot, which `RateLimiter` largely handles, and misses the cheat anyone would write: shoot blocks normally, produce traffic indistinguishable from real play, never memorize, cast freely. In a word game that makes the premise optional.

Reframed from "how do we bound energy" to **"does the server ever learn a word was spelled?"** — the question every option is a different answer to. Chosen: **validated memorize.** The server keeps a per-player multiset of letters consumed since that player's last memorize (26 letters x 3 colours = 78 integers), a new remote carries the word, and the server validates against [[systems/Dictionary]] and credits exact `EnergyEconomy.splitByColor`; `spec.cost` is debited per accepted cast. Memorize clears the *entire* held set rather than the word's letters, mirroring `MemorizeAction.tryMemorize` draining the whole buffer — which also handles double-tap-discard with no second remote, since discarded letters clear on the same event the client cleared them, and any resulting superset is the safe direction.

Two problems from the ledger design vanish rather than getting solved: `MAX_LETTER_VALUE` is not needed because credit is exact (fortunate — no such constant exists in `src/`), and [[systems/Wildcard]] needs no special case, since the claimed word carries resolved letters and held stars cover any letter during the coverage check.

Two couplings to Phase 5.7 found while designing, both load-bearing. Stage 4's consume-rejection rollback (`reject()` echoing the client-minted request id, `BlockTapController.onRejected` calling `WordBuffer:removeLastMatching`) closes the one false-reject path this design had, keeping client buffer and server held-set in sync by construction — the residue is only a reply lost past `PENDING_TTL_SEC`. And PvP moves the whole item's stakes: the standing justification for deferring it was "a self-cheat in a PvE game, not a way to grief other players", which stops being true. That caveat in [[design/build-plan]] Phase 5.4 has been corrected rather than left standing.

Deliberately **not** closed: banking, where a client bypassing the mind-full gate shoots far past the 12-slot cap between memorizes. A hard cap on held-set size would reject a legitimate player who discards aggressively, so the high-water mark gets logged and tightened against evidence instead. Ships in **shadow mode** — compute the verdict, log it, reject nothing — flipping to enforce once the friends playtest shows zero false positives.

Not yet built. Pages touched: [[systems/SpellCastService]], [[design/build-plan]].

## [2026-08-10] ingest | Phase 5.7 stage 5 — hover affordance (glow scope reduced)

Built the hover outline; dropped the planned in-range glow on every reachable block. Roblox renders a bounded number of Highlight instances (~31) against 40 blocks in the arena, and "which of these twenty can I reach" is not a question players ask — one highlight under the cursor answers it and shows where reach ends. Three states: block tint + white outline (poppable), grey (out of reach or mind full), off. First build tinted the outline with the block's own colour and was invisible; every property assertion passed and only a screenshot caught it, which is the CLAUDE.md presentation-verification rule earning its keep again. Reach needed no retune and the hardening fixture derives from the constant. See systems/BlockShoot § Hover affordance, systems/LetterBlock § Color tints, design/tap-to-pop stage 5.

## [2026-08-10] ingest | Phase 5.7 stage 6 + collect-stream receive path verified

Wiki sweep: client-server-boundary's LetterBlaster row cited two deleted files and is now BlockTapController at its real line; index and tap-to-pop frontmatter still promised the in-range glow that stage 5 replaced with a hover outline. Plans, dated audits and changelog entries left as written. Also closed the two-client verification outstanding since Phase 5.6 — testable with one client because BlockTapController never draws the stream locally, so anything on a client came over the wire. A server-side VfxBroadcast.collect produced 1 anchor + 8 motes on the client; an absent collectorUserId produced nothing, no error and no orphaned anchor (the player-leaves-mid-flight case). Still unshown: a stream funnelling at another player's character, though resolveCollector has no local-player branch so it is the same code with a different Player. See systems/BlockShoot § Stream layers.

## [2026-08-10] ingest | Validated memorize built and shipped dark

Implements the design decided earlier today. New `server/Economy/`: `EnergyLedger` holds, per player, the letters consumed since their last memorize plus a per-colour earned-minus-spent ceiling; `EconomyConstants` carries the `ENFORCE` flag; `EconomyService` owns the new `ReportMemorize` remote and the ledger lifecycle. Credit hooks the accepting branch of `BlockShootService` (which already read the block before destroying it — only the letter was being discarded); the price check and debit sit in `SpellCastService`. Client side, `client/EconomyReport` is the single seam every memorize goes through, so the wire format exists once and a new call site cannot silently skip the report.

`MemorizeAction.scoreTiles` extracted so client and server price a word with the same code. Two implementations of "what is this word worth" would drift, and the server's copy is only useful while it agrees with the client's on every honest play.

**The client never names its own word.** The payload is the raw buffer tiles with wildcards still `*`; the server checks those against the blocks it watched that player take and then resolves the word itself. A client that pre-resolves its star is naming a tile it does not hold, and fails coverage — asserted in the suite.

Three decisions worth keeping. Memorize clears the **entire** held set rather than the word's letters, mirroring the buffer drain and handling double-tap-discard with no second remote; any resulting superset leaves the server holding more than the client, which is the direction that cannot reject honest play. A fizzle is distinguished from a coverage failure by an explicit `fizzle` flag, because shadow mode's whole output is its failure log and a player mistyping FROG as FRGO must not read as an exploit. And the debit runs *before* the remaining target checks, since the client's predicted run has already drained its reservoir by the time the relay arrives — a server that only charged for casts which fully landed would drift permanently richer than the client it is pricing.

Banking is deliberately left open: `HELD_BANKING_LOG_THRESHOLD` is a reporting threshold and explicitly not a cap, because refusing consumes past a limit would reject a player who discards aggressively, and rejecting real play is the one thing this design may not do.

Verified: suite `Economy/ledger_prices_a_cast` 1/1 across 12 scenarios, including *shooting alone earns nothing* — the assertion the rejected energy-ceiling ledger would have failed, pinned so a regression toward it fails loudly. Live wire check from the Client VM produced `would reject memorize ... claimed 1 x A/red, holds 0` with nothing refused, confirming shadow mode end to end. One test bug found and fixed en route: `D*G` was pinned to `DOG`, but every candidate scores identically so `resolve` returns whichever it finds first (`DIG`) — the assertion is now a shape, not a tie-break the suite has no business owning.

**Owed:** the happy path end to end. Tapping real blocks and watching the credit land needs actual tapping rather than injected Luau, so the credit path is proven by the suite and not yet in a live session. `ENFORCE` stays false until it is.

Noted at the dev seam and on the system page: `DevDebug`'s `[` conjures letters without consuming a block, so every dev memorize logs a coverage failure. Those are not findings.

Pages touched: [[systems/SpellCastService]].

## [2026-08-10] ingest | Phase 5.7 recorded in build-plan; EffectSpec.anchor union corrected

Two items deferred while a parallel session held the files. **build-plan**: Phase 5.7 marked complete with a stage→commit table, stages 5 and 6 filled in with what actually shipped (hover outline not in-range glow; reach raised then reverted once the coordinate-space aim bug surfaced), stage 3's "two-client check still owed" resolved to what one client could establish, and a changelog entry for the divergences. **VfxConfig**: `EffectSpec.anchor` still declared `"casterStaffTip"` while two entries assigned `"caster"` and `"blockPosition"` — neither a union member, so this was a live strict-mode type error. Union is now `"caster"`, the block-pop entry uses the existing `"worldPosition"`, and the field carries a note that nothing reads it. That is why it rotted quietly: descriptive metadata with no consumer cannot fail loudly. Stale mirrors in systems/VisualEffects (type block, two example specs, and the anchor-resolution row describing a walk to a deleted Tool) updated to match.

## [2026-08-12] ingest | Phase 5.8 — hold-to-charge tier selection

The game shipped four spell tiers per colour and no way to pick one: a tap fired whatever was affordable, so "save big, fire small" — the decision the spell economy is built around — was unreachable in-game. The design doc's answer since the first pass was a drag-from-reservoir tier menu, never built. **Superseded, not deferred**: a menu opening over the arena hides the arena, in a game whose other two verbs are single taps. Press the panel, hold to climb, release to fire. The old menu's rationale is kept in [[design/gameplay-loop]] as superseded history, because it is still the reason the cast lives on the reservoir at all — and because what it was better at is worth naming: it was a *legend*, and notches plus a numeral teach a first-time player less than a list of named tiers did.

**Mana flows; the thresholds are the costs.** `chargeTimeFor(tier) = (cost − T1 cost) / MANA_FLOW_PER_SEC`, so there is no second tuning table and T4 reads as a commitment for free — it costs 8× a Firebolt and takes 8× as long to pour in. One constant is the whole feel lever.

**Reserve, spend on release** is what kept the blast radius small. The reserve band and counting-down numeral are a promise, not a debit; `castSpecific` drains one tier cost on release. So cancelling is free, there is no refund path to get wrong, and [[systems/EnergyReservoirs]] needed **zero** changes — its `:drain` is all-or-nothing by contract and a reservation model would have meant inventing a second, partial one.

The orb needed a new lane. `spawnEffect` returns nothing and bakes its duration at author time; its only sustained branch is a `task.delay` flipping `Enabled = false`. There is no handle to grow or stop, and a charge has no author-time duration. So: `StatusVisuals/ChargeOrbVfx` copying `ShieldVfx`'s shape, driven by `_chargeColor`/`_chargeTier` on the character — which is what makes "every player sees your windup" nearly free, since the rig is server-owned and the attributes replicate without a fan-out remote. **The attribute write order on `end` is load-bearing**: tier first, colour second, because the controller reads the tier on the frame the colour clears to tell a cast from a cancel. Clearing colour first would make every cast look like a cancel.

Two smaller calls worth keeping. The ceiling pulse is an overlay Frame, not a `UIScale` tween, because `playAffordBounce` already owns the panel's `UIScale` — [[concepts/SingleOwnership]] applies to GUI properties too. And the fill bar's `UIGradient` had to stop carrying hue: it was a `ColorSequence` of the panel's own colour multiplied over an identical `BackgroundColor3`, and `TweenService` cannot tween a `ColorSequence`, which made the below-T1 desaturation inexpressible as a tween. Gradient is now a neutral ramp.

Verified live: 15/15 `CastAction/__tests` (six new, expressing holds as `chargeTimeFor(t)` so they survive the retune that is coming); a tap on 40 mana drained 5 and a 2.5 s hold on 15 mana drained 10, which is the ceiling clamp and the tap-is-T1 change in one pair; a drag-off cancel left the reservoir at 40 with no orb, no motes and no attributes. The orb was checked **from the Client datamodel against a rig the local player does not own** — server-written attributes on the Boss produced a client-rendered orb, welded, tinted, with its emitter and light — which is the second-client path without a second client, per the § Player-Facing Output rule. 20 charge cycles left zero orphans.

**Owed:** the feel check. Whether 1.75 s reads as commitment or as lag is not a thing tests can answer, and `MANA_FLOW_PER_SEC` is expected to move.

Pages touched: new [[systems/ChargeCast]]; [[design/gameplay-loop]], [[design/build-plan]], [[systems/CastAction]], [[systems/HUD]], [[systems/VisualEffects]], [[systems/SpellCastService]], [[index]]. Corrected while there: HUD's file list still carried `ReservoirBarsBuilder`/`Config` as `[unused]` entries — both were deleted in the Phase 4.8 R-2 cleanup — and omitted `ReticleBuilder`/`ReticleConfig`, which exist.

## [2026-08-12] ingest | Spell cast panels became circles

Follow-up to the 5.8 hold-to-charge landing. The three cast panels are now discs: mana fills outward from the centre, the tier thresholds are concentric rings (a `UIStroke` on a circular Frame — the cheapest true annulus the engine offers), the reserve is an annulus eaten off the fill's outer edge, and the ceiling pulse is a rim halo instead of a wash. Rationale is affordance: a bar reads as a meter you watch, and press-and-hold needs a panel that reads as something you push — which also lines the column up with the DASH button below it, already a circle.

The spell name came off the panel (no room inside a disc) and the numeral moved from the top-right corner to the centre, since a circle's bounding-box corners are empty space outside the disc. `FILL_RADIUS_EXPONENT = 1` keeps the bar's cost curve exactly — rings at 8.3/16.7/33.3/66.7% of the diameter, verified live to four decimals — at the cost of the disc looking emptier than its numeral, and of T1/T2 rings small enough to sit under the numeral. That is the trade the exponent exists to reverse. Rings are dark rather than white: they spend their life on top of a lit fill, where white on bright is nothing.

Two ideas filed rather than built: an **arc gauge** (mana around a 270° ring — linear encoding *and* readable tick spacing, but needs the two-half rotation mask), and a **spell name label above the charge orb**, with its known weakness recorded — an orb only exists during a charge, so it can never teach the roster before you press. See `systems/ChargeCast` § What the circle encodes, `systems/HUD`, `ideas`.

## [2026-08-12] ingest | Spell name label on the charge orb

The name that came off the cast panel when it became a circle is back, on the orb instead of the HUD. A `BillboardGui` over the charge orb reads the spell the current tier would fire — `Firebolt` → `Fireball` → `Volley` — popping in from zero scale on each crossing (`Back, Out`) and dissipating upward on release. Remote observers get it for free: `ChargeOrbVfx.setTier` resolves the name from the entry's own colour, and `ChargeOrbController` already drives `setTier` off the replicated attributes, so the PvP read needed no new wiring.

Four things pinned in the code and on the page. `AlwaysOnTop` is off — a label that reads through a wall turns a tell into a wallhack. `MaxDistance` is 120, inside the orb's own visibility, so distant opponents read *that* you are charging, not exactly what. The GUI hangs off the **head** rather than the orb, because the 0.3 s dissipate outlives the orb's 0.16 s release flash. And `spellNameFor` bounds the tier with `tierCount` rather than `getSpell` alone — `getSpell` validates against the roster maximum of 4 while green tops out at 3, so `getSpell("green", 4)` passes validation and returns nil; the same off-by-one the tier rings dodge.

Idea moved from Open to Shipped in `ideas`, with the weakness it was filed with left standing: the label only exists during a charge, so it still cannot teach a new player the roster *before* they press. That half of the legend gap is still open and still belongs to `systems/Tutorial` — recorded in `design/gameplay-loop` rather than quietly closed. See `systems/ChargeCast` § The name label, `systems/VisualEffects`.

## [2026-08-12] ingest | Charge timing retuned, MANA_FLOW_PER_SEC 20 -> 5

First pass at the feel check owed since 5.8 shipped. Holds are 4x longer: T2 goes 0.25s -> 1s, T3 0.75s -> 3s, T4 1.75s -> 7s. T1 stays a tap at any rate, because `chargeTimeFor` measures cost *above* T1.

The lever behaved as designed — one constant moved and nothing else had to. The HUD rings, the orb growth curve, the reserve band and the six `CastAction/__tests` charge scenarios all derive from `chargeTimeFor` rather than from literal seconds, so the suite still passes unchanged and no second tuning table drifted out of step.

What did need updating was prose: the constant's own comment and four wiki pages quoted the old table. Fixed in `systems/ChargeCast` (charge model), `design/gameplay-loop`, `systems/SpellCastService` (the skip-the-windup note, which is now worth *more* to a lying client — the longer the windup, the bigger the tell being skipped) and `index`. Worth flagging as a design consequence rather than a pure tuning one: a 7s T4 is long enough that an opponent has real time to react to the orb, which pushes the charge from a tell toward a commitment they can punish.

## [2026-08-12] ingest | The square in the charge orb was the Roblox shirt template

User reported square artifacts at the centre of the charge orb. `rbxassetid://1913819781` — textured onto five of the seven `VfxTemplates` emitters — is the **Roblox shirt template**, the clothing UV guide with "Torso / Left Arm / Right Arm" printed on it. Every impact, heal and burst effect in the game has been drawing tiny opaque rectangles of a clothing template, tinted by the emitter colour.

It survived because all five are used by *bursts*: speed 10-18, ~22 particles, dead in 0.3s. Hard-edged rectangles thrown outward that fast read as sparks. The ChargeCast halo is the project's first **sustained** emitter (speed 1-4, ~108/sec, ~48 alive), which is the first case that holds them still and stacked long enough to see. Pinned by elimination rather than by guessing: disabling only the halo left a clean sphere; switching the emission shape from Box/Volume to Sphere/Surface left the square untouched, ruling out the obvious suspect; rendering the texture at 256px on a dark frame settled it.

Fixed all five to `rbxasset://textures/particles/sparkles_main.dds`, the engine default (read off a fresh `ParticleEmitter` rather than trusting a remembered path), under a ChangeHistoryService waypoint. **Lives in the .rbxl only** — `VfxTemplates` is not Rojo-tracked, so this is not in any commit and a fresh clone will not have it.

The sharper correction is to this page's own advice: `1913819781` was the *recommended known-good control* for texture probes, described as "the project's blob texture". It always loads, so it passed as a control while being the wrong image entirely — and the earlier note that "one Creator Store fire flipbook rendered a shirt template" was almost certainly this asset being seen and blamed on the listing under test. `IsLoaded` answers whether bytes arrived, not whether it is the picture you wanted. Control id updated to the engine sparkle in `systems/VisualEffects` and in the corresponding memory.

## [2026-08-12] ingest | Spell panels glow while they can cast

The panels said "this one is dead" by draining to grey, and nothing said "this one is loaded, press it". The negative cue is the weaker half of the pair: grey only reads as grey when there is a lit panel beside it to compare against, which is exactly the case that fails when all three are drained or all three are full. A castable panel now breathes a coloured halo at its rim.

Two strokes rather than one. A single `UIStroke` is a hard line and reads as a *border* — a thing the panel has — where a crisp 4px edge over a wide faint inner bloom reads as light coming off it. Only the crisp stroke bleeds outward and only by its own thickness, so two lit neighbours keep 2px of air in the 10px `BUTTON_GAP`; the bloom is inset and faces inward, which is what keeps the halo from eating the gap.

Two halos now want the rim, and they are mutually exclusive **by construction** rather than by z-order: the ready glow is suppressed for whichever colour is being pressed, so the ceiling pulse owns the rim during a charge. That is also the honest reading — "you could press this" stops being information the instant you do. One idempotent predicate (`refreshReadyGlow`) owns the decision and every state change calls it rather than reasoning about which transition it is, which is the same reason the desaturation hangs off the existing `wasAffordable` edge instead of a second detector. The periods are pulled apart too: 0.42s for the ceiling ("act now") against 1.2s for the glow (idle heartbeat).

Verified by client screenshot at each state rather than by reading properties — a halo is exactly the kind of thing that can exist in the tree and render as nothing. All three lit at 10 mana; holding green dropped only green's halo and replaced it with the white ceiling ring; releasing into a T2 Stone Wall drained green to 0 and left it grey and dark while red and blue kept glowing. No console errors. See `systems/ChargeCast` § The panel (3) and § Ready glow.

## [2026-08-12] ingest | Ready motes orbit the cast panels

Follow-up to the ready glow, same session. A halo is a static shape and the eye stops seeing it; motion is what survives peripheral vision, and the cast panels live in the corner of the screen where that is the only vision they get. Six sparks now orbit just inside the rim of any panel that can cast, on the same lifecycle as the glow.

They are **not** a `ParticleEmitter` — that is a 3D instance and does not exist in a `ScreenGui`, so "add particles to the HUD" is not the same job as adding them to the world. They are plain circular Frames parented to a transparent full-size ring whose `Rotation` is tweened, which makes the whole orbit one tween and no per-frame code. That is a dividend of the circles: on a disc, "orbit" and "rotate the parent" are the same operation, where the old rectangular panels would have needed a Heartbeat and a path.

Two anti-lockstep details, both there because three panels usually light on the *same* Memorize and would otherwise animate as one rigid mechanism: per-mote size and twinkle-period jitter, and alternating spin direction per panel. The jitter is rolled once at build rather than per activation, so a panel's character is stable instead of rerolling every time its reservoir crosses T1.

Verified by client screenshot, including two captures 1.5s apart to confirm the motes actually move and twinkle out of phase rather than sitting as a static ring of dots. Suppression and teardown ride the existing `refreshReadyGlow` predicate unchanged — holding green dropped its motes along with its halo, and releasing into a T2 Stone Wall that drained it to 0 left it dark while red and blue kept orbiting. Rotation resets to 0 on stop so a relit panel starts from a known pose. See `systems/ChargeCast` § The panel (3).

## [2026-08-12] ingest | Dead spell panels recede as well as grey out

Third pass on the same question: how loudly does the HUD say a colour can cast? The castable/dead distinction was expressed purely in colour, so a panel that could not cast still held its full weight in the layout. It now fades too — `FILL_BASE_TRANSPARENCY` 0.72 against a new `_DEAD` at 0.88. Alpha and saturation are separate channels and the eye reads them separately.

Deliberately the **dead** value that moves rather than the live one. Making castable panels more opaque would brighten all three at once on a full reservoir, which is exactly when the HUD is already at its loudest; pushing the dead ones back costs nothing at that moment and pays out when only one colour is live.

The interesting part is the bug it forced. `playFiredFlash` dims the base disc and tweens back, and it captured `origTransp` off the live frame when the flash *began*. That was harmless while the value was constant. With two values it is not: a cast is exactly the event that can drop a panel below T1, so the captured value would restore the castable alpha onto a panel that had just gone dead — and it would win, because the restore lands **after** the desaturation tween `setReservoirs` started. Now resolved from state when the flash ends. Sampling live state at the start of an animation and writing it back at the end is the general shape of this, and it stays latent until someone makes the sampled thing state-dependent.

Build-time init also now calls the same `baseColorFor(color, false)` / `baseTransparencyFor(false)` selectors the tweens use, instead of restating the drained values inline — one definition of "dead" rather than two that can drift.

Verified by client screenshot across all three states, including the cast-dry case that would have caught the flash bug. **Owed:** whether 0.88 is too far — a dead panel is now nearly invisible while still being a live press target, and the argument for that being fine is that pressing a dead panel is a no-op. See `systems/ChargeCast` § The panel (2) and § Dead-panel transparency.

## [2026-08-12] ingest | Panel alpha split retuned, 0.50 / 0.72

Answering the question the previous entry left owed. Rather than pulling the dead value back from 0.88, the split moved wholesale: castable 0.72 -> **0.50**, dead 0.88 -> **0.72**. The old single value becomes the *dead* one and the castable state gets heavier instead.

Better than softening 0.88 would have been. The split widens (0.22 against 0.16) while nothing is ever fainter than it was before the split existed, so the gain is bought by making live panels more present rather than by hiding dead ones — which matters because a dead panel is still a live press target. Two constants, no behaviour change.

## [2026-08-20] ingest | Letter blocks got a face, and stopped overlapping

Two pieces of one session: a polish pass on the blocks, and the overlap bug the polish exposed.

**The face.** Blocks read as flat floating swatches — a saturated cube has no silhouette against the skybox, and a white glyph on a saturated fill loses to the fill. Four changes, all driven from `applyVisualState` so they are versioned in Rojo rather than authored into the `.rbxl` Template, which is where the Cube and its six SurfaceGuis already live and drift.

A `UIStroke` border per face, deliberately **not** a `Highlight` per block: the engine renders a bounded number (~31) against an arena of 40, which is the same budget that already forced `BlockTapController` to keep one reused hover highlight. A dark inset panel behind the glyph, with the glyph lightened toward white rather than plain white, so a red block's letter reads hot red. And a value tell — the mana emitter's rate and spark size scale continuously with `EnergyEconomy.letterValue`, so a Q looks worth ten times an E and scanning the arena becomes a decision rather than a hunt.

Three things pinned by measurement rather than assumption. `Model:ScaleTo` scales `SurfaceGui.PixelsPerStud` **inversely**, so a face canvas is a constant 200 px at any `BLOCK_SCALE` and the border thickness needs no correction — but it *does* scale `ParticleEmitter.Size`, and `spawn()` applies visuals before scaling, so `applyValueTell` takes the current scale or a re-applied block's sparks shrink by `BLOCK_SCALE` against a fresh one. `letterValue` returns 0 for a wildcard, which would have rendered the most valuable block in the arena as the dullest. And the intro fade had to learn about `UIStroke.Transparency` and `Frame.BackgroundTransparency`, or a refilling block flashes an opaque plate and wireframe before it arrives.

Corrected on `systems/LetterBlock` while there: the standing rule that the palette tints are unusable as an outline colour is about *value*, not hue — driven far enough toward black they read fine and keep colour identity. The real remaining constraint is that white and grey belong to the hover and out-of-reach cues, so any permanent mark on a block must be dark or it steals the hover cue's only channel.

**The overlap.** User reported blocks interpenetrating and worsening over time. Two bugs compounding. `BLOCK_MIN_SPACING` was a literal 4 studs guarding 6-stud blocks — `BLOCK_SCALE = 1.5` had made the 4×4×4 template 6 wide, and `BLOCK_SCALE`'s own comment asked whoever changed it to update the spacing by hand. That coupling broke silently the first time it moved. Spacing is now derived: `LetterBlocks.tumbleDiameter()` returns the cube's circumsphere (`edge × BLOCK_SCALE × √3`), and `BLOCK_SPACING_CLEARANCE` is a multiplier that cannot drift out of step with block size.

The second bug is the more interesting one. The retry loop re-rolled on collision and, when every attempt collided, fell through and spawned at the **last rejected** position — an arbitrary failing candidate rather than the least-bad one, and silently. A too-dense arena was indistinguishable from a healthy one right until blocks visibly overlapped. `pickSpacedCFrame` now keeps the roomiest candidate seen and warns on exhaustion, naming the lever. The general shape: a fallback that picks the *last* thing it tried is a fallback with no opinion, and one that does not log is a bug that reports itself as working.

Worth recording honestly that the tumble caused the report. A Y-only spin sweeps a cylinder needing ~8.5 studs; a tilted tumble sweeps the full circumsphere at 10.39. The bug predated the change, but widening the requirement is what made it visible.

Verified on the server VM across all 780 pairs, then 60 blocks churned through the refill path (destroy half, wait out the 3 s cooldown, re-survey, ×3): zero pairs inside the required clearance on every round, closest 10.63–11.51 studs, no density warnings. Headroom was never the constraint — 397,600 cu studs holding 40 blocks is 6 % fill.

**Owed:** render cost is unmeasured. The arena now carries 1,200 GUI instances, and an in-Studio A/B read exactly 15.0 fps with decor on, decor hidden, and *every* SurfaceGui disabled — a floor-limited test with no resolution, not a clean result. One frame also showed a face rendering without its border while all six verified as populated and enabled, which points at Roblox's SurfaceGui render budget. Both need a real client.

Pages touched: [[systems/LetterBlock]], [[systems/BlockSpawner]], [[index]].

## [2026-08-20] ingest | The block faces cost less than feared, and the border never worked

Closing the two items the face-treatment session left owed. Both answers inverted the question.

**Render cost.** The instrument was the problem, not the machine. The previous A/B "read 15.0 fps with decor on, decor hidden, and every SurfaceGui disabled, so the test was floor-limited" — but 15.0 in the *cheapest* condition is not a floor, it is a ceiling, and `RenderAverage` sitting at exactly 66.668 ms (1/15 s) against a `RenderThreadAverage` of 2.4 ms says the renderer did 2.4 ms of work and slept for 64. All three conditions were above the cap, which is the only reason they tied. A duration that lands on exactly 1/15 s is a pacing target, not a measurement.

`Stats.RenderBreakdown` and `Stats.FrameRateManager` report per-frame **counts**, so they do not care about pacing at all. 40 blocks on screen cost **+120 draw calls, +120 batches, +7,590 triangles** and a render-thread delta of ~0.3 ms that is smaller than the spread between two identical replicates — so the timing is honestly unresolvable and the counts are the result.

The useful finding is what the counts are *of*. 121 draws over 40 blocks is 3.0 — exactly the most faces of a cube a camera can see, so culling is already exact and the 1,200-instance figure is not what the renderer charges for. Hiding the border, the panel or the glyph individually left draws at 121: a face's contents batch into one call, so the decoration is nearly free and only face count matters. Flat across distance to 350 studs and across every quality level. Not a performance concern, and the lever the last entry proposed — decorating fewer faces per block — would not have moved it.

**The border.** Not a render budget, not quality, not the fade. A 12 px stroke on a 200 px canvas is 6 % of the face, so its width *on screen* is 4.2 px at 40 studs, 0.94 at 180 and 0.68 at 250. Below a pixel a line renders on subpixel coverage, and these blocks tumble at 28°/s, so it flickers frame to frame. Reproducible, not the stray frame it was recorded as.

What made it severe was a stale number: the arena is **219×20×248 studs**, not the 40×8×40 the index asserted (that figure is the config's fallback; real bounds come from tagged `BlockSpawnVolume` parts). Profiled by viewer position, the share of blocks with a solid border was 8 % from the arena centre and **0 % from the player spawn**. The border's stated purpose is the silhouette at distance. It worked everywhere except the case it was added for.

Thickness is now derived per block from camera distance to hold ~5.5 px on screen, driven by `LetterBlockAnimator` on the same rolling bucket as the transform but deliberately not behind the transform's cull gate — that gate freezes distant blocks, which are exactly the ones that need correcting as the camera closes. The cube edge cancels out of the derivation, so `BLOCK_SCALE` does not appear in it; deriving rather than hand-setting is the direct lesson of the `BLOCK_MIN_SPACING` overlap bug in the entry above.

Clamped [6, 20] where the ceiling is geometry: the stroke spans 0..T from the canvas edge and the panel starts at 26, and the ring of block colour between them is the only thing carrying red/green/blue once the glyph is unreadable — which is *which reservoir the letter feeds*. So the target width only holds to ~51 studs and past that the border thins from 20 px instead of 12. Solid range 85 → 141 studs; 180 and 250 come back out of sub-pixel.

Two process notes. The measurement mattered more than the fix: three plausible hypotheses (SurfaceGui render budget, quality-level culling, fade desync) were each disconfirmed by a controlled test, and one of them — quality-level culling — I had already called a "smoking gun" off a reading where I moved the camera and the quality level in the same step. And verification was Edit-mode: Studio's play mode wedged in the MCP proxy, so the fix is confirmed by replaying the animator's exact computation on real blocks at controlled distances plus before/after captures, not by a playtest. The live Heartbeat path is unverified in a running game.

Pages touched: [[systems/LetterBlock]], [[index]].

## [2026-08-20] ingest | Phase 6 planned — lobby & PvE/PvP mode selection

Design pass with the user on a welcome lobby, prompted by wanting a PvP mode. New page `design/lobby.md`; Phase 6 + changelog entry added to `design/build-plan.md`; index updated. The finding: mode choice is a **session-container** problem, not UI — `GameModeService`/`RoundManager` are a server-wide singleton and `BlockSpawner` pools every `BlockSpawnVolume` globally, so two groups can't be in different modes at once. Decided: hub place with in-place arena zones (multi-place rejected — cross-place identity needs the unbuilt Phase 5.5 persistence; whole-server vote rejected — makes PvE hostage to PvP), co-op queued PvE with `minPlayers = 1`, 1v1 duels on a 2-pad pool, diegetic portals with live queue counts over a menu screen. Also pinned a trap worth not rediscovering: **`PLAYER_VS_PLAYER_ENABLED` does not gate spell damage** — spells write `Humanoid.Health` directly and bypass `applyDamage`, so 5.1's deferred split-brain unification is a Phase 6 prerequisite. Stage 5 (duels) gated behind Phase 5.4; stages 1–4 aren't. No code written.

## [2026-08-20] ingest | Phase 6 stage 1 — RoundManager becomes per-session

`RoundManager` moved from a server-wide singleton (state in file-locals, module-table API) to `RoundManager.new(deps)` with `arenaId` and a roster, plus the project's `:disable()` / `:destroy()` pair. `GameModeService` is now a session manager: it owns `sessions[arenaId]` and `playerSessions[player]`, creates exactly one `Default` session at boot, and its two `RoundManager.isActive()` calls became an `isPlayerRoundActive(player)` lookup. Pure refactor — one `NoOp` session, whole server, no observable change.

The reason the refactor exists went in with it: `broadcastState` was `FireAllClients`, which with N sessions hands a duellist the boss arena's round state. It now iterates the session roster and `FireClient`s each member; `waitForPlayers` gates on roster count instead of `#Players:GetPlayers()`. Payload shape deliberately untouched — `GameStateGui` / `RoundTimerGui` / `DeathScreenGui` are out of scope.

Also resolved the `task.cancel(roundThread)` question the brief raised: it is dropped. It was redundant with the `running` flag (every await is a `task.wait` behind a liveness check) and strictly worse — `task.cancel` errors on an already-finished thread, which the old `stop()` could reach because it never cleared `roundThread` on natural exit, and would error if a mode callback re-entered from the round thread. A `_generation` counter replaces the one thing cancel bought: no overlap between a winding-down loop and an immediate `start()`.

Verified by Studio playtest — clean boot, `[RoundManager] [Default] Session created with mode: No-Op` → `Waiting` → `Active`, player spawned, and a client-side listener confirmed 3 `GameStateChanged` payloads in 3.2s with `roundState = Active` (so the per-roster `FireClient` reaches players at the same ~1/s cadence `FireAllClients` did). Two Edit-mode harness sessions with disjoint rosters also ran concurrently — impossible before — with zero cross-session leakage.

Left deliberately: `ScoreTracker` (3 `FireAllClients` sites) and `SpawnManager` are still singletons with the same problem — Phase 6 stage 2/4. `BossService` / `BossStates` broadcast globally too and are unscoped.

Pages touched: [[systems/GameMode]] (rewritten off its singleton + `6610291`-stale file tree), [[index]].

## [2026-08-20] ingest | Phase 6 gained a broadcast-audience stage

Follow-up to stage 1 (`b38a99c`). Grepping `FireAllClients` across `src/` after the RoundManager refactor found **eleven** remaining sites, not the one the plan had treated as a detail — the broadcast audience is a class of bug, not a RoundManager quirk. Split recorded in `design/lobby.md` § Broadcast audience: the six **screen-space** sites genuinely break with two arenas (`BossService`'s BossHealthChanged ×3 / BossPhaseChanged ×2 → BossHudGui, `ScoreTracker`'s ScoreUpdate + KillFeed ×2 → Scoreboard/KillFeed GUIs — a duellist would get the boss's health bar on screen), while the **world-space** VFX lane (`VfxBroadcast` ×5, `VfxBroadcastService`, `SkillDelivery`, boss windup) costs instantiation but is never seen from another arena, so it stays with VisualEffects' existing PERF guardrails rather than gaining a roster lookup on the game's hottest path. `DevSmokeTestKillFeed`'s three sites are a dev harness, left alone. New stage 3 in both `design/lobby.md` and `design/build-plan.md`; hub/PvE/duel/wiki renumbered 3–6 → 4–7. No code changed in this ingest.

## [2026-08-20] ingest | Phase 6 stage 2 — block and player spawning bound to an arena

`BlockSpawner` was a file-local singleton whose module *was* the arena: `BlockSpawnerService` swept every part tagged `BlockSpawnVolume` in the world into one array and called `start()` once. It is now `BlockSpawner.new(opts)`, one pool per arena, with the `disable()`/`destroy()` pair — the idiom stage 1 (`b38a99c`) gave `RoundManager`. The service groups tagged volumes by `Arena.idOf(part)` and starts one pool per group. New shared `src/shared/GameMode/Arena.luau` declares the `ArenaId` attribute, the `Default` id, the `LobbySpawn`/`PvEArenaSpawn`/`PvPArenaSpawn` authoring tags and `idOf()`, because three scripts across two domains read those strings.

**Density was the half that could have shipped broken.** `targetCount = density × total_volume / 1000` summed all tagged volumes; per-arena it must be that arena's volume. The single-arena case gives the right answer either way, so the bug would have surfaced only once a second arena over- or under-filled. Verified with two probe pools over disjoint 100k and 50k cu-stud boxes resolving to 10 and 5 blocks rather than 15 each. **Absent `ArenaId` resolves to `Default`** — the shipped arena's eight volumes are tagged but unattributed, so requiring the attribute would have stopped it spawning with clean logs throughout.

`SpawnManager` moved from one file-local `spawnTag` to `registerArena(arenaId, spawnTag)` + `getBestSpawn(player, arenaId)`, matching candidates on tag **and** `Arena.idOf` so stage 6's two `PvPArenaSpawn` pads stay apart. `filterSpawnsForPlayer` untouched. The `SpawnLocation` fallback is deliberately not arena-filtered — it is the misconfigured-scene path, and the shipped place takes it on every spawn since nothing carries `FFASpawn`.

Verified by playtest: clean boot, one `Default` pool over 8 boxes / 397,600 cu studs / target 40, spawned 40 all inside tagged volumes, a client-fired `ConsumeBlock` popped and refilled to 40, player on the existing pad at (257, 206.5, 26) rather than origin. The four Phase 3 block suites now build their own pool instead of stopping the live one — under the singleton each fixture called `BlockSpawner.stop()` in setup and never restarted it, so a test run left the real arena frozen for the rest of the playtest. `BlockShoot`'s reach comment reworded: the 240 × 259 span it cites is the default arena's, not "the arena's". No observable change to the shipped game.

Pages touched: [[systems/BlockSpawner]] (§ Arena binding; API table is now the instance API; density and arena-box tunables corrected off the live 0.1 / 397,600 figures), [[systems/GameMode]] (§ Arena binding + per-arena SpawnManager; file tree), [[design/lobby]] (stage 2 marked done).

## [2026-08-20] ingest | Phase 6 stage 3 — screen-space broadcasts scoped to a session roster

The nine screen-space `FireAllClients` sites now route through a single new seam, `src/shared/GameMode/BroadcastAudience.luau`: `ScoreTracker`'s `ScoreUpdate` ×1 and `KillFeed` ×2, and `BossService`'s `BossPhaseChanged` ×3 and `BossHealthChanged` ×3. Stage 1 fixed `RoundManager` by giving it a roster to iterate; these two senders have no roster to hold — `ScoreTracker` is a server-wide singleton and `BossService` is a top-level Script nothing injects into — so `GameModeService` registers a resolver over its session tables and callers resolve per fire. The module stores no roster of its own; it is a late-binding pointer.

**The judgement call was the boss.** It is not owned by a session today, so "which roster" was a real question. Threading a session reference through `BossService` would have been a large refactor that stage 5's `Modes/PvEBoss.luau` immediately redoes, so the boss resolves its audience the same way every other arena-bound thing does: `Arena.idOf(BossPoint)`, read once per boss cycle (so retagging survives a respawn) with the roster behind it resolved per fire (so it tracks joins and leaves under a long-lived boss). Stage 5 sets the attribute and changes nothing else.

**The fallback is everyone, not nobody** — an unresolved lookup returns `Players:GetPlayers()`, the pre-stage-3 behaviour, plus a warn throttled to 30 s because the boss health path fires at 10 Hz. An empty audience would silently blank a HUD, which is the failure mode that costs a playtest to notice; an *empty table returned by a resolver* is distinct and honoured as-is. Kill feed anchors on the **victim**, not the killer, since a victim is always a real Player in a session where an environment kill has no killer; `recordBotKill` inverts this of necessity.

**Deliberately left behind:** `ScoreTracker`'s scores are still one server-wide table, so a duellist can still read another arena's names off their scoreboard — only the *audience* moved, because the payload shape had to stay byte-identical for `ScoreboardGui` and `KillFeedGui`. Per-session score state is stage 5. The eight world-space VFX sites keep `FireAllClients` by design (see [[design/lobby]] § Broadcast audience) and `DevSmokeTestKillFeed`'s three are a dev harness.

Verified by playtest to the single-session bar: clean boot, `Starting boss cycle in arena Default`, the resolver registered ahead of `ScoreTracker.initialize`, no fallback warnings, `BossHudGui` and `ScoreboardGui` alive. **The two-session disjoint-roster cross-talk test did not run** — MCP `start_stop_play` wedged (`"Start play hasn't finished yet"`, the same failure the stage 1 session hit) and would not restart Studio for it. It is the test that catches the bug this stage exists to prevent and remains outstanding.

Pages touched: [[systems/GameMode]] (§ Broadcast audience; file tree), [[systems/Boss]] (§ Broadcast audience; remote table), [[design/lobby]] (stage 3 marked done).

## [2026-09-07] ingest | Phase 6 stage 4a — the lobby is a session, and `transferPlayer` is the primitive

Planned stage 4 and shipped its first third (`dbc88c4`). The stage was expanded into a § Stage 4 detail section on [[design/lobby]] recording four decisions, then split 4a/4b/4c so each lands verifiably.

**The decision that shaped the rest: the lobby is an arena slot with a session, not the absence of one.** `Arena.LOBBY_ID` + `Modes/LobbyMode.luau`, created at boot and joined by every player. Modelling it as `playerSessions[player] == nil` looked cheaper and was not — stages 1-3 spent their whole budget making *arena id* the key that spawns, block pools and broadcast audiences agree on, and a lobby with no id puts a `nil` branch back into all three. The lobby session is **created but never `start()`ed**, gated by a new optional `runsRounds` field on the mode config; absent means true, so no existing mode was edited. `RoundManager` learns nothing about lobbies.

What falls out is `transferPlayer(player, arenaId)` — remove from one roster, add to another, restamp attributes, respawn at the target's pads. Stages 5 and 6 are that call with a queue in front of it. Exposed as a `TransferPlayer` BindableFunction because the session tables live in a Script, not a module. The character is **pivoted, not reloaded**: reloading resets health, drops the equipped Tool and rebuilds every `ResetOnSpawn` ScreenGui on a path a player crosses repeatedly, and restoring health belongs to a mode's round start where it can mean something.

`PlayerState` and `ArenaId` are attributes on the **Player** — they replicate on their own, so there is no join-order race between a LocalScript starting and the server telling it where the player is. State is *derived* from the session's mode rather than stored, so it cannot drift from the roster it describes.

**Two consequences worth the writing-down.** The arena round no longer starts at boot: `_waitForPlayers` gates on roster count and the Default roster is empty until somebody walks in. Correct — it is what "a round is a session, not a server" means — but a lobby player now receives no `GameStateChanged` at all. Nothing in the gameplay chain (blocks, energy, casting, boss) turned out to be coupled to round state; only `GameStateGui`, `RoundTimerGui` and `DeathScreenGui` are, and all three are `ArenaOnly` under [[concepts/HudGate]]. Second: a session emptied mid-round stays `Active`. Harmless for `NoOp`, but stage 6 must not inherit it or a duel pad never frees — it belongs to the mode's win condition, not to the transfer.

**A latent bug the stage surfaced by accident:** the respawn loop was gated on `isPlayerRoundActive`, which was correct while every session ran a round. The hub's session never enters Active, so the old gate would have left a player who fell off the lobby dead on the floor with nothing in the log. Rewritten as "has a session", with the arena resolved through the existing `arenaIdForPlayer`.

Verified live rather than by inspection: a joining player reads `InLobby`/`Lobby`, `TransferPlayer:Invoke` moves them to `InArena`/`Default` and back, and an unknown arena id is refused rather than silently dropping the player out of every roster. Clean boot, no errors. The position did not change across the transfer, which is the expected 4b gap — no lobby pads are authored yet, so both arenas resolve through `SpawnManager`'s misconfigured-scene `SpawnLocation` fallback.

**Stage 4b shrank in the reconciliation.** A concurrent session's [[concepts/HudGate]] established that the player-facing energy grant happens at **memorize**, not at pop, which inverted the "practice blocks grant no energy" plan — there was no per-block grant to suppress, and since the lobby grants real energy, lobby pops must reach the shadow ledger *too*. The planned `ArenaId` stamp on spawned blocks went with it: the hub sits hundreds of studs from the arena and `BlockShootValidation.checkRange` already refuses a pop at that distance. 4b is now Studio work plus tags.

Pages touched: [[design/lobby]] (§ Stage 4 detail added; stage 4 row rewritten; 4a marked done; 4b/4c reconciled against HudGate), [[concepts/HudGate]] (new, by the parallel session; § reference corrected), [[systems/Boss]] (BossHudGui's own-ScreenGui correction), [[index]].

## [2026-09-07] ingest | Phase 6 stage 4b — the hub exists, and a transfer now moves your body

Authored `Workspace.Lobby` via MCP under two `ChangeHistoryService` waypoints: a 140 × 140 walled shell at `(-600, 202, 28)` with corner pillars, two portal arches, five `LobbySpawn` pads, a practice-block volume, a target dummy, and a `LobbyReturnPad` on the arena side. Floor top matches the arena plaza at `y = 203`; the hub sits 533 studs clear of the nearest arena block volume, which is what lets `BlockShootValidation.checkRange` refuse cross-arena pops without an arena-id check — the reason stage 4b was able to drop the planned `ArenaId` stamp on spawned blocks.

**The spawn change had a non-obvious second half.** Disabling `Arena.SpawnZone.SpawnLocation` is what makes Roblox's initial spawn land a joining player in the hub. But the arena's pad also had to be tagged `FFASpawn`, because `SpawnManager`'s `SpawnLocation` fallback is deliberately not arena-filtered (it is the misconfigured-scene path, and `Default` was still reaching it). Adding a `SpawnLocation` to the lobby while `Default` still fell through would have made the hub a candidate *arena* spawn. Both arenas now resolve by tag and neither reaches the fallback: `[Lobby] registered with 5 spawn points`, `[Default] registered with 1`.

`BlockSpawnerService` reports `2 arena(s): Default=40, Lobby=8` — the per-arena density arithmetic from stage 2 doing its job unmodified on a second pool. A transfer now moves the body, `(-650, 207, 28)` ↔ `(257, 206, 26)`, where in 4a it moved only the roster.

**The dummy cost no code**, as [[concepts/HudGate]] predicted: cloned from `ServerStorage.AIWorldData.Rigs.Patroller`, anchored at the root, tagged `Damageable`, and `DeathHandler` logged `Created template for 'TargetDummy'` on sight. `HealthService` overrides the authored 200 HP with its own 100 — correct, it owns that number. The `DamageableTemplates` copy in ServerStorage draws a second `Damageable initialized` line because `HealthService` scans the tag rather than the workspace; cosmetic, pre-dates this stage.

**One layout bug, found by screenshot rather than by log.** The block volume was centred on the hub and swallowed the dummy, so blocks spawned in front of the one thing you are meant to cast at. Every server log was clean. Dummy moved north, volume z-extent pulled back — the same lesson as the VFX rule in `CLAUDE.md`, reached from the other direction: a clean server log says nothing about what the player is looking at.

The geometry lives in `BrainFighter.rbxl`, not in git. Rojo maps only `ReplicatedStorage`, `ServerScriptService`, `StarterGui` and `StarterPlayer`, so `Workspace.Lobby` is safe from a sync deleting it — and is not versioned until the place file is saved and committed.

Pages touched: [[design/lobby]] (4b marked done, with the spawn-fallback interaction and the geometry-not-in-git note).

## [2026-09-07] ingest | Phase 6 stage 4c — the HUD knows where you are, and the portals work

Stage 4 closes. [[concepts/HudGate]] is implemented as `src/shared/Hud/HudGate.luau`: a required third argument on `HudLayoutManager:register` for the nine region-registered elements, and `HudGate.bindScreenGui` for the six that own a ScreenGui. Making the argument mandatory broke all nine call sites on purpose. Plus `PortalPanelBuilder`/`PortalPanelConfig`/`PortalGui` for the confirm panel and floating signs, `src/server/Lobby/LobbyService.server.luau` for the server half, and `EnergyReservoirs:reset()` cleared on the transition into `Active`.

**The bug worth the entry: Roblox fires property-changed signals deferred.** HudGate has to tell its own writes from the owning script's, because a gate that force-*shows* on arena entry would reveal an empty boss bar and a death overlay to a living player — `BossHudGui` and `DeathScreenGui` both manage their own visibility. The first implementation set an `applying` flag around the write and cleared it on the next line. Deferred signals meant the flag was already false when the handler ran, so the gate read its own suppression back as *the owner wanting the element hidden*. The playtest showed a perfect lobby and an arena with no health bar, no kill feed and no boss HUD — a bug that only exists in the direction nobody tests first. The fix removes the flag: with the gate open it never writes, so any change is the owner's; with it closed, a value going true can only be the owner, and a value going false is assumed to be ours.

**`LobbyOnly` ended up with no users.** The concept page assigned the portal panel `LobbyOnly`, which stops being right the moment the arena contains a portal — and stage 4b put a return pad there. The panel is `Always`, gated by proximity and by the same arena check the server makes. The enum value stays for a surface that really is lobby-only.

**Two non-findings.** `DashButtonGui` is hidden in both zones because it is touch-only and its owner never asked for it — the "gate never reveals" rule working, not failing. `RoundTimerGui` returns early on `ROUND_TIMER_ENABLED = false` and has no ScreenGui at all; its binding is correct and dead until stage 6.

The server half refuses everything the client could lie about: the part must carry the `ModePortal` tag, the player must be within `SERVER_RANGE_STUDS` (34, deliberately looser than the client's 22 so a walking tap is not lost to latency), and the portal must belong to the arena the player is standing in. Verified: `Portal refused for ZandaLuki (Pad): out of range (80 studs)`. Counts are published as attributes on the pad rather than pushed over a remote, so a late-joining client reads current numbers the moment it asks — the sign shows `0/2 in - 1 waiting` while somebody waits for a duel pad that stage 6 has not built yet.

`EnergyReservoirs:reset()` fires once per colour that actually moved, and `EnergyRoundReset` clears on the *transition* into Active rather than on every one of RoundManager's per-second Active broadcasts. Verified live (`round went Active (from nil) — reservoirs cleared`) and by two new cases in `__tests` covering the fire count and the silent-on-empty path, run green in Edit mode.

Also: the return pad moved 17 → 52 studs from the arena spawn, because arriving in the arena inside the return prompt's range greeted the player with "Return to lobby".

Pages touched: [[design/lobby]] (4c marked done; the deferred-signal finding and the LobbyOnly correction).

## [2026-09-07] lint | full wiki audit — stage renumber left half-applied

Swept all 57 pages for broken wikilinks, orphans, dead `src/` citations and
`updated:` drift. **Clean:** no orphans, no broken page-to-page links. The dead
`src/` paths on `Weapon`/`Loadout`/`Character`/`BossAdapter`/`LetterBlaster` are
intentional — those pages are REMOVED records — and [[systems/VisualEffects]] +
[[design/ui-architecture-review]] already flag their own stale sections in place.

**The one real contradiction:** when `2d5579f` inserted broadcast audience as
Phase 6 stage 3, it renumbered [[design/lobby]] but only the `##` headings in
[[systems/GameMode]]. Four references kept the old numbering — the round/PvP
flags (stage 5 → 6), the arena seam (stages 3–5 → 4–6), and the Modes table's
PvE/PvP rows (4/5 → 5/6). Corrected.

Also corrected the "NoOpMode is the only registered mode" claim, false since
`dbc88c4` registered `Lobby`: frontmatter description, the Files list (now
carrying `LobbyMode.luau` and `runsRounds = false`) and the [[index]] entry. The
page *body* still describes the NoOp-only world — that rewrite is stage 7 work
and is now labelled as such rather than reading as current. Bumped stale
`updated:` on [[index]] (from 2026-08-20) and [[systems/BlockSpawner]]
(→ 08-21), and demoted four `[[CLAUDE.md]]`/`[[NIM-4]]` pseudo-wikilinks to
code spans — neither is a wiki page.

Audit covered committed state only; stage 4b/4c was uncommitted and in flight.

Pages touched: [[systems/GameMode]], [[index]], [[systems/BlockSpawner]], [[concepts/HudGate]], [[systems/ChargeCast]], [[systems/WordBuffer]].

## [2026-09-08] ingest | System design audit 2026-09 — report and tickable refactor plan

Whole-`src/` design audit against the June/UI/boundary audits as baseline; three read-only area sweeps, every finding hand-verified at `file:line`, no code changed, no playtest run. Report at [[design/system-audit-2026-09]] (45 findings, 12 wiki-vs-code drifts, 11 questions for the user); plan at [[design/refactor-plan-2026-09]] (12 one-session chunks with owns / must-not-touch / done condition / risk / playtest / depends-on, each with a `Status:` line and checkboxes so other sessions can claim and tick). Recorded as Phase 7 in [[design/build-plan]].

**Closed since June:** Skills Humanoid leak, BossAdapter, template cut, Skills tests, effect stubs, `damageAmpMultiplier`, boundary stages 1–6. **Still open and now load-bearing:** the split-brain damage path — `SkillEffects` writes `Humanoid.Health` directly, so a spell kill never fires `PlayerEliminated` and Phase 6 stage 6 cannot credit a duel; the server-wide `ScoreTracker`, spawn threat scoring and boss/NPC targeting that stage 5 needs per-session; a three-way respawn ownership split with a stale `pendingRespawns` entry; the `HudGate` reveal on DeathScreenGui (owner writes the gated property); the client-originated `BroadcastSpellVfx` relay the boundary audit never listed; a server ledger that never resets while the client does. Seven of ten `__tests.luau` are not reachable from the autorunner, and three Multiplayer suites require deleted systems.

Pages touched: [[design/system-audit-2026-09]] (new), [[design/refactor-plan-2026-09]] (new), [[design/build-plan]] (Phase 7 + changelog), [[index]].

## [2026-09-08] ingest | Audit questions Q1–Q11 answered; refactor plan unblocked

The user validated the recommended option on all eleven questions from [[design/system-audit-2026-09]]. Recorded as a § Decisions table plus a `Decision:` line on each affected chunk in [[design/refactor-plan-2026-09]]; the three chunk items that had been written conditionally (Melee suite, settings config extraction, bot-kill suite) are now unconditional. Nothing in the plan has started; chunk 0 is next.

Pages touched: [[design/refactor-plan-2026-09]], [[design/system-audit-2026-09]] (answered banner), [[design/build-plan]] (Phase 7 decisions line).

## [2026-09-08] ingest | Refactor chunk 0 — turned the lights off

Deleted dead flags, dead utility/HUD/CastAction code, and unread constants per [[design/refactor-plan-2026-09]] chunk 0: `GameConfig` lost `TPS_CHARACTER_ENABLED`, `SHOW_WEAPON_ROLODEX`, the three `*_SPEED_MULTIPLIER` keys, `DEV_AUTO_EQUIP_TOOL`, `DEV_SIMULATE_LOADOUT_CYCLING`, `DEV_BOT_COUNT` (and `DEV_COUNT_POP_VFX` flipped back off); the three Dev scripts (`SimulateLoadoutCycling`, `DevAutoEquipTool`, `BotSpawner`) and four dead `src/utility/*` modules, `Core/Cleanup`, two `TypeValidation` functions, `Reticle`/`TouchControl` Builder+Config, `TeamScoreGui.client.luau`, three `HudLayoutManager` methods, and `CastAction.tapReservoir`/`resolveTapSpec` (with their `__tests` cases, renumbered) are gone. Six unread constants deleted from `GameModeConstants`/`HealthConstants`/`NPCConstants`. Four stale comments fixed (`SkillEffects`, `BossHudGui`, `SettingsMenuGui`; `DevDebug` was already correct). Every deletion was grep-verified against `src/` before landing.

**Deferred, not deleted:** the `PlayerRespawned` BindableEvent fire + `.model.json` — `Suites/Multiplayer/multiplayer_invariants.luau` structurally asserts it exists, and chunk 1's stated trim list for that file doesn't name this check, so there's no pre-committed fix to land alongside. Left for chunk 1 to resolve. `BotSpawner` was deleted despite `Suites/Multiplayer/applydamage_credits_bot_kill.luau` depending on its listener, because chunk 1's Decision Q8(a) already deletes that exact test file next — the two chunks were sequenced with this dependency in mind.

Two boot-smoke playtests (clean console both times); the first surfaced nine Studio-side stale duplicates of deleted scripts that Rojo hadn't pruned (`Reticle`/`TouchControl` Builder+Config, `bindToInstanceDestroyed`, `Core.Cleanup`, two `TypeValidation` functions, `TeamScoreGui`) — removed via a `ChangeHistoryService`-wrapped `execute_luau` pass; the second playtest (fresh Studio instance) found none. This session ran concurrently with chunk 2 (constants) and chunk 3 (HUD ownership) in the same working tree; several shared files (`CastAction/__tests.luau`, `HudConstants.luau`, `GameModeConstants.luau`, `HealthConstants.luau`, `NPCConstants.luau`, `SkillEffects.luau`) carry chunk 2/3 lines riding along in this chunk's commit — whole-file staging, not separated.

Pages touched: [[systems/HUD]] (Reticle/TouchControl/Team-score-gate sections marked removed, diagram pruned), [[concepts/DevDebugHotkeys]] (`;` lives in BossHudGui note), [[design/refactor-plan-2026-09]] (chunk 0 status/checkboxes).

## [2026-09-08] ingest | Refactor chunk 2 — one name per number

Consolidated per-color duplicate declarations and drifted-value constants per [[design/refactor-plan-2026-09]] chunk 2. New `src/shared/Core/Colors.luau` (`--!strict`, `SpellColor`/`TileColor`/`Tile`/`SPELL_COLORS`/`isSpellColor`) is now the one place `"red" | "green" | "blue"` is spelled out; `WordBuffer`, `EnergyEconomy`, `EnergyReservoirs`, `SpellRegistry`, `BlockSpawner`, `VfxConfig`, `SpellMenuConfig` and `DevDebug` all alias or read through it instead of redeclaring the union or the `{red,green,blue}` list. `ChargeStateService` dropped its `EnergyReservoirs` require entirely (only needed it for `COLORS`, now `Colors.isSpellColor`); `EnergyLedger` kept its `EnergyReservoirs` require (still needs `CAP_PER_COLOR`) with a comment saying so.

Other consolidations: `SpellRegistry.AUTO_TARGET_RANGE_STUDS` (150) replaces the independently-declared 150 in `SpellMenuGui` and `SpellCastConstants` — see [[systems/SpellCastService]] § Tuning. `VfxConfig.SFX.FIZZLE_PLAYBACK_SPEED` replaces three copies of `0.55` in `BlockTapController`/`GameplayHudGui`/`SpellMenuGui`. `NPCConstants.EYE_HEIGHT` (1.5) replaces three raw `Vector3.new(0, 1.5, 0)` literals in `Perception`/`Actions`. Skills delivery/effect fallback defaults (projectile count/speed/spread/lifetime/proximity/stagger/trackTarget/impactRadius/color/size, aoe radius/windup/complete, freeze duration, knockup force) moved from bare `params.x or <N>` literals into named `SkillConstants.DEFAULT_*` constants.

Two value fixes, not pure moves: `EconomyConstants.REJECTION_LOG_THROTTLE_SEC` was `5` while its own comment claimed to match "both hardened remotes" (`BlockShootConstants`/`SpellCastConstants`, both `10`) — restored to `10`. `RoundManager._broadcastState` now sends an additive `respawnTime` field (from `modeDefinition.getConfig().respawnTime`, currently `GameModeConstants.RESPAWN_TIME = 4` for every registered mode) in the `GameStateChanged` payload; `DeathScreenGui` reads that instead of branching between `GameModeConstants.RESPAWN_TIME` and `HealthConstants.RESPAWN_TIME` (5) — the two were never the same constant (Health's still prices the generic Damageable-NPC respawn timer and the manual `RequestRespawn` server gate), but `DeathScreenGui`'s branch was guessing between them instead of asking the server, and the non-active-round display silently changes from 5s to 4s as a result. Comments on both `RESPAWN_TIME` declarations now cross-reference each other's remaining scope.

**Divergence from the plan:** chunk 2 depends on chunk 1 (autorunner suite wiring), which had not landed. Verified the seven pure-module `__tests` directly via `execute_luau` in Edit mode instead — six passed (`WordBuffer`, `EnergyEconomy`, `EnergyReservoirs`, `SpellRegistry`, `MindFullManager`, `CastAction`); `MemorizeAction.__tests` failed a pre-existing assertion unrelated to this chunk (scenario 2 expects an invalid-word memorize to preserve the buffer, but `MemorizeAction.tryMemorize` has called `buffer:clear()` on the invalid path since at least commit `9ae3719`, well before chunk 0/2 — the test file's comment is stale, not the implementation, or vice versa; flagged for whichever session owns `MemorizeAction`/Tests next, not fixed here as it's outside chunk 2's `Owns`). `Suites/Skills` (5/5), `Suites/Hardening` (3/3) and `Suites/Economy` (1/1) all passed in one playtest — `Skills` via the `RunTests` attribute + autorunner per CLAUDE.md, `Hardening`/`Economy` via a direct `TestRunner.runSuite` call in the same live session (Server datamodel) rather than two more playtest restarts, since `TestAutoRunner` only reads its attribute once at boot and the 2-iteration cap didn't leave room for three full restarts; `TestRunner` is documented as MCP-callable this way. Console was clean throughout; boot smoke (HUD, all controllers) initialized without error.

Pages touched: [[systems/SpellRegistry]] (`Color` alias, new § Auto-target range), [[systems/SpellCastService]] (§ Tuning — duplicate-constant note resolved), [[design/refactor-plan-2026-09]] (chunk 2 status/checkboxes, § Divergence log).

## [2026-09-08] ingest | Refactor chunk 3 — HUD ownership

F4 fixed. `DeathScreenGui` bound `screenGui.Enabled` to [[concepts/HudGate]] (`ArenaOnly`) **and** wrote that same property in its own `show()`/`hide()`. With the gate closed in the hub, `show()` wrote `true`, the gate correctly read that as owner intent, recorded `ownerWants = true` and re-suppressed; `hide()` then wrote `false` onto an already-`false` property, which fires no changed signal, so the retraction never reached the gate. The next arena entry faithfully restored a full-screen death overlay over a living player at full health. There is no repair on the gate's side — the write it would need to observe is one Roblox never reports — so the fix is a rule about call sites: **an owner never writes its own gated property.** `DeathScreenGui` now leaves the ScreenGui enabled and toggles a child `overlay.Visible`, the split `GameStateGui` and `ScoreboardGui` already used (which is why neither ever showed the bug); the countdown loop's liveness check follows the overlay. `HudGate` gained a throttled `Logger` warning at the one moment a violation is detectable (a closed-gate `true` write) — a warning is not a repair, but it names the file instead of leaving a cosmetic bug for a playtest six weeks out.

New `src/shared/Hud/__tests.luau` (`M.run()`, client-only — `HudGate` resolves `Players.LocalPlayer` at require time) pins all of it in four scenarios: (1) reproduces the F4 sequence and asserts the leak, deliberately, because the leak is the reason the rule exists; (2) the shipped `DeathScreenGui` shape — lobby death then arena entry draws nothing, and an arena death still shows the overlay; (3) `ownerWants` ends `false` for a compliant owner, read through the property after the gate opens since `ownerWants` is a module local; (4) `Always` is never suppressed and a `nil` `PlayerState` degrades to visible.

`_G` removed from the HUD. `_G.BrainFighter.requestDash` became `src/client/DashApi.luau` — a ModuleScript both `DashManager` (`setProvider`) and `DashButtonGui` (`requestDash`) require, resolved at request time so registration order does not matter, and returning `false` when unregistered so the button can log a real warning. All five `_G.PlayerHud.*` writers (`BuffTrayGui`, `DashButtonGui`, `GameplayHudGui`, `MindFullIndicatorGui`, `SpellMenuGui`) were deleted rather than ported: a grep of `src/` found no readers for any of the seven handles.

`TopRight` now stacks (F20/F22). It had `KillFeedGui`'s container and `BuffTrayGui`'s tray registered with no layout, so both drew at the region's top-right corner. Added `stackVertical = true` / `stackPadding = 8`; the feed keeps `LayoutOrder = 0` and its exact former position, the tray declares `BuffIconConfig.LAYOUT_ORDER = 1` below it. The tray container also moved to `AutomaticSize.XY` with a zero authored size — `AutomaticSize` treats the authored `Size` as a *minimum*, so the old `ICON_SIZE`-tall frame would have reserved a row in the new stack and pushed the feed down with no buffs active. Verified in-game: empty tray measures 0 × 0.

Config extraction (F23) for the five pairs named in the plan — SpellMenu, AttributeBar, BuffTray, PortalPanel, MemorizeButton (SettingsMenu deliberately skipped; it is deleted in chunk 12 per Q5). Every extracted number keeps its value. `AttributeBarConfig`: `TEXT_STRIP_HEIGHT`, `LABEL_INSET`, `LABEL_WIDTH_FRACTION`, `LABEL_HEIGHT`, `NUMERIC_RIGHT_INSET`, `NUMERIC_WIDTH_FRACTION`, `NUMERIC_FORMAT`, `NUMERIC_PLACEHOLDER`, `GAIN_SWEEP_START_WIDTH`/`_COLOR`/`_TRANSPARENCY`, `DRAIN_RIPPLE_START_SIZE`/`_END_SIZE`/`_COLOR`/`_TRANSPARENCY`/`_CORNER_SCALE`. `BuffIconConfig`: `LAYOUT_ORDER`, `ICON_IMAGE_INSET`, `STACK_INSET`, `STACK_WIDTH`, `STACK_HEIGHT`, `STACK_MIN_TO_SHOW` (the duplicated `stacks > 1` ternary became one `stackLabelFor` helper). `MemorizeButtonConfig`: `VALID_STROKE_PULSE_TRANSPARENCY`. `PortalPanelConfig`: `PRIMARY_LABEL`, `ORDER` (title/status/primary/cancel), `SIGN_LABEL_HEIGHT_FRACTION`, `SIGN_COUNT_HEIGHT_FRACTION`, `SIGN_LABEL_STROKE_TRANSPARENCY`, `SIGN_COUNT_STROKE_TRANSPARENCY`, `SIGN_ORDER`. `SpellMenuConfig`: `FILL_GRADIENT_ROTATION`, `LABEL_HEIGHT`, `LABEL_TOP_OFFSET`, `NUMERAL_FORMAT`, `FIRED_FLASH_COLOR`, `FIRED_DIM_TRANSPARENCY`. What is left inline in the Builders is `0.5` for centring and `* 255` for RGB channel conversion — geometry and unit constants, not tunables.

**Playtest (one iteration, all states verified on the client, not the server).** A per-frame client sampler recorded, across 3158 frames spanning a lobby death, an arena transfer and an arena death: `everEnabledInLobby = false`, `everOverlayInLobby = true`, `everEnabledInArena = true`, `everOverlayInArena = true`. Read that as: the owner did toggle its overlay on the lobby death (as it should), and the gate never once let the ScreenGui through in the hub, so nothing was drawn — screenshot of a visibly dead character in the lobby shows no dim, no countdown, no respawn button, with the buffer/ABSORB/spell orbs still up. On arena entry the gate restored `Enabled = true` with `overlay.Visible = false`: screenshot shows the boss bar and health bar returning over a living player and **no death overlay**. Dying in the arena drew the overlay with "Respawning in 2..." over an emptied health bar. `Hud.__tests` printed `[Hud.__tests] all scenarios passed`. The DASH button (mobile override on) was tapped for real via `user_mouse_input`: console logged `[DashController] roll start` and peak character speed went 0.0004 → 61.8 studs/s, with no "no dash provider is registered" warning — so `DashButtonGui → DashApi → DashManager → DashController` is wired end to end. Boot console clean, no compile errors, no HudGate owner-write warnings.

**Divergence from the plan:** the plan asks for the `HudGate` test as a unit suite entry, but the `Suites/Unit` wrapper is chunk 1's job and chunk 1 has not landed — the suite was invoked directly via `execute_luau` on the Client datamodel instead (it cannot run on the Server: `HudGate` resolves `Players.LocalPlayer` at require time). Second, scenario 1 of that test asserts the *broken* outcome for a non-compliant owner, which is unusual and deliberate: it is the only way to pin why the rule exists, and its message says to delete the scenario rather than weaken it if the gate ever learns to see the missing write. Third, the plan's `TopRight` item offered "stackVertical **or** BuffTray to its own region"; `stackVertical` was taken, and the tray's `AutomaticSize` change was a necessary consequence of it (documented above) rather than a separate decision.

Pages touched: [[concepts/HudGate]] (new § Owners never write the gated property; the triage table's retired `_G.PlayerHud.BuffTray` reference), [[systems/HUD]] (new § The dash bridge, § TopRight stacks; DashButton rows in the file listing and widget table; the ownership invariant), [[design/refactor-plan-2026-09]] (chunk 3 status/checkboxes, § Divergence log).

## [2026-09-08] ingest | Refactor chunk 1 — test harness tells the truth

Before this chunk, `RunTests="all"` could report a clean summary while silently skipping tests: two `__tests.luau` modules (`Dictionary`, `EnergyEconomy`) ran their asserts at `require` time instead of behind a callable, `WordBuffer.__tests` returned a bare function instead of a table (so the autorunner's `collectTestsInFolder`, which only accepts `{name=..., run=...}`-shaped tables, would have rejected a wrapper for it), and seven pure-Luau modules (`WordBuffer`, `EnergyEconomy`, `EnergyReservoirs`, `Dictionary`, `SpellRegistry`, `MemorizeAction`, `MindFullManager`) plus `Hud` had no `Suites/` wrapper at all — reachable only by a human typing `require(...).run()` into the command bar. Fixed: `Dictionary` and `EnergyEconomy` now expose `M.run()`/`{run=runAll}` instead of executing on require; `WordBuffer.__tests` now returns `{run=runTests}`; new `Suites/Unit/` wraps all eight in the same shape `Suites/Skills/castaction_tests.luau` established, with `SpellRegistry`'s wrapper following `spellexecutor_tests.luau`'s `(passed,failed)`-tuple idiom instead since its `__tests.luau` exposes `.runAll()`, not `.run()`.

Dead suites deleted (Decision Q8(a)): `Suites/Melee/*` (the melee chain is dead code; chunk 11 removes the modules it exercised) and three Multiplayer suite files whose C1/C2 deliverables' only listener (`BotSpawner`) chunk 0 already deleted — `drop_request_zone_gated`, `respawnzone_tracks_hrp_presence`, `applydamage_credits_bot_kill` — plus their shared `Helpers/restoreToSafeSpawn.luau`. `multiplayer_invariants.luau` trimmed to remotes that still exist (dropped the Weapon.Remotes and TDM-team blocks) and to drop its `Health.Events.PlayerRespawned` structural check, which chunk 0 had deferred (F19) because this test was the only reason that BindableEvent was still fired. The fire in `HealthService/init.server.luau` and the versioned instance (`PlayerRespawned.meta.json` — the plan named it `.model.json`, which was wrong; it's a bare `BindableEvent`) are both deleted now that nothing listens.

`MemorizeAction/__tests.luau` scenario 2 asserted an invalid word preserves the buffer; [[systems/MemorizeAction]] documents the buffer clearing on the invalid path as intentional ("letters are consumed regardless"), and `tryMemorize` has done that since `9ae3719` — the test was stale, not the module. Fixed the assertion to check `size() == 0` and `res.pattern == "XYZ"` instead.

NPC suites needed a live, state-machine-driven `Patroller_1`, not just the raw rig Model — a bare `ServerStorage.AIWorldData.Rigs.Patroller:Clone()` has a Humanoid but no `NPCController`, so `CurrentState` would never be set. New `Helpers/ensurePatroller.luau` reuses a boot-spawned `Patroller_1` when one exists (the observed common case — `NPCService` spawns it from `AIWorldData` before the autorunner's startup delay elapses) and only falls back to cloning + wiring its own `NPCController` (requiring `ServerScriptService.Server.NPC.Scripts.NPCController` directly, ticked on `Heartbeat`) when none exists; `teardown` only destroys what it created. `Hud/__tests` hit a different wall: it requires `Players.LocalPlayer` and errors on any server VM, and `TestAutoRunner.server.luau` is server-only with no client counterpart — `Suites/Unit/hud_tests.luau` checks `RunService:IsServer()` and reports an explicit `"skipped — client-only"` pass instead of manufacturing a false fail for a harness gap; it runs for real on an actual client VM.

**Playtest (one iteration).** `RunTests="all"` → `[AUTORUN DONE] 26/28 passed, 2 failed`, zero `[AUTORUN WARN] Skipped` lines, zero setup/run pcall errors — every failure was a real `verify` returning false. Per suite: NPC 2/3, Multiplayer 0/1, Phase3 7/7, Skills 5/5, Hardening 3/3, Economy 1/1, Unit 8/8 (including `hud_tests`' server-VM skip). Two pre-existing, out-of-scope bugs surfaced now that the harness isn't hiding them: `npc_deals_damage` fails intermittently from cross-test interference (the preceding `combat_disengages` test can leave the player mid-respawn right as this test snapshots its initial health), and `multiplayer_invariants` fails on a real placement regression — `ShotReplication` LocalScript missing from `StarterPlayerScripts`. Per "must not touch the modules under test," both are left failing and recorded on the chunk page rather than fixed here.

Pages touched: [[systems/Tests]] (full rewrite — discovery rules, the two `__tests` wiring idioms, fixture requirements, suite table with LIVE/deleted status, known-failing tests), [[concepts/MultiplayerTestPattern]] (retired § Shape 2 — its `BotSpawner`/`applydamage_credits_bot_kill` example no longer exists), [[systems/Loadout]] (drop-zone tests it cited are deleted; path is currently uncovered), [[design/refactor-plan-2026-09]] (chunk 1 status/checkboxes, § Divergence log, § Found).

**Follow-up (2026-09-08, same day, parent review).** Both "Found" items from the run above turned out to be test-side bugs inside this chunk's own `Owns`, not real regressions or out-of-scope module bugs — parent review sent them back before marking the chunk done.

`multiplayer_invariants`'s ShotReplication check was stale, not a live placement bug: `git show --stat 6610291` confirms `src/client/ShotReplication.client.luau` was deleted on purpose in that commit, alongside the Weapon.Remotes files this suite had already stopped asserting on. Deleted both halves of the check (StarterPlayerScripts-presence and stray-in-ReplicatedStorage) and the header comment bullet that motivated it; `wiki/concepts/LocalScriptPlacement.md` needed no change since it documents the historical incident, not current state.

`npc_deals_damage`'s flake was confirmed as cross-test interference: `combat_disengages` teleports the player 80 studs from the NPC as part of its own test, which can land them into `Workspace.Arena.DeathZone` and trigger a `DeathZoneService` → Lobby-and-back trip that's still resolving when the next test starts. Fixed test-side only (`NPCService`/`Perception`/`Actions`/`HealthService` untouched): `combat_disengages`'s `teardown` now calls `Helpers/restoreToSafeSpawn.luau` — recovered verbatim from before its deletion in this same chunk, since the exact fixture it implements ("put the player back on solid ground") was needed again — and `npc_deals_damage`'s `setup` gained `waitForStableFullHealth`, a bounded poll (8s) for the player's Humanoid to hold `Health >= MaxHealth` for a continuous 1s window, restarting on any mid-wait respawn and failing `setup` with a clear reason if it never settles.

Re-verification surfaced a third, previously-passing test failing for an unrelated reason: `blockspawner_fills_to_target` hardcoded `color ~= "red" and color ~= "green" and color ~= "blue"` in its `verify`, predating the wildcard tile system, so a block randomly rolling the shipped `"wild"` color intermittently failed a passing suite. Fixed by deriving the accepted color set from `Core/Colors.SPELL_COLORS` (reservoir colors' source of truth) plus `Wildcard.COLOR` (the wildcard tile color's source of truth) instead of a hardcoded list.

**Playtest (two more iterations, three total for this chunk).** Run 2 (after the ShotReplication + npc_deals_damage fixes): NPC 3/3, Multiplayer 1/1, Phase3 6/7 (new `blockspawner_fills_to_target` failure), Skills 5/5, Hardening 3/3, Economy 1/1, Unit 8/8 — 27/28. Run 3 (after the color-vocabulary fix): **`[AUTORUN DONE] 28/28 passed, 0 failed`** — NPC 3/3, Multiplayer 1/1, Phase3 7/7, Skills 5/5, Hardening 3/3, Economy 1/1, Unit 8/8. `RunTests` cleared and the playtest lock released after both.

Pages touched (this follow-up): [[systems/Tests]] (replaced § Known failing tests with § Stale-assertion pitfall — the general lesson: check what an assertion names against `git log`/`git show` before treating a failure as a live regression; `Files`/Fixture requirements updated for the restored `restoreToSafeSpawn.luau`), [[design/refactor-plan-2026-09]] (chunk 1's Found/results sections rewritten with root causes and fixes, three-run results table).

## [2026-09-08] ingest | Refactor chunk 4 — one damage path

Closed audit F1/F2 and the F34 kill-feed "Unknown" (decisions Q1(a), Q2(a)). `applyDamage.process` / new `applyDamage.heal` are now the only `Humanoid.Health` writers outside spawn-init: `HealthService` injects the module into `SkillEffects.setDamageSink`, the `damage`/`heal` handlers build a request (`sourcePlayer` from the delivery `source`, `damageAmp` folded in, `cause` = the skill name passed through `SkillDelivery.applyImpactEffects` → `SkillEffects.apply(spec, target, source, cause)`) and refuse with no sink — the client build has none, so "predicted run writes nothing" is now structural. The upward `pcall(require)` and `EffectSpec.useApplyDamage` are gone. `DamageRequest`/`DamageResult` carry `cause`; `GameModeService.onPlayerEliminated` credits it (the equipped-Tool read never worked — the Spelling Staff cast everything). `DeathZoneService` goes through the same path (`HealthConstants.INSTANT_KILL_DAMAGE`, `cause = death_zone`). PvP gate: `GameConfig.PLAYER_VS_PLAYER_ENABLED` deleted; `GameModeDefinition.getConfig().allowsPvP` (false on Lobby/NoOp), answered from the victim's session by a new `AllowsPvP` BindableFunction that `GameModeService` binds at file scope, injected into `applyDamage` as `allowsPvPFor(victim)`. `SkillBuffs.consumeShield` documented as shell-only; the body drain is `DamageModifierRegistry` alone.

**Playtest (one iteration, lock `chunk-4-damage`).** `RunTests="all"` → `[AUTORUN DONE] 28/28`, `RunTests` cleared. `Skills/__tests` scenario 8 now drives 25 damage through `SkillEffects.apply` into a 40 pool: Health untouched, pool 15 — drained once. `predicted_run_writes_nothing` listens on `PlayerDamaged` and asserts Inferno's `DamageResult.cause == "Inferno"` on the authoritative trial and no event on the predicted one (observed `causes=Inferno,Frost Nip`). Kill feed read from the **Client** datamodel via a `KillFeedEntry` recorder: `[death_zone] ZandaLuki`, `[FireballVolley] ZandaLuki`. Boss numbers unchanged: GroundSlam 25, Brain volley 5/shot, `cause=` stamped on every line. Player-sourced spell kills on another player still want the two-client check (Phase 6 stage 6).

Pages touched: [[systems/Health]] (rewritten: one damage path, callers table, PvP gate), [[systems/SkillPipeline]] (damage paths unified; stale `drawnLocallyBy`/`casterUserIdFrom` bullet and § Reserved Hooks deleted; shield drain paragraph), [[design/lobby]] (blocker closed, § PvP gate), [[systems/GameMode]], [[systems/Boss]], [[design/build-plan]], [[index]], [[design/refactor-plan-2026-09]] (chunk 4 done + divergences; chunk 9 note on NPC melee `cause`).

## [2026-09-08] ingest | Refactor chunk 5 — one respawn owner

Three player-respawn paths collapsed to one. `Players.CharacterAutoLoads = false` is now set first thing in `GameModeService.initialize`, and `GameModeService` is the only `LoadCharacter` caller for players — the first spawn in `onPlayerAdded`, every later one from the `Humanoid.Died` handler that knows the player's session (and so the delay and the pad). `HealthService`'s `RequestRespawn` remote is deleted along with the death-screen button that fired it (the button only became visible after the server had already respawned, so it was decorative), and `pendingRespawns` is gone from `HealthService` and `applyDamage` — the stale entry there let a client reload a *living* character. `HealthConstants.RESPAWN_TIME` renamed `NPC_RESPAWN_TIME` (non-player rigs only; the player number is `GameModeConstants.RESPAWN_TIME`). Also F17: `ScoreTracker.recentDamage` now expires on insert and drops the key on the victim's `Died`/`Destroying`; and F13's two `SpawnManager` offsets are named `SPAWN_VERTICAL_OFFSET` / `SPAWN_FALLBACK_CFRAME`. Verified in playtest: exactly one `CharacterAdded` per death in hub and arena, overlay shows and clears, harness 28/28. See systems/Health § Respawn, systems/GameMode § Respawn, design/refactor-plan-2026-09 § Chunk 5.

## [2026-09-08] ingest | Refactor chunk 6 — the energy ledger enforces

`EconomyConstants.ENFORCE` flipped to `true`: `EnergyLedger.checkCast` now refuses casts a player provably never earned, closing the last item of the 5.4 hardening brief and the "client-trusted affordability" PvP blocker. The flip was only meaningful once F9 was closed in the same commit — `RoundManager` now passes its roster on `RoundStarted` and `EconomyService` resets each member's account, so the server ceiling no longer carries across rounds and lobby banking. `EnergyLedger.reportMemorize` also refuses any payload above `WordBuffer.DEFAULT_CAP` outright, ahead of the account lookup and the per-tile walk, in both modes.
Measured playtest: four honest words and three casts through the real client modules and remotes produced **zero** would-reject lines, with a reset line on every round start; harness `all` 30/30 before and after the flip. Sample limits (one player, no discards, no wildcards) recorded on systems/SpellCastService and in the plan. See systems/SpellCastService § Validated memorize, design/lobby § PvP blockers (+ the Q4(a) charge-tier note), design/refactor-plan-2026-09 § Chunk 6.

## [2026-09-08] ingest | Refactor chunk 7 — one VFX broadcast lane

The client-trusted spell-VFX relay is gone: `VfxBroadcastService`, `BroadcastSpellVfx` and `SpellVfxEvent` deleted (audit F6), and with them the prediction layer's habit of drawing impact bursts at a target the server had not confirmed (F7). `VfxController` now listens on the Rojo-versioned `CastAction/Remotes/SpellResolved` BindableEvent — no `CastAction` require, so no executor chain on a presentation script (F29) — and draws the cast cue only, via the new `SkillVisuals.spawnCastCue`. The authoritative run raises the same cast cue for everyone else from `SpellExecutor.cast` with `drawnLocallyBy = ctx.predictedBy`, and the `instant` handler raises impact cues for every client (`SkillVisuals.spawnImpactCues`, tier-aware through the new `DeliveryCtx.tier`) — Q9(a): one RTT on impacts, accepted. `ProjectileVfxEvent` folded into `VfxBroadcast` as the `projectile` kind and `ProjectileVfxController` into `WorldVfxController`, so `WorldVfxEvent` is the one server→client lane. `SkillDelivery`'s hittables cache now connects its Heartbeat on first use (authoritative-only callers, so server-only). F21: the HUD stopped running gameplay — `client/SpellCastController` owns auto-target, `castSpecific` and the `SpellCastServer` relay, `SpellMenuGui` forwards `castRequested` through a `RequestCast` BindableFunction and plays the result.
Verified on the caster's client with honest energy: `cast_green_t1` local at t+0, `impact_heal` from the server at t+63 ms, one of each; a ledger-refused cast drew the cast cue only. Harness 30/30, `predicted_run_writes_nothing` green. **Two-client count outstanding** (local-server windows are not visible to the MCP proxy) — chunk stays `claimed`. Pages: [[design/client-server-boundary]] (relay row + chunk-7 note under Stage 6), [[systems/VisualEffects]] (frontmatter `implemented`, banner, § Architecture and § RemoteEvent Contract rewritten for the one lane), [[systems/HUD]], [[systems/CastAction]], [[systems/SkillPipeline]], [[index]], [[design/refactor-plan-2026-09]] § Chunk 7.

## [2026-09-09] ingest | Refactor chunk 7 closed — two-client VFX count

Chunk 7 (`e5d31a7`) moves from `claimed` to `done`. The outstanding two-client check ran on a Studio local server with two players and the paste-in counter (`nimbalyst-local/chunk7-client-counter.lua`) in each client's Command Bar. Caster Player1 with honest energy (`RAN`, `DATE`, ledger enforcing) cast a T1 Mend: the caster drew the predicted cast cue at t+0, received the server's copy 47 ms later with `drawnLocallyBy` = itself and did not draw it again, then received and drew `impact_heal` once; the observer Player2 received the cast payload once (`drawnLocallyBy` = caster) and drew it once, and received and drew `impact_heal` once. Three further Mends the server refused (`green cast costs 5, ledger has 1`; the next two silent under the rejection-log budget) drew the cast cue on the caster only and nothing on the observer. Every block pop reached both clients with `drawnLocallyBy` = the popper, skipped on the popper's client and drawn on the other. This is the first VFX verification in the project taken on a second client rather than inferred from payloads. Pages touched: [[design/refactor-plan-2026-09]] § Chunk 7 (status + counts), [[design/client-server-boundary]] (Stage 2 "still outstanding" closed).

## [2026-09-09] fix | Attack spells fizzled in the lobby — TargetDummy was never an auto-target candidate

Reported after the chunk 5/7 playtests: `Firebolt` in the lobby always logged `cast fizzle — no target in range`. Not a chunk 7 regression: `findAutoTarget` (moved unchanged from `SpellMenuGui` into `SpellCastController`) only ever considered `NPC`-tagged models and `workspace.Boss`, both of which live in the Default arena; `Workspace.Lobby.TargetDummy` carries only `Damageable`, 95 studs from the lobby spawns and well inside the 150-stud range. Chunk 5 made the first spawn land in the lobby, which is what surfaced it. Fix: the picker also iterates `HealthConstants.DAMAGEABLE_TAG` models (same living-Humanoid + nearest-distance filter). The server side needed nothing — `SpellCastValidation.checkTarget` accepts any workspace Model within `MAX_TARGET_DISTANCE_STUDS`. Verified in an MCP playtest from the lobby spawn: red and blue T1 casts now pass target resolution and stop at the client affordability check (`cannot afford Firebolt (cost 5, have 0)`) instead of `no target in range`; a full server apply on the dummy is the next honest-energy cast anyone makes there. Pages touched: [[systems/SpellRegistry]] (candidate set + controller name), [[systems/SpellCastService]] and [[systems/Boss]] (stale `SpellMenuGui.findAutoTarget` name).

## [2026-09-09] ingest | Refactor chunk 8 — sessions own their scores (and their registry)

`SessionRegistry` (`src/server/GameMode/Scripts/SessionRegistry.luau`) now owns `sessions` / `playerSessions` / `queued` and the `create` / `destroy` / `transferPlayer` / `setQueued` / `forPlayer` / `forArena` / `rosterOf` / `allowsPvPFor` calls; `GameModeService` is boot wiring, the player lifecycle and kill routing only. The three BindableFunctions (`TransferPlayer`, `SetPlayerQueued`, `AllowsPvP`) are deleted from disk and gone from Studio — `LobbyService` and `HealthService` require the module (F16, Q6). `ScoreTracker` is an instance per session, built and owned by its `RoundManager`, broadcasting `ScoreUpdate` / `KillFeed` to its own members; the leaderstats mirror and the assist history stay module-level; `recordBotKill` deleted (F12). `SpawnManager.getBestSpawn(player, arenaId, roster)` scores threats from the roster it is handed (F13). Every team branch is gone — `TEAMS_ENABLED`, the friendly-fire branch in `applyDamage`, nametag team colour, `winnerTeamName` (payload, `RoundManager`, `GameStateGui`), `getTeamConfig`, `teamBased`, `GameModeTypes.luau` — and `ROUND_TIMER_ENABLED` / `ROUND_COUNTDOWN_ENABLED` became `timeLimit` / `countdownSec` on the mode config; `RoundTimerGui` shows its chrome only when the payload carries `timeLimit` (F34, Q7). `Arena.SpawnTags.Default` names the shipped arena's `FFASpawn` pad. Three new `Suites/Multiplayer` tests; harness 33/33. Single-client playtest through the real portal: a lobby death gave the client a 1-row scoreboard (`d1`), the transfer started the Default round with a fresh 1-row scoreboard (`d0`), nothing reset the lobby, and the timer chrome stayed hidden. Two-client scoreboard check user-driven via `nimbalyst-local/chunk8-client-scoreboard.lua`. Pages: [[systems/GameMode]] (full stage-7 rewrite), [[design/lobby]] (§ Session model registry/scores rows, § Stages 5–7, PvP gate, stage-4 "deliberately not"), [[systems/Health]] (PvP gate wording, friendly-fire section removed), [[index]], [[design/refactor-plan-2026-09]] § Chunk 8.

## [2026-09-09] ingest | Refactor chunk 8 closed — two-client scoreboard check

Chunk 8 (`be227ba`) moves to `done`. On a Studio local server with two players and `nimbalyst-local/chunk8-client-scoreboard.lua` in each client's Command Bar, Player1 took the PvE portal: its client received one `ScoreUpdate` listing only itself and `GameStateChanged Active timeLimit=nil` (then the existing 1 Hz Active broadcast); Player2, still in the lobby, received no score or state broadcast at all. That is the disjoint-roster case the suite could not build with one player — a round start in one session reaches only that session's roster, and each scoreboard shows only its own session. Pages touched: [[design/refactor-plan-2026-09]] § Chunk 8 (status + layer-2 line).

## [2026-09-10] ingest | Refactor chunk 9 — the world knows its arena

Boss and NPCs are per arena session: `BossService` and `NPCService` build one cycle / one NPC set per arena off the GameMode `RoundStarted` / `RoundEnded` events (which now carry `arenaId`), reconcile against `SessionRegistry.all()` at boot, stamp every spawned rig with `ArenaId`, and gain `disable()`/`destroy()`. New `src/shared/Skills/Hittables.luau` is the one target definition — `SkillDelivery.collectHittables`, `CosmeticProjectile.collectRigs` and NPC `Perception` all read it, filtered to the source rig's arena (players via the Player attribute, rigs via their own; absent = Default). Blocks carry the pool's `ArenaId` and `ConsumeBlock` refuses a mismatch (`checkArena`, before range). NPC damage requests now carry `cause = Archetype`. Pages: systems/Boss, systems/NPC, systems/BlockShoot, systems/BlockSpawner; plan: design/refactor-plan-2026-09 § Chunk 9.

## [2026-09-10] ingest | Portal panel would not re-show after a "Not now"

User-reported from play: declining a portal, walking off the pad and walking back on left the confirm panel absent. Not the dismissal bookkeeping — `PortalGui.dismissedPortal` clears correctly on walking out of range, and the same failure reproduced with no dismissal at all, on any second approach. Root cause is in `PortalPanelBuilder:setShown`: the hide path connected a `Completed` handler that set `Visible = false`, and the show path cancelled that tween. `Tween:Cancel()` fires `Completed` again with `Enum.PlaybackState.Cancelled`, even on a tween that already finished, and the deferred fire landed between `Visible = true` and the show tween's first move off transparency 1 — so the stale handler hid the panel it was reopening. Measured in a playtest before the fix (`Visible=false transp=0.120`, a faded-in frame that is not on screen) and after (`Visible=true transp=0.120` on re-entry, both with and without a "Not now"); harness 34/34. Fix: hide only on `PlaybackState.Completed`, and disconnect the listener before cancelling. Pages touched: [[design/lobby]] § stage 4c.

## [2026-09-10] ingest | Dev mana cheat works again under ENFORCE

Reported from play: the `1`-`4` mana hotkeys stopped producing castable mana. Not a regression in the keys — chunk 6 flipping `EconomyConstants.ENFORCE` to true is what exposed them. The cheat only ever filled the client's `EnergyReservoirs`; the server prices casts against `EnergyLedger`, which credits only spelled-for energy, so every cheated cast died at `checkCast`. Reproduced with `DevFillMana = 2` and a real `RequestCast` invoke: `[DevDebug] reservoirs set to T2 (10 each)` followed by `[SpellCastService] rejected SpellCast — red cast costs 5, ledger has 0`. The cast reports `ok` on the client and silently never lands, which is why it reads as broken spells rather than a stale cheat. Fix gives the cheat its missing server half in the system that owns the answer: new `Shared/Economy/Remotes/DevGrantEnergy` RemoteEvent, `EnergyLedger.devSetCeiling` (set, not add, mirroring the client's fill so pressing 2 after 4 lowers both sides), and a handler in `EconomyService` gated on `RunService:IsStudio()` — the wire carries a tier, not an amount, so a forged fire can ask for no more than the keyboard already gives. Verified: `dev mana grant — ZandaLuki ledger set to T2 (10 per colour)`, then red and blue T1 casts both reached `(server apply)` and took the dummy 100 -> 95 -> 90. Harness 34/34. Pages touched: [[concepts/DevDebugHotkeys]], [[systems/SpellCastService]] § Validated memorize.

## [2026-09-10] ingest | The `[` / `]` dev word earns real ledger energy

Follow-up to the mana-cheat fix, same split-brain one key over. `DevDebug`'s `[` conjures a letter into the buffer without popping a block, so the ledger never held it and `]` failed coverage. Reproduced through real key input: seven `[` presses then `]` gave `[MemorizeAction] memorize ok — CATALOG` on the client and `[EconomyService] rejected memorize from ZandaLuki — claimed 2 x A/blue, holds 0` on the server — under ENFORCE the client banks energy the server will not let any cast spend. Fixed with a new `Shared/Economy/Remotes/DevCreditLetter`: `[` reports the conjured letter and `EconomyService` credits it with `EnergyLedger.creditBlock`, the same call `BlockShootService` makes on an accepted consume. Deliberately a credit and not a grant — the `]` then runs the real `ReportMemorize` path, real coverage check and real `EnergyEconomy` split, so only the letter's ORIGIN is faked and a dev word earns exactly what a spelled word earns. Verified: `[EconomyService] ZandaLuki memorized CATALOG`, then blue and red T1 casts funded by that word alone both reached `(server apply)` and damaged the dummy. Harness 34/34. The standing "discount any would-reject line after a `[` press" advice is retired on both pages — a rejection there is a real finding again. Pages touched: [[concepts/DevDebugHotkeys]], [[systems/SpellCastService]] § Validated memorize.


## [2026-09-11] ingest | Refactor chunk 10 — presentation dedupe and layering

The four attribute-driven status visuals (freeze, burn, shield, charge orb) now share one binder: new `src/shared/Vfx/CharacterAttributeWatcher.luau` owns the rig table, the cached Humanoid, both exits (`Died` + `AncestryChanged`), the `initial` refresh a late joiner needs and the tagged-rig retry, with `enable()`/`disable()`/`destroy()`. Each controller is reduced to its handler pair plus two flags, and the flags are deliberately not uniform: Freeze and Inferno watch tagged rigs (freeze is aimed at the boss more than anything else), Shield and Charge watch players only — Shield because the absorb pool is selfTarget-only and both shell tests scan players, so a bubble on a boss would deflect nothing; Charge because nothing writes the charge attributes on a rig and the boss windup now has its own lane. The controllers also tear down on `script.Destroying`, since Rojo replaces them on every sync and each replacement used to strand connections and welded shards.

**`grep "require(.*Skills" src/shared/Vfx` is down to one line** — `SkillConstants`, for the damageable-tag list — which is the point of the chunk: Skills may require Vfx, Vfx may not require Skills. The three offenders now take the gameplay fact as a parameter. `ShieldVfx` is handed `diameterStuds` (still `SkillBuffs.SHELL_RADIUS_STUDS * 2`, now resolved by the controller). `ChargeOrbVfx` is handed `ChargeInputs` — the roster's top tier and this colour's tier names — instead of querying `SpellRegistry`, which also retires the `getSpell` pcall guard: a colour that tops out at T3 simply has no fourth name. `CosmeticProjectile` takes `drawAt`, `shellContactFor` and `rigWithin`; `shieldedRoots` and the two closures *moved* into `WorldVfxController`, a client script that may require what it likes, and `SkillBuffs.shellEntry` stayed put so the drawn block and the authoritative one cannot disagree about the same sphere.

New `src/shared/Vfx/MotePath.luau` is the one copy of the curved mote flight (quadratic Bézier, control point bowed in a random roll around the travel axis, per-mote flight shortened by a jitter fraction), shared by `ChargeOrbVfx` and `collectStream` which had drifted copies. The numbers stay with the callers — a block's take is a quick shower, a charge is a slow inward pull — and the jitter bands are named constants on both sides.

The boss windup telegraph lost its private lane: `BossWindupEvent` and `client/BossWindupClient.client.luau` are deleted, `BossStates` calls `SkillVisuals.spawnTelegraph(style, rig, durationSec, radiusStuds)`, and that routes server→`VfxBroadcast.telegraph` / client→draw like every other primitive in that module. Both renderers moved with it and their inline tuning became `TELEGRAPH_*` constants. `WorldVfxEvent` is again the one server→client VFX lane.

Verified, single client (one playtest, lock `chunk-10`): harness `all` **34/34**, `RunTests` cleared. With the statuses written from the server, the **Client** datamodel showed 15 `IceShard` welded to the rig, 16 Inferno instances in it and 1 `SpellShieldBubble`, all going to 0 with no strays when the attributes cleared. After taking the PvE pad the client rendered both telegraph styles off the new lane — `TelegraphChargeGlow` growing 3 → 5.4 studs in 0.35 s, `TelegraphAoeIndicator` at `0.25 × 44 × 44` (GroundSlam's 22-stud radius) — and a boss volley drew 11 `CosmeticProjectile` Parts, so the injected seams fly. The charge orb is the one visual a single client cannot check (the controller skips the local player by design), so it leads the two-client snippet. Rojo removed both deleted Studio instances itself; the `.rbxl` needs saving.

Pages touched: [[systems/VisualEffects]] (new § "Who each status watches", new § "The Vfx layer does not depend on the Skills layer", telegraph row on the kind table), [[systems/SkillPipeline]] (status-visual rows), [[systems/ChargeCast]] (players-only watcher, `ChargeInputs` for the name label), [[design/client-server-boundary]] (the retired `BossWindupEvent` lane), [[design/refactor-plan-2026-09]] § Chunk 10.

## [2026-09-14] ingest | Test-harness wiki pages brought back in line with the tree

The three testing pages had drifted since the 2026-09 refactor. [[systems/Tests]] listed the Multiplayer suite as one test and Hardening/Economy as 3/1; the tree has 4/4/3 (chunks 6, 8, 9 added `ledger_*`, `registry_views_agree`, `sessions_isolate_scores`, `transfer_moves_roster_and_attributes`, `blockshoot_arena_match`). Added the full per-suite file list, a "Test module shape" section (lifecycle, console markers, `TestResult_*` / `TestRunSummary` attributes, 10s + 3s boot timing), fixture notes for the Economy and session tests, and the 34-test total (last verified 34/34 on 2026-09-11). [[concepts/MultiplayerTestPattern]] still described `multiplayer_invariants` as asserting `ShotReplication` placement and TDM spawns — it now checks GameMode remotes and Health events only (the stale assertion was trimmed in `f8d9dc1`); added Shape 3 for the single-player `SessionRegistry` tests. [[concepts/ServerLogicTestHarness]] named `SimulateLoadoutCycling`, `DevAutoEquipTool` and `BotSpawner` as the working examples; all three were deleted in chunk 0 (`ba9891d`), leaving `DevSmokeTestKillFeed`. Marked the pattern mostly superseded — the autorunner is a server Script, so a suite module drives server modules directly — and pointed to writing a suite test first. Index line for Tests still said "NPC/Melee"; fixed. Follow-up the same day: added a § "Pipeline at a glance" Mermaid flowchart to [[systems/Tests]] (drive → boot → run → report → read back, stacked top-to-bottom so it stays legible at page width; render-checked headless) and a § Glossary (Studio terms such as workspace attribute, DataModel, server/client VM; harness terms such as suite, test module, `ctx`, wrapper, result attributes).

Not touched: [[systems/LetterBlaster]] line 43 and [[design/tap-to-pop]] still describe `DevAutoEquipTool` / `DEV_AUTO_EQUIP_TOOL` as if present (deleted in chunk 0). Left for a LetterBlaster-page pass.

## [2026-09-14] ingest | Refactor chunk 10 closed — two-client visuals check

The last gate for chunk 10 (`b77ec1c`) was the user's 2-player local-server run with both players in the Default arena and `nimbalyst-local/chunk10-client-visuals.lua` pasted into each window. Each client reported the OTHER player's charge orb APPEAR while a panel was held and GONE on release, the other player's shield bubble APPEAR, burn and freeze APPEAR/GONE on `Patroller_1` and on `Boss`, and `TelegraphChargeGlow` appear/gone on every boss windup. All five presentation lanes render on a second client. The parent's pre-commit harness runs (33/34, then NPC-only 2/3, a different NPC test each time) are NPC-suite flakiness — the fixture rig flaps `Combat -> Idle -> Combat` and path-fails toward the arena's patrol points from the Lobby — and are noted under plan chunk 11, which owns the AI files. Pages: design/refactor-plan-2026-09 § Chunk 10 (status + divergences), § Chunk 11 (note).

## [2026-09-14] ingest | Refactor chunk 11 — boss ownership, the AI layer moves, the melee stack finally goes

Two commits. `53a43d5` first, on its own, so the harness could be trusted for
the rest: the NPC suite's flakiness was not the fixture but the decision tick.
`PathfindingService:ComputeAsync` yields, so calling it from a state's `update`
parked the whole tick and the next Heartbeat started a second one on a fresh
thread — two ticks racing over one blackboard, with a stale Patrol update
issuing `Humanoid:MoveTo` seconds after the machine had entered Combat and
walking the rig out of the fight. Path computes now run on their own thread and
the action reports Running until the result lands. A patrol route is also local
to the rig now (`NPCConstants.PATROL_ROUTE_MAX_RANGE`), so the Lobby fixture
stops path-failing at the arena's points every frame — which is what used to
truncate the whole test log out of the console. NPC suite 3/3 twice in a row,
then 34/34 on the full run.

The refactor commit: `Perception`, `StateMachine` and `Actions` moved from
`server/NPC/Scripts` to `server/AI/Scripts`, which is what they always were —
the boss ticks all three. `States/` stayed under `NPC/`, being archetype
behaviour rather than the generic layer. Both the boss's CFrame lerp and the
Patroller's CFrame snap are gone, replaced by one `Actions.FaceTarget` that
owns an `AlignOrientation` per rig and switches `AutoRotate` off only for as
long as it holds it. `laserBeamEffect` moved to `shared/Vfx` and the NPC tracer
now goes over `VfxBroadcast.beam` to a client draw that already existed —
verified with the NPC in Combat for 361/361 frames while the Server datamodel
held 0 beams and the Client drew 13. `Actions.MeleeAttack` and
`Weapon/Melee/*` are deleted; `src/shared/Weapon` holds no Luau at all now,
only the two `ignoreUnknownInstances` metas that keep Rojo off the Studio-side
`Objects` and `ViewModels`. Freeze restores `BaseWalkSpeed` read at restore
time, so a boss whose phase changed mid-freeze thaws at the new phase's speed
(checked live: 6 → 0, base bumped to 10 while frozen, lifted to 10).

Two things worth knowing. Every shipped boss type has exactly one phase and
`BossPhaseManager` scans from index 2, so the phase-change race F5 describes is
latent, not live — the mid-freeze base bump stood in for a transition that
cannot currently happen. And the before/after yaw sampling did not reproduce
F5's turn jitter on the server (4.63 vs 5.87 degrees max per frame); the
constraint is right by the ownership rule, but if the jitter is real it is a
client-side artifact of replicating those CFrame writes.

Studio: empty `Weapon.Scripts` / `Weapon.Melee` folder shells were pruned by
hand under a ChangeHistoryService waypoint — **the `.rbxl` needs saving**.
Pages: [[systems/NPC]], [[systems/Boss]], [[systems/Weapon]] (final REMOVED
note), [[systems/Health]], [[systems/VisualEffects]], [[systems/LetterBlaster]],
[[index]], design/refactor-plan-2026-09 § Chunk 11 (done + divergences).

## [2026-09-15] ingest | Chunk 12 — HUD ports + settings cut

`DeathScreenGui`, `DamageFeedbackGui`, `GameStateGui`, `ScoreboardGui`,
`BossHudGui` and `KillFeedGui` were hand-built inline (F24); each now has a
`<Name>Builder.luau` / `<Name>Config.luau` pair in `src/shared/Hud/`, same
split as the rest of the HUD. `HudConstants.LAYERS` replaces the five
per-file `DisplayOrder` literals (and the unread `HUD_DISPLAY_ORDER`) with
named tiers (`Hud`/`Overlay`/`Feedback`/`Scoreboard`/`Modal`);
`HudLayoutManager:attachScale` gives each own-ScreenGui element a `UIScale`
driven by the same `viewportY / REFERENCE_HEIGHT` formula the shared `HudGui`
uses, so none of them ignore `HudConstants.REFERENCE_HEIGHT` any more.
`RoundTimerGui` was not ported (still hand-built) but its literal
`DisplayOrder` was switched to `LAYERS.Overlay` too, since the chunk's
done-condition was "no literal `DisplayOrder` left in `src/client/UI`".

Settings menu cut per Q5(a)/F25: `SettingsMenuGui.client.luau`,
`SettingsMenuBuilder.luau`, `SettingsMenuConfig.luau` and the `P` keybind are
deleted — the menu wrote `Settings_*` attributes nothing read, and its
intended crosshair consumer (`ReticleBuilder`) was already dead code. Tracker
BRA.21 (local key, no team on this workspace) tracks a real settings surface
for later.

Verification: harness `RunTests=all` and a client-side playtest checking
each ported element's `UIScale.Scale` against the viewport formula — see the
chunk's session report for the actual numbers. Two-viewport (720p/1440p)
confirmation via Studio Device emulation is user-driven and was still
pending when this entry was written.

Pages: [[systems/HUD]], [[concepts/HudGate]], [[concepts/BuilderConfigLayout]],
[[design/lobby]], design/refactor-plan-2026-09 § Chunk 12 (done + divergences).

## [2026-09-15] ingest | Refactor plan 2026-09 closed — chunk 12's 720p check

The user ran `nimbalyst-local/chunk12-viewport.lua` at 1280×720 in the arena:
the five own-ScreenGui HUD elements sat at `UIScale` 0.6667 (720/1080) and the
shared `HudGui` at 0.6130 (662 px after the inset), both exact, with
DisplayOrders reading from `HudConstants.LAYERS`. No 1440p preset exists in
the Device list, so that size was not run; three exact heights and an
unclamped formula were accepted instead. Chunk 12 is done, which closes every
chunk of [[design/refactor-plan-2026-09]] and Phase 7 of [[design/build-plan]].
Plan page header and `updated:` bumped; build-plan Phase 7 marked done.
Still open from the plan: chunk 9's two-arena client check (user skipped),
`RoundTimerGui` unported, tracker BRA.21 for a settings surface.

## [2026-09-19] ingest | Phase 6 stage 5 — PvE boss mode

The shipped arena runs a round with a beginning and an end. `Modes/PvEBoss`
is the registry default and what `Workspace.ActiveGameMode` now names (it
said `TeamDeathmatch`, stale since `6610291`, and had been falling back to
No-Op all along). Taking the PvE portal starts a 5 s countdown, then a 300 s
round; players keep respawning, there is no wipe rule, and the clock is the
fail state. The objective is not a player kill: `BossService` fires a new
server-side `BossDefeated(arenaId)` Bindable from its Died handler, beside
the Boss RemoteEvents so the mode module — in ReplicatedStorage like its
siblings — never reaches into ServerScriptService. Mode callbacks
(`onRoundStart` / `onRoundEnd` / `checkWinCondition`) now carry the arena
id, because one mode table serves every session running it and PvEBoss
keeps `defeated[arenaId]`. An empty score table also ends the round, which
closes the stage-4a trap (a session left empty stayed Active) where 4a said
it belonged. Going home is `RoundManager.onIntermissionEnd` → the registry's
`sendRosterHome`; RoundManager still knows nothing about lobbies.
`LobbyService` refuses a portal join while the target is in PostRound.

Verification: Multiplayer suite 7/7 with three new `pve_*` tests (defeat,
emptied roster, intermission → lobby — the last through a real transfer and
the real 10 s intermission). One playtest of the full loop, read from both
VMs: `Transferred Lobby → Default` → `Countdown: 5 seconds` → `Round
started! Timer: 300s` → Boss spawned with `ArenaId=Default` → client
`RoundTimerGui` reading 4:45 → server-side `Humanoid.Health = 0` →
`Boss defeated — respawning in 5 s` / `Win condition met! Winner: none` /
`NPC set torn down` / `Boss cycle stopped` (no second spawn) → client card
`ROUND OVER / No winner / Next round in 7...` → `Transferred Default →
Lobby`, `PlayerState=InLobby`, BossHud/GameState/RoundTimer ScreenGuis
disabled by HudGate.

Worth knowing: the round-over card reads "No winner" for a boss kill — the
payload has no outcome field; "BOSS DEFEATED" is a small follow-up on
`GameStateChanged`, not done here. The `refuse()` path only logs on the
server, so a player refused during an intermission gets no message; that
rides with stage 6's queue work. The `.rbxl` needs saving (`ActiveGameMode`
changed with no undo waypoint available).

Pages: [[design/lobby]] (§ Stage 5 detail + stage row), [[design/build-plan]],
[[systems/GameMode]], [[systems/Boss]], [[systems/Tests]], [[index]].

## [2026-09-19] ingest | Phase 6 stage 6 — PvP duel

`Modes/PvPDuel.luau` on two scene-authored duel pads (`Workspace.DuelPads/{Duel1,Duel2}`, `ArenaSlot` tag + `ArenaId`/`Mode` → `GameModeService.createSceneSlots`). `ModeConfig.minPlayers`/`maxPlayers`, `RoundManager.minPlayers()`/`freeSeats()` (a capped round fills before it starts) and a post-countdown roster re-check; `LobbyService` queue made real — `TargetMode` pool portals, intake only when a pad can start, 1 s flush, PvE PostRound refusal → queue, published `Capacity`. `RoundOutcome` ids on `checkWinCondition`/`getRoundLeader`/`RoundEnded`/the PostRound payload, `Hud/RoundOutcomeCopy`, `GameStateBuilder.setOutcome`, `RoundTimerGui` ported to Builder+Config; `HealthService` round-start heal via `applyDamage.heal`. User calls: forfeit = survivor wins; `DuelKillLimit`/`DuelTimeLimitMin` Workspace tunables; heal every mode. Multiplayer suite 10/10, one client-verified playtest (queue → cancel → boss round at full HP → `BOSS DEFEATED` card → lobby). Pages: design/lobby (§ Stage 6 detail, open questions resolved), design/build-plan, systems/GameMode, systems/HUD, systems/Health, systems/Tests, index. The `.rbxl` holds the pads and both attributes and needs saving.

## [2026-09-20] ingest | Arena instancing — future-work plan, decision = stay single-server

New `design/arena-instancing.md` written the day after stage 6, prompted by "should a new duel pad spawn when the hub is busy?" Compares the three Roblox patterns (reserved match servers, fixed in-server arenas, in-server dynamic instancing); records the user's decision to stay on fixed scene-authored pads and author more before writing code. Costs both switch paths against the actual `src/` seams — `DeathZoneService`/`SpawnManager`/`livePortals`/`Hittables` already runtime-safe, only `BlockSpawnerService` and `createSceneSlots` scan once at boot — with Mermaid diagrams and a teardown-race warning. Linked from `index.md` and `design/lobby.md` (not-in-stage-6 list).

## [2026-09-20] ingest | Phase 6 stage 7 — systems/Lobby written, Phase 6 closed; game-page drafts

New `systems/Lobby.md`: ownership table, the two portal shapes (`TargetArenaId` / `TargetMode`), the queue algorithm as a flowchart (`pruneQueue` → `candidateSessions` fullest-first → `intake` → `transferPlayer`), the validation table, published counts and sign copy, `PortalGui` behaviour, player state, the hub geometry, constants, files, verification history, and the test gap (queue logic is Script-local; extract `LobbyQueue` if it grows rules). Stage 7 row ticked on `design/build-plan` and `design/lobby`; `systems/GameMode` description no longer says "Lobby and NoOp". New `design/game-page.md` drafts the Phase 5.4 store assets (descriptions, icon concept, thumbnail shot list, upload path) — nothing uploaded.

## [2026-09-20] lint | BRA.20 wiki lint re-run after Phase 7 + Phase 6

Mechanical pass over 60 pages (script: wikilinks/orphans, `src/` citations, `updated:` vs git). 0 orphans; the 6 broken wikilinks are `WIKI.md` template placeholders and historical `log.md` entries. 59 dead `src/` citations, 56 on REMOVED / self-flagged / planning / log pages by design; 3 fixed on live pages — `systems/AudioSFX` (weapon `playSoundFromSource` marked historical), `concepts/ModelJsonInstances` (melee example → `PortalRequest.model.json`), `design/tap-to-pop` (`Actions.luau` moved to `server/AI`). 8 `updated:` bumps where chunk 7/10/11 docs edits skipped the frontmatter, plus `index`. `git log --name-only` since `c026a03`: every `src/` commit without a wiki file was covered by a docs commit in the same batch (chunk 12's `79298f8`, chunk 11's NPC fix in `systems/NPC`). The 12 design-intent drifts in `design/system-audit-2026-09` cross-checked and annotated: all closed.

## [2026-09-20] ingest | Settings surface — SFX volume, Reduced effects, letter palette (BRA.21)

New `systems/Settings.md`. `Settings` is a pure module (keys, defaults, normalize on read and write, attribute IO on any holder — LocalPlayer in the game, a Folder in the Unit suite). `SettingsController` owns a `SoundService.Sfx` SoundGroup and routes every Sound into it (scan + DescendantAdded on SoundService and workspace, one writer of `SoundGroup`), and applies the palette through `Colors.setPalette` plus a repaint of every tagged block. `Colors` now owns `PALETTES` (default = the LetterBlocks tints; high_contrast = Okabe–Ito) and `tint()`; block faces, hover fill, buffer tiles and spell-menu discs (incl. ready halo + motes on `repaint`) draw through it — the Phase 5.3 "colour type dedup ×4" closed as a side effect. `spawnEffect` drops lights and halves bursts, `ScreenImpact` skips, when Reduced effects is on. `SettingsGui` = gear in TopRight + panel at Modal, both `LobbyOnly` (first users). Pages touched: HUD, HudGate, LetterBlock, VisualEffects, Tests, index, build-plan (5.3 row + changelog).

## [2026-09-22] ingest | Phase 5.4 analytics — onboarding funnel + loop-health events

New `systems/Analytics.md`. Roblox `AnalyticsService` via one listening Script (`AnalyticsReporter`) over a pure `OnboardingFunnel` (once, strictly in order, gap reported not filled, refused send retries) and an injectable, token-bucketed, pcall-wrapped `AnalyticsSink`. Domains gained server BindableEvents on their accept branches — `BlockShoot/Events/BlockConsumed`, `Economy/Events/{WordMemorized,MemorizeFizzled}`, `SpellCast/Events/SpellCast` — and `BossSpawner` exports `BOSS_TAG`. `Analytics_FunnelStep` / `Analytics_Events` published on the Player. New `Suites/Analytics` (2 tests). Verified in one playtest: suite 2/2, the engine's `event fired` acknowledgement on all ten sends, and a real `ConsumeBlock` + `SpellCastServer` observed firing the new events. Pages touched: index, build-plan (5.4 row ✅ + changelog), Tests, BlockShoot, SpellCastService, Boss.

## [2026-09-22] ingest | Portal signs cleared the lobby arches (per-portal `SignHeight`)

Polish: the PvE/PvP signs hung inside their arch. `Lobby.SIGN_HEIGHT_STUDS = 16` is measured from the pad centre and suits the return pads (waist-high walls), but the two lobby arches run pillars to Y=226 and a lintel to Y=230 over a pad at 203.5 — the sign landed at 219.5, in the doorway. Rather than lift every portal, `Lobby.Attributes.SignHeight` is a new optional per-portal override that `PortalGui.signHeightOf` reads with the constant as fallback; both lobby pads carry `SignHeight = 38` (scene attribute, alongside `ModeLabel`/`TargetArenaId`). 38 rather than the ~28 the arch's extents suggest: a `BillboardGui` is a camera-facing plane at the pad's own depth, so the lintel's near top edge occludes it from well above the arch — tuned by client screenshot at eye height from 30, 25 and 13 studs out, not from geometry. Return-pad signs unchanged at 16. Pages touched: `systems/Lobby`.

## [2026-09-22] ingest | Training dummy health readout — bar, damage numbers, 1s respawn

The hub dummy took spell hits in silence, so there was nowhere to find out what an attack spell is worth. New `TrainingDummy` tag (`HealthConstants.TRAINING_DUMMY_TAG`), separate from `Damageable` so tagging a rig "can be hurt" does not put a bar over every NPC. `TrainingDummyBuilder` + `TrainingDummyConfig` draw a world-space bar with a `current / max` line and pop a rising `-N` per hit; `TrainingDummyGui` finds the tagged rigs and binds `Humanoid.HealthChanged`. No remote: Health already replicates, so the delta between two replicated values is the damage `applyDamage` computed — hits inside one replication batch read as one combined number, which for a practice target is the honest total. The dummy has no `maxHealth` attribute, so it sits on `DEFAULT_MAX_HEALTH` = 100, the same as a player, and its numbers transfer directly (damage is `fractionOfMaxHP`). Death needed no new code — `DeathHandler` already fires an `Explosion` plus 8 flung fragments, both of which replicate; `respawnTime` authored at 1s so the fresh clone stands up inside the 3s debris. Verified in one playtest from the client: bar at 40/100 in the warning colour with `-20` in flight, client-side `DescendantAdded` counting Explosion x1 + fragments x8, and three death/respawn cycles each re-attaching a readout. Pages touched: `systems/Health` (new § Training dummies), `systems/HUD` (new § World-space builders).

## [2026-09-22] ingest | Dummy readout generalised to a combatant nameplate; NametagService retired

Follow-up to the training-dummy readout the same day. The dummy is meant to teach the display a real opponent shows, but opponents showed only a name (`NametagService`, server, no health), so the dummy was teaching a screen that did not exist. `TrainingDummy{Builder,Config,Gui}` → `Nameplate{Builder,Config,Gui}`, now attached to every *other* player's character as well as every `TrainingDummy` rig, through one builder — if the two diverge the tutorial is lying. `NametagService` deleted: one head cannot have two BillboardGui owners, and the health half has to be client-side since it is computed from replicated `Humanoid.Health`. Names are client-drawn now; `PlayerToHideFrom` became "skip the local player". Dummy carries a `NameplateLabel` attribute ("Training Dummy") so the plate does not read an instance name.

**Distance scaling: the fix was deleting code, not adding it.** A `BillboardGui` sized in `Offset` already renders at a fixed pixel size at any distance — measured by pinning the plate at 220 px and capturing at 20 and 70 studs, where the bar spans an identical width while the rig shrinks away. A draft that rescaled the plate per `RenderStepped` to cancel a falloff that does not exist was removed; it would have made the plate *grow* as you backed away, i.e. introduced the exact scaling it was meant to prevent. `AbsoluteSize` is a trap here — inside a BillboardGui it reports the billboard's own canvas (it equalled `Size.Offset` at every distance) and says nothing about screen pixels. Verified in one playtest: plate on the dummy reading `Training Dummy / 100 / 100`, plate on a live player rig via a temporary tag with exactly 1 BillboardGui on the head (no nametag duplicate). Pages touched: `systems/Health` (§ Training dummies → § Nameplates), `systems/HUD`, `systems/GameMode`.

## [2026-09-22] fix | Nameplate sized in studs — it was a banner over a distant dummy

Reported from the lobby spawn: the plate covered the whole dummy and looked huge. Root cause is the sizing unit, and the correction reverses the note in the entry above. A `BillboardGui` sized in `Offset` holds a fixed *pixel* size at any distance — true, measured, and exactly wrong for a nameplate: at 137 studs (the nearest `LobbySpawn` to the dummy) a 220 px plate is a banner over a rig the size of a thumbnail, covering the dummy and the portal signs behind it. `PLATE_SIZE` and `DAMAGE_SIZE` are now in studs (`Scale`), so the engine shrinks them with the rig; `CORNER_RADIUS`, `BORDER_THICKNESS` and `TEXT_INSET` follow, since pixel trim is meaningless against a canvas that is ~17 x 2.4 units at range. `NAME_ROW_HEIGHT`/`BAR_ROW_HEIGHT` renamed to `*_WEIGHT` — they were only ever a ratio. Cost: at ~35 studs the fill fraction reads but the numbers do not, which is the right gradient (numbers at the dummy you walk up to, fraction across a duel pad). Verified in one playtest at 137, 35, 18 and 14 studs, including a `-20` popup at 18. `AbsoluteSize` note for next time: it mirrors `Size.Offset` for an Offset-sized billboard (useless) but tracks projected size for a Scale-sized one (168 px at 14 studs, 17 px at 137). Pages touched: `systems/Health`, `systems/HUD`.

## [2026-09-22] fix | Two health bars over the dummy — the engine draws one too

Reported: the dummy showed two health bars and two names. Not a duplicate instance — there was only ever one `BillboardGui` on the Head. The second is the **engine's**: a `Humanoid` draws its own name and, when damaged, its own health bar, so `Humanoid.DisplayName` ("Practice Dummy") sat under the plate's label ("Training Dummy") with a second bar above it. It hid through development because `HealthDisplayType` defaults to `DisplayWhenDamaged` and every screenshot was of an undamaged 100/100 dummy. `NameplateGui.attach` now sets `DisplayDistanceType = None` per rig — that covers name and bar together, where `HealthDisplayType` alone would leave the engine's name. Written client-side, where the plate lives and where the property matters.

Same pass, user's call: the bar's `current / max` text is gone. Unreadable at any range worth reading a bar at, and the floating damage number already says what a hit was worth. The bar keeps the job it does well from a distance — a fraction — and got slimmer for it (`PLATE_SIZE` 1.3 → 1.0 studs tall, row weights 22/34 → 62/38 so the name is the taller row). `TEXT_FONT`/`TEXT_COLOR`/`TEXT_STROKE_TRANSPARENCY`/`TEXT_INSET`/`TEXT_FORMAT` deleted. Verified live in the user's own running playtest without restarting it — engine plate silenced, one slim bar at ~60% fill. Pages touched: `systems/Health`.

## [2026-09-22] ingest | Nameplate layout expressed as three studs, not a ratio

The plate's vertical layout was a fixed height split by two weights, which coupled every knob to every other: the name's font size could not move without changing the bar, and there was no gap between them to change at all. `NameplateConfig` now states the layout as three independent measurements in studs — `NAME_HEIGHT_STUDS` (which *is* the font size, since the label is `TextScaled` and its glyphs fill the row), `ROW_GAP_STUDS`, `BAR_HEIGHT_STUDS` — and the builder sums them for the plate height. `PLATE_SIZE`/`NAME_ROW_WEIGHT`/`BAR_ROW_WEIGHT` replaced by those plus `PLATE_WIDTH_STUDS`. Caveat recorded in the config: a long name runs out of width before height and shrinks to fit, so `NAME_HEIGHT_STUDS` is the largest the name will draw, not a guarantee. Verified in one playtest at 16 studs: 0.66 / 0.10 / 0.54 studs, plate 1.30 tall, gap visible and the bar unchanged from the previous commit.

## [2026-09-22] ingest | Nameplate session closed — carry-forward recorded

Session wrap for the nine commits `422cc4a..1e55eaa` (portal signs, dummy readout, shared nameplate, studs sizing, engine plate silenced, bar/spacing knobs). Two things moved out of chat and into `systems/Health` so a fresh session finds them: **§ Verification status** — the plate is proven on the dummy and on a player rig via a temporarily tagged local character, but `watchPlayer` has never run against a real second client, which is the one branch a single-client playtest cannot reach; and **§ Scene state, not repo state** — the `TrainingDummy` tag, `NameplateLabel`, `respawnTime = 1` and both pads' `SignHeight = 38` live in the `.rbxl` like the portals' existing `ModeLabel`, so a hub rebuild drops them and the code falls back to defaults silently.

## [2026-09-23] ingest | T4 parked — the roster stops at three tiers

Design call, user's: disable tier 4, because it is not well defined. Only red ever defined one — `Volley`, authored as a projectile proof-of-concept (3 × flat 12) that the Inferno one rung below it out-damages — so the top of the ladder was strictly worse than the middle and had no design to balance against. Parked rather than rebalanced: what a fourth tier is *for* (finisher? school ultimate? cross-colour cast?) is the open question, and picking numbers before answering it is how Volley happened the first time.

**One constant does it.** `SpellRegistry.MAX_ENABLED_TIER = 3`; a loop after the `SPELLS` table trims every school to it, and `NUM_TIERS` is now that constant rather than `#TIER_COSTS`. The `Volley` spec literal and the 40-mana rung both stay in the file, so un-parking is a one-line change. Nothing else in `src/` needed touching — the cast panel's rings, the charge orb's scale, `CastAction.resolveSpecAtCharge` and `ChargeStateService`'s clamp all already counted tiers from `tierCount(color)`, which existed precisely because red was the odd school out. `getSpell("red", 4)` now **errors** instead of returning nil, so `SpellCastValidation`'s existing pcall turns a forged T4 cast into `unknown spell red/4` — checked live on the Server VM.

Verified in one playtest: `RunTests="all"` → **43/43 passed, 0 failed**, attribute cleared after. Both VMs log `Loaded — 3 colors × up to 3 tiers`. Tests updated where they pinned the old ceiling: red@40 now lists 3 spells, a new case asserts `tierCount == 3` for all three schools, `getSpell("red", 4)` is now an expected-throw case, and `CastAction`'s long-hold scenarios derive their duration from `NUM_TIERS` instead of naming tier 4.

**Two consequences flagged, not fixed** (both recorded on the pages, both tuning calls for the user): the 60 reservoir cap was sized as "one T4 cast plus change" and now buys three T3 casts with surplus left over; and the longest hold in the game fell from 7 s to 3 s, which shrinks the charge orb's PvP tell — the outermost cast panel ring went with it, leaving the outer two-thirds of every disc unmarked. Pages touched: `design/gameplay-loop` (the park's rationale + the roster and threshold tables), `systems/SpellRegistry` (new § "T4 is parked"), `systems/ChargeCast` (new § "What parking T4 took off the panel"; the pre-park verification runs left as the record they are), `design/build-plan`, `concepts/DevDebugHotkeys`, `index`.

## [2026-09-23] audit | Post-refactor sanity check — wiki, graph, Studio tree, trackers

- **Latent fresh-clone break found and fixed.** `Shared/Health/Remotes/{DamageConfirm,DamageFeedback}.meta.json` and `Server/Health/Events/{PlayerDamaged,PlayerEliminated}.meta.json` were *lone* meta files (no sibling script/folder) since the initial commit. Rojo 7.7 creates nothing from that pattern — its `/api/read` tree showed both folders empty — and the four events the damage path depends on lived only in the `.rbxl`, in a second Studio-only `Remotes` / `Events` folder kept alive by the parent's `ignoreUnknownInstances`. Code worked only because `FindFirstChild` returned the Studio copy first. Renamed the four files to `.model.json`, collapsed the duplicate folders in Studio (one `Remotes`, one `Events`, two children each), and re-ran `RunTests="all"`: **43/43** — `multiplayer_invariants` covers exactly these events. [[concepts/ModelJsonInstances]] § The trap and [[concepts/RojoJsonValidator]] corrected (the validator's "Rojo creates these in many cases" claim was wrong); `tools/validate_rojo_json.py` docstring updated, rule not yet hard-blocked.
- **Knowledge graph was stale.** `graphify update .` (even `--force`) kept 166 deleted files — the whole Weapon/Firearm/Loadout/LetterBlaster/Spelling Staff/SettingsMenu tree — because its `cache/stat-index.json` and `cache/ast/` still held them. Pruned both plus the dead `graph.json` nodes, rebuilt: 6024 → 5152 nodes, 0 references to missing files.
- **Wiki drift closed:** [[systems/EnergyReservoirs]] still said `ReservoirBars` "exists but unused" (deleted 4.8 R-2); [[concepts/HudGate]] still listed `TeamScoreGui` and `ReticleBuilder` as live (deleted chunk 0, `ba9891d`); [[systems/VisualEffects]] still cited `MAX_TIER = 4` / `MAX_IMPACT_EFFECT_IDS` (gone with `VfxBroadcastService`, chunk 7; T4 parked); [[systems/Tests]] + [[index]] said 7 suites / 40 tests (8 / 43 — Analytics + `settings_tests`). Everything else the identifier lint flagged was already marked historical.
- **`CLAUDE.md` § Project Structure** rewritten — it still listed Firearm, Loadout, CameraManager/LocomotionManager, `StarterPack/Spelling Staff`, BossAdapter, `server/Vfx/VfxBroadcastService` and a Melee suite.
- **Trackers:** BRA.1–19 (Phase 1–4 build tasks + the 4.8 H-1 decouple) were still open months after shipping — all closed as done.
- **Studio junk, left for the user (all `.rbxl` content, nothing references it):** `ReplicatedStorage.Spawner` (Loadout pedestal/spawner meshes), `ReplicatedStorage.AnimationCarousel` + `ServerStorage.AnimationCarousel`/`AnimationCarouselData` (plugin dev copies), `ServerStorage.RBX_ANIMSAVES` (TPS-era animation editor saves), `Shared.Weapon.ViewModels` (already noted on [[systems/Weapon]]), `Shared.LocomotionAnimations` (also dead on disk — 2 meta files, no code reads it), `Packages/Promise` (wally dep, zero requires). `Shared.Weapon.Scripts/Effects` (empty, untracked dirs) removed from disk and Studio.
- **Also observed:** `rojo serve` died silently mid-session (no crash line in its log) — restarted detached; the Studio plugin needs a manual reconnect. Refactor plan chunks 0–12 all read `done` with commit hashes; working tree was clean and fully pushed before this pass.

## [2026-10-15] ingest | Agent instructions split for progressive disclosure; weapon-era tooling removed

- **`CLAUDE.md` cut from 217 to 38 lines.** The root file keeps the project sentence, the stack, the start-of-task steps, five rules that apply to every task, and the Rojo JSON hard rules. The hard rules stay in the root because `evals/rojo_schema/` runs with tools disabled and can't follow links. Everything else moved to `docs/agents/` (`rojo-sync`, `studio-and-playtests`, `vfx-sfx`, `luau-conventions`, `project-structure`, `sessions-and-subagents`, `commit-and-wiki`), and the root links to each file.
- **Contradictions resolved by the user.** Wiki updates now go in the same commit, and parallel build sessions leave the wiki to the parent. That rule moved to the user's global `~/.claude/CLAUDE.md` so it applies to every project. A session is marked `complete` only once its work is committed. Agents read `wiki/index.md` first, then use graphify for code. **The Ollama layer is dropped** (pre-flight, `ask_ollama.py`, and the permissions in `settings.local.json`); simple work goes to haiku/sonnet subagents instead.
- **Weapon-era tooling deleted:** the `weapon-builder` agent, the `create-weapon` and `capture-grip` commands, the `creating-weapons`, `generate-weapon-icons` and `setup-project` skills, and the `tools/` icon pipeline (`weapon_icon.py`, `weapon-icon.sh`, `render-*`). [[concepts/RobloxOpenCloudAuth]], [[design/game-page]] and [[systems/HUD]] now treat `weapon_icon.py` as deleted. Kept: `meshy-prompt`, which also covers environment assets.
- **Still stale, not fixed:** `.claude/agents/ui-builder.md` points agents at `WeaponPanelBuilder`/`ReticleBuilder` as examples (both deleted), and `.claude/skills/game-system-design.md` still cites `FirearmController`/`WeaponStateMachine`.
- **Rojo schema eval re-run on the new root file:** 46/50, against 47/50 in May (`runs/harness-progressive-disclosure-2026-10-15`; Opus 5.5 now vs Sonnet 4.6 then, so not a like-for-like comparison). **All 50 outputs pass the validator.** The three May failures recur unchanged. The one new failure is `P3e`: the prompt says "sibling Value children will be added separately", and the agent applied the root file's folder-of-children rule, writing `init.meta.json` where the case expected a `.model.json`. `run.py` now launches the bundled `claude.exe`, because subprocess can't run the npm `claude.cmd` shim on Windows.

## [2026-10-15] ingest | ui-builder agent and game-system-design skill brought up to date

Closes the two stale files flagged in the entry above.
- **`.claude/agents/ui-builder.md`.** Its registration example would have asserted, because `HudLayoutManager:register` requires a `HudGate` policy; it now passes one and explains the three policies. Its tool list used the dead `robloxstudio-mcp` names, so the agent had no working Studio tools; it now uses `Roblox_Studio`. The region map now matches the real `register` calls (BottomLeft is free, the health bar is in BottomCenter, TopRight has the kill feed, buff tray and settings gear), and own-ScreenGui elements use `LAYERS` + `attachScale`. Spell colours must go through `Colors.tint`. The existing-component list and the reference builders (DashButton, KillFeed) replace the deleted WeaponPanel, Reticle and TouchControl builders.
- **`.claude/skills/game-system-design.md`.** The domain examples are now the BrainFighter systems instead of Blaster and locomotion. The template is the current flat layout (`{System}Service.server.luau` + `Constants` + `Validation` + `Events/`), with older `Scripts/` systems left as they are. The extensibility examples are now `SpellRegistry` specs and `SkillDelivery.handlers` instead of `FirearmController` and `WeaponStateMachine`. Validation points at `Utility/TypeValidation`, `RateLimiter` and the per-system validation modules. The checklist now uses `Logger`, `disable`/`destroy`, the `.model.json` events rule and the VFX broadcast rule.
- **Still stale:** `.claude/agents/test-runner.md` also lists `robloxstudio-mcp` tools, which means `/run-tests` has no working Studio tools.

## [2026-10-15] ingest | test-runner agent reconnected to Studio

`.claude/agents/test-runner.md` (behind `/run-tests`) listed only dead `robloxstudio-mcp` tools, so the subagent had no Studio access. Its tools are now `Roblox_Studio` (`start_stop_play`, `get_console_output`, `execute_luau`, `user_keyboard_input`/`user_mouse_input`/`character_navigation`, `inspect_instance`, …), plus `PowerShell` for the lock snippets. The run loop now acquires and releases the playtest lock, runs `execute_luau` with `datamodel_type` `"Edit"`, clears `RunTests` immediately, and stops after two wedged `start_stop_play` attempts. The old claim that `execute_luau` can't reach the playtest VMs is replaced with the real reason the auto-runner exists: injected code gets its own copies of every module. "Weapons" and "TPS shooter" are gone, and the current suite list is recorded.

## [2026-10-15] ingest | `.claude/settings.json` pruned

Allow list cut from 72 to 53 entries. Removed: the one-off Sandbox find/grep/mkdir commands, the template-era `.lua`→`.luau` renames (`Bash(mv:*)` already covers them), the Read grants for another machine's `achong` profile and the old `d:\` Sandbox, `mcp__robloxstudio-mcp__*`, and the `python -c` entries that `Bash(python:*)` already covers. The retired `nimbalyst-mcp` / `nimbalyst-session-naming` tool names are now the current `mcp__nimbalyst__*` / `mcp__nimbalyst-trackers__*` names. `additionalDirectories` now holds only `RobloxPlugins`; all 11 Sandbox and `d:\` paths are gone. The graphify PreToolUse hook and `acceptEdits` are unchanged.

## [2026-10-15] ingest | wiki/reference/ added; platform gotchas moved out of concepts and memory

- **New category `reference/`**: external platforms as tested here, one page each, with the version verified against and a link to the official docs. The pages are [[reference/rojo]] (was `concepts/ModelJsonInstances`), [[reference/open-cloud]] (was `concepts/RobloxOpenCloudAuth`, plus the `rbxthumb://` rule), [[reference/studio-mcp]] and [[reference/roblox-engine]]. The last two are new, built from six auto-memory files that are now deleted and replaced by one pointer memory. `WIKI.md` gets the `reference` page type, a rule against copying official docs, and a corrected folder layout (the never-created `status/` folder and the Weapon/Locomotion/TDM examples are gone). `index.md` gets a Reference section, and CLAUDE.md and `docs/agents/{rojo-sync,studio-and-playtests}` link to it. Links rewritten in RojoJsonValidator, build-plan, LetterBlock, NPC, VisualEffects, ServerLogicTestHarness, ValidateBeforeShip, HybridMeleeHitDetection and Tests.
- **Benchmarked with the new `evals/agent_bench/`**: 6 lookup questions × 3 runs through the real harness, read-only, MCP off. All arms answered 18/18 correctly.

  | arm | fixed prompt | mean context/question | mean turns | mean wall | 18-run cost |
  |---|---|---|---|---|---|
  | A: old 217-line CLAUDE.md | 36.8k | 55.9k | 1.50 | 8.3 s | $1.42 |
  | B: 38-line CLAUDE.md + docs/agents | 30.6k | 51.9k | 1.67 | 8.3 s | $1.02 |
  | C: B + reference/ move | 30.3k | 74.3k | 2.39 | 9.7 s | $1.32 |

  The CLAUDE.md split saves about 6.2k tokens on **every** turn of every session. The move made the moved-fact questions slower: `execute_luau` and `rbxthumb` questions went from 1 turn to about 3 (+50–65k tokens, +4 s), because their answers used to sit in the always-loaded memory index lines and now need a page read. Questions whose facts were already in the wiki (Rojo, the Open Cloud 401) didn't change or got slightly cheaper.

## [2026-10-15] ingest | CLAUDE.md § Hot facts: two lookups inlined again

Following up the entry above. The `rbxthumb://` rule and "`execute_luau` gets its own module copies; drive gameplay through attributes" are copied back into a new `CLAUDE.md` § Hot facts. The section says why it exists and what it takes to add a line: the fact must already be on a `reference/` page, fit on one line, come up often, and have a benchmark case showing the saving; the list stays under 10 lines. `WIKI.md`'s `reference` page type now says to update the CLAUDE.md copy when a hot fact changes.

Arm D (`evals/agent_bench/runs/D-hot-facts.jsonl`), 18/18 correct: both questions are back to **1 turn / ~30.7k tokens**, from 2.7–3 turns / 83–96k in arm C. The fixed prompt grows by 74 tokens (30,637 → 30,711). Mean wall time rose (14.4 s median against 7.2 s in B), but median API time is flat (7.6 s against 7.7 s), so the extra time was local process overhead on the machine, not the model. Cost rose for a similar reason: editing CLAUDE.md invalidated the prompt cache, so D wrote 146k cache tokens against 85k in B. `studio-fps` still takes 3 turns (2 in B, when the memory index carried the RenderBreakdown hint), which makes it the first candidate for a third hot fact.

## [2026-11-04] ingest | status review after the six-week pause; soft launch set as the goal

- **Where things stood:** the last gameplay commit was 2026-09-23, followed only by agent-tooling docs on 2026-10-15. Open toward the 5.4 gate: the tutorial (no code yet), real SFX, the tuning pass, the game-page upload and the rollout. Never-run checks: the stage 6 two-client duel, the chunk 9 two-arena check, the charge-tier hold check Q4(a), the nameplate check, and analytics dashboard delivery (needs a publish).
- **Decisions (user):** the goal is the soft launch. The tutorial's seen flag goes in a minimal `PlayerData` (ProfileStore) pulled forward from 5.5. Audio sourcing is deferred until before the public listing. The order is recorded in [[design/build-plan]] § Current focus.
- **Housekeeping:** [[systems/AudioSFX]] lost the firearm, melee and loadout-drop sections and gap rows (no `AudioPlayer` consumer is left in `src/`). The backends table became one paragraph. The two SCOWL-80 plan trackers in `nimbalyst-local/plans` were closed, because the dictionary shipped as SCOWL 60 + supplements.
- **Not done:** the re-baseline suite run. The `Roblox_Studio` MCP registered with zero tools in this session and in the test-runner subagent, so no suite ran. Rojo 7.7.0 was serving normally.

## [2026-11-04] ingest | re-baseline suites pass after the pause

The Studio MCP reconnected later in the session. `RunTests=all` in one playtest gave **43/43 passed**, the same suite count as before the pause, with all 8 suites and a clean server and client boot. Validated memorize reports ENFORCING, and the dictionary preloads 79,897 words. The one new item in the console is `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type` ×3 on the client. The id appears nowhere in `src/` or the Edit DataModel, so it is created at runtime, possibly by the engine or a default character asset. Not traced yet. The client checks in [[design/build-plan]] § Current focus step 1 are still open.

## [2026-11-13] ingest | Phase 8 boss arena layout planned

New [[design/boss-arena]] and a to-scale sketch beside it. The user asked for a boundary and risk/reward level design; the 200-stud pop reach made position meaningless on a 300-stud disc with no walls. Decisions: value rings, cover, jackpot ledges; keep the reach and rely on line of sight (taps and fireballs already stop at walls); boss attacks that miss destroy walls, some of which hide reward areas; most walls are gone for the round, reward-guarding ones regenerate. The page fixes the `BreakableWall` and letter-zone attribute contract. Phase 8 added to [[design/build-plan]]; stages 1–2 handed to two build sessions, the greybox waits on the user. Also noted: [[systems/Boss]] quotes the volley as 30 and 3 shots, and `BossConfig` says 20.

## [2026-11-13] ingest | Phase 8 stages 1, 2 and 5 built; layout revised

Three Sonnet build sessions ran against the contract on [[design/boss-arena]]: [[systems/BreakableWalls]] (new; boss fireballs and Ground Slams wear down tagged walls, fed by `SkillDelivery`'s new `WorldImpact` / `AoeImpact` Bindables), [[systems/BlockSpawner]] § Letter zones (per-volume `LetterTable` / `ColorOnly` / `BlockQuota`, shipped arenas unchanged at 40/5/5/8) and [[systems/ArenaEntry]] (new; one-way pad from the ready room). `RunTests=all` went 43 → 58, all passing; [[systems/Tests]] gained the `Arena` suite and a note that test names must fit a 100-character attribute name. The user asked for a more organic level and then for a teleporter instead of the bridge: the sketch is now an irregular island with the Spit, the Stones and the Overhang in place of three identical balconies, and the ridge is closed all round. Not verified: a real boss shot against a wall, the physical pad touch, and any of it in the place, since the greybox (stage 3) has not started. [[systems/Boss]] volley count corrected to 20.

## [2026-11-13] ingest | Phase 8 sequenced before the unlisted publish

Two user decisions recorded on [[design/boss-arena]] and [[design/build-plan]] § Current focus: the new boss arena lands before the unlisted publish (step 1a), and leaving the arena is the `LobbyReturnPad` in the ready room, with no in-fight button.

## [2026-11-13] ingest | Island greybox staged beside the old arena

`Workspace.Arena.IslandGreybox` built through MCP, 500 studs +Z of the old plaza, under `ArenaId = IslandStaging` so the shipped arena is untouched: irregular floor, ridge with three regenerating gates, ten rock clusters, two caves, the Spit, the Stones, the Overhang, 17 quota letter zones. Sightlines and zone clearances checked by raycast; one playtest boot confirmed the zone attributes are read off real volumes (first time) and 26 walls register. Not walked, not fought on, not swapped in. Details in [[design/boss-arena]] § Greybox staging. Place file only.

## [2026-11-13] ingest | First walk-through of the island: letters raised, overlook arrival

The user walked the staged island through a temporary lobby pad and found the arrival view blocked and the level crowded at player height. Recorded on [[design/boss-arena]] § After the first walk-through: the assistant proposed a shorter pop reach with low cover and the user declined it, choosing to raise the letters and see. Applied in the place file: open-ground letter zones at 18-28 studs, the shielding rock replaced by a 16-stud overlook shelf carrying the arrival point. Stage 6 added to Phase 8 and handed to a build session: a boss entrance timed from the first arrival, and brief arrival protection.

## [2026-11-13] ingest | Island cover set to mixed heights

On the user's suggestion the staged island's cover now mixes heights by role: inner clusters all low (6-8 studs), each outer cluster one tall landmark piece (16-20) with low companions; 5 tall and 23 low, down from 20 tall. Recorded on [[design/boss-arena]] § After the first walk-through. Place file only; not yet playtested.

## [2026-11-13] ingest | Phase 8 stage 6 built: boss entrance and arrival protection

A Sonnet build session added the arrival beat. [[systems/ArenaEntry]] now announces `PlayerEntered`; [[systems/Boss]] § Entrance holds a padded arena's first boss spawn for the first arrival and then counts down `entranceDelaySec` (Brain 8 s) with a client countdown; [[systems/Health]] § Protection adds a `_protectedUntil` window that `applyDamage` respects, granted for 2 s on arrival. Finding: the PvE round goes Active while the first player is still in the ready room, so the delay had to key on the arrival; an earlier note that the round starts at server boot was wrong and is corrected. `RunTests=all` 58 → 64, all passing. Not verified: the entrance end to end on the island, which needs the swap (the ready-room pad must carry `ArenaId = Default`). Open: the existing 3 s respawn `ForceField` may not block `applyDamage` at all.

## [2026-11-13] ingest | Island: three spires, hollow boulder cave removed

At the user's request three tall rocks on the staged island became spires (36-44 studs) and one cave was removed; the mid-field hollow boulder went and the ridge cave stayed. 25 breakable walls and 56 letter blocks remain. Recorded on [[design/boss-arena]] § After the first walk-through. Place file only.

## [2026-11-13] ingest | Island: ridge cave reshaped as a rock outcrop

The staged island's ridge cave was a plain box. It is now clad in 21 tilted rocks so it reads as the ridge bulging inward, with the sealed chamber kept inside; the boss sightline to the plug was re-checked by raycast. Recorded on [[design/boss-arena]] § After the first walk-through. Place file only.

## [2026-11-13] ingest | Cave reward decided: a ready-made word

The user chose the cave's carrot: five or six one-colour letters guaranteed to anagram into a real word, with the colour changing each time the plug re-seals. [[design/boss-arena]] gained a Word kits contract (`WordKit` / `KitGate` on a spawn volume, `GateId` on a wall, letters laid in a row along the part's X axis, words from a curated list). Added as Phase 8 stage 7 and handed to a build session.

## [2026-11-13] ingest | Mechanics ideation: fossil letters and hungry brain chosen

A read-only Opus session proposed twelve level mechanics, objects and hazards for the boss island. The user picked two to build now: fossil letters (a breakable rock hides a letter, shown on crack, freed on break) and the hungry brain (the boss eats nearby letters and heals a little). Both contracts are on [[design/boss-arena]] and are Phase 8 stages 8 and 9 in [[design/build-plan]]; they start after the word-kit build because all three edit the spawner. The toppling spire and the riddle stone were filed in [[ideas]]. The session also found that the premium ring may carry little risk now that letters float high; recorded as unchecked on the design page.

## [2026-11-13] ingest | Word kits built; the cave holds a ready-made word

Phase 8 stage 7 landed: a `WordKit` spawn volume holds one curated 5- or 6-letter word in one colour and is replaced whole when its `KitGate` wall re-seals or a round starts ([[systems/BlockSpawner]] § Word kits). The build showed a straight 5-letter row needs 52 studs against a 32-stud cave, so the parent session added a zig-zag layout and amended the contract on [[design/boss-arena]]. The staged cave is tagged and rolled three different words in a playtest. `RunTests=all` gave 74/74; two earlier runs each had one unrelated intermittent failure, recorded on [[systems/Tests]].

## [2026-11-13] ingest | Fossil letters built; island rocks hide letters

Phase 8 stage 8 landed: a `FossilTable` breakable wall publishes a hidden letter, the wall-visuals client shows it on a crack, and the break frees it as a 20 s block ([[systems/BlockSpawner]] § Fossil letters). Tagging the island's 20 rocks made the game's watcher run beside the tests' watchers, and each cleared the other's letters (4 tests failed); the parent session fixed the watcher to ignore walls of arenas it has no pool for. `RunTests=all` then gave 79/80 with only the intermittent NPC test failing. The fade tell on a freed block is not built.

## [2026-11-13] ingest | Hungry brain built; Phase 8 code complete

Phase 8 stage 9 landed: the Brain eats the nearest letter within 25 studs every 5 s and heals 1% ([[systems/Boss]] § Hunger), reaching the pool through the new `BlockPoolRegistry` ([[systems/BlockSpawner]] § Pool registry). `RunTests=all` gave 89/90, the failure being the intermittent NPC damage test. It was never seen on a real Brain because no letter is in reach in the old arena. Every code stage of Phase 8 is now committed; [[design/boss-arena]] gained § Pick up here listing what is left: the walk-through, the swap and tuning.

## [2026-11-14] ingest | Review copy of the boss island; entry pads gain EntryLink

The user asked for a senior level-design review on a copy of the island. `Workspace.Arena.IslandReview` was cloned 700 studs along +X under `ArenaId = IslandReview`, with its own orange lobby pad. Two lobby pads would have picked at random between both islands, so [[systems/ArenaEntry]] gained an optional `EntryLink` attribute that pairs a pad with its arrival points; one new test, Arena 26/26, both pads walked. Recorded on [[design/boss-arena]] § Review copy. The clone is in the place file only.

## [2026-11-14] lint | Wiki-vs-code reconciliation

The pages under `wiki/systems/`, `wiki/concepts/`, `wiki/reference/` and the non-changelog parts of the `wiki/design/` pages were checked against `src/` (some concept, reference and design pages for names and constants only); the code won each disagreement. The biggest fixes: Brain fireball damage is 5, not 15 ([[systems/Boss]]); the damage/refund order and the executor's signatures in [[systems/CastAction]], [[systems/SpellExecutor]] and [[systems/SkillPipeline]] (`canCast` runs before the drain, `tapReservoir` is gone); the `BlockShoot` consume distance (300, not 1400 + 100); the spell-tier thresholds in [[design/gameplay-loop]] (5 / 10 / 20, not 10 / 30 / 80); and [[systems/VisualEffects]], which claimed PERF guardrails that are mostly unbuilt. Smaller path, name and status fixes landed on HUD, Wildcard, GameMode, Lobby, Tests, ArenaEntry, LetterBlock, AudioSFX, Tutorial, build-plan and several concept pages; the index summaries for HUD, AudioSFX, VisualEffects, Tutorial and CastAction were corrected too. Dated verification records, changelogs and the boss-arena review/stages sections were left alone.

## [2026-11-14] ingest | Senior review of the island copy

A senior-designer session reviewed `IslandReview` around the Brain's numbers and ran four designer sessions: exits made jumpable with stairs back in, the rim broken up, cover regrouped into formations, spires reshaped, a dais at the boss spot, the cave reshaped. Its main finding is that the Brain is nearly harmless at the 100 studs where it stops to fire, which geometry cannot fix; five recommendations await the user. Recorded on [[design/boss-arena]] § Senior review of the copy. Place file only.

## [2026-11-14] ingest | Decisions after the senior review; measured layout page

The user decided the review's five recommendations: tighten the Brain's volley spread (10 to 4 degrees, done in `BossConfig`), defer the premium reach rule to the balancing pass, replace "lower the letters" with the boss pulling letters to itself, try gates that stay open while a player is beyond them, and widen the cave plug (done on the review copy, 12 to 17 studs). Contracts for the letter pull and gate hold zones are on [[design/boss-arena]] and two build sessions were started. A new page, `design/boss-arena-review-layout.html`, draws the review copy top-down from geometry exported from Studio; the old concept sketch now points to it.

## [2026-11-14] ingest | Letter pull and gate hold zones built

Two builds from the user's decisions landed. The Brain now pulls the nearest letter within 60 studs toward itself and eats it on arrival; a player can pop it in flight ([[systems/Boss]] § Hunger, [[systems/BlockSpawner]] § Tows). A regenerating wall now waits while a player is inside a `GateHoldZone` with its `GateId` ([[systems/BreakableWalls]]); four zones were placed on the review copy and the Spit gate was seen held open and released. Both sessions reported unverified test fixes; the parent's full run was 101/102, the failure a real one-step lag in `isTowed`, fixed, then Arena 37/37. Nobody has watched a tow on a client.

## [2026-11-14] ingest | End of session: pick-up list rewritten

[[design/boss-arena]] § Pick up here now reflects the day's work: two islands in the place file, the review copy as the candidate, and what is still unseen (a letter pull on a client, anything under real boss fire). No code changed.

## [2026-11-17] ingest | Boss fight enabled on the review island

`IslandReview` was made a scene slot running `PvEBoss`, with a small ready room and the orange lobby pad turned into a portal, so the user can fight the Brain there. A scripted run saw the entrance, six letter pulls, a tether on the client and a kill in the open at 76 studs. It also found the boss cannot path to the overlook, which sits beyond its attack range, so a player who stays there is never attacked. Recorded on [[design/boss-arena]] § Boss fight on the review copy. Place file only.

## [2026-11-17] ingest | Seven code issues from the reconcile fixed

The 2026-11-14 reconcile listed seven possible code bugs; each was checked against `src/`, handed to its own session, reviewed and fixed. Two were code: `NPCService.equipWeapon`, which indexed the missing `Shared.Weapon.Templates`, was removed with `weaponTemplateName` and the blackboard `weapon` field ([[systems/Weapon]]), and `SkillSpec.minRange`, always an upper bound, was renamed `maxSelectRange` ([[systems/Boss]], [[systems/SkillPipeline]]). One was a file: the lone `LocomotionAnimations/Backward.meta.json` was deleted and the folder kept, because the place still holds a hand-made `Backward` Animation there ([[systems/Character]]). Four were comments that described things the code no longer does: the block density example in `GameConfig`, the affordability check "shipping dark" in `SpellCastService`, a runtime light throttle in four `Vfx` files ([[systems/VisualEffects]]), and a `MemorizeAction` test comment. `RunTests=all` gave 102/102 and then 101/102, the failure being the intermittent `pve_round_ends_on_boss_defeated` ([[systems/Tests]]).

## [2026-11-17] lint | Documentation drift left by the reconcile

The items the 2026-11-14 reconcile left alone were checked and fixed. [[systems/BreakableWalls]], [[systems/ArenaEntry]] and their index lines said no wall or pad was in the place; the place holds 50 walls and the entry pads on the two staged islands (counted in Studio), while the shipped arena still has none. [[design/gameplay-loop]] now describes tapping blocks instead of shooting them, names the wildcard as the one uncoloured block and drops a constant that never existed. [[systems/Tutorial]] carries a banner that its DataStore flag was superseded by the minimal `PlayerData` decision. `TEMPLATE.md` is marked historical. The three [[design/boss-arena]] lines the reconcile listed had already been corrected, and `sourcemap.json` is gitignored, so neither needed a change.

## [2026-11-17] ingest | AI playtest of the boss arena: plan, simulator, first results

New `design/ai-playtest` (Phase 9): fun pillars, an 18-metric matrix and six bot personas from a designer pass, and a Monte-Carlo fight simulator under `src/shared/Playtest/` that reads the real config and casts real rays against the greybox from Edit mode. Baseline on `IslandReview` (100 fights per persona, simulated, not yet checked against a real fight): Novice wins 0%, Strong kills in 47 s with an 89% burst, the Turtle on the overlook is never fired at, no gate or cave opens. Fixes 1, 2 and 4 swept; they repair the strong speller and the safe spot and leave the novice at 0%. Four decisions recorded for the user. Index and build plan updated. Tier 2 (the real bot) is not built.

## [2026-11-17] ingest | AI playtest: spore letters and the word ward modelled

`design/ai-playtest` gains the mechanics sweep. Spores that only hand out letters leave the Novice at 0%; spores that do 3% to the boss when popped (3 a lob) give Novice 96% wins in 226 s, Strong 85 s and a 2.7 skill ratio, with Average now too fast at 117 s. The word ward is the only variant that brings the 5 s burst under 50%. Simulated only; the spore pop rates are the parent session's guess.

## [2026-11-17] ingest | AI playtest: the real bot built and run once

`design/ai-playtest` gains § Tier 2. A client bot and a server recorder play a persona through the production path (portal, entry pad, `RequestPop`, `EconomyReport.memorize`, `RequestCast`) and write the same events the simulator does. One real fight as Average on `IslandReview`: lost on the clock with 12 deaths, the boss healed 44% by eating letters, five real words spelled. It agrees with the simulator for a player who stands still; the strafing hit rate is still unchecked. `BlockTapController` gained a Studio-only `RequestPop` bindable.

## [2026-11-17] ingest | Tuning fixes 1, 2 and 4 built; gate redesign proposed

Decided by the user from the AI playtest and built: boss `attackRange` 150 with a new `stopRange` 70 (it now walks during Cooldown), spell damage 7 / 16 / 32% with a 1.5x Stasis amp and a 4 s boss freeze immunity, a 5-energy floor on a valid word's largest colour, `eatHealFraction` 0.005. `systems/Boss` (new § Range split), `design/gameplay-loop`, `systems/SpellRegistry`, `systems/EnergyEconomy` and `systems/Tests` (103 tests, 101/103 with the two known intermittents) updated. `design/ai-playtest` gains the designer's three gate options (key letters recommended, not decided) and a note that Edit mode's require cache hides config changes from the simulator until Studio restarts.

## [2026-11-17] ingest | Spore letters built; gate rule decided

`systems/Boss` gains § Spore letters and `systems/BlockSpawner` § Spores: every second volley is a lob of three letter blocks that burst after 6 s unless popped, and a pop does 3% to the boss. Six `spore_*` tests; the first run caught `clearSpores` leaving its bookkeeping to a deferred signal, fixed at the source, then 109/109. Not yet seen on a client. `design/ai-playtest` records the user's choice of key letters for opening gates (pop the three letters carved on a gate) and the next steps.

## [2026-11-18] ingest | Asset-type warning traced to the Rojo plugin

The `rbxassetid://203785492 … Asset type does not match requested type` warning, open since the 2026-11-04 re-baseline, is the Rojo Studio plugin preloading its own notification sound as an image. Nothing in `src/` or the place references the id. Recorded on [[reference/rojo]]; the note in [[design/build-plan]] § Current focus is closed. No code changed.

## [2026-11-18] ingest | AI playtest second pass: key letters modelled, spore sweep, word ward built

`design/ai-playtest` gains § Second pass. Key letters in the simulator: gates open in 44 / 60 / 94% of Novice / Average / Strong fights and the cave in 18 to 38%, where neither ever opened before; nobody opens one by accident at a 40-stud reach; a trip pays Average 1.6x and costs Strong (0.6x), so the ledge reward is now the weak part. A spore sweep found no setting that puts Average in its band while the Novice still wins; nothing was retuned. The word ward is built: `systems/Boss` § Word ward and a two-phase table, `systems/Health` § Health floor, `systems/BlockSpawner` § Ward letters, three tests (`systems/Tests`: 111/112, the failing new test traced to a deferred signal, fixed, not re-run). The bot learned to pop spores and ward letters and the recorder to log spores, but the second bot run produced no fight: the bot mistook the ready room for the island (entry pad not yet streamed in); fixed, not re-run. A simulator fault that kept players on the cave roof was fixed.

## [2026-11-18] ingest | Ward and spores seen in a real fight; two decisions

With the user's go-ahead for runs beyond the session cap: `RunTests="all"` gave 112/112, and the bot (Average) won a real fight on `IslandReview` in 143 s with 4 deaths, against a loss on the clock with 12 deaths before the fixes. The boss closed to 70 studs, lobbed spores (24 popped, 67% of its damage), stopped at half health until the four ward letters were popped, and sped up in phase 2. `design/ai-playtest` § Third and fourth runs, and decisions 5 (keep 3 spores at 3%) and 6 (build key letters, 4 wildcards a ledge). `systems/Boss` and `systems/Tests` verification lines updated.

## [2026-11-18] ingest | Key letters built; ledges hold 4 wildcards

Decision 6 built. A gate's key letters are a word kit in front of it (`KitOpensGate`, key-word lists of 3 and 4 letters worth 8 to 14 energy) with a 40-stud `PopReach`; popping the last letter makes the pool announce it, `WordKitWatcher` fires the walls' new `OpenGate` event, and the gate breaks and later re-seals with a fresh word. `systems/BlockSpawner` § Key kits and pop reach, `systems/BreakableWalls` § Key letters, `systems/BlockShoot` § A block's own reach, `systems/Tests` (116/116). On `IslandReview` four key volumes were placed and the ledge zones grown to 4 wildcards (place file; needs saving). Seen on the island with keys popped server-side; no client has tapped one. The simulator reads the keys and ledges from the level: Average opens a gate in 72% of fights at a 1.7x payoff, Strong at 0.7x.

## [2026-11-18] ingest | Level art kit for the boss island, in a showcase

`design/boss-arena` gains § Level art: the user asked for the greybox to be arted with native Roblox primitives by a team of artist agents, in a separate space, without replacing it. A senior-designer session (read-only) ruled on the collision envelope, a `Body` + `Deco_` / `Seam_` convention for one-part breakables, reserved colours and clear air space; the rulings marked [J] are its own judgment and unconfirmed. Three artists built 36 assets (rocks, terrain, set pieces) and the lead a vignette under `Workspace.LevelArtShowcase`, generated from `src/server/Dev/LevelArt/` (dev tooling carried by Rojo; a loader in `ServerStorage` runs a file with `loadstring`). Checked by script: 998 parts, none tagged, none colliding. Checked by screenshot only: the breakable / core / gate read and letter legibility. Not checked: the 1-stud envelope numerically, anything in a playtest. `design/ArtDirection`, the index and the build plan (Phase 8 stage 10) updated. Studio's assistant sandbox blocks localhost HTTP and a new Rojo project mapping needs a serve restart, which is why the tooling sits under `src/server/Dev/`.

## [2026-11-18] ingest | The review island dressed with the level art; designer agrees

At the user's request the kit went onto `IslandReview` in place of the greybox look. Four dress passes under `src/server/Dev/LevelArt/dress/` place assets over hidden greybox parts, turn the 25 breakable walls into asset bodies with `Deco_` / `Seam_` children, and re-skin the floor; nothing in the greybox moved, and each pass can be undone. `BreakableWallVisuals` now tints and fades those children with the wall (`systems/BreakableWalls` § Client look), seen in one playtest on a cover and a gate. The senior designer reviewed it in Studio: two blockers (the Spit's drawn floor off the real floor, a cyan neon arrival mark), both fixed and re-measured, final verdict agree; it widened its own envelope for spires and tall cover above +12. `design/boss-arena` § The island dressed, `design/ArtDirection`, the index and the build plan (stage 10b and 10c) updated. Not checked: real boss fire on dressed walls, fight VFX, a player camera, frame rate. The place needs saving.

## [2026-11-18] decision | Boss movement plan (Phase 8 stage 11)

The user asked for a boss whose movement telegraphs attacks and shows vulnerability, using native Roblox only. New page `design/boss-movement`: the server keeps owning the root, a client puppet writes `Motor6D.Transform` (never replicated) from intent attributes; a rebuilt primitive rig; a pose per attack; vulnerability windows. Found while reading: the rig is a welded sphere, the windup has no body motion (`windup_*` tracks are requested but the rig has none), `CurrentState` is read by no client, phase 2's colour is never shown. Decisions: both vulnerability windows at x1.5 tuned in the simulator first, a separate spore-lob tell, rebuild the rig. Build plan Phase 8 stage 11 and the index updated.

## [2026-11-18] ingest | Boss body and client puppet (stage 11a)

`Shared/Boss/BrainBody` replaces the template's welded sphere at spawn with lobes, a core, eyes, a stem and neurons on Motor6Ds (`body = "Brain"` on the type spec); `client/Vfx/BossPuppet` writes their `Transform` (hover, breath, lean, eyes, neurons, hit wobble and flash, freeze hold) from `BossPuppetConstants`. `BossController` publishes `Phase` and recolours the body, so phase 2's Crimson shows. Seen in a playtest with a hand-moved boss (lean 9.6° at speed 6, hit flash and squash, freeze hold, screenshots); Arena suite 48/48. Not seen in a real fight. `systems/Boss` § Boss Model and § Phase System, `design/boss-movement`, the build plan and the index updated.

## [2026-11-18] ingest | Boss movement foundation for stages 11b-11d

Before splitting 11b/11c/11d across parallel sessions: `BossStates` publishes `PendingAttack` and `WindupEndsAt`, reads per-attack prep lengths (`attackPrepSec`: Volley 0.8, SporeLob 0.9, GroundSlam 1.0) and honours a `stunnedUntil` hold and an `onAttackFinished` hook; `BossWard` publishes `WardUp` / `WardLettersLeft`; the puppet applies three pose layers (`client/Vfx/BossPoses/`, stubs). Compile-checked in Studio; not playtested (the session's two playtests were spent on 11a). `design/boss-movement` § Foundation.

## [2026-11-18] ingest | Level art: the user accepts the designer's rulings and picks IslandReview

`design/boss-arena` § Level art: the user accepted the senior designer's rulings and named `IslandReview` as the island to art, closing pick-up item 1. The four rulings the designer amended after the dress pass are read as covered by the same acceptance, and the page says so. The user also asked for a session to make `BreakableWallVisuals` follow `Deco_` / `Seam_` children; that had already shipped in `69af2ef` the same day, so no session was started. No code changed.

## [2026-11-18] ingest | Lighting pass on the boss island (stage 10d)

The user asked for a lighting pass as a senior lighting artist and chose an arena-only preset, a high-altitude dusk and a designer review. The Lighting service is one per place, so `client/Arena/ArenaLighting` records the place's look as the hub's and cross-fades to a preset (`Shared/Arena/ArenaLightingConstants`, `BossDusk`) while the player is `InArena` in an arena whose mode asks for one; the place file's Lighting is unchanged. A dress pass `dress/lighting.luau` adds six shadowless PointLights (dais, cave, rim crystals), none on a breakable. Seen in a playtest: hub → BossDusk → hub with every value restored exactly, real letters legible in both palettes. The designer agreed with two conditions (other islands still visible; high-contrast blue lost against the west ridge's navy shadow), fixed with denser haze and a near-neutral shadow fill and re-shot in a second playtest. `design/boss-arena` § Lighting, `design/ArtDirection`, the build plan (10d), the index and the LevelArt README updated. Not checked: a real fight under the light, frame rate. For the swap: remove `LevelArtShowcase` as well. The place needs saving (the lights).

## [2026-11-19] ingest | Ten points of interest added to the level-art showcase

`design/boss-arena` gains § Points of interest: the user asked for level pieces to use as POIs. Three artist agents built ten landmarks (broken arch, colonnade, stone ring, bridge stub, natural arch, geode boulder, petrified tree, beacon, colossus head, ring shrine) into `Kit_POI` on a new showcase strip, each with invisible `Collide_<n>` proxies and a placement class; the prelude gained `ART.poi` / `ART.proxy` and the README a POI section. The senior designer ruled on them between rounds (no breakable tan, bridge stub and ring shrine hub-only, nothing hovering on the island, proxy rules against safe spots) and proposed where five would stand on `IslandReview`; those rulings and placements are unconfirmed by the user and nothing was placed on the island. Checked by script (no tags, no `ArenaId`, no lights, only proxies collide) and by screenshot on the stage; not checked at arena distance or from a player camera. `design/ArtDirection`, the index and the build plan (stage 10e) updated.

## [2026-11-19] ingest | A positioned screen_capture leaves the edit camera Scriptable

The user found the editor camera stuck after the level-art sessions. Traced in Studio: `screen_capture` with `camera_position` sets `workspace.CurrentCamera.CameraType` to `Scriptable` and leaves it, while restoring the camera position (`Fixed` before one capture, `Scriptable` after). Reset to `Fixed`. Recorded on [[reference/studio-mcp]]; the reset is now a rule in `docs/agents/studio-and-playtests.md` § Screenshots and in the level-art README. No code changed.

## [2026-11-19] ingest | Edit camera stuck on Scriptable: corrected cause

The earlier entry today blamed a positioned `screen_capture`. A listener on `CameraType` showed otherwise: `execute_luau` restores the camera type it found at call start about 20 ms after returning (so a reset inside a call never sticks), and a positioned capture switches to `Scriptable` and restores the previous type 0.3 s later. The stuck state most likely came from the two overlapping while parallel artist agents worked; inferred, not reproduced. Reset with a delayed task and confirmed `Fixed` across later calls and a capture. [[reference/studio-mcp]] and `docs/agents/studio-and-playtests.md` (now § Editor camera) rewritten; the level-art README points there. The probe's two listeners stay connected in the editor until Studio restarts; their attributes were cleared.

## [2026-11-19] ingest | Five POIs placed on IslandReview

The artist worked with the designer to place the POI kit on the review island. Five went on: beacon, broken arch, geode, colonnade and colossus head. They were placed at the designer's measured spots by a new `Dress_POI` pass. Their proxies were dropped, so no collision was added.
- The geode takes a rim crystal cluster's slot.
- The beacon's lamp strips are now a `Lamp` role, so the gate-seam glow stays unique to gates.
- The designer reviewed the built pass and agreed. The natural arch and the four hub-only pieces stay off the island.
- See design/boss-arena § Placed on IslandReview.

## [2026-11-19] ingest | POIs seated on the island after the user's review

The user found the broken arch floating over the ridge. A review from inside the ring, outside it and below found three more problems: the colonnade stood past the floor's edge, the head's chin hung over the cliff, and the geode read as two balls.
- New `ART.seatPoi` sinks each POI to the ground under it and adds rock footings, or one outcrop where part of it is over open air.
- The colonnade moved to r 154 and the geode to r 140; the geode's halves were rebuilt from faceted blocks.
- Every piece is at least 14 studs from any letter or hold zone. The designer has not re-reviewed. See design/boss-arena § Placed on IslandReview.

## [2026-11-19] ingest | Level-wide art review for floating and gaps

Three artist sessions audited the dressed island by sector, and the lead ran an island-wide contact check. Nothing floats like the POIs did.
- Fixed in the terrain pass: the underside's first layer broke through the floor as pale slabs, a see-through window in the ridge at bearing 90 (tall masses now have hidden cores), and two underside spikes hanging free.
- The gate-seam look waits for the user. See design/boss-arena § The island dressed.

## [2026-11-19] ingest | Gate seams reworked with the designer

The gate seams read as stray scratches. The designer ruled for masonry joints: light leaks round each gate's smooth key slab on three sides and from a few uneven joints in the pilasters and lintel, with nothing on the outer edges. Strips are 0.32 wide and GateSeam is now #b8cce4. All four gates were rebuilt (6 Deco_ + 6 Seam_ each) and checked under BossDusk. See design/boss-arena § The island dressed.

## [2026-11-21] decision | The scramble bomb replaces the spore lob (Phase 8 stage 12)

The user found spore letters carry no risk. A design pass with three agent roles traced it to the timeline (about five quiet seconds between landing and the next volley, a 200-stud tap) and showed in the simulator that every way of making the pop harder costs the Novice its win. Offered pop-tuning packages, the user asked for more creative ideas and chose a letter-puzzle bomb, and said the 3% a pop rule may be replaced. New page `design/scramble-bomb`: the rule, starting numbers, simulator rows with the ward on (Novice 63 to 70% in 229 to 240 s, Average 148 to 156 s, Strong 134 to 150 s), the engineer's contract and six stages. The build plan and the index updated. Nothing is built; `src/shared/Playtest/` gained opt-in `tune.spore` knobs and a `tune.bomb` model, not type-checked beyond loading in Studio and not committed. The numbers rest on guesses about how a young child notices and unscrambles.

## [2026-11-21] ingest | Scramble bomb built and run once

At the user's request the bomb was built the same day (stages 12a to 12e) by four builder agents and run by a playtest session. `design/scramble-bomb` § Built and first runs: the Boss bomb and tap path, the word credit through the ledger, the client look and tap input, the bot, the recorder and the simulator's as-built default. Tests: bomb, ledger and spore suites pass; a second full run was 126/131 with `NPC deals damage` and four `gate_*` tests failing for a cause not found (they passed in the first run and touch no bomb code). One Average bot fight on `IslandReview`: won in 142 s, 5 of 9 bombs defused, 47% of boss damage, credit and next cast confirmed on both sides. Not seen by a person: screen captures do not draw the letter tiles. The header was cut from 8 by 5 studs to a fixed 280 by 170 px, unseen. Spores stay in the code, switched off for the Brain by precedence. `BlockTapController` no longer starts its cooldown on a missed tap. Nothing committed; the systems pages (Boss, BlockShoot, Tests, Analytics) are to be updated with the commit.

## [2026-11-21] ingest | Fall containment on the boss island

The user asked that no fall on the boss arena end in open sky. A raycast survey found the ridge collider ring closed except at the three exits, the kill volume invisible 77 studs down, and the ready room outside every kill volume behind rails a jump clears. Built on `IslandReview`: a spike pit with its own `DeathZone` under the Stones, the Spit and the Overhang, invisible `Fall_Collider` walls joined to the ring, and walls on the ready-room rails. Generated from `src/server/Dev/LevelArt/greybox/hazards.luau` (gameplay parts) and `dress/hazards.luau` (art, by an artist agent); `greybox/hazards_check.luau` throws 25,680 simulated bodies and none escapes; one playtest confirmed the four falls and the rail. Open: the walls stop block-tap rays from a camera beyond them. See design/boss-arena § Fall containment.

## [2026-11-21] decision | Letter missiles replace the static scramble bomb

The user played the bomb and found its tiles overlapped and blocked each other by camera angle. A client fix put the tiles in a camera-facing row (compiled, unseen). Offered that, a chasing bomb or homing letter missiles, the user chose the missiles: pop them in spelling order to fire the word back, pop out of order to be safe with no reward, ignore them and they hit. `design/scramble-bomb` § Revision holds the rule and starting numbers; the tap rule, word credit and ownership carry over. Being modelled and built.

## [2026-11-23] ingest | Synthesized audio FX plan proposed (Phase 10)

The user asked to replace the stand-in sound effects and fill the silent events with sounds synthesized from scratch. New page `design/audio-sfx-synthesis`: a code audit (40 effect entries on 6 assets, about 60 silent events, no looping path, three probable audio bugs), the Roblox constraints researched the same day (no in-place audio update, an unresolved upload quota, moderation risk for short sounds), a kit of seven voices, cue tiers A to D, the `tools/sfx/` pipeline, the team and nine stages. Proposed only: five decisions wait on the user and nothing is built. `design/build-plan` gained Phase 10 and a changelog line. `systems/AudioSFX` is stale in places and is left for stage 8.

## [2026-11-23] decision | The puzzle rests, then hatches seekers

Chase-from-launch letter seekers were built and run (135/135; an Average bot won twice and no seeker ever hurt it; walking away was free). The user then said what they had meant: the letters land and are solved on a timer, and only an unsolved puzzle turns into seekers that chase and burst. `design/scramble-bomb` § The two-phase puzzle is now the current design, with the sweep: failing costs 15 to 21 health a puzzle, the Novice wins 0% if it never solves and about 70 to 80% as played with a 6 and 8 s timer and a 2 s hint. Built the same day, compiles, not yet run. Nothing committed.

## [2026-11-24] ingest | The two-phase puzzle run; seekers given a pause and made to respect cover

A playtest session ran the rest-then-hatch puzzle: 136/138 (two tests read a deferred event too early, fixed), and an Average bot won on `IslandReview` in 102 s with 5 of 7 puzzles solved and 47% of boss damage from solves. A failed puzzle cost 15 to 30 health and cannot be walked away from. The first burst came 0 to 0.7 s after the hatch and reached through cover, so a hatched seeker now hangs still for 1 s (`bombSeekerArmSec`) and a burst needs line of sight and a like height; Arena re-run 69/69, the changes unseen in a fight. `design/scramble-bomb` § The two-phase puzzle and the build plan (stage 12) updated. Nothing committed.

## [2026-11-25] ingest | Hatched seekers are fireballs that fly fast and turn wide

At the user's request a hatched letter is drawn as a fireball (no letter, border or "!"; `client/Vfx/BombVisuals`), and seekers fly at 30 studs a second with a limited turn of 70 degrees a second (`bombSeekerTurnDegPerSec`, a turning circle of about 25 studs) so a sidestep when one is 10 to 20 studs off makes it fly past. Worked out on paper: standing still or running straight away is hit in under a second; a sidestep at 7 studs or less is too late; at 100 degrees a second no sidestep works. Arena 69/69 (the fixture switches the turn limit off, so no test covers a miss). Not seen in a fight; the simulator and the bot do not model dodging. `design/scramble-bomb` to be brought up to date with the commit.

## [2026-11-25] ingest | Seekers lock their course on the final approach

At the user's request a seeker stops tracking 20 studs from its player (`bombSeekerCommitStuds`), locks onto where the player stands at that instant and flies straight at 34 studs a second (`bombSeekerDashSpeed`) for at most 45 studs before bursting; the fireball turns white-hot and larger as the cue (`Committed` on the part). On paper a player who starts stepping aside within about 0.3 s of the lock is missed when it locks at 20 studs; a letter that hatches closer than that leaves less time. Compiles; the test fixture switches the lock off, so no test covers it and it has not been seen in a fight.

## [2026-11-25] ingest | Seekers launch one at a time, in an arc

At the user's request the seekers of a puzzle start chasing 0.7 s apart (`bombSeekerLaunchStaggerSec`, on top of the 1 s arming pause) and each rises 5 studs in an arc over its first second (`bombSeekerArcHeight`, `bombSeekerArcSec`); the lifetime went from 7 to 9 s so the last of four still has its flight. Arena 69/69, but the fixture switches the stagger and the arc off, so no test covers either and neither has been seen in a fight.

## [2026-11-25] ingest | Two switches on the puzzle, both off for the user's trial

`BossConfig` gained `bombTapReachEnabled` (false: a resting puzzle can be solved from the ordinary 200-stud tap range, published through `BombReach` so the client follows) and `bombDefuseDamageEnabled` (false: a solved puzzle does not hurt the boss; the word's energy is the whole reward). Both are set false at the user's request to feel the difference, with `bombEnergyScale` raised from 0.5 to 1. The test fixture forces both on. Full run 137/138: `ledger_grants_bomb_word` expected the boss type's scale where its own event carried a half; fixed, Economy 4/4. Not seen in a fight.

## [2026-11-25] ingest | Scramble puzzle committed

The scramble puzzle (Phase 8 stage 12a to 12e) is committed with the boss work it was built on (the spore-lob telegraph, the lash-and-yank hunger, the exposure windows). `design/scramble-bomb` gains § As committed, the page's statement of what the code does now, including the user's own flight tuning (lock at 30 studs, dash at 100) and the two trial switches left off. `systems/Boss` § Scramble puzzle, `systems/Tests` (138 tests, 137/138 then fixed), the index and the build plan updated. Known gaps recorded: no test covers the newer flight options, the simulator and bot do not model them, spores are not retired, no strict type check.

## [2026-11-25] ingest | Sound direction written; sounds chosen for upload

The synthesized-audio sessions of 2026-11-23 to 25 produced the first chosen sounds and a sound theme. New page `design/AudioDirection`: one console palette, a world layer (physical, noise-led) and a progress layer (musical, sparse), the decided sound of each element, and open questions, every rule citing the user's words. `design/audio-sfx-synthesis` records each round (16-bit chip model, ice, fire, measurement-based screening, letter and collect labs). Chosen and packaged for a hand upload: Fireball explosion, Frost Nip cast, Burning loop, four collect cracks and the collect stream (`tools/sfx/chosen.json`, fingerprinted). The agent guide `docs/agents/audio-sfx.md` is linked from `CLAUDE.md` and loads the theme first. Nothing is wired into the game yet.

## [2026-11-28] ingest | Sound files lose their version suffix

The user called the `_v1` suffix on upload files a bad convention: a version belongs in the record, not the name. `package.py` now names files `BF_<What>.wav`; `chosen.json` drops its `version` field, and shipping a re-render means clearing `sha256` and `assetId` (an empty `assetId` already means "needs uploading"). Updated `design/audio-sfx-synthesis`, `docs/agents/audio-sfx.md` and `tools/sfx/README.md`. The eight approved sounds are byte-identical; only their file names changed.

## [2026-11-28] ingest | Every live stand-in sound has a synthesized replacement

Three audio-lane sessions (fire, nature, boss) produced a sound for each placeholder the game plays, and the director reviewed the whole upload set on one scale. `design/audio-sfx-synthesis` records the lanes, who picked what (the user chose 23 of the 41 by ear; the rest are unheard) and the review (levels balanced, seven tonal or late nature picks revised). `design/AudioDirection` gained the boss rules from the user's notes and picks, and two director's rulings marked as unheard. `docs/agents/audio-sfx.md` gained a section on running lanes. 49 files are packaged for upload; nothing is uploaded or wired.

## [2026-11-28] ingest | The synthesized sounds are uploaded and wired in

The user imported the 49 packaged sounds in Studio; the ids were read back through Open Cloud and written to `tools/sfx/chosen.json` and `VfxConfig.SFX` (one entry per file). `systems/AudioSFX` describes the wiring: own effect entries for the boss, scramble and teleporter events that borrowed another effect, dash, roll and the collect stream as sound-only effects, a looping path (`Vfx/LoopSound`) for burning and the shield hum, the Ground Slam warning timed by the client's Telegraph, the slam sound no longer cut off by its ring, and a client preloader. `design/audio-sfx-synthesis` records the upload and what is still open (scramble tap pitch, the entrance rumble's length, volumes). `systems/Boss`, `systems/Character`, `systems/VisualEffects`, `design/build-plan`, the index and `docs/agents/audio-sfx.md` were brought in line. Checked that every sound loads and each new path plays on a client; nobody has judged them by ear in a fight yet.

## [2026-11-28] ingest | Colour lab: spells of different colours sounded alike

The user's first in-game listen found red, blue and green spells indistinguishable by ear, and measurement agreed (casts differ more within a colour than across). `design/audio-sfx-synthesis` § Colour lab records the cause, the four candidate fixes in `tools/sfx/cues/lane_colour.py` with their numbers, and the naming decision (colour in the file name). `design/build-plan` notes it under Phase 10. Nothing is chosen, uploaded or changed in the game; the user has not listened to the lab yet.

## [2026-12-04] ingest | Green spells get bells

The user asked for the green spells to be more distinct, with "a magical twinkle sound, like chimes or bells". `design/AudioDirection` records that as a rule replacing the director's unheard ruling that healing is physical; `design/audio-sfx-synthesis` records the green lab (`tools/sfx/cues/lane_green.py`, three bell takes with their measurements). Nothing is chosen, uploaded or changed in the game.

## [2026-12-04] ingest | Green bell take picked; nine coloured casts packaged

The user picked the green lab's `shimmer` take for all three green casts. `design/AudioDirection` and `design/audio-sfx-synthesis` record the pick and the packaging of nine replacement casts under colour names. `package.py` now leaves already-uploaded sounds out of the upload folder. Not yet uploaded; the game still plays the earlier casts.

## [2026-12-17] ingest | Coloured hits built; twelve sounds packaged

On the user's go-ahead to build with the director's recommendations, the colour signatures were carried onto the damage, freeze and heal hits (`tools/sfx/cues/lane_hits.py`). `design/audio-sfx-synthesis` records the build and its measurements; `design/AudioDirection` gained the colour rule in the user's words. Twelve files wait for upload; the game still plays the earlier sounds.

## [2026-12-17] ingest | Colour-coded casts and hits are in the game

Twelve sounds were uploaded through the Studio MCP at the user's choice and their ids swapped into `VfxConfig.SFX`. `design/audio-sfx-synthesis` records the upload route and the check; `systems/AudioSFX`, `design/build-plan` and `docs/agents/audio-sfx.md` were brought in line. Checked that each plays and loads on a client; not yet judged by ear.

## [2026-12-24] ingest | Bot duel mode proposed (Phase 11)

The user asked for a way to try versus mode against a bot. A designer, a systems architect and a bot engineer (agents, read-only) reported, and the merged plan is the new page `design/bot-duel`: a `PvPBotDuel` mode with a scored bot opponent, one seam per system into the real pipeline, three tiers, dedicated pads. `design/build-plan` gained Phase 11 and a changelog line; `index` lists the page. The user decided the same day (start now, one moderate bot, a dedicated arena, its own portal), recorded in the page's § Decisions. Nothing is built or run.

## [2026-12-24] ingest | Bot duel: arena plan, the sight rule, arenas cloned on demand

A senior level designer planned the dedicated arena (`design/bot-duel` § The arena). The user decided that cover blocks instant spells for everyone, with feedback to the caster, and that arenas are cloned on demand so nobody waits. A separate session planned the cloning on `design/arena-instancing` (new dated section); `design/bot-duel` gained the combined order and five corrections from it. `index` and `design/build-plan` brought in line. Nothing is built or run.

## [2026-12-24] lint | Wiki re-linted against the code at d897799

75 pages: 0 orphans, 0 missing from the index, 2 broken relative links fixed (`concepts/RojoJsonValidator`); 3 broken wikilinks sit in old entries of this log and stay as written.
Drift fixed against committed code on the system pages (mostly scramble-puzzle, audio and balance changes: Boss, Health, Tutorial, EnergyEconomy, VisualEffects, BlockShoot, BlockSpawner and others), test counts now 138,
stale "not committed" / "not started" status lines corrected (045a575, 0dda034, 1fd8e1e), missing frontmatter `type` added to `systems/AudioSFX`, and 34 index entries cut to summaries. Not audited: the bot-duel and arena-instancing pages (owned by another session).

## [2026-12-24] ingest | Bot duel built to stage 6; sight rule; arena cloner

Phase 11 stages 1–6 and arena-instancing I1–I3 are in the code: the `PvPBotDuel` mode with a scored `Combatant`, the bot (`server/BotDuel/`), the seams it shares with players (`BlockConsume`, `CastPipeline`, `ChargeState`, `sourceModel`), line of sight for instant spells in every mode, the arena cloner (not live until I4) and the return-pad fix. New pages `systems/BotDuel`, `systems/ArenaInstancer`, `systems/LineOfSight`; BlockShoot, SpellCastService, ChargeCast, CastAction, SkillPipeline, VisualEffects, Health, GameMode, Lobby, BlockSpawner, NPC, Tests, the three design pages, ai-playtest (moved `BotVocabulary`) and the index updated.
Gate run 174/175, the one NPC test passing on re-run; one live round in `BotDuel1`. The arena greybox is in Studio and the place is not saved. Open: stage 7, I4, tuning, and the unverified list on `design/bot-duel`.

## [2026-12-24] ingest | Bot duel stage 7 and I4: cloned arenas live, hunt and aim error, loss tip, analytics

`PvPBotDuel` now clones `ServerStorage.ArenaTemplates.BotDuel` per player (`BotDuel1` is gone; place saved as version 654, not published). The bot hunts for sight, stands still while popping, aims up to 3 studs off through a new `CastPipeline` `aimPoint`, publishes `BotState`; loss tip and three analytics events added.
Second gate 180/181, the failure a test fault (Skills then 10/10); 182 files against 181 results: the gap was an Arena test that had never loaded, fixed, Arena then 86/86. Updated BotDuel, ArenaInstancer, Analytics, SpellCastService, GameMode, Lobby, BlockSpawner, Tests, bot-duel, arena-instancing, build-plan, index. Noted: the bot duel has its own analytics send budget.

## [2026-12-24] ingest | No-waiting criterion: audit, staged plan and decisions

New page `design/no-wait` from a read-only audit at `b5f2ed3`, with the user's five answers; the reconciliation of answers 1 and 2 is marked as awaiting confirmation. Stages 1 and 2 are in progress, not built; the unfightable human duel is read from code, not played.
Updated build-plan (Phase 12, current focus, the stale "save the place" in 1c), bot-duel (auto-target line) and index.

## [2026-12-24] ingest | Boss scaling, join vote and rewards: plan and decisions

New page `design/boss-scaling` from a read-only plan at `66ff264`, rewritten where the user chose otherwise (health never falls; a refusal lasts the round). Starting values from arithmetic only; nothing built here.
Updated no-wait (cross-link and the conflict), build-plan (Phase 13, current focus) and index.

## [2026-12-24] ingest | Boss island re-themed as a school gym

The user asked for the boss arena to follow the bot duel arena's look. `design/boss-arena` gains § School-gym re-theme (decisions, what was built, what is unchecked); `design/ArtDirection` names the gym as the level theme; build-plan gets Phase 8 stage 10f. Rulebook and files: `src/server/Dev/LevelArt/gym/`. Built blind by five artist agents; four screenshots seen by the lead; no designer review, no playtest.

## [2026-12-24] ingest | Gym theme: clipping fixed

After the user's first look. `design/boss-arena` § School-gym re-theme gains the clipping record: a box-maths checker (`gym/clip_check.luau`), 481 overlapping pairs down to body-in-body only, corner posts at wall joints, stacks pulled clear of the store, cover trimmed. Run order of the dress passes changed.

## [2026-12-24] ingest | Gym theme: polish round

After the user's second look. `design/boss-arena` § School-gym re-theme gains the polish record (warmer mats, gate seams on three sides, wall fittings built to fit, store wall closed, roof supports, bell and goal, four-wedge pencils, wider pendants) and a rewritten weak-points list. All passes audit clean; five screenshots by the lead; still no dusk, playtest or frame-rate check.

## [2026-12-24] ingest | End of day: no-wait 1–2, boss scaling 1–2, bot tuning, arena shell

New `systems/AutoTarget`. Updated Boss, Health, SkillPipeline, GameMode, SpellCastService, LineOfSight, HUD, EnergyEconomy, Analytics, BotDuel, Tests, the no-wait, boss-scaling, bot-duel and build-plan pages (§ Pick up here) and index. Third gate 194/196.
In progress and not described: bot-duel kill limit 1, word blocklist. Corrected stale spell damage shares on Health.

## [2026-12-24] ingest | Kill limit 1, word blocklist, final gate

Bot duel ends at one defeat; `Dictionary/Blocklist` drops 688 words (list awaiting review). Final gate 197/197; place saved as version 688, not published. Updated Dictionary, BotDuel, GameMode, Tests, bot-duel, build-plan and index.

## [2026-12-24] ingest | Gym theme: painted sky for the whole place

The user asked for a sky that fits the gym theme and chose to change it place-wide. `design/boss-arena` § School-gym re-theme gains the sky record; the gym rulebook gains § Sky (asset ids, generator `tools/sky/make_gym_sky.py`, way back). Three textures uploaded with the user's approval. Seen in Edit in daylight and with the dusk numbers; no playtest.

## [2026-12-25] ingest | Lobby reworked into a school entrance hall

The user asked for the lobby to be made ready for players. `systems/Lobby` § The hub, in the scene is rewritten (new layout, art passes, Boss Fight door to the gym island, stud-sized door signs); `design/no-wait` stage 7 is done; `design/boss-arena` records the door. Files: `src/server/Dev/LevelArt/lobby/`. Built by three artist agents; seen by the lead in Edit captures and two playtests (spawn, 24 letters, signs, Boss Fight door). No duel or bot duel door was used, no fight played.

## [2026-12-25] ingest | Lobby: placeholder-looking pieces replaced

The user saw grey-box-looking pieces in the new lobby: the default grey dummies and the pale mats and wall pads at the dummy stations. The dummies are recoloured by `lobby/layout.luau`; the mats and wall pads are rebuilt in navy vinyl. Rule added to the lobby rulebook (`src/server/Dev/LevelArt/lobby/README.md`). Seen by the lead in one Edit capture.

## [2026-12-25] ingest | Bot arena: cover and pads dressed

The user saw grey boxes in the bot arena: its six cover pieces and four pads, left greybox for tuning. `design/bot-duel` stage 9 records the new pass (`src/server/Dev/LevelArt/botduel/cover.luau`), which follows the parts wherever tuning puts them. Seen by the lead in three Edit captures of a copy of the template; no bot duel played.

## [2026-12-25] ingest | Duel spells planned (Phase 14)

The user asked whether PvP needs different spells after playing the bot duel. New page `design/pvp-spells`, with their decisions: one spell set; one defeat wins, target 60–90 s; duel damage 17.5 / 40 / 50 / 12.5 (Inferno held down so saving for it does not win); variants for Shield (real block cost, shockwave), Sanctuary, Stasis and Frost Nip; an on-screen warning for Inferno and Stasis; red only while frozen. `design/build-plan` gains Phase 14. Planned from the code and arithmetic: nothing built, played or simulated.

## [2026-12-25] ingest | Chill and melt

The user found Frost Nip too punishing: it now slows duelists, red casts melt your own ice, and only red goes out while frozen. Gate 199/199. Updated SkillPipeline, SpellRegistry, SpellExecutor, SpellCastService, VisualEffects, BotDuel, ChargeCast, AudioSFX, Tests, gameplay-loop, bot-duel and index.

## [2026-12-25] ingest | Duel spells stage 1

Duel casts use `duelSkill` numbers, human duels end at one defeat (set in Studio 2026-12-25), bot handicap 1.5. Gate 201/201. Updated SpellRegistry, SpellExecutor, SpellCastService, GameMode, BotDuel, Tests, pvp-spells, bot-duel, build-plan and index. Scripted-duel results held back: cover did not block sight during that run.

## [2026-12-25] ingest | Spell VFX overhaul planned, stages 0 and 1 (Phase 15)

The user asked for better spell visuals with an art director and a team. New page `design/spell-vfx`: gym audit, the "chunky toy magic" direction, a sound review with the audio session (five new sounds wanted, none built). Built: `VfxStage` (dev capture stage), `SolidBurst` and `solids` on effect entries, `VfxTypes`, one effects file per school. Skills 16/16; no spell changed. Updated VisualEffects, build-plan and index.

## [2026-12-25] ingest | Destructible cover, sight fix, duel draw

Bot-duel cover breaks to spell shots and regrows; invisible cover blocks sight again (`BlocksSight`; it had not since `4106c28`); a double defeat in a human duel is a draw. 208/208. Updated BreakableWalls, LineOfSight, BotDuel, ArenaInstancer, GameMode, Tests, ArtDirection, boss-arena, bot-duel, pvp-spells and index. Place saved as version 708 (cover marks, cabinet art on the boxes, `Workspace.DuelKillLimit` 1); not published.

## [2026-12-25] ingest | Duel re-run with breakable cover

208/208 on the second run. Scripted duels miss the length and win-rate targets; results and next order on `design/pvp-spells` § Measuring, pointers on BotDuel and build-plan.

## [2026-12-25] ingest | Spell VFX first pass (Phase 15)

Red, blue and green artists reworked hits and lasting effects: fire keeps its orange on cream walls, ice is shards and a Stasis casing, the shield is a faceted shell, Mend and Sanctuary are leaves and standing stones. Checked on the capture stage in the hub; no real cast yet. Five ice sounds uploaded by the audio session, unwired. Updated spell-vfx, VisualEffects, build-plan and index.

## [2026-12-25] ingest | Spell VFX second blue pass (Phase 15)

Five ice sounds wired (melt, Stasis hit, ice shatter, ice flight, shockwave), unheard; `impact_buff` silent. The shield is thinner for its holder. New looks `projectile_blue_t1` and `shield_shockwave` for Phase 14 stages 4 and 5, not used by any spell yet. Updated spell-vfx and build-plan; AudioSFX is the audio session's to update.

## [2026-12-25] ingest | Five ice sounds for the spell VFX overhaul

Melt, Frost Nip's flight, Shield's shockwave, the Stasis hit and the ice shatter were synthesized (`lane_ice.py`), uploaded and, by the spell VFX session, wired. `design/audio-sfx-synthesis` holds the review, measurements and ids; `systems/AudioSFX` holds the wiring. No one has listened yet.

## [2026-12-25] ingest | Release-readiness review and release plan

Four read-only reviewers (game director, technical, Roblox platform, mobile and UX) audited the build for a public release. The merged list and the user's decisions are in design/build-plan § Release plan: under-16 audience from the start, first outside test on PC, minimal saved data and four badges before the listing, the join vote cut. No code changed.

## [2026-12-26] ingest | Shield and Frost Nip change places

The user's call: Shield is blue's 5-mana tap (25 for 4 s, taps add up, a stronger shield looks stronger), Frost Nip the 10-mana hold (damage doubled), in duels and the boss fight. Duel shots now spend their damage on a shield. In the simulator an Average player is unaffected; a player who only taps wins less. Updated pvp-spells, gameplay-loop, SpellRegistry, SkillPipeline, BotDuel, ai-playtest, spell-vfx, AudioSFX and build-plan.

## [2026-12-26] ingest | Stone Wall becomes the Charging Wall in duels

The user found Stone Wall lame against a thinking player. In a duel it now rises facing the rival, stands 2 s, shakes, then slams at them for 25; one Fireball breaks it; the boss fight is unchanged. New `Skills/ChargingWall` and `client/Vfx/ChargingWallVfx`; the bot casts and dodges it. All 210 tests have passed, across two runs. Updated pvp-spells, gameplay-loop, build-plan, SkillPipeline, SpellRegistry, BotDuel, BreakableWalls, Tests and index.

## [2026-12-26] ingest | One clean run over both duel spell changes

The Charging Wall and the blue swap together: 210/210 in one run, 210 results for 210 files. The earlier combined run was 209/210 on `bot_state_is_forgotten_on_removal`, a fault in the test: it waited on a body read before the bot respawned, so the wait returned before the service ended the duel. It now waits for the ledger row to clear, and `botDuelFixture`'s floor matches the real arena (136 x 96) so the test bot cannot walk off an edge. That the bot fell off the old 120 x 80 floor is inferred from its movement limits, not seen.

## [2026-12-26] ingest | Game page copy and images

Everything for the Roblox game page is in `marketing/game-page/` as files to upload by hand: description (952 of 1000 characters), icon, three thumbnails, four badge icons, a copy sheet with alt text, and the scripts that rebuild them. Genre Puzzle > Word. The images show a polished Brain (professor's cap, white mustache) that is not the boss in the game yet. Nothing uploaded. Rewrote design/game-page; updated build-plan, index and reference/open-cloud (an Open Cloud route for icon and thumbnails exists).

## [2026-12-29] decision | Shield: blocks the slow, pushes on every tap

The user settled the two open Shield questions on design/pvp-spells § The blue swap: a fully blocked Frost Nip does not slow, and the stage 5 shockwave fires on every tap. They also asked for a way to cancel a charge; releasing off the panel already does it for free (systems/ChargeCast § Cancelling) but nothing shows it, so visible feedback is being built.

## [2026-12-29] ingest | Shield stops the slow; a cancel you can see

Both built the same day. A duel Frost Nip that a shield fully holds does not slow. Dragging off a spell button shows "let go to cancel", with a set margin; also fixed: lifting any finger ended a charge. 212/212, 212 files. Not tried on a real phone or with two clients. Found: Frost Nip hits probably draw Fireball's explosion. Updated systems/ChargeCast, SkillPipeline, Health, Tests and design/pvp-spells.

## [2026-12-29] ingest | The boss wears the game-page look

The professor Brain of the game-page images is now the boss in the game: folded red lobes, white eyes, mustache, mortarboard, dark outline. The server keeps a small jointed skeleton (`BrainBody`); each client welds on the look (`client/Vfx/BrainDress`), driven by `BossPuppet`. Also: neurons orbit above the cap (user's choice), the BOSS label stands higher, the core light is dimmer, and exposed eyes no longer roll out of sight while the boss eats. The images need no reshoot. Slam, exposed, burning and frozen were seen only by setting client attributes; no phone check. Rewrote systems/Boss § Boss Model and design/game-page; added nested Highlights to reference/roblox-engine; updated build-plan, index and design/boss-movement.

## [2026-12-29] ingest | Frost Nip no longer draws Fireball's explosion

Confirmed on a client, then fixed: impact effects now follow the spell's colour, so only red and boss skills draw the fire hit. 213/213. Updated systems/SkillPipeline, Tests and design/spell-vfx.

## [2026-12-29] update | The boss's eyes stand out from the brain

The user saw that the eyes looked sunk into the brain from the side. Three depths were compared; they picked 0.6 stud further forward, with the brows and mustache following. From the front it barely shows, so the game-page images still match. Arena suite 93/93. Updated systems/Boss and design/game-page.

## [2026-12-29] ingest | Background music: sketches picked, full tracks built

Phase 16 added. A music sequencer on the effects' chip model (`tools/sfx/music/`), six sketches, and the user's picks: lobby "Warm and curious", versus "Playful rivalry", boss a mix of both. Full-length tracks are built (two boss takes) and unheard; nothing is uploaded or in the game. New page design/music; updated AudioDirection (rule 7), build-plan, index and docs/agents/audio-sfx.

## [2026-12-29] update | Lobby: spawn circle and cones

The user saw a UFO in the lobby's spawn circle and asked for orange cones. The circle is now a basketball centre circle on bare boards, and the lobby cones are tapered and traffic orange (`GymCone`), a user exception to the reserved-orange rule. Checked in a playtest, place saved. The boss island's cones are still teal and slate. Updated systems/Lobby, design/spell-vfx and the lobby art README.

## [2026-12-29] decision | Lobby and versus music approved, boss music starts over

The user approved both full-length tracks and rejected both boss mixes as "travelling in the open world rather than a boss fight". Three new boss sketches (short repeating figures, half steps, no major resting chord) are built and unheard. Approved songs are fingerprinted in `tools/sfx/music/approved.json`. Updated design/music, AudioDirection, build-plan, index and docs/agents/audio-sfx.

## [2026-12-30] decision | Boss ready room removed, Leave button, nothing carries between arenas

The user asked why a room stood between the lobby and the boss, found the instant "return to lobby" panel irritating, and saw mana carry over. The room is gone: players land and respawn on the island and the boss entrance starts with the round (its separate 5 s countdown dropped). A Leave button with a confirm replaces the pop-up. Mana and letters are cleared on every arena change; letters popped before a round start now stay valid. Also fixed: a stale boss bar on re-entry, a second respawn after leaving while dead, and the portal panel's button hanging out of its frame. 208/208, then checked on a client through the real portal; place saved. Two clients not checked. Updated systems/ArenaEntry (removed), Boss, Lobby, Health, EnergyEconomy, GameMode, HUD, Tests, concepts/HudGate, design/boss-arena and build-plan.

## [2026-12-30] decision | Sanctuary and Stasis to be rethought

The user put the planned duel changes to both on hold. Filed on design/pvp-spells § Ideas: their plant clone that attacks and draws the boss, and four suggestions for blue (Blizzard recommended). Nothing decided or built.

## [2026-12-30] ingest | Boss fight respawns out of the boss's sight

Everyone landed and respawned on one spot in the boss's fire. The island now has four pads behind cover, and a boss fight picks the one the boss cannot see, then the emptiest, then the farthest. Duels and the lobby pick as before. 209/209; on a client, one arrival and four deaths used three pads, all hidden, with no health lost in the 5 s after. A group landing together is covered by the test only, not by two clients. Place saved. Updated systems/GameMode, Boss, Tests and design/boss-arena.

## [2026-12-30] ingest | Letter blocks are glass orbs, with a hover glow and sticky aim

The user asked to try spheres because the cubes were jarring and too big, then for a less prototype-looking surface, then for a glow in place of the hover outline that also made orbs easier to hit. The cube stays behind `GameConfig.BLOCK_STYLE`. A blind reader got 54/54 letters and colours; Phase3 31/31; near-miss click checked in the lobby. Not seen in a boss fight, a duel or on a phone. Updated systems/LetterBlock, BlockShoot, design/build-plan and index.

## [2026-12-30] ingest | Background music is in the game

The user picked "Closing in" for the boss, approved it at full length, asked to keep every unchosen song as a backup, and approved the boss and versus uploads. All three passed Roblox's review. `MusicController` plays lobby, boss (from the landing to the defeat) and versus, with a Music slider. Unit 12/12; one playtest measured every transition. Not yet heard in the game by the user. New page systems/Music; updated design/music, build-plan, index, systems/Settings, AudioSFX and Tests.

## [2026-12-30] ingest | Level art polish: cones, cover and the duel arenas

The user took an arena cone for "robot poop" and asked for an art team. Rebuilt: cones, floor props (dumbbells replace beanbags), the centre circle, breakable cover, the lobby's rope and plants, and both 1v1 arenas, which were still greybox. A playtest caught the duel camera sitting behind a crest board; wall art there now collides. Checked on one client, place saved; the Arena suite did not start and was not run, and no two-player duel was played. Updated design/boss-arena, lobby, ArtDirection, build-plan, systems/Lobby and the level-art READMEs.

## [2026-12-30] ingest | Tech-debt audit and batches 1–2

The user asked for an engineering team to find accumulated tech debt before it hardens. Five read-only auditors swept `src/`; the September debt is mostly paid and the risk sits in the safety net: ungated dev tooling, a test runner that dropped load failures and counted skips as passes, transfer and round loops that yielded or ran unsupervised, and refusals the client never heard. New page design/system-audit-2026-12 with the user's six decisions and a five-batch plan; Phase 17 in build-plan. Batches 1 and 2 built: Studio gates, `SuiteLoader` + SKIP + timeouts, `CharacterPlacement`, a supervised round loop, `CastRequest` with a reply for every refusal (unaffordable → resync to the ledger), `TargetRules`, `TapRules`/`TapInput`, `BufferDragRules`, `makeInert`, `LinearVelocity` dash, a projectile end cue. Full run 224/225, 0 failed, 1 skipped (`hud_tests`, client-only), 225 files. Updated Tests, GameMode, Lobby, Boss, SpellCastService, CastAction, EnergyReservoirs, AutoTarget, ChargeCast, SkillPipeline, VisualEffects, BlockShoot, Character, DevDebugHotkeys, ServerLogicTestHarness, MultiplayerTestPattern, tap-to-pop, the test-runner agent doc, build-plan and index.

## [2026-12-30] ingest | Audit batch 3: spores deleted, dead code, tooling, wiki drift

Batch 3 of Phase 17. Spores deleted outright (BossSpores, SporeLetterVisuals, SporeConstants, sporeFixture, six tests; the lob attack is `BombLob`); the GameModeService ForceField and two dead constants gone; RoundManager's unused session `onRoundEnd`, `Actions.MoveTo`, `WorldDataManager` helpers, the empty BuffTray scaffold, `SkillBuffs.purge`, `SkillEffects.isBurning`, `cued`, seven unread PERF keys removed; ScoreTracker keeps the damage history 1 s past `Died` so assists survive either signal order; wally Promise, aftman.toml and the loadout plan removed; `.gitattributes` fixes line endings. The `Test Area` NPCSpawn marker and the orphaned Packages folder were removed from the place (saved). Full run 220/222 then Arena 86/86 after a test fix; one honest skip. Wiki drift W1–W10 and the spore/ForceField/BuffTray mentions reconciled across about 35 pages; project-structure.md tree refreshed; 14 trackers filed for Phase 17 and the release gate.

## [2026-12-30] ingest | Audit batch 4: shipped-tree hygiene

Batch 4 of Phase 17. The test tree (`src/tests` → `ServerStorage.Tests`, 227 files) and the fight simulator (`src/playtest/Sim` → `ServerStorage.Playtest.Sim`) no longer replicate to clients; personas, vocabulary, metrics and the new `PlaytestContract` stay shared. LevelArt, rock art included, archived under `tools/levelart/` with `levelart.project.json`. selene 0.33.0 in rokit and the pre-commit hook (53 baseline warnings, errors block). One colour list (`Colors`), `RejectionLog`, `CharacterRefs`, `makeInert`, `Settings.isReducedVfx`, `FizzleSound`, one `AnalyticsSink`; constants moved to their owners; DeathHandler keeps one template per rig; `ArenaTemplate.validate` rejects WordKit/FossilTable attributes; a round cut short tells its mode; HUD tween leak, Mind Full banner below the boss bar, BotDuelTip as Builder/Config. Six tests added. Three full runs: 226/227, then two test-fixture races surfaced by the move (`botDuelFixture.close` skipped `ArenaLifecycle.closing`; `ensurePatroller` read a character still loading) and fixed, then 226/227 again with the one honest skip. Place saved. Updated about 30 system/concept/design pages for the new paths and helpers, the audit page, build-plan, Tests, index, docs/agents and the test-runner agent.

## [2026-12-30] ingest | Audit batch 5: strict everywhere, teardown pattern, client test runner

Batch 5 of Phase 17. Every production file under `src/` is now `--!strict` (about 70 converted; attribute reads `type()`-checked). luau-lsp joined rokit with `tools/typecheck.sh`: 554 pre-existing type errors before the batch, 490 after, none introduced; the burn-down is tracked and the hook does not block on it yet. `enable`/`disable`/`destroy` on ten client controllers and nine server services, `ArenaInstancer.stop()`, bound to server close. The harness moved to `ReplicatedStorage.TestHarness`, client suites to `ReplicatedStorage.ClientTests`, and a Studio-only `TestClientRunner` ran `hud_tests` on the client for the first time: the full run reads **229/229** with no skip. VFX audience measured during one bot duel (46 world-VFX remotes in 99 s, 0.47/s, about 30 B/s): no change before launch. Playtest: join, bot duel, death and respawn, Leave, server close, all clean. Left for a dedicated pre-launch session: the splits (G8, G9, S8, S9, S10, G13). Updated the audit page, build-plan, Tests, index, ArenaInstancer, GameMode, Boss, Health, HUD, Lobby, BlockSpawner, EnergyEconomy, VisualEffects, design/lobby, docs/agents (conventions, commit, project-structure, studio-and-playtests), the test-runner agent.

## [2026-12-30] decision | Blizzard replaces Stasis; the plant is a plain turret

The user chose Blizzard for blue. For green they lean to a turret that shoots seeds and dropped drawing the boss, as too much complexity. Starting numbers and open questions: design/pvp-spells § Ideas.

## [2026-12-30] ingest | Gameplay camera: no clipping, see-through walls

The user's playtest found the camera clipping into walls and going through the floor. Cause: the stock occlusion only stops at visible, colliding parts, and our levels are invisible colliders plus non-colliding art. New `src/client/Camera/`: `CameraBoom` (floors never crossed, walls pull in to 10 studs, cover ignored), `SeeThrough` (own grid of level art, fades what is in the way), installed in `Poppercam.Update`. `BlockAim` taps through see-through walls. Zoom cap 40. An independent review found six defects, all fixed before the full run (231/231). The whole-view fade came after the last playtest and was seen in Edit only. New page Camera; updated BlockShoot, Tests, boss-arena, roblox-engine, build-plan, index, project-structure.

## [2026-12-30] ingest | Lobby door signs no longer cut into the door

The user saw the text over the lobby portals clip from the side. The signs turned to the camera and swung into the door frame; they now hang flat on the doors (`SignMount` on the three pads, in the place file) with a thicker outline. Seen on a client from the spawn, the side and close up. Updated systems/Lobby.

## [2026-12-30] decision | Tap to target

The user wants a target mechanic for destroying plants in a duel: tap a plant to aim spells at it, tap the rival to switch back. Popping a plant with taps was turned down. Built together with the plant: design/pvp-spells § Ideas.

## [2026-12-31] decision | The turret plant replaces Sanctuary

The user confirmed it: the plant shoots seeds and slowly heals its caster nearby; Sanctuary's half heal is dropped. Built after Blizzard, with tap to target. Numbers: design/pvp-spells § Ideas.

## [2026-12-31] decision | Background music accepted for now

The user: "music seems good for now", to iterate in a later session if needed. Phase 16 has no work owed; a pick-up list is at the top of design/music. Updated systems/Music, build-plan and index.

## [2026-12-31] decision | Pootunia

The user named the turret plant Pootunia, wants it to heal teammates too, and asked for new sounds and effects for it and Blizzard. See design/pvp-spells § Ideas.

## [2026-12-31] ingest | Blizzard replaces Stasis

Built in duels and boss fights as a new `storm` delivery; Stasis is gone. 233/233. Simulated boss fights barely change. Not played by a person yet. Updated design/pvp-spells, gameplay-loop, spell-vfx and systems/SkillPipeline, SpellRegistry, BotDuel, ChargeCast, LineOfSight, SpellCastService, AudioSFX, Tests.

## [2026-12-31] decision | Pootunia is a Stink Onion that lobs bombs

From the user's sketch: a fat ribbed bulb about 1.5 characters tall that lobs exploding baby onions over cover, with a landing circle. Replaces the whoopee flower and its seeds. See design/pvp-spells § Ideas.

## [2026-12-31] ingest | Pootunia replaces Sanctuary, and tap to target

The Stink Onion is built: lobbed bombs, a slow heal, a swell-squash-stretch shot, and a tap that aims spells at a rival's plant. Sanctuary is gone. 239/239; seen in live bot duels, not played by a person, on a phone or by two players. The practice room's sign no longer names Stasis (place version 809). Updated design/pvp-spells, gameplay-loop, ai-playtest, bot-duel, build-plan, index and systems/SkillPipeline, SpellRegistry, SpellExecutor, BotDuel, BlockShoot, Tests.

## [2026-12-31] ingest | Pootunia's bombs leave a stink cloud

The user asked for a lingering area, bigger and rarer bombs, a longer life and real gas. Built: 16 s plant, a bomb every 4 s, a 7 stud circle that stays a cloud for 4 s, soft smoke for every puff. Damage and healing over a plant's life are about the same against a boss. Simulator (200 fights each): win rates unchanged. The bot walks round clouds. 239/239. Updated design/pvp-spells, gameplay-loop and systems/SpellRegistry, SkillPipeline, BotDuel, Tests.

## [2026-12-31] ingest | Pootunia is placed by hand, and its bombs fly higher

The user asked for a step to choose where the plant goes, with a white or red marker, and a higher arc. Built: `SpellPlacing`, `PlantSpot`, `TapInput.take`; the server checks the spot again. Arc 20 studs over the line (was 15), 1.8 s in the air. Seen in a bot duel with real clicks; not on a phone. The bigger bot arena is a session of its own. Updated design/pvp-spells and systems/ChargeCast, SkillPipeline, SpellRegistry, SpellCastService, BotDuel, Tests.

## [2026-12-31] ingest | Stone Wall is placed by hand too

The user asked for Pootunia's marker on Stone Wall. Same step, a box the size of the wall; in a duel it still turns and charges. `PlantSpot` is now `PlaceSpot`. Closes the reticle left open since Phase 5.2. Updated design/gameplay-loop, pvp-spells and systems/ChargeCast, SkillPipeline, SpellRegistry, Tests.

## [2026-12-31] ingest | The Brain fires an eye laser

The user asked for a tracking eye laser in place of the fireball volley. Built as `BossEyeLaser`: 1.2 s charge, 3 s burn, 5 damage every 0.15 s, blocked by cover. Each client draws the beam relative to the player it sees, because the server lags a runner. 249/249; seen in a live fight by one client, not by two players or on a phone. Five sounds chosen by the user, uploaded and wired. Updated systems/Boss, AudioSFX, BreakableWalls, design/AudioDirection and index.

## [2026-12-31] ingest | A bigger bot arena, and a duel that opens face to face

The user found the arena too small and felt alone on arrival. Of three greyboxes they chose Face-Off (200 x 140, 18 cabinets, nothing between the pads) and that both are held for the countdown. The bot now waits on its pad, the player is anchored and turned to face it, and at GO the bot runs for cover. Found on the way: a side step could enter another cloud; fixed. Updated design/bot-duel, pvp-spells, build-plan and systems/BotDuel, GameMode, Health, Character, BreakableWalls, Tests.

## [2026-12-31] ingest | Full health from the moment you arrive in a duel

The director reported that health carried over between duels and the user asked for a full refill. The round start already healed everyone; only the countdown showed the old number. Players are now healed on arrival as well. BotDuel suite 25/25 and one live duel entered at 10 health. Updated systems/Health.

## [2026-12-31] ingest | Performance audit, and the boss drawn outside its rig

A frame-rate audit found the boss's breathing rebuilding its whole mesh every frame, because scaling a mesh under a Humanoid invalidates the rig's batch. `BrainDress` now draws the scaled parts in a client-only `BrainShell` outside the boss, linked by the new `Shared/Vfx/BodyShell`. On one live boss: scene prepare 4.9 to 0.9 ms, render thread 10.1 to 5.7 ms (desktop; no phone yet). New client suite Boss (`brain_shell`). Full run 249/250: `bomb_seeker_reaches_player` fails because the heal on arrival (9f882e3) lands after the test's bombs. Added design/performance-plan; updated systems/Boss. Still to add once their pending edits are committed: index, build-plan and systems/Tests.

## [2026-12-31] ingest | Letter spawners off in the unused arenas

At the user's request, the 24 spawn volumes of `Default` and `IslandGreybox` were retagged `BlockSpawnVolumeDisabled` in the place file; the arenas stay for now. Letters in the game: 207 to 106. Updated design/performance-plan (with how to undo it).

## [2026-12-31] ingest | Bomb tests wait for the arrival heal

`bomb_seeker_reaches_player` failed once: the new heal on arrival landed after the test's burst. `bombFixture.begin` now waits for it; the game was not affected. Full run 250/250. Updated systems/Health.

## [2026-12-31] ingest | Checked against Roblox's performance guidance; development content out of Workspace

The user asked whether the game meets Roblox's recommendations. It does on a desktop PC; the open gaps are an untested phone, small shadows and per-frame letter scripts. design/performance-plan has the table, the order of work and proposed phone targets. First item done: showcase, preview, dummy and clips moved to `ServerStorage.DevContent` (Workspace 14,330 to 8,464 instances), and `tools/levelart` looks there too. design/boss-arena still says `Workspace.LevelArtShowcase`; it has another session's pending edits.

## [2026-12-31] ingest | The old arenas moved to ServerStorage

At the user's request, `IslandGreybox` and the old `Default` arena joined `ServerStorage.DevContent`, with their tags kept in a `StoredTags` attribute. Workspace is 8,171 instances, from 14,330 at the start of the day. Full run 250/250, `bomb_seeker_reaches_player` included. Updated design/performance-plan. The release-plan line in design/build-plan that asks for this is not ticked yet; that page has another session's pending edits.

## [2026-12-31] ingest | Letters out of view hold still

Performance plan step 3. Baking letters into the orbs was considered and measured first: drawing about 40 letters costs 0.2 to 0.3 ms, while `LetterBlockAnimator` cost about 1.0 ms moving orbs nobody could see. It now skips blocks outside the camera's view (new `Shared/Vfx/ViewCone`) and costs about 0.3 ms in a boss fight. New client test `view_cone`; full run 251/251. See [[design/performance-plan]] and [[systems/LetterBlock]].

## [2026-12-31] ingest | Ward letters circle the boss on screen

The user reported a boss that would not go below half health. The word ward was holding, but clients drew its four letters where they spawned instead of round the boss: `LetterBlockAnimator` rewrote their pivots. The pool now publishes `Block.WardPosition` and the animator follows it. New client test `ward_letter_follows`; full run 252/252. Updated [[systems/Boss]], [[systems/BlockSpawner]] and [[systems/LetterBlock]]. systems/Tests has another session's pending edits, so its total is not updated.

## [2026-12-31] ingest | Letters no longer swell and hide their glyph

The user saw letters by the cave doors enlarged with nothing on them. Any letter could do it: streaming delivered its parts one by one, and those arriving during the spawn-in were scaled up with it. Letters now stream atomically. New test `letter_streams_whole`; full run 253/253. Updated [[systems/LetterBlock]].

## [2027-01-01] ingest | The word ward tells the player what to do

At the user's request: the boss bar reads "SHIELDED! Pop the N letters" while the ward holds, and the ward letters glow gold (new `client/Vfx/WardLetterVisuals`). New client test `ward_cues`; full run 254/254. Updated [[systems/Boss]].

## [2027-01-01] ingest | The boss wakes up instead of dropping in

At the user's request: a boss round now opens on the sleeping Professor Brain, with a cutscene that tells his story and names him, players held in clear view of him, then a 3 s head start. A 4 s version plays once everyone there has seen it. The "BOSS INCOMING" countdown is gone (`BossEntranceCountdown` deleted; `boss_entrance_counts_down` became `boss_sleeps_then_wakes`, and `boss_opening_holds_players` is new). Nine opening pads were added to the place file (saved, not published). Full run 255/255. Updated [[systems/Boss]], [[systems/GameMode]], [[concepts/HudGate]], [[systems/AudioSFX]]. [[systems/Tests]] still needs its count and an entry for this run; another session has uncommitted edits there.

## [2027-01-01] ingest | Duel spells: Inferno warns, Shield pushes, the bot shields

Phase 14 stages 3, 5 and 6. A red glow at the screen edge warns of a rival's Inferno from 1.7 s into the hold, and the server refuses duel spells that were not held. Every Shield tap in a duel pushes rivals within 15 studs about 20 away. The bot taps Shield against Inferno. The duel doors list what is different. Stage 4 is cancelled: the user kept Frost Nip instant. In every mode, mana gained mid-hold now climbs from the tier already reached. Full run 260/261, the failure a mistake in a new test, since fixed. Updated design/pvp-spells and systems/ChargeCast, SkillPipeline, BotDuel, Lobby. Still to add once their pending edits are committed: design/build-plan (the Phase 14 table) and systems/Tests.

## [2027-01-01] ingest | The boss gets up like something heavy

The user found the wake-up mechanical. The sleeping pose was dropped in a single frame and the stir was a steady wobble; both are replaced by one continuous motion (`BossPoses/WakeMotion`): snort, push up, sag, crouch, leap, slam. New client test `wake_is_one_motion`. Updated [[systems/Boss]].

## [2027-01-01] ingest | Boss feedback: pacing, warnings, a death worth watching, gate letters from anywhere

The user's playtest: attacks too frequent and unannounced, the boss's death an anticlimax, a range limit on the gate puzzles. The boss rests 0.5 to 1.5 s longer and every attack has a card, a sound and a pointer. Its death is a 5.4 s cutscene that ends in a burst of letters. Key letters can be popped from any distance (place saved as version 862, not published). Full run 268/268. Updated [[systems/Boss]], [[systems/GameMode]], [[systems/BlockShoot]], [[systems/BlockSpawner]], [[reference/studio-mcp]], design/ai-playtest and boss-arena. Open: round length 300 or 330 s, sounds of their own, two clients, a phone. Still to add once their pending edits are committed: design/build-plan and [[systems/Tests]].

## [2027-01-01] ingest | Swapping two letters leaves the others where they are

At the user's request: dragging a tile onto another, or tapping both, now trades their places. `WordBuffer:reorder` used to remove and re-insert, which shifted every tile in between. Unit suite 21/21. Updated [[systems/WordBuffer]] and design/gameplay-loop.

## [2027-01-01] ingest | Pootunia finds its own place and grows from a thrown seed

The user found placing it too busy in a fight and its arrival unexplained. Releasing the charge now casts at once on a clear spot (`PlaceSpot.pick`, `placeNearStuds`), and each client draws the caster tossing a seed that the plant grows from (`client/Vfx/PootuniaSeedVfx`). New client test `pootunia_grows_from_a_seed`; `pootunia_placed` gained the picked spots. A full run was 271/271; after re-timing the throw, 271/272: `bot_casts_and_dodges_walls` failed (the bot was hit by a wall it noticed), cause not traced. Seen in the lobby only: no duel, no second client. Updated design/pvp-spells, [[systems/ChargeCast]], [[systems/SpellRegistry]] and [[systems/SpellCastService]].

## [2027-01-01] ingest | The boss leaps at players and slams

The user had never seen Ground Slam: it needs a player within 18 studs of a boss that stops at 70. Every third laser is now a leap to where a player stood, with a floor circle 2.4 s ahead, 50 damage and an exposed window after. New `BossLeap`, `LeapPath`, `LeapMotion`; the fight simulator uses the same rule (Novice about 84% wins). Updated [[systems/Boss]] and design/boss-arena.

## [2027-01-01] ingest | Tech-debt review since the audit: a ledger, no clean-up

The spring-clean session re-measured the tree ten days after batch 5: 491 type errors against 490, 51 selene warnings against 53, the same 17 test files without `--!strict`, 263 test files. Walked the 31 commits since `6859458` (boss voice, intro and death, eye laser, Pootunia, Blizzard, placing, the bigger bot arena) for rule breaks. Found: four new client scripts with no `script.Destroying` teardown, one server call to `spawnEffectAtPoint`, in-file tunables in PlaceSpot and Pootunia, the 13 `__tests.luau` still shipped in ReplicatedStorage, `DuelBot` up 38 % to 1,118 lines, `Workspace.Test Area` and a stray top-level `Decal` in the saved place. Nothing changed; everything went into the new [[design/tech-debt-ledger]] with a trigger rule. Studio was read in Edit only; another session held the playtest lock.

## [2027-01-01] ingest | Pootunia picks spots where it stays solid

At the user's request: `PlaceSpot.pick` now takes the caster's velocity and avoids spots where the plant would be drawn see-through as they run on. Six real casts in the lobby (standing, running four ways and diagonally) never faded in the 1.5 s measured. Full run 274/275: the failure was a wrong expectation in a new `pootunia_placed` case, corrected, and the Skills suite then passed. Updated design/pvp-spells and [[systems/ChargeCast]].

## [2027-01-01] ingest | Instruction files: contradictions resolved, dated history out

The user asked for a progressive-disclosure pass over CLAUDE.md. It already was one (47 lines plus eight topic docs), so the work was drift and three contradictions, each settled by the user: every subagent runs on sonnet; unit tests for pure modules go under `src/tests/Suites/Unit`, never `<Name>/__tests.luau` beside the module in ReplicatedStorage; module-private named constants are allowed beside the `*Constants.luau` rule. CLAUDE.md gained the lint and typecheck commands and a "nothing dev-only ships to clients" rule and lost the dated wally note. `project-structure.md` swapped its stale file tree for a folder-to-Studio table. `audio-sfx.md` kept procedure (92 to 57 lines); its feedback-to-metric table, traps and Roblox constraints moved to [[design/audio-sfx-synthesis]] § Working knowledge. The [[design/tech-debt-ledger]] lost R-2 (the eye-laser call goes through the allowed `SkillVisuals` wrapper) and R-5 (resolved by the constants decision).

## [2027-01-01] ingest | The boss door is the middle one

At the user's request: the Boss Fight and Bot Duel doors traded places on the lobby's east wall, so the boss door is straight ahead of the spawn (`Portal_PvE` z 28, `Portal_BotDuel` z 70). Moved in the place file and in `tools/levelart/lobby/layout.luau`. Updated [[systems/Lobby]].

## [2027-01-01] ingest | Pootunia blocks boss attacks

At the user's request, reversing "boss attacks do nothing to it": a plant now stops a boss's eye laser, aimed shots and bomb seekers and shelters whoever is behind, losing 1 of its 25 health a hit (`Plants.inTheWay`, `Plants.BOSS_HIT`, `TargetRules.plantBlocks`). Slams still ignore it, as they ignore walls. The drawn beam ends where the server's does. New tests `bomb_seeker_hits_plant` and client `laser_stops_at_a_plant`; `eye_laser_burn` and `pootunia_ends` gained a plant. Full run 277/277. The fight simulator models it: win rates unchanged. Not seen in a real boss fight. Updated design/pvp-spells, design/scramble-bomb, [[systems/SkillPipeline]] and [[systems/Boss]].

## [2027-01-01] ingest | Cover shows that it is breaking

The user did not know cover was destructible. Every hit now shakes and flashes the whole piece and throws chunks, it turns gradually red and smokes, and it throbs and shudders when about to break. A first version with crack lines was rejected by the user. Client test `cover_shows_its_damage`; seen on one client with hits fired by hand, not in a real fight. Updated [[systems/BreakableWalls]].

## [2027-01-01] ingest | Every player-facing line reviewed, 54 reworded

The user reviewed all 129 lines. Professor Brain is now a pompous teacher who cannot stop eating the lesson ([[systems/Boss]] § Dialogue, "His voice"). His health bar and label say PROFESSOR BRAIN; the bar's side texts moved right to make room. "Hub", "opponent" and "can't shoot" are gone from the screen, the bot duel's door reads "Practice Duel", and its tips are shorter. Kept by the user: ABSORB, Mend, VICTORY!, Kills and Deaths. Door, exit pad and room sign text is in the place file. Unit suite 22/22; seen on one client: door panel, boss bar, a bubble, victory card. Updated [[systems/Lobby]], [[systems/HUD]], [[systems/GameMode]], [[systems/Health]], [[systems/LineOfSight]], [[systems/ChargeCast]], [[systems/ArenaInstancer]].

## [2027-01-01] decision | Flame Cloak will replace Fireball

The user found Fireball too similar to Firebolt and proposed a spell that sets the caster on fire, speeds them up, lets them jump higher and hurts the boss as they run through it. Decided: two passes a cast, one 40-damage ram in duels. New page [[design/flame-cloak]]; pointers in design/build-plan (Phase 14 stage 8), design/pvp-spells and the index. No code changed.

## [2027-01-01] ingest | The word bomb slams like the boss does

The user found the word bomb floaty. It now flies the leap's path (fast launch, short hang, straight drop) in the same 1.5 s. The shape moved out of `LeapPath` into `shared/Core/SlamPath`, which both use. New page [[concepts/HeavyArcs]] records why even arcs float and how to tune a thrown object. Test: `word_bomb_drops_like_a_slam`.

## [2027-01-01] ingest | Flame Cloak stage 1 built, Fireball gone

Red tier 2 is now Flame Cloak: double speed, a 12-stud jump, 10% for each run through the boss (two at most), pushed out if it ends inside, one 40-damage ram in duels. New `cloak` delivery owned by `Skills/FlameCloak`. Suite 282/282 and one live boss check. The bot does not cast it, it does not wear cover, and its flames are a placeholder. Updated design/flame-cloak, build-plan, pvp-spells, gameplay-loop, systems/SpellRegistry, SkillPipeline, BotDuel, BreakableWalls, ChargeCast, Health.

## [2027-01-01] ingest | Every level closed for Flame Cloak's speed and jump

A level designer session added invisible walls and ceilings to the bot duel template, Duel1, Duel2, the lobby and the boss island, and plugged a rock well. Two things left for the user: all three boss gates can be skipped with the boost, and a dash into a wall can fling a player upward. Updated design/boss-arena, flame-cloak, bot-duel, systems/Lobby.

## [2027-01-01] ingest | Both boss cutscenes can be skipped

A Skip button (or X) in the top bar after 1 s. User decisions: the opening ends only when everyone there asks, the death ends for whoever asks and the trip home shortens once all have. New `SkipBallot`, `CutsceneSkipService`, `CutsceneSkip`, remote `SkipCutscene`; `RoundManager.endHold` and `shortenIntermission`. The boss's waking line now waits until he is up. Four tests, full run 283/283; both skips seen on one client in a real round, two clients still owed. Updated [[systems/Boss]] § Skipping a cutscene and [[systems/GameMode]].

## [2027-01-01] ingest | Localization planned, the first slice in Spanish

Phase 18 ([[design/localization]]): every player-facing line becomes translatable, proven with Spanish. The plan holds the inventory (about 170 keys, 12 in the place), the Roblox facts checked against the docs and in Studio, and the user's four decisions (Spanish; jokes written by a person; spell names and the boss's name translated; translations in the repo). Built: `Shared/Localization` (`Locale` reader, `Strings.csv` synced by Rojo as a LocalizationTable), `tools/localization/extract.py`, and the slice: "Waiting for players...", the ward line with `{1:int}`, and the 38 dialogue lines as `L(key, English)` with the four waking lines in Spanish. Seen on a client in a playtest: Spanish under the Studio-only `LocaleOverride`, English unchanged without it; a blank cell falls back to English. Not yet: the real bubble on screen in Spanish (the Boss suite did not start from the attribute mid-play), the Player Emulator locale, a phone.

## [2027-01-01] ingest | Words, not free stars, behind every boss gate

The user found the four wildcards behind a gate a cheap win and asked for the caves and secret areas to hold letters that spell a word. On `IslandReview` (place file, saved as version 926) `Zone_Overhang`, `Zone_Spit` and `Zone_Stones` (was `Zone_Stone_3`; `Zone_Stone_2` deleted) now carry `WordKit = 5` and `KitGate` for their own gate, the contract the ridge cave already used; no zone rolls the `Wildcard` table. Seen in one playtest boot: THUMB, SHARK and PIXEL rolled in one colour each, no spacing warning. Updated [[systems/BlockSpawner]] § Word kits and [[design/boss-arena]].

## [2027-01-01] ingest | Localization becomes a package, and a framework that transfers

The user asked for the language system to be usable in the next Roblox game and for the idea to carry to other engines. The reader moved into `packages/localization/roblox` (no game dependency, `Localization.new({ table, localeId, log })`), the extractor into `packages/localization/tools/extract.py` driven by `localization.json`, with `FRAMEWORK.md` (eleven rules, guards, table shape, a Roblox / Godot / Unity / Unreal mapping) and `README.md` (install in a game). `Shared/Localization/Locale` is now the 100-line adapter, English-only on the server or when the package has not synced. Rojo maps `packages/localization/roblox` to `ReplicatedStorage.Packages.Localization`; the running Rojo session did not pick the new project entry up, so the package is unverified in a playtest until `rojo serve` restarts. Updated design/localization § Design.

## [2027-01-01] ingest | Every line translatable, Spanish drafted, guards in place

Phase 18 stages 2–5 ([[design/localization]]). Four workers converted the HUD configs, round flow, lobby and menus, casting and practice: 162 keys in `Strings.csv`, each with a Spanish draft for a native reader to check; spell names and PROFESSOR BRAIN translated. Door pads carry `ModeLabel` keys and the nine bot-duel sign labels a `LocalizedText` tag (place saved as version 933). Guards: the pre-commit hook runs `extract.py --check` (raw-text lint plus CSV staleness), `Hud/localization_coverage` fails on any visible text that is neither marked never-translate nor in the table, `Unit/boss_dialogue_rules` checks every language column. Nine labels that still showed Roblox's default "Label" were found by the new test and now start empty. English full run 284/284; Spanish Hud suite 3/3; lobby and settings seen in Spanish. Not seen in Spanish: a boss fight, a practice duel, the result card, a phone. `BossWarningConfig` waits for the copy-review session. Updated [[systems/HUD]], [[systems/Boss]] § Dialogue, [[systems/Lobby]], build-plan Phase 18, `docs/agents/luau-conventions.md`.

## [2027-01-01] ingest | Players no longer trip

The user saw their character "lie flat with its animations disabled" after a boss hit or a collision with level geometry. Not a tracked bug: the Humanoid's default `FallingDown` and `Ragdoll` states, which nothing in the game turned off. The slam knockup landing on uneven ground and a dash into a wall under the unlimited-force `LinearVelocity` both tip the root past the engine's threshold. New `src/client/HumanoidStates.client.luau` disables both states on every character. Playtest A/B on one rig: an 80-degree tilt plus a sideways throw produced no state change with the fix and `FallingDown > GettingUp > Running` with the flags back on. [[systems/Character]] § No tripping.

## [2027-01-02] ingest | A dash into a wall no longer throws the player up

The dash kept pushing into the wall with unlimited force, which tipped the body over until the engine threw it out. New `Character/DashPath` turns the push along the wall. Measured 19 of 40 flung before, 0 of 40 after. Updated systems/Character, systems/Tests, design/boss-arena.

## [2027-01-02] ingest | Spanish boss round seen on desktop and a phone

Phase 18 stage 4 ([[design/localization]]): one boss round with `LocaleOverride = es-es`, joined through the boss portal from the MCP. The intro caption and Skip, the boss bar and label (PROFESOR CEREBRO), two speech bubbles (the rewritten Spanish jokes), the bomb warning, and the result card with its stats and return countdown all read in Spanish. The Device Simulator can be driven from the MCP through `StudioDeviceSimulatorService` on the Client during play; on an iPhone XR in landscape every label fit, and the only tiny text is the boss bar's 9 px labels, which are tiny in English too. The attack warnings ("EYE LASER", "Run or hide!") are still English until the copy-review session's `BossWarningConfig` lands. Left: a practice duel in Spanish, a native reader. Studio restored (no device, no override).


## [2027-01-02] ingest | Sealed boss gates hold, and the dash fix is finished

The ridges beside Stones, Spit and Overhang are 22 studs high with steps outside. The first dash fix still threw a player about once in 38 dashes at a gate: the dash and roll poses lean the chest up to 2 studs ahead, past the gap it left. The gap is now 2.25 studs. Updated systems/Character, systems/Tests, design/boss-arena, design/flame-cloak.

## [2027-01-02] ingest | UI overhaul built: Toy Box with the scoreboard accent

Phase 19 ([[design/build-plan]], style guide [[design/ui-visual-direction]]): every HUD surface now draws from `HudTheme` and `HudKit` ([[systems/HUD]]). Leave is a door icon and, with touch input, stands left of the mana circles that used to cover it. The spell circles went from 180 to 150 reference pixels so the column fits a phone. The word bomb's letter strip joined the theme and scales with the HUD; the name over the boss lost its red box. Found on the way: `UITextSizeConstraint` ignores `UIScale`, which cut the spell names on small screens ([[reference/roblox-engine]]). Suites 286/286; boss round seen on desktop and in the phone simulator. After that run only the spell names' size cap and the strip's row height were adjusted. The letter orbs get their own restyle in a separate session.

## [2027-01-02] ingest | Letter orbs restyled to match the Toy Box UI

The user picked the glow ball from three variants shown beside the old orb: an ink rim replaces the halo, the letter is Fredoka One with an ink stroke, size and hitbox unchanged. The rim is fitted to the ball's true outline each frame (`OrbBody.rimShape`, test `orb_rim_fits_ball`). One more draw call per orb, about a third fewer triangles. The gate key's near fill went from 0.45 to 0.75 so a red key no longer reads as orange. Bomb, cracked-wall and charge letters use the same face. 287/287; duel and a real phone not seen. See systems/LetterBlock § The Toy Box restyle and build-plan Phase 19 stage 6.

## [2027-01-02] ingest | Monetization principles decided

New page [[design/monetization]]: never sell power, randomness or pressure; launch with nothing for sale and rely on Creator Rewards; mastery cosmetics stay earned-only; one optional supporter pass may follow. This relaxes the "No Robux" line in design/persistence-progression and build-plan Phase 5.5, both updated. Nothing built.

## [2027-01-02] ingest | Orb rim no longer comes loose at the sides of the screen

The user saw the new ink rim sit off the ball, and the ball jitter in it, toward the edges of the view. The rim was a BillboardGui, which the engine does not draw exactly where the math puts it. It is now a thin disc part turned to the camera each frame: even at every screen position, and no measurable draw calls. Phase3 33/33, seen at the screen edges. See systems/LetterBlock § The Toy Box restyle.

## [2027-01-02] ingest | Training cones are Blender meshes, and small props may be

Phase 20 stage 1 ([[design/build-plan]]): the primitives-only rule now covers architecture, and small props may be meshes ([[design/ArtDirection]]). `tools/meshart` builds a prop in headless Blender, checks it and renders a preview; `ART.meshProp` places it. All 37 cones went from 20 parts to 2, and the lobby's stacks are whole nested cones. Lobby and island: 5,950 to 5,286 parts. Seen in the lobby in play and on the island in Edit; frame time not measured. Place version 954. Updated systems/Lobby.

## [2027-01-02] ingest | Pencil points and the rope pile are meshes

Phase 20 stage 2 ([[design/build-plan]]): the 113 pencils in the boss pits keep their shaft and collar and get a mesh point, its tip within 0.0002 studs of the old one, so the kill height holds; the lobby's rope pile is one twisted rope. Mesh dumbbells and plants were modelled, looked worse than the primitives and were dropped. `ART.meshProp` can stretch and tint; `ART.lobbyAudit` accepts registered meshes only. Updated systems/Lobby, design/boss-arena.

## [2027-01-02] ingest | The tutorial room is built

Phase 21 ([[design/tutorial]]): a new player starts in a private room, spells FIRE, absorbs it and hits a dummy; a fourth hub door replays it; an arrow then points to the Boss Fight door. `PlayerData` on a vendored ProfileStore holds the tutorial flag, the first saved data in the game (a mock in Studio). The playtest found the camera facing a side wall on arrival and a letter ring that did not draw; both fixed. 293/293; seen on desktop and a simulated iPhone. Place version 960. Updated systems/Lobby, systems/BlockSpawner, systems/Analytics, systems/ArenaInstancer, systems/GameMode, systems/Tutorial, design/persistence-progression, design/tech-debt-ledger, reference/studio-mcp.

## [2027-01-02] ingest | Professor Brain's halves and folds are meshes

Phase 20 stage 3 ([[design/build-plan]]): 6 Blender meshes (8,780 triangles) replace 162 ellipsoids; the user approved the renders. Winding folds with a bumpy outline, same size, same skeleton and hitboxes. The fold-stepping code went with the 160 parts. Fire and ice now sit on the lobes only. Seen in a bot boss round: idle, laser, frozen, burning, exposed, phase 2, death burst. Tests 292/293; the one failure is `NPC enters Combat when player is within engage range` (got Patrol), which does not involve the boss and was not rerun. Frame time not measured. The game page's images still show the old folds. Updated systems/Boss, design/game-page.

## [2027-01-02] ingest | ABSORB moved under the letters

The user's finger covered the letter row when pressing ABSORB. The bottom stack is now letters, health, ABSORB ([[systems/HUD]]), set by `LAYOUT` in `GameplayHudGui`. Seen in the hub and in a boss round on the phone simulator.

## [2027-01-02] ingest | Uploaded textures are allowed

The user dropped the "no uploaded textures" rule: a model may have one when it needs it, it looks better and it fits. Flat palette colour stays the starting point. Updated design/ArtDirection, design/build-plan, the meshart and levelart READMEs, and the lobby art audit, which now accepts a `SurfaceAppearance`. Professor Brain is the first textured model: grey shading baked into his folds and tinted in code, so new colours need no upload (systems/Boss). Seen in a bot boss round on desktop.

## [2027-01-02] ingest | The rest of the level props are meshes

Phase 20 stage 4 ([[design/build-plan]]): the user asked for a pass over every level object. 25 Blender props replace primitive ones: bell, lockers, coats, sneakers, bags, trophies, balls, cooler, pennants, gym apparatus, mats, dummy stand, door pads, floodlights, lamp shades, chairs and small desk items. What stays primitive, and why, is listed under the stage. The tutorial's crash mat is an invisible collider under the mesh. Lobby and tutorial room seen in play (all 107 lobby meshes loaded, 59 fps in the lobby on the dev PC); island and duel floors in Edit only. Test suites not run. Updated systems/Lobby, design/tutorial, the meshart README.

## [2027-01-02] ingest | Uploaded assets get readable names

The user's inventory was full of assets called "mesh", the name Roblox's importer gives every mesh in a model. The meshes from Phase 20 are renamed, and CLAUDE.md now requires a clear name on every upload. How, and the 50-character limit: reference/open-cloud.

## [2027-01-02] ingest | The lobby trophy cabinet has colour

The user asked why the cups, ball and knobs were grey: the reserved-colour rule kept gold and orange out, so everything was steel. The cabinet is now an exception ([lobby README](../tools/levelart/lobby/README.md) § Rules): gold, silver and bronze cups, a brown leather ball with dark seams, brass knobs on backplates. Six new palette roles, for this cabinet only. The arena trophy case stays silver. Edited in place in Studio with the same values as `lobby/furniture.luau`; that pass has not been rerun.

## [2027-01-02] ingest | Lobby leaderboards planned

The user chose a Japanese-school-style results banner for the lobby: fastest solo Brain defeat, different words spelled and duels won, weekly with all-time champions, a ribbon as the reward, before the public listing. New page design/leaderboards; design/build-plan gains Phase 22 and its release list changes; design/persistence-progression no longer waits for analytics. Stage 1 is built the same day: saved stats and personal bests (`PlayerData`, new `PlayerStats`), suites 295/295. The user picked the noticeboard look with medal ribbons.

## [2027-01-02] ingest | Uploaded models reviewed for textures

New page design/texture-review covers 31 meshes. Built-in Leather and Fabric fixed the crash mat, pommel horse, vaulting box top and backpack with no upload (`material` on a piece in `ART.MESHES`). Textures for the Inferno flames and the school bell exist as Blender previews only.

## [2027-01-02] ingest | Level sweep: grey and unfinished pieces

After the trophy cabinet the user asked for a sweep of all level objects, then picked what to fix. Dummies (lobby and tutorial) have a chest target, belt, straps and button eyes (`lobby/dummy.luau`). The island's gates are pale timber and its shutter pale planks (`GateDoor`, `GateShutter`), still flat where letters are drawn; the stray joint pieces and slat tabs are gone. The island's trophy case has gold, silver and bronze cups. The reception desk has forms, a clipboard and a lost-property box; notices carry grey rules; coat pegs are brass; the lobby and duel clocks have hands. Left alone: the island's pale cover. Applied in place in Studio; the passes and kits have not been rerun, so the gate and trophy case copies in the showcase are old. Seen in Edit view only, no playtest.

## [2027-01-02] ingest | Health is a heart, and low health warns

The health bar row is gone. The user chose a draining heart left of ABSORB from four mocked-up shapes and asked for a warning when health is low: the heart beats and the screen's edges pulse red at 35% and under ([[systems/HUD]] § The health heart). `AttributeBarBuilder` and its two strings are deleted. A first version of the red edges tinted the mana circles, so they moved under the HUD. Seen in a boss round on desktop and the phone simulator.

## [2027-01-02] ingest | Leaderboards: the board service

Phase 22 stage 3: `src/server/Leaderboards` ranks the saved stats in six ordered stores and sends the weekly top ten, all-time champion and each player's own line to clients. In memory in Studio; live stores unproven. Contract and stand-in rows: design/leaderboards § Stage 3 as built.

## [2027-01-02] ingest | Leaderboards: two noticeboards, and a score instead of a time

Phase 22 stages 4 and 4b: the weekly board hangs on the lobby's north wall and the all-time one on the south, drawn by `src/client/Leaderboards`; gym equipment moved clear and the ball rack is gone. Suites 301/301. The user then chose a Brain score (speed, deaths, different words) over the fastest time, and a team ranking over different words: planned as stage 4c in design/leaderboards.

## [2027-01-02] ingest | Sudden death planned for the boss fight

The user dropped the boss fight's hard time limit for meteors that fall on the players faster and faster. New page design/sudden-death (Phase 23) with a first set of rules; built after the Brain score.

## [2027-01-02] ingest | Leaderboards: the Brain score

Phase 22 stage 4c: a beaten boss gives a score (speed, deaths, different words), counted up on the victory card and ranked solo and in a team on both noticeboards; fastest time and different words are no longer ranked. Owners and what was tested: design/leaderboards § Stage 4c as built.

## [2027-01-02] ingest | Ground warnings are outlines you can see through

The user found the slam's circle read as a solid textured shape. `CosmeticRing.warning` is now the one look for ground that is about to hurt: solid edge, faint inside, a line sweeping out to the edge as the hit lands. Used by the slam, lob marker, bomb timer, seeker rings and a rival's Pootunia bomb; the slam's black shadow is deleted. Rings also rose from 0.15 to 0.3 studs, above the floor art that was cutting through them ([[systems/Boss]]). Seen in the arena; suites 303/303.

## [2027-01-02] ingest | A charge wraps the caster in its element

The user asked for a shroud that grows with the charge instead of a ball overhead, and for the spell name in colour with its element around it. `ChargeOrbVfx` became `ChargeShroudVfx` plus `Vfx/ChargeShroud/`; the two duel tips that said "orb" now say "Rival powering up?", with new Spanish drafts. Two findings: lights bright enough for the old ball bleached the pieces standing inside them, and spacing both height and angle by the golden ratio strings every piece along one ribbon. Details: [[systems/ChargeCast]] § The shroud.

## [2027-01-02] ingest | Inferno and Blizzard drawn with modelled shapes

The user found both spells underwhelming and visibly made of primitives. Flames, cloud, wind, snow and ice are now Blender meshes loaded by `Vfx/VfxMesh`; `SolidBurst` gained flame, crystal and snowflake pieces, `disorder` and `clearsCamera`. Blizzard's square chunks at the end, start and thaw are crystals. Boss bombs keep the old burst as `bomb_burst`. Skills 30/30; not seen in a real fight, on a phone or with Reduced effects. Details: [[design/spell-vfx]] § Inferno and Blizzard on modelled shapes.

## [2027-01-02] ingest | Leaderboards: ribbons and champions' cups

Phase 22 stage 5: players in a weekly top ten wear a ribbon by their name in the lobby, and plates on the trophy cabinet name the all-time champions. Nameplates gained a badge slot; the easel moved off the cabinet. Left: the live check (stage 6).

## [2027-01-02] ingest | Letter orbs stay round near the sides of the screen

The user saw orbs go slanted and long toward the screen edges: the camera's perspective, which draws a true sphere 1.7 times longer in a corner. Shell, core and rim are now flat and parallel to the screen (worst stretch 1.04), and the animator no longer spins orbs. Test `orb_round_on_screen` replaces `orb_rim_fits_ball`. Seen in the lobby; not in a boss fight, a duel or on a phone. Details: [[systems/LetterBlock]] § The Toy Box restyle.

## [2027-01-02] ingest | Lobby court lines are flat meshes

The user saw that the floor lines and circles were raised blocks. The lobby's 109 parts are now two flat meshes (white, navy; model 82081013080813), 0.02 studs over the boards, with true circles. Layout source: `tools/meshart/props/lobby_court.py`. The boss arena, duel and tutorial floors still use raised parts, waiting for the user's look at the lobby. See systems/Lobby.

## [2027-01-02] ingest | Cones and dumbbells can be kicked and blown about

The user asked for the orange cones to be real rigid bodies. 43 props in the lobby and on the boss island are now: each client simulates its own copy, so nothing in a fight can be blocked by one. Kicks come from any moving rig, blasts from the same message the spell effects are drawn from. A playtest caught fallen cones sinking into the boards, which are drawn above the solid floor. Not seen in a boss fight or with two clients. Details: [[systems/LooseProps]].

## [2027-01-02] ingest | A shield fills the heart in blue

The user asked for it. The heart's number is now health plus shield, and the shield fills the empty part above the red; at full health only the number and the blue rim show it. The low-health warning counts the shield too, so it waits until the shield is nearly gone. Seen in a boss round on desktop (25 + 30, 100 + 30, and hits draining the shield first); Unit 33/33, Hud 5/5. Not seen on a phone or in a duel. Details: [[systems/HUD]] § The health heart.

## [2027-01-02] ingest | Inferno's flames are coloured by an image

One image, yellow at the foot to red at the tip, sits on all three flame shapes, so a flame is one part where it was two or three. The impact's light went from 2.5 to 0.8 because it bleached the image to plain yellow. The school bell stays flat. Seen on the effect stage in Studio; not in a real fight or on a phone, and no suites run. Details: [[design/spell-vfx]] § Inferno and Blizzard on modelled shapes.

## [2027-01-02] ingest | Sudden death built for the boss fight

When the boss fight's clock runs out, meteors fall on the players faster and faster, nobody respawns, and the round ends when the Brain or the last player falls. Played in Studio to a win and a loss, full suites 311/311; teams were tested only with stand-ins and a real phone not at all. The victory card stays up longer, so the finished Brain score can be read. Details: [[design/sudden-death]].

## [2027-01-02] ingest | Frost Nip's hit is modelled ice

The wedges in Frost Nip's hit are now a jagged ice shard (model "Frost Nip Shard" 111330838655474, 46 triangles), in `impact_chill` and the unused `impact_freeze`. The leg frost, the frozen casing and Blizzard are unchanged. Compared side by side with the old wedges and seen on the effect stage in Studio; not in a real duel or boss fight, or on a phone. Suites 311/311. Details: [[design/spell-vfx]] § Blue.

## [2027-01-02] ingest | Inferno's flames fade instead of bulging

The user said the flames bulged like a balloon. The causes were an overshoot at birth, a pulsing width, a shiny surface and staying solid until they shrank. Flames now shoot up, thin, sway and fade see-through on a matte surface (`SolidBurst`). Skills 30/30; judged from stills in Studio, not in a real fight, on a phone or with Reduced effects. Details: [[design/spell-vfx]] § Inferno and Blizzard on modelled shapes.

## [2027-01-02] ingest | A private solo boss fight

The Boss Fight door now offers Team up or Solo. Solo opens a copy of the boss island for one player, so nobody can turn a solo score into a team score. 20 copies with live bosses held 60 fps in Studio. Word kits and fossil walls now work in any arena opened at runtime. Played once by the bot to a saved solo score; two players, a phone and a real connection are open. Details: [[design/solo-boss]].

## [2027-01-02] ingest | Letters no longer jitter in their orbs

Roblox draws a `BillboardGui` only at whole pixels, so letters jumped in front of a ball that glides. Letter and shine are now a SurfaceGui on an invisible plate; 40 fewer draw calls with 40 orbs, slightly more script. Two new engine facts in [[reference/roblox-engine]]: billboards snap to pixels, and `TextScaled` stops at size 100. Details: [[systems/LetterBlock]] § The Toy Box restyle.

## [2027-01-02] ingest | Both slam warnings say "Watch out!"

The user shortened the advice on the Ground Slam and Jump Slam cards. Everyone reads the same words; only the pointer still differs between a leap's target and bystanders. The warning cards (`BossWarningConfig`) are now free to translate. Details: [[systems/Boss]], [[design/localization]].

## [2027-01-02] ingest | The lobby's potted plants are meshes after all

The user asked for a bespoke mesh, reversing the drop in Phase 20 stage 2. Each of the three pots is now an agave of 5 meshes (1,334 triangles) in place of 64 art parts; model asset 71126951118068, source `tools/meshart/props/potted_plant.py`. Placed by hand in Studio with the same values as the build script; two of the three seen in Edit, none in a playtest. Details: [[systems/Lobby]].

## [2027-01-02] ingest | Red and blue charges wear small flat pieces

The user found the tall flames and ice blades circling a charging caster weird and distracting, but liked green's leaves. Red now has small flat flames and blue has snowflakes, both winding up the body like the leaves; green is unchanged. The ring of small pieces round the spell name is gone for all three schools, also at the user's request. Details: [[systems/ChargeCast]] § The shroud.

## [2027-01-02] ingest | Pootunia is made of modelled meshes

The stink onion and its baby onion bomb are now 9 Blender meshes (model asset 96621294734593) posed by the same rig, in place of stretched spheres: a smooth ribbed bulb, curled husks that peel off, forked roots, a five-petal petunia. Size, colours, timing and server code are unchanged; the bulb now swells as one instead of bottom first. Suites 313/313; shot, hurt, kill, wilt, bombs and the fade seen live in Studio with staged plants, a rival's only in Edit. Not seen in a real fight or on a phone; frame time not measured. Details: [[systems/SkillPipeline]] § Pootunia.

## [2027-01-02] ingest | Pootunia farts and splats

The user found Pootunia's sounds too electronic and asked for organic, "splatoon and farts". All seven were remade without the console model (lane `pootunia`), uploaded and wired; the bomb has its own splat instead of the seed-hit placeholder, and shots, hurts and splats vary more in pitch. A recorded exception to the one-palette rule. Every cue seen playing on a client with a staged plant; not yet heard by the user, and not tried in a real fight. Details: [[design/AudioDirection]] rule 3, [[design/audio-sfx-synthesis]].

## [2027-01-02] ingest | Pootunia's sprout pops in time with its picture

The sprout is now two sounds, chosen by the user by ear: a flick as the seed leaves the hand (`C.Vfx.THROW`, played by `PootuniaSeedVfx`) and a short fart-and-pop timed to the bulb breaking the surface. Changing `RISE_SEC` needs a new render. New habit in docs/agents/audio-sfx.md: animate the motion beside the takes when a sound follows a picture. Details: [[design/audio-sfx-synthesis]].

## [2027-01-03] ingest | Pootunia wilts like a dying fart

The wilt sound was rebuilt from measurements of real, openly licensed recordings (analysis only) and picked by the user by ear. Same key (`SFX.plantWilt`), new asset, volume 0.3. New rule in docs/agents/audio-sfx.md: for a sound everyone knows, measure real ones first. Details: [[design/audio-sfx-synthesis]].

## [2027-01-03] ingest | Pootunia strains, then lets go

The shot sound was redone on the measured fart model and picked by the user by ear. It now starts 0.37 s before the bomb leaves (`SHOT_SOUND_LEAD_SEC`, was 0.08), so it is heard as a warning too. Details: [[design/audio-sfx-synthesis]].

## [2027-01-03] ingest | Pootunia tries to hold it in when killed

The kill sound was redone on the measured fart model and picked by the user by ear. It now starts at the kill (`C.Vfx.SWELL`), not when the plant is let go, and bursts at 0.97 s. Changing `KILL_SWELL_SEC` or `DEFLATE_SEC` needs a new render. Details: [[design/audio-sfx-synthesis]].

## [2027-01-03] ingest | Charging a spell makes a sound

The user asked for sounds for the three charge shrouds. Each colour has a loop that swells with the charge and an accent at tiers 2 and 3: six synthesized files (lane `charge`), uploaded and wired through the new `ShroudSound`. Best guess, unheard by the user. Details: [[systems/AudioSFX]].

## [2027-01-03] ingest | Every Pootunia sound is now picked by ear

Hurt (a slap and a short fart), the bomb (goo, no fart) and the heal (one bubble) were redone and picked by the user. Same keys, new assets, volumes 0.73, 0.52 and 0.24. Details: [[design/audio-sfx-synthesis]].

## [2027-01-03] ingest | Boss teams gather at the door and nobody joins later

Two ready players start a 10 s countdown; then the team enters its own copy of the island together. Joining in progress, added time and the shared boss arena are gone; a player toughens the boss only once they act. Every door knows which one you wait at, and Cancel works anywhere. Big arenas are copied and removed a few pieces a frame (`ArenaCopy`, `FramePacer`): longest piece about 4 ms, was one 143 ms frame. Suites 318/318; Solo and a one-player countdown seen on a client, two players not. Page: [[design/team-gathering]] (Phase 25).

## [2027-01-03] ingest | The team board names who you won with

The user asked how teams are shown. Rows stay one player each, and a team row now adds "with Ben, Cho". The ids are kept in a memory store that forgets by itself, because Roblox's automatic erasure cannot find them under another player's key. Full suites 319/319, then the board suites 4/4 after the last text change; seen with stand-in rows in English and Spanish. Not seen after a real team win, or with the live store. Details: [[design/leaderboards]] § Teammates.

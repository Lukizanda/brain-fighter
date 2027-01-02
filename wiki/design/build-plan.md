---
type: design
description: Phased build plan for Brain Fighter's core gameplay systems — construction order, parallel vs sequential dependencies, parallel-session strategy
updated: 2027-01-03
---

# Build Plan

Phased construction of Brain Fighter's gameplay systems. Each phase ends with a playtestable verification milestone. Companion to [[design/gameplay-loop]] (the WHAT) — this doc is the WHEN and HOW.

Work items are tracked as Nimbalyst `task` trackers, tagged with their phase. Each system below maps to one tracker.

## Strategy

- **Pure-Luau modules with no inter-deps run in parallel sessions** (Phase 1 and parts of Phase 4).
- **Anything that wires multiple modules together runs sequentially** so the integrating session has its dependencies pinned (most of Phase 2 + Phase 3).
- **Assets that need design judgment (LetterBlock look, spell VFX, boss model) are coordinated synchronously with the user** rather than fanned out to subagents — to avoid taste drift.

The plan is a living doc — update it as systems land or discover new dependencies. Each landing system gets a wiki/systems/`<Name>`.md page and a `log.md` ingest entry. Cross-link from this plan to those pages.

## Current focus (set 2026-11-04)

### Release plan (agreed 2026-12-25)

A release-readiness review by four read-only reviewers (game director, technical,
Roblox platform and compliance, mobile and UX). Everything below was read from code
and the current Roblox docs. Nothing was played, and phone sizes are arithmetic.
This list is the gate for the outside playtest and the public listing; the
soft-launch order further down still gives the overall sequence.

**The user's decisions (2026-12-25):**

- **Audience: under-16s from the start.** A public release reaches only
  age-checked 16+ users and Trusted Friends by default. Reaching younger players
  needs an age-checked account with 2-Step Verification, the full content
  questionnaire, a 1,000 Robux fee or a subscription, and Roblox's evaluation
  (the docs say 100 plays by engaged 16+ users within 60 days; the threshold is
  unconfirmed).
- **First outside test on PC**, as soon as the safety fixes land. The phone test
  follows the compact HUD.
- **Launch devices: computer, phone and tablet.** Console and VR are off; nothing
  can be operated with a gamepad.
- **Minimal saved data before the public listing:** the tutorial-seen flag and
  three personal bests (best word, fastest Brain kill, Brain kills). This pulls
  those fields forward from Phase 5.5; the rest of 5.5 stays post-launch.
  *Changed 2027-01-02: leaderboards come before the listing too (Phase 22).*
- **Tutorial as contextual prompts**, built after the first outside playtest. *Changed
  2027-01-02: a private tutorial room, built now ([[design/tutorial]]).*
- **The boss join vote (Phase 13 stage 4) is cut.** Joining stays open, with scaling.
- **Four achievement badges** replace the five team-size ones: beat the Brain, win
  a duel (the bot counts), spell a 7-letter word, beat the Brain with four or more.
- **No feature freeze.** The director recommended stopping new phases until
  outsiders have played; the user did not take that, so Phases 12 to 15 continue.
- **Scramble-bomb switches stay as they are.** The director recommended turning
  defuse damage back on; the user did not take that. A novice's solo win is
  therefore unproven and needs a real fight or a simulator re-run.

**Before anyone else plays:**

1. Build safety.
   - ✅ 2026-12-30 (audit batch 1): `DevDebug.client.luau`, the `;` boss debug label and `TestAutoRunner` are
     gated to Studio.
   - ✅ 2026-12-30 (batch 1): `GameModeService` connects `PlayerAdded` before it spawns existing players.
   - ✅ 2026-12-30 (batch 2): a cast's target must be in the caster's arena for every target kind, and a
     self-only spell ignores a supplied target (`TargetRules`, `SpellCastValidation`).
   - ✅ 2026-12-30 (batch 1): the round loop's callbacks run in `pcall` and the loop restarts if it throws;
     the portal queue flush is per-player `pcall`. **Open:** the bot watchdog still wraps only `brain.tick`.
   - ✅ 2026-12-30 (batch 1): `TestAutoRunner` counts a test file that fails to load as a failure, and a
     skip is reported as a skip, not a pass.
   - Commit the open work from the other sessions and run the full suite.
2. Half-built states that are unsafe to leave.
   - `BlocksSight` on the 76 invisible parts on `IslandReview`.
   - Remove the old `Default` arena, `IslandGreybox` and `LevelArtShowcase` from
     the place, after a backup save.
   - Phase 14 stage 2 (built 2026-12-31 as Blizzard and Pootunia): the user's
     playtest of it, above all whether one-defeat duels stall to the clock.
   - The blocklist review. Also reject kit and bomb shuffles that contain a blocked
     word; 20 of the 225 kit and key words hold the letters of a shorter one.
   - ✅ 2026-12-30: two touch bugs closed. A second finger no longer cancels a charge
     (`SpellPressRules`, 2026-12-29) or hijacks a buffer drag (`BufferDragRules`, batch 2), and a camera
     swipe that starts on a block no longer pops it: touch pops on release under a move threshold
     (`TapRules`, batch 2). Not yet tried on a phone.
3. The user's checks.
   - One boss fight on the island and one bot duel at the current numbers.
   - The two-client checks under § Pick up here.
   - The place in Edit mode: no saved `RunTests`, remove the `CamProbeLog`
     attribute, `MaxPlayers` 20 (it reads 60).
4. Platform.
   - Account age check and 2-Step Verification, then publish.
   - Console and VR off.
   - Voice chat on or off; the questionnaire answer has to match.
   - Invite up to 10 early testers. An unlisted link may not admit under-16 friends.

**Before the public listing:**

1. Teach the loop.
   - Short failure messages (not a word, need more mana, no one in range, too far).
   - Rename "ABSORB" (the stale "MIND FULL" copy was fixed 2027-01-01; the user kept ABSORB in that line review).
   - An icon for each colour, so hue is not the only cue.
   - The tutorial room, then a pointer to the Boss Fight door (Phase 21).
   - A mode description on each portal panel, and a line for a lone duel queuer.
2. Phone layout.
   - A compact HUD: every phone lands on the 0.35 scale floor today (26 pt tiles,
     4 pt text).
   - Tap forgiveness for small blocks.
   - No overlap with Roblox's thumbstick and jump button.
   - Reduced effects on by default for touch.
   - Then a device test on a real phone.
3. A reason to return.
   - A result card with boss health left and a personal readout.
   - Play again (Phase 12 stage 5).
   - The four badges.
   - The minimal `PlayerData`, keyed by user id with the erasure template set up.
   - The lobby leaderboards (Phase 22, [[design/leaderboards]]).
4. Balance.
   - A novice can sometimes beat the boss and the bot.
   - Letter supply in a real group fight: boss health grows 75% for each joiner and
     the letters do not.
5. Polish.
   - VFX stage 2, the readability pass.
   - The listening pass on the unheard sounds.
   - Replace audio `17682723174`, which another user owns.
   - Hub spawns nearer the doors.
6. Server hygiene.
   - A `Logger` level, with info off outside Studio.
   - Rate-limit `PortalRequest` before it logs a refusal.
   - Global effect caps if the phone test needs them.
   - Fire the analytics "joined" step once `Presence` is connected.
7. Game page ([[design/game-page]]). Copy and images done 2026-12-26; the
   uploads, the questionnaire and the fee are the user's and still open.
   - ✅ Icon and thumbnails that show no character attacking another.
   - ✅ A rewritten description (952 of 1000 characters).
   - ✅ Genre decided: Puzzle > Word.
   - ✅ Four badge icons, names and descriptions (the badge code is item 3).
   - ✅ The boss in the game wears the polished Brain look of the images
     (2026-12-29, [[systems/Boss]] § The professor look). No reshoot needed.
     Check its cost in the phone test.
   - The uploads, the content questionnaire and the fee.

**After launch:** cloned human duel arenas (Phase 12 stage 3), the queue place kept
through a bot duel, gamepad support and the rest of Phase 5.5.
Possibly one optional supporter pass; the launch itself sells nothing ([[design/monetization]]).
(Music was on this list on 2026-12-25; it shipped early and has been in the game
since 2026-12-30, `e0b0e9a`, Phase 16.)

**Not checked:** dev-only content saved in the place file (Studio was in Play
mode), anything at runtime (20-player load, phone frame rate), and the exact
evaluation threshold.

### Pick up here (end of 2026-12-24)

1. **The user's two-client checks.**
   - Human duel, seven steps: each spell both ways in the open; cover blocks the
     instant ones; no targeting in the hub or between boss teammates; targeting
     returns after a respawn; then swap roles ([[design/no-wait]]).
   - Two bot duels at once: separate arenas, no cross-targeting or popping, one
     leaving closes only their own ([[design/bot-duel]]).
   - A boss team of two: ready, countdown, one cancelling, landing together, bar and
     "×2", one leaving ([[design/team-gathering]]).
2. **The user's own playtest** of the tuned bot (feel, Frost Nip freeze
   frequency, a novice's experience, loss-tip wording and its 5 s) and of the dressed arena.
3. **Open decisions:** whether a duel queue place follows a player into a bot
   duel they start ([[design/no-wait]]); the four boss-scaling defaults
   ([[design/boss-scaling]]); the blocklist review.
4. **User actions:** set Maximum Visitor Count to 20 in the Creator Dashboard
   (it showed 50); create the ~~five~~ four badges (changed 2026-12-25).
5. **Next build stages:** no-wait stage 3 (cloned human duel arenas; needs a
   `Duel` template authored from the practice arena with pads on opposite
   sides); ~~boss-scaling stage 4 (join vote; shares `LobbyService` with no-wait 3,
   so they take turns)~~ (join vote cut 2026-12-25); then boss-scaling 3, 5, 6; the second art pass once the
   layout settles.
6. **Known weaknesses:** the intermittent NPC test; `TestAutoRunner` hides a
   test file that fails to load; a novice cannot score against the bot; the
   boss-fight simulator has not been re-run with the sight rule or the damage
   base; no group fight has ever been played.

**Built late in the day:** bot-duel kill limit 1 (no live round has ended at one
defeat yet) and the word blocklist ([[systems/Dictionary]]). Final gate 197/197.
The place is saved (version 688), not published.

The soft-launch order below still stands.

**Goal: ship the Phase 5.4 soft launch.** The user picked this over more gameplay features or doing persistence first. Order:

1. **Re-baseline.** Run all 8 suites (10 as of 2026-12-30) after the six-week pause, and do the open client checks: the stage 6 two-client duel ([[design/lobby]]), the chunk 9 two-arena check, the charge-tier hold check Q4(a), and the nameplate check. *Suites done 2026-11-04: `RunTests=all` passed 43/43 with a clean boot, after the Studio MCP reconnected. The only new console noise was `ContentId rbxassetid://203785492 … Asset type does not match` ×3 on the client. That id is not in `src/` or the Edit DataModel, so something creates it at runtime. Traced 2026-11-18: it is the Rojo Studio plugin preloading its notification sound as an image, harmless and not part of the game ([[reference/rojo]] § Console noise from the Rojo plugin). The client checks are still open.*
1a. **Boss arena layout (Phase 8), before the publish.** Added 2026-11-13: the user chose to land the new arena ahead of the unlisted publish, so the friends playtest sees it. All code stages (1, 2, 5–9) are in as of 2026-11-13; what remains is the user's walk-through, the swap and the tuning playtest (stages 3–4). See [[design/boss-arena]] § Pick up here. **Corrected 2026-12-30:** the walk-through is done (`IslandReview` picked 2026-11-18) and no swap is needed: the lobby's `Portal_PvE` has targeted `IslandReview` since 2026-12-25. Left: the tuning fight (stage 4) and removing the old `Default` arena, `IslandGreybox` and `LevelArtShowcase` from the place.
1b. **AI playtest of the boss arena (Phase 9), before a human playtest.** Added 2026-11-17 at the user's request: bots and a fight simulator score the arena against a fun-metric matrix, so the human playtest starts from a polished level. The simulator and its first results are in; the four design decisions were made 2026-11-17, and the tuning fixes, spores the word ward and key letters (2026-11-18) are built, and the bot has won a real fight on the new build. Next: a person taps a key letter on a client, then the human playtest. See [[design/ai-playtest]] § Pick up here.
1c. **Bot duel (Phase 11), built; tuning open.** Added 2026-12-24: the user chose to build a practice duel against a bot ahead of the unlisted publish. Stages 1–7 and arena cloning (I0–I4) were built the same day. The place is saved (version 654, not published). Open: the two-client check, the user's playtest of the tuned bot, and the boss-fight simulator re-run with the new sight rule before it ships. See [[design/bot-duel]] § Pick up here.
1d. **No waiting (Phase 12).** Added 2026-12-24: the user set the criterion "people should be able to start playing the game without waiting". Stages 1 (human duels fightable) and 2 (dead time) are built; no two-client play yet. See [[design/no-wait]].
1e. **Boss scaling, join vote and rewards (Phase 13).** Added 2026-12-24. Stages 1 (damage base) and 2 (growth on join) are built; the vote was next until it was cut on 2026-12-25 (§ Release plan). See [[design/boss-scaling]].
1f. **Duel spells (Phase 14).** Added 2026-12-25: the user decided how spells differ in duels. Stages 0 (chill and melt) and 1 (duel damage, one defeat wins) are built; the re-run of the scripted duels with working cover (2026-12-25) misses the length and win-rate targets. **2026-12-30: stage 2 replaced by two new spells**; the user chose **Blizzard to replace Stasis** (built 2026-12-31) and **Pootunia, an onion-shaped turret plant that lobs bombs, to replace Sanctuary**, healing its caster and teammates nearby, destroyed through a new **tap to target** (both built 2026-12-31; 239/239, not played by a person), see [[design/pvp-spells]] § Ideas. Order: stage 2, stage 3, stage 4, then re-measure with mana recorded, then attack rate before damage, then the bot's search time; a person plays to judge cover. See [[design/pvp-spells]] § Measuring.
1g. **Spell VFX overhaul (Phase 15).** Added 2026-12-25: the user asked for better spell visuals. Stages 0 and 1 and a first pass of all three schools are built, seen on the capture stage only; next are a real-cast check, the user's review, cast moments and the duel looks. Inferno and Blizzard were rebuilt on modelled shapes 2027-01-02. See [[design/spell-vfx]].
2. **Unlisted publish, early.** This is the only way to check analytics delivery to the dashboard. It also gives the friends playtest a build, and that playtest feeds the tuning pass.
3. **Tutorial (5.3), on a minimal `PlayerData`.** The user chose to pull the ProfileStore-backed `PlayerData` module forward from 5.5, with a schema holding only the tutorial-seen flag. 5.5 then extends that module instead of starting from nothing. The tutorial needs a design pass first: [[systems/Tutorial]] still assumes a raw DataStore flag.
4. **Audio (5.2): decision deferred.** The stand-in SFX stay for the unlisted friends test. Buying a pack versus using free sources is decided before the public listing, because the milestone requires no placeholder audio.
5. **Tuning pass, thumbnails from a client shot, then the public listing.**

## Phase 1 — Foundations (parallel)

Pure Luau modules. Zero Roblox-instance dependencies. All five built in parallel sessions.

| Module | API surface | Notes |
|---|---|---|
| **Dictionary** | `isWord(s)`, `getStats()` | Hashtable lookup. 26 per-letter sub-modules from SCOWL 60 (~79.5k words); background-preloaded at game start. |
| **EnergyEconomy** | `letterValue(c)`, `lengthMultiplier(len)`, `computeWordEnergy(word)`, `splitByColor(tiles)` | Scrabble values × length tiers. Sanity-checked against the worked examples in `gameplay-loop.md`. |
| **SpellRegistry** | `getSpell(color, tier)`, `listAffordableSpells(color, energy)` | Config for 9 spells (R/G/B × T1–T3) — cost, targetingMode, `skill:SkillSpec`. Red's T4 Volley shipped here and was **parked 2026-09-23**; see [[systems/SpellRegistry]] § "T4 is parked". |
| **WordBuffer** | `new(cap)`, `:append(letter,color)`, `:remove(idx)`, `:reorder(from,to)`, `:clear()`, `:asWord()`, `:colorBag()`, `:isFull()`, `.changed` | 12-slot state + changed signal. |
| **EnergyReservoirs** | `new()`, `:add(color,n)`, `:get(color)`, `:canAfford(color,n)`, `:drain(color,n)`, `.changed(color)` | 3-color state with per-color signal. Cap 60 per color. |

**Milestone:** each module passes its own smoke-test asserts (e.g. `Dictionary.isWord("FIRE")` → true, `EnergyEconomy.computeWordEnergy("FLAME")` → 15). Each ships with a `wiki/systems/<Name>.md` page.

## Phase 2 — Action systems

Each depends on one or more Phase 1 modules. Some parallel-safe; sequencing noted.

| Module | Depends on | Parallel-safe? |
|---|---|---|
| **MemorizeAction** | Dictionary + EnergyEconomy + WordBuffer + EnergyReservoirs | Yes (with SpellExecutor, MindFullManager) |
| **SpellExecutor** | SpellRegistry | Yes (with MemorizeAction, MindFullManager) |
| **MindFullManager** | WordBuffer | Yes (with MemorizeAction, SpellExecutor) |
| **BlockSpawner** | Dictionary + LetterBlock template | Sequential — needs Phase 3 LetterBlock first |
| **CastAction** | EnergyReservoirs + SpellRegistry + SpellExecutor | Sequential — needs SpellExecutor first |

**Parallel strategy:** spawn MemorizeAction + SpellExecutor + MindFullManager once Phase 1 lands. BlockSpawner and CastAction wait for Phase 3 / Phase 2 prerequisites.

## Phase 3 — World instances + level integration

Mix of code + Roblox assets. Asset-heavy items need user coordination.

| Module | Notes |
|---|---|
| **LetterBlock** template | Roblox model — Part + letter glyph + color tint. Needs design coordination on look. |
| **BlockShoot** | Input handler — click on a LetterBlock → consume → append to WordBuffer. |
| **BossAdapter** | Reuses existing NPC system (Patroller archetype). Takes damage from SpellExecutor. |

## Phase 4 — HUD (parallel)

Five HUD pieces. Each builds against an already-shipped state module and runs in its own session.

| Piece | Depends on |
|---|---|
| **HUD: BufferDisplay** | WordBuffer |
| **HUD: ReservoirBars** | EnergyReservoirs |
| **HUD: MemorizeButton** | WordBuffer + MemorizeAction |
| **HUD: SpellMenu** | EnergyReservoirs + SpellRegistry + CastAction |
| **HUD: MindFullIndicator** | MindFullManager |

**Parallel strategy:** spawn five sessions once their backing modules are stable. Each session lands a builder under `src/shared/Hud/`.

## Phase 4.5 — Bug Fix Sprint

Play-test all current features end-to-end. Fix bugs as found, one session per bug.
Phase complete when the current feature set (Phase 1–4) feels stable during play.

No predetermined list — issues are raised by the user after playtesting.

## Phase 4.6 — LetterBlaster Tool

Replace the bare `BlockShootBoot` click handler with a dedicated weapon Tool.

| Item | Detail |
|---|---|
| **Tool placement** | `StarterPack` via MCP — auto-equips on spawn |
| **Input** | `Tool.Activated` replaces raw `UserInputService.InputBegan` |
| **Reticle** | Reuse `ReticleBuilder.build()` in a full-screen ScreenGui |
| **Rate of fire** | 0.25s cooldown (`os.clock` gate on `Tool.Activated`) |
| **Sounds** | `FireSound` on shot, `HitSound` + hitmarker on confirmed consume |
| **Model** | Handle MeshPart in `StarterPack.LetterBlaster` (placeholder neon cyan) |
| **Server** | `BlockShootService.server.luau` unchanged |

**New files:**
- `src/shared/LetterBlaster/init.luau` — controller (mount/fire/reticle/sound)
- `src/shared/LetterBlaster/LetterBlasterConfig.luau` — tuning constants
- `src/client/LetterBlasterBoot.client.luau` — mounts controller on CharacterAdded

**Deleted:** `src/client/BlockShootBoot.client.luau`

## Phase 4.7 — Letter Slot Reorder ✓ COMPLETE

Add drag-to-reorder and tap-to-swap interactions to the BufferDisplay letter tiles. The backend `WordBuffer:reorder(fromIdx, toIdx)` already exists and is unit-tested — this phase is purely UI input wiring.

| Item | Detail |
|---|---|
| **Drag-to-reorder** | `DragDetector` (or `InputBegan`/`InputChanged`/`InputEnded`) on each tile cell; ghost tile follows pointer; drop calls `session.wordBuffer:reorder(fromIdx, toIdx)` |
| **Tap-to-swap** | Tap selects a source tile (highlight); second tap on a different tile swaps the two indices; tapping the same tile or an empty tile cancels selection |
| **Visual feedback** | Selected tile gets a highlight border; drag ghost is a semi-transparent copy of the tile; both modes snap-animate on drop via `TweenService` |
| **Input routing** | Works on both mouse and touch; `UserInputService.TouchEnabled` decides gesture threshold |
| **Scope** | Changes confined to `BufferDisplayBuilder.luau` (adds input handlers to each tile frame) and its boot wiring in `GameplayHudGui.client.luau` |

**Backend:** `src/shared/WordBuffer/init.luau` `:reorder(from, to)` — already implemented, no changes needed.

**Files to modify:**
- `src/shared/Hud/BufferDisplayBuilder.luau` — main input handler work
- `src/client/UI/GameplayHudGui.client.luau` (or equivalent boot script) — wire `session.wordBuffer` into tile event callbacks

## Phase 4.8 — UI Architecture Review ✓ COMPLETE

Before Phase 5 polish work, conduct a structured review of the client UI system for modularity, single-ownership, and software design quality. Scope: `src/client/UI/`, `src/shared/Hud/` (`src/client/PlayerHud/` removed since the original audit).

**Status (2026-06-05):** Re-audited from current source; GO for Phase 5 confirmed. The recommended cleanup (R-1 SettingsMenuBuilder decouple / NIM-19, R-2 dead ReservoirBars delete, R-3 BufferDisplay constants → Config, R-4 DashButton region geometry → HudConstants) landed and was verified by playtest. No High findings remain open; R-5..R-9 (2 Medium / 3 Low) deferred into Phase 5. Full findings + resolutions: [[design/ui-architecture-review]].

| Question | What to check |
|---|---|
| **Single ownership** | Any two scripts writing to the same Frame, LayoutOrder, or property? |
| **Coordinator clarity** | Is `GameplayHudGui` the only BottomCenter coordinator, or do other scripts still self-register? |
| **Builder/Config/Layout compliance** | Every HUD element built via a Builder? Config values all in `*Config.luau`? No magic numbers inline? |
| **Lifecycle completeness** | Every controller/builder that holds connections have a `:destroy()` path? |
| **Dead code** | Any scaffold files or `[unused]` entries still in `shared/Hud/` that should be deleted? |
| **Coupling** | Do Builders depend on LocalScript globals (`_G`, `Players.LocalPlayer`)? Should be pure-module. |

**Deliverable:** A short findings doc or tracker entries for any issues found, with a go/no-go on Phase 5 polish starting before the fixes land.

## Phase 5 — Polish

Split into three sub-phases (2026-07-15), sequenced so correctness debt lands before content built on top of it. Source of the item list: [[design/system-audit-2026-06]] (re-verified against `src/` on 2026-07-15 — Skills leak, stub-spell mana drain, and placeholder sounds all confirmed still live).

### Phase 5.1 — Correctness sprint ✅ (2026-07-27)

The audit's Tier 1 items that survived the template cut. Small scope, gates 5.2. **Complete — all four items landed and playtest-verified (Skills suite 4/4).**

| Item | Detail | Outcome |
|---|---|---|
| **Skills Humanoid state leak [H]** | `SkillEffects._freezeState` + `SkillInterrupt._active`/`_silenced` were cleaned only by timer/finish paths. | ✅ One-shot `Died` + `HealthChanged<=0` + `Destroying` cleanup purges both registries (HealthChanged backs up Died — the Dead state never fires on partial rigs; place runs deferred signals). Also fixes orphaned FreezeVfx shards. |
| **Stub spells drain mana** | `shield`/`wall`/`buff` handlers no-op'd but returned `ok=true`, so CastAction never refunded. | ✅ Stubs return `ok=false, reason="unimplemented"`; the `world_spawn` delivery stub too (Stone Wall's actual no-op path — its `onImpact` is empty). Sanctuary's stub `shield` entry removed until 5.2 (real heal + refund would have been a free full heal). Refund verified end-to-end. |
| **Split-brain damage path [M]** | Spells write `Humanoid.Health` directly; boss attacks use `applyDamage.process`. | ✅ Decision (user, 2026-07-27): documented as out of scope for spells — `applyDamage` is server-only while spells cast client-side; unify when 5.4 hardening moves casting server-side. See [[systems/SkillPipeline]] § Damage paths. |
| **SkillInterrupt tests** | The Skills layer had zero `__tests`. | ✅ `src/shared/Skills/__tests.luau` (7 scenarios incl. death/despawn purge races) + `Tests/Suites/Skills/` autorunner suite wrapping it with SpellExecutor, CastAction, and an end-to-end refund check. Also modernized 2 stale SpellExecutor tests (Frost Nip 3s, Fireball-as-projectile). |

**Milestone:** ✅ freeze/death races show no leaked registry entries; casting a stub spell refunds its mana; Skills suite 4/4 in playtest.

### Phase 5.2 — Content completion

Make the full spell roster and AV feedback real.

| Item | Detail | Status |
|---|---|---|
| **Implement shield / wall / buff** | Replace the 5.1 `ok=false` stubs with real effects (design pass with user on behavior first). | ✅ 2026-08-03 — see below |
| **Real SFX assets** | Replace `rbxassetid://0` placeholders (SpellMenuGui, GameplayHudGui, VfxConfig fizzle sites); work the [[systems/AudioSFX]] gap priority list. | open — no `rbxassetid://0` remains in `VfxConfig.SFX` (2026-08-03/04 swapped in reused interim assets: 12 entries, 6 distinct ids), but none is purpose-made |
| **VFX gaps** | Green cast effects + PERF guardrails from [[systems/VisualEffects]]. | Green cast effects exist (`cast_green_t1..t3`, 2026-08-03). The PERF cap/evict/throttle guardrails are still not implemented (only `allowLights`, `reducedVfxEmitScale` and `maxBlockPops` are read), so this stays open |

#### shield / wall / buff — design pass + implementation (2026-08-03)

Design decisions taken with the user, then implemented and playtest-verified. Full engineering detail in [[systems/SkillPipeline]] § Defensive layer.

The three stubs resolved into two real effects and one deletion — `wall` had no consumer at all (Stone Wall is a `world_spawn` *delivery* with empty `onImpact`; the effect handler was a decoy), while `buff` had no consumer either until Stasis's damage amp became its first.

| Decision | Choice | Rationale |
|---|---|---|
| **Shield mechanic** | Flat absorb pool, 40 HP, **no expiry** | Reuses the `_shield` attribute that Health's `DamageModifierRegistry` already drains inside `applyDamage` — the path boss attacks take. 40 ≈ two boss hits. Indefinite by user call; add a duration if playtest says it overstays. |
| **Self-target identification** | `selfTarget` flag on `SpellRegistry.Spec` + `needsEnemyTarget(spec)` | The cast UI inferred it from colour ("green means self"), so blue Shield demanded an enemy in range and passed *that enemy* as the target — a naive shield would have shielded the boss. |
| **Shield authority** | Extend the existing relay to self-casts | A client-set attribute never replicates upward, so an unrelayed shield protects nothing. Overlaps cleanly with 5.4 rather than fighting it. |
| **buff / wall fate** | Delete `wall`; make `buff` real via Stasis | Stasis declared `damageAmpMultiplier = 2.0` that the freeze handler silently ignored — a live roster lie. It's now a composed `{ freeze, buff }`. |
| **Stone Wall** | Solid blocker, blocks everything incl. the caster, 6 s | A wall you can walk through but the boss can't reads as broken; boxing yourself in is what makes placement a decision. |
| **Sanctuary** | Restored to full heal + shield | Stripped in 5.1 only because the failing stub refunded mana while the heal still landed. |

**Verified in playtest**: Skills suite 11/11, SpellExecutor 11/11, CastAction + refund suite pass; Shield pool absorbs 25 with zero HP loss then bleeds 10 through on the second hit; Stone Wall spawns collidable and flush with the floor.

**Carried forward, not done here:**
- **No placement reticle.** `world_spawn` honours an explicit `Vector3`, but no cast UI supplies one — Stone Wall drops 12 studs ahead of the caster's facing. Reticle UX belongs to 5.3 ([[design/gameplay-loop]] § Targeting).
- **No shield HUD.** The pool is invisible to the player. `BuffTray` exists and boots as an empty tray "awaiting adapter wiring" — that's its adapter. (The empty tray was removed 2026-12-30; a shield readout now exists on the health bar, [[systems/SkillPipeline]] § Shield.)

### Phase 5.3 — Polish & tutorial

| Item | Detail |
|---|---|
| **Tuning passes** | Energy curve, spawn density, tier thresholds. |
| **UI review leftovers** | R-5..R-9 from [[design/ui-architecture-review]] (2 Medium / 3 Low). R-5 and R-9 are closed in `src/` (see the status check on that page); R-7 looks closed, R-6 not re-checked. |
| **Tier 3 debt (opportunistic)** | ~~Color type dedup ×4~~ (closed 2026-09-20 — one palette table in `Colors`, see below), Skills/Vfx magic-number extraction — as polish touches each area. |
| **Settings surface** | ✅ **2026-09-20** (BRA.21, user call: build all three). SFX volume, Reduced effects, letter palette with an Okabe–Ito high-contrast option. [[systems/Settings]]. Persistence waits for 5.5. |
| **Tutorial** | Guided first-play sequence per [[systems/Tutorial]] (shoot → buffer → memorize → cast → boss hit). The "seen it" flag lives in a minimal `PlayerData` pulled forward from 5.5 (decided 2026-11-04). |

## Phase 5.4 — Release gate: public soft launch

Release target decided 2026-07-27: **public soft launch** (unlisted first, then listed). The bar is everything in 5.1–5.3 that players touch, plus two items previously outside the plan. Explicitly *not* required: UI review leftovers R-5..R-9 and Tier 3 debt — those stay opportunistic.

| Item | Detail |
|---|---|
| **Server trust hardening** | ✅ **Mostly done 2026-08-03.** `ConsumeBlock` validates payload / in-workspace / tag / range / rate; `SpellCastServer` validates spell / caster / target / range / rate. Covered by the `Hardening` suite (3/3) and a live playtest. See [[systems/BlockShoot]] § Trust model and [[systems/SpellCastService]] § Trust model. **Corrected 2026-12-30:** server-side affordability is delivered. The server `EnergyLedger` prices every cast and `EconomyConstants.ENFORCE = true` since 2026-09-08 (`37a170b`). The rest of this cell is the state of 2026-08-03: ⚠️ **Server-side affordability NOT delivered** — energy state lives only in `client/PlayerSession`, so the server has nothing to price a cast against. The cast rate limit is a flood guard standing in for it, not a price check. **Decided 2026-08-03: close it with an energy-ceiling ledger** (not a server-authoritative economy). Design + rationale in [[systems/SpellCastService]] § Blocked; scoped as its own item below. |
| ~~Energy-ceiling ledger~~ → **Validated memorize** | Added 2026-08-03 as the energy-ceiling ledger; **redesigned 2026-08-10** after the bound was worked against the real constants and found to saturate at `CAP_PER_COLOR` within ~8 s of shooting — it would have passed nearly every cast an actively-shooting client made, catching cast-spam bots the rate limiter already handles while missing the cheat that matters (shoot normally, never memorize, cast freely). Replaced by **validated memorize**: the server tracks the letters each player has consumed, a new remote carries the word on memorize, and the server validates it against [[systems/Dictionary]] and credits exact `EnergyEconomy.splitByColor` energy; `spec.cost` debited per accepted cast. Ships in **shadow mode** first (log the verdict, reject nothing) and flips to enforce once the friends playtest shows zero false positives. Own session: needs its own suite plus a playtest. Full design + rejected alternative in [[systems/SpellCastService]] § Validated memorize. **Done 2026-09-08** (`37a170b`): the ledger enforces, no longer shadow mode (noted 2026-12-30). |
| **Game page assets** | Icon, thumbnails, description, badge icons. **Made 2026-12-26**: files and copy sheet in `marketing/game-page/`, record and upload checklist in [[design/game-page]]. Nothing uploaded yet. The boss in the game wears the images' polished Brain look since 2026-12-29. |
| **Analytics** | ✅ **2026-09-22.** Added 2026-07-27 (from the persistence discussion): `AnalyticsService` onboarding funnel (join → first shoot → first memorize → first cast → first boss damage → boss kill) + custom loop-health events. Pulled into the gate because the soft launch exists to observe retention — unobservable without it. See [[design/persistence-progression]]. Built as [[systems/Analytics]]: domains fire their own events on the accept branch, one listening reporter, budgeted sink; suite 2/2 and the engine acknowledged every call in a playtest. **Dashboard delivery from a published server is the one thing left to eyeball after the unlisted publish.** |
| **Rollout** | Unlisted link → friends checkpoint → public listing. The friends checkpoint after 5.1 feeds tuning and the shield/wall/buff design pass before they're built. |

**Sequencing:** 5.1 → friends-playtest checkpoint → 5.2 + hardening (parallel) → tutorial + tuning (5.3) → store assets → listing.

**Milestone:** a cold player (no instructions) completes shoot → memorize → cast → boss damage inside their first session, with no placeholder audio and no client-trusted remotes.

> The "no client-trusted remotes" half of this milestone is **not** met yet, and won't be by hardening alone: a client can still cast a spell it never earned the energy for. Whether that blocks the soft launch is a judgement call, but it should be a conscious decision rather than an assumption. See [[systems/SpellCastService]] § Validated memorize.
>
> **Corrected 2026-12-30:** that half is met for energy. `EconomyConstants.ENFORCE = true` since 2026-09-08 (`37a170b`), so the server refuses a cast the ledger cannot pay for. The two paragraphs around this note are kept as the record of the decision.
>
> **The judgement changed on 2026-08-10.** This was previously written off as "a self-cheat in a PvE game, not a way to grief other players". Phase 5.7 plans for PvP, and against other players a client casting spells it never spelled for is griefing, not self-cheating — and in a word game it makes the premise itself optional. That moves the item from *defensible to defer* toward *should ship*.

## Phase 5.5 — Persistence & progression (post-launch)

First phase after the soft launch. Decisions and rationale live in [[design/persistence-progression]] (2026-07-27): **mastery-first** progression — no session-to-session content gating; retention via personal bests and stats.

| Item | Detail |
|---|---|
| **PlayerData module** | ProfileStore (session locking) wrapped in a single server-side `PlayerData` module — the only file allowed to touch DataStores ([[concepts/SingleOwnership]]). Schema versioning + reconcile-with-defaults from day one. **The skeleton moves to 5.3 (2026-11-04):** it ships with the tutorial, holding only the tutorial-seen flag, and 5.5 extends its schema. |
| **Settings persistence** | Input prefs, UI options. |
| **Word stats & personal bests** | Total words, highest-value word, longest word, best boss clear time, boss kills, total sessions — all from existing MemorizeAction/CastAction/Boss events. |
| **Cosmetics schema reservation** | `owned`/`equipped` slots in the profile template; **no cosmetic content in 5.5**. Mastery cosmetics are earned only, never sold; a separate supporter pass may come after launch ([[design/monetization]]). |
| **PB surface in HUD** | Minimal personal-bests display (end-of-run summary vs. menu page — design pass at kickoff). |

**Explicitly out of 5.5:** leaderboards (now Phase 22, before the listing, 2027-01-02), streaks/run history, spell/tier meta unlocks (rejected), cosmetics content.

**Milestone:** rejoin after a session and see settings + personal bests intact; a second-device login is safely locked out mid-session (ProfileStore session lock verified).

## Phase 5.6 — Client/server boundary (post-launch refactor)

Added 2026-08-04 after four consecutive VFX/SFX bugs traced to one root cause. Full audit, architecture and stage-by-stage plan in [[design/client-server-boundary]].

**The finding:** the caster's client runs the entire spell simulation (`CastAction` → `SpellExecutor` → `SkillDelivery`), and then the server runs it again from `SpellCastService`. Both VMs spawn projectiles, run hit detection, apply damage and write status. It is implicit client-side prediction with authoritative re-simulation that was never designed as one — no prediction layer, no reconciliation, no marker saying which run is which. The audit confirmed the duplication is confined to the Skills chain; `BlockShoot`, `LetterBlaster` and `BlockSpawner` all came back clean.

**The recommendation:** an explicit **authority / prediction / presentation** split, with server-only delivery as the destination and an explicit `mode: "authoritative" | "predicted"` field as the scaffold that gets there safely.

**Hitscan (noted 2026-08-04):** the original rationale leaned on "Brain Fighter has no hitscan, so prediction buys ~nothing". Hitscan spells are now expected later, which changes the cost of Stage 4 for those skills but **not** the architecture — it promotes Stage 6 from optional to required and makes it the prerequisite for shipping any zero-travel skill. Contract for a future `hitscan` delivery kind is in [[design/client-server-boundary]] § Zero-travel skills. The general rule: the shorter a skill's time-to-effect, the more of its feel depends on predicted presentation.

| Stage | Item | Ship window |
|---|---|---|
| 1 | ✅ **Done 2026-08-04.** `mode` field on `DeliveryCtx`, set once at each entry point. No behaviour change — nothing reads it yet and every `IsServer()` guard is untouched. `SpellExecutor.cast` takes it as a required 4th arg (no default: a default would let a new call site silently pick a side). `CastAction` → `"predicted"`, `SpellCastService` + `BossStates` → `"authoritative"`. Verified: Skills suite 4/4, SpellExecutor 11/11, clean boot. | Pre-launch safe (can fold into 5.3) |
| 2 | ✅ **Done 2026-08-04.** Delete `casterUserIdFrom`; `DeliveryCtx.predictedBy` set from fact at the entry point (`SpellCastService` knows which player fired the relay). `SpellExecutor.cast`'s 4th arg became a `RunContext` table. Two plan corrections recorded in the design page: `SkillVisuals` keeps `drawnLocallyBy` and its `IsServer()` branch until Stage 4 (its presentation-layer callers have no run context), and the `ProjectileVfxEvent` payload key `casterUserId` was renamed `predictedBy`. Verified by suites + a live client-side wire check. Two-client visual confirmation still outstanding. | Pre-launch safe |
| 3 | ✅ **Done 2026-08-04.** Damage/heal/freeze/knockup/shield/buff stop running twice. Gate sits in `SkillDelivery.applyImpactEffects`, not inside `SkillEffects` — the layer doing the writes shouldn't decide whether a write is allowed; its caller holds the run context. Verified by a direct A/B on one VM with mode as the only variable (predicted: nothing written; authoritative: health/WalkSpeed/`_frozen`/`_shield` all set). `CastAction/__tests` damage+heal assertions inverted to "predicted must not touch Health". | Post-launch |
| 4 | ✅ **Done 2026-08-04.** All four handlers now gate on `ctx.mode`; `SkillDelivery` calls `RunService:IsServer()` nowhere. Client-side Part + parallel hit detection deleted. **Trap handled:** with prediction drawing nothing, `predictedBy` had to stop excluding the caster or they'd see no shot at all — all `drawnLocallyBy` args and the payload's `predictedBy` removed. Verified client-side: predicted run spawns 0 parts; casting client now receives its own shot's payload. **Correction:** does NOT delete `SkillVisuals`' `IsServer()` branch (legitimate server-describes / client-draws split) and causes **no** cast-feel regression — see Stage 6. | Post-launch |
| 5 | ✅ **Done 2026-08-04 — moved ahead of Stage 3.** `SkillEffects.canApply` + `SkillDelivery.canDeliver` + `SpellExecutor.canCast` are pure predicates; `CastAction` checks before draining. Suite `cast_refund_on_failure` → `cast_rejected_before_drain`, asserting zero `EnergyReservoirs.changed` fires. **Ordering correction:** 5 had to precede 3 — Stage 3 makes predicted effects return `ok = true`, which is what the refund path read, so doing 3 first would have eaten mana on unresolvable casts. | Pre-launch safe |
| 6 | ✅ **Done 2026-08-04 — smaller than planned; the prediction layer already existed unnamed.** `VfxController` ← `CastAction.spellResolved` draws the caster's cast burst locally in 0.39 ms and survived Stage 4 untouched. Landed: the contract documented on the signal and the controller (may draw/sound/own-HUD; must not write another entity's state, resolve a victim, or show a hit marker), plus new suite `predicted_run_writes_nothing` — 4 spells cast twice, asserting predicted writes nothing AND authoritative writes everything, so the negative half can't pass vacuously. A predicted-endpoint argument was deliberately **not** added: no skill consumes one yet, and the hitscan contract is pinned in the design doc. | Post-launch |

**Not in scope:** the client-trusted affordability hole. That is a separate problem with a separate decided answer (the energy-ceiling ledger, Phase 5.4) and the two are compatible — the ledger prices casts at the remote boundary, which none of this changes.

**Survives untouched:** attribute-driven status visuals (`_shield`, `_frozen`), `VfxBroadcast`, the server-side refusals in `spawnEffect` / `FreezeVfx.start`, and server-owned gameplay objects like the Stone Wall slab.

**Milestone:** a two-client playtest shows exactly one projectile and one impact burst per cast on both screens, with no `RunService:IsServer()` guard remaining in `SkillVisuals`.

## Phase 5.7 — Tap-to-pop (retire the Spelling Staff) ✅ **Complete 2026-08-10**

Added 2026-08-10. Full plan in [[design/tap-to-pop]]. All six stages shipped the
same day: `be2b1a2`, `14881d9`, `3204b0d`, `08a2e5a`, `e5f72cc` + `1080233` +
`2139661`, `d4bcfc3` + `4cc0ab6`.

**The finding:** the Spelling Staff is a wrapper around "click the thing you want". There is no aiming skill, no reticle (by design), no ammo, no alternate fire, and nothing else in the game is shot. What it costs is a boot chain no other input has — `StarterPack` → `Backpack` → `Tool.Equipped` → `LetterBlaster:mount()` — which with `SHOW_BACKPACK = false` means core input in a shipped build depends on the *dev-only* `DevAutoEquipTool` firing. Plus a two-VM muzzle position, a Studio-managed `Muzzle` attachment outside the Rojo tree, and a fizzle `SoundId` duplicated into `.model.json`.

**The change:** click/tap a block directly and it pops. Input and presentation layers only — `ConsumeBlock`'s payload, `BlockShootValidation`'s three checks and the rate limiter's tuning source are all unchanged. ClickDetector was rejected: the word buffer is client-side, so a server-side `MouseClick` would destroy blocks the client had already refused to buffer.

| Stage | Item |
|---|---|
| 1 | Input moves off `Tool.Activated` to `UserInputService.InputBegan` (MouseButton1 + Touch) in `src/client/BlockTapController.client.luau`; tunables to `shared/BlockShoot/BlockTapConfig`. **`gameProcessedEvent` guard is the whole risk** — the mouse is free during play and the HUD is click-driven, so without it every spell button press also pops the block behind it. |
| 2 | Delete `StarterPack/Spelling Staff/`, `shared/LetterBlaster/`, `BlockShoot.muzzlePosition`/`resolveHandle`, `BlockShootService.broadcastShot`. Keep `laserBeamEffect` — NPC `Actions.luau` still uses it. |
| 3 | ✅ **Done 2026-08-10 — all three layers.** `block_pop_{red,green,blue,wild}` + `resolveBlockPopId`, new `VfxBroadcast.collect` kind, shared `collectStream` module drawn by both the popper (prediction) and every other client (broadcast). Flight is deliberately **longer** than the tap cooldown — overlapping streams read as "that player is banking fast", which is the tell; the concurrent cap (`PERF.maxBlockPops`, which already existed) bounds cost instead. Verified against a **moving** collector: endpoint-to-HRP gap 0.00 studs over 25 frames while the character travelled 19.2 studs. Motes landed after stage 4: 8 per stream on one shared Heartbeat driver, quadratic Bézier with the endpoint re-read per frame, thinned 8 → 3 under load and distance-culled, with the local player's own stream exempt. Measured 8 peak / 24 frames / 34 distinct sizes / 0.27-stud closest approach / 0 leaked. **Receive path since verified** — testable single-client precisely because the popper's stream is *not* drawn locally, so anything on a client came over the wire: a server-side `VfxBroadcast.collect` produced 1 anchor + 8 motes, and an absent `collectorUserId` produced nothing, no error, no orphaned anchor. Only "a stream aimed at *another* player" still wants a second client, and `resolveCollector` has no local-player branch. |
| 4 | ✅ **Done 2026-08-10.** Rejection reply on `ConsumeBlock` carrying a **client-minted request id, not the block** — echoing the block fails precisely in the case that matters, because losing a race means the winner already destroyed it and a destroyed Instance reference is the nil-arrival trap. Rollback via new `WordBuffer:removeLastMatching` (6 unit cases). Cosmetics split rather than both gated: the burst stays predicted (true either way — the block popped), the **stream** is drawn only from the server's confirmed branch, since attribution is a hit-marker-class claim the prediction layer may not assert. Verified live: `[N,Y,W,T]`, reject the older W → `[N,Y,T]`. |
| 5 | ✅ **Done 2026-08-10, and diverged from the plan twice.** *Reach*: raised 200 → 1400 chasing a "range is too short" report, then reverted to 200 once the real cause surfaced — `BlockTapController` paired `input.Position` with `ViewportPointToRay`, two coordinate spaces one GUI inset apart, tilting every ray 7.7° and capping effective reach at ~30 studs no matter what the constant said. An *angular* error grows with distance and is indistinguishable from a range cap by feel; the tell was that a 7× raise changed nothing. Fixed to `ScreenPointToRay`, verified against the engine's `Mouse.Hit` at 0.00 studs and by sweep (buggy pairing hit 0/40 on-screen blocks, fixed 18/40, rest genuinely occluded). No `TAP_REACH_STUDS` — reach stayed the single `MAX_RAYCAST_DISTANCE` everything already derives from, so `blockshoot_range_and_rate` needed no retune. *Glow*: shipped as **one** hover outline with three states, not a glow per in-range block — Roblox renders a bounded number of `Highlight` instances (~31) against 40 blocks, and the question is only ever about the block under the cursor. First build tinted the outline with the block's own colour and was invisible against it; every property assertion passed and only a screenshot caught it. |
| 6 | ✅ **Done 2026-08-10.** `LetterBlaster` → REMOVED record; `BlockShoot`/`LetterBlock`/`AudioSFX`/Tutorial updated. Plus one the plan missed: [[design/client-server-boundary]] carried a `LetterBlaster` row citing two deleted files. Plans, dated audits and changelog entries describing what was true when written were left as history. |

**Attribution is a PvP requirement, not juice.** The beam was the only thing linking a taker to a block for other players. The collect stream replaces it and reads better: the beam said where a shot came from, the stream says who got it and which colour they banked — deliberately leaking that read, because "red has been flowing into him for ten seconds" is a tactical tell worth having. Destination is a `collectorUserId` re-resolved per frame, not a baked Vector3: the collector is running during the stream's flight. Layered ribbon → motes → arrival flash so a busy fight degrades to ribbon-only rather than losing the cue exactly when it matters most.

**Deferred, not dropped:** a cosmetic hand-held prop. Hands are empty after this; a non-functional staff can come back as a separate silhouette/polish item with no input logic attached.

**Milestone:** two clients, empty hands, no hotbar. Pointing at a block says whether a tap will land — and greys out past reach — blocks pop on **both screens**, and a colour-matched stream funnels onto whoever took it while they run. Both tap the same block on the same frame → exactly one letter, exactly one stream. Server logs do not verify stage 3; a second client does, and it has to be a moving one. *All of this is verified except the two-client line itself; see the stage 3 row for what a single client was able to establish.*

## Phase 5.8 — Hold-to-charge tier selection ✅ **Complete 2026-08-12**

Added and shipped 2026-08-12. Full system page: [[systems/ChargeCast]].

**The finding:** the game has four spell tiers per colour and **no way for the player to choose one**. A tap fired whatever was currently affordable, so "save big, fire small" — the decision [[design/gameplay-loop]] § "Spell economy" is built around — was unreachable in-game. The design doc's answer was a drag-from-reservoir tier menu; it was never built, and by the time it came up for building the objection was that it costs a *mode*. A menu that opens over the arena hides the arena, in a game whose other two verbs are single taps.

**The change:** press a colour panel and the charge climbs through the tiers you can afford; release to fire what you reached. Mana *flows* at `SpellRegistry.MANA_FLOW_PER_SEC`, so `chargeTimeFor(tier) = (cost − T1 cost) / flow` and there is no second tuning table — T4 costs 8× a Firebolt and therefore takes 8× as long to pour in.

| Chunk | Item |
|---|---|
| 1 | ✅ **Charge state machine.** `SpellRegistry.chargeTimeFor` / `tierCount` / exported `TIER_COSTS`; `CastAction.resolveSpecAtCharge` (pure, clamps at the affordability ceiling, nil below T1); `SpellMenuBuilder` swaps `MouseButton1Click` for the `BufferDisplayBuilder` press/release idiom plus a Heartbeat live only while held. `castRequested` **changed signature** to `(color, tier)`. |
| 2 | ✅ **Reservoir panel rework.** Tier notches at `TIER_COSTS[t] / FILL_MAX` (count from `tierCount`, so green gets three not four), desaturate-below-T1 off the **existing** `wasAffordable` edge flag, persistent numeral replacing the transient tap popup, charge reserve band + counting-down numeral, active-notch highlight, ceiling pulse, and `playFiredFlash` — written since Phase 4 and never called — finally wired. |
| 3 | ✅ **Charge orb over the character, for all players.** New `StatusVisuals/ChargeOrbVfx` + `client/Vfx/ChargeOrbController` + `_chargeColor`/`_chargeTier` attributes + `ChargeState` remote + `server/SpellCast/ChargeStateService`. The existing VFX lane could not do this: `spawnEffect` returns nothing and bakes its duration at author time, so there is no handle to grow or stop. Attribute-driven like `_shield`, which is what makes "everyone sees it" nearly free. |
| 4 | ✅ **Mana motes flowing into the orb.** `charge_motes_{red,green,blue}` + `resolveChargeMotesId`; convergence math lifted from `collectStream`, ring source, orb destination. The project's **only sustained emitter** — budgeted explicitly (6 halos / 48 mote Parts) rather than leaning on `PERF.maxEmitters`. |
| 5 | ✅ **Trust, tests, wiki.** No new trust hole — the client already picked the tier and the server already prices it. What the server *cannot* verify is hold duration, now recorded in [[systems/SpellCastService]] § "Not checked: hold duration" rather than left implied. Six new `CastAction/__tests` scenarios (15 total). |

**Reserve, spend on release** was the decision that kept the blast radius small. Nothing is drained while the charge is held; `castSpecific` drains exactly one tier cost on release. So cancelling is free, there is no refund path to get wrong, and [[systems/EnergyReservoirs]] needed **zero changes** — its `:drain` is all-or-nothing by contract, and a reservation model would have meant inventing a second, partial one.

**Milestone:** a quick tap is a Firebolt and a held press is a Volley, the panel shows which notch you are at and what it will cost, and a second player can see the orb over your head grow and pop. Verified live in Studio: 15/15 tests, tier clamping at the ceiling on a thin reservoir, a cancelled charge leaving the reservoir untouched, the grey→saturated flip landing exactly on the T2 notch, an orb rendered **from the Client datamodel** on a rig the local player does not own, and zero orphans after 20 charge cycles. *Owed:* the feel check — whether a 1.75 s T4 hold reads as commitment or as lag. `MANA_FLOW_PER_SEC` is expected to move.

> **Since shipped:** the panels in chunk 2 are no longer vertical bars. They are circles that fill from the centre, with the tier notches as concentric rings; the spell name moved off the panel and onto a label over the charge orb. And the feel check owed above has had its first pass — `MANA_FLOW_PER_SEC` went **20 → 5**, so a T4 is a 7 s hold rather than 1.75 s. See the follow-up entries in the changelog below, [[systems/ChargeCast]] § The charge model and § The name label.

## Phase 6 — Lobby & mode selection

Added 2026-08-20. Full plan in [[design/lobby]]. Prompted by the decision to add a PvP mode.

**The finding:** a welcome lobby reads like UI work and isn't. Mode choice is a **session-container** problem — `GameModeService` + `RoundManager` are a server-wide singleton (one round, one mode, everybody in it), `Modes/init.luau` registers only `NoOp` since `6610291`, and `BlockSpawner` pools every tagged `BlockSpawnVolume` globally. There is no way to express "these three are fighting the boss and those two are duelling". The menu is the cheap part.

**The decision:** a **hub place with in-place arena zones** — one `.rbxl`, lobby zone plus arena zones in the same server. Multi-place + `TeleportService` was rejected on a hard dependency, not on taste: cross-place identity needs [[design/persistence-progression]], which is Phase 5.5 and unbuilt, so a teleported player arrives with nothing — and it splits a pre-launch population across places, making a 1v1 queue unfillable. A whole-server mode vote (no hub, lobby as `RoundManager.Waiting`) was rejected for making PvE hostage to PvP: a solo player in an empty server could never start anything. Outgrowing the hub later changes *where a session lives*, not *what a session is*.

**Shape:** PvE is **co-op** — one boss arena, `minPlayers = 1`, everyone queued at round start goes in together, so a lone player never waits. PvP is **1v1 duels on a pool of authored pads** (2 for v1; the pad count *is* the concurrency limit). Selection is **diegetic portals with live queue counts**, not a menu screen — same argument that reshaped [[systems/ChargeCast]]: a menu costs a mode in a game whose verbs are all single taps.

| Stage | Item | Gate |
|---|---|---|
| 1 | ✅ **Done 2026-08-20 (`b38a99c`).** `RoundManager.new(deps)` with `arenaId` + roster + `:disable()`/`:destroy()`; `GameModeService` owns `sessions[arenaId]` + `playerSessions[player]`. Per-roster `FireClient` landed with it. `task.cancel` **removed** rather than kept — the old `stop()` never cleared `roundThread` on natural exit, so a second `stop()` would have thrown; a `_generation` counter covers the overlap case. Verified by a client-side listener + a two-session disjoint-roster cross-talk test. | — |
| 2 | ✅ **Done 2026-08-20 (per [[design/lobby]] stage table).** **Arena binding.** `ArenaId` on `BlockSpawnVolume` + per-arena block pools; `LobbySpawn` / `PvEArenaSpawn` / `PvPArenaSpawn` tags. `SpawnManager.filterSpawnsForPlayer` already resolves by tag, so this is data. | — |
| 3 | ✅ **Done 2026-08-20 (per [[design/lobby]] stage table).** **Broadcast audience** *(added 2026-08-20)*. Nine HUD sites: `ScoreTracker`'s `ScoreUpdate` ×1 + `KillFeed` ×2, `BossService`'s `BossPhaseChanged` ×3 + `BossHealthChanged` ×3. Copy stage 1's roster pattern. VFX lane (8 sites) out of scope — see [[design/lobby]] § Broadcast audience. | Before stage 6 |
| 4 | ✅ **Done 2026-09-07 (4a/4b/4c, per [[design/lobby]] § Stage 4 detail).** **Hub greybox + player state.** Lobby zone, two portals, practice blocks, `InLobby/Queued/InArena` and the HUD suppression table. Still `NoOp` behind the portals. | — |
| 5 | ✅ **Done 2026-09-19.** `Modes/PvEBoss.luau` runs the shipped `Default` arena — co-op, 5 s countdown, 300 s clock as the fail state, ends on a new server-side `BossDefeated(arenaId)` Bindable or an emptied roster, roster transferred home after the intermission through a `RoundManager.onIntermissionEnd` hook owned by `SessionRegistry`. Mode callbacks now carry the arena id. Verified by suite (7/7) and one playtest of the full loop; details in [[design/lobby]] § Stage 5 detail. | — |
| 6 | ✅ **Done 2026-09-19.** `Modes/PvPDuel.luau` on two scene-authored duel pads (`ArenaSlot` tag + `ArenaId`/`Mode` attributes → sessions at boot). Exactly two — `minPlayers`/`maxPlayers` on the mode config, and a capped round fills before it starts — `allowsPvP = true`, kill limit and clock as Workspace tunables (`DuelKillLimit`, `DuelTimeLimitMin`), leaving or disconnecting mid-round is a forfeit. The portal queue became real (pool portals via `TargetMode`, intake only when a pad can start, 1 s flush; the PvE PostRound refusal now queues). Round outcome ids ride `RoundEnded` and the PostRound payload so the card reads `BOSS DEFEATED` / `OPPONENT LEFT` / `DUEL OVER` instead of `No winner`; `RoundTimerGui` ported to Builder+Config; every round starts at full health. Suite 10/10, one client-verified playtest; the 1v1 itself is a user-driven two-client check ([[design/lobby]] § Stage 6 detail). | — |
| 7 | ✅ **Done 2026-09-20.** [[systems/Lobby]] written (portals, queue, validation, counts, PortalGui, hub geometry); the [[systems/GameMode]] rewrite and the session lifecycle tests (`sessions_isolate_scores`, `transfer_moves_roster_and_attributes`, `registry_views_agree`) had already landed with refactor chunk 8. **Phase 6 closed.** | — |

**The lobby does not unblock PvP, and shipping it must not be mistaken for shipping PvP.** Three live blockers, recorded in full in [[design/lobby]] § What this does *not* unblock:

- ~~**`PLAYER_VS_PLAYER_ENABLED` does not gate the damage path players actually use.**~~ Closed 2026-09-08 by refactor chunk 4: every spell goes through `applyDamage.process`, and the gate is `allowsPvP` on the mode config, resolved through the victim's session ([[design/lobby]] § PvP gate).
- ~~**Client-trusted affordability** (5.4 validated memorize).~~ Closed 2026-09-08 by refactor chunk 6: the server `EnergyLedger` prices every cast and `EconomyConstants.ENFORCE = true` (checked in `src/server/Economy/EconomyConstants.luau`).
- ~~**`ROUND_TIMER_ENABLED` / `ROUND_COUNTDOWN_ENABLED` are both `false`.**~~ Both flags were deleted in refactor chunk 8; the timer and countdown are `timeLimit` / `countdownSec` on each mode config (`PvPDuel` sets a clock via `DUEL_TIME_LIMIT_MIN = 3`).

Hence the gate column: stages 1–5 are safe against the current trust model (PvE co-op cheating is self-cheating); stage 6 lands after Phase 5.4.

**Interface change:** `GameModeDefinition` is kill-centric (`onPlayerKill`, `scoreLimit`, `checkWinCondition` over kills/deaths/assists). That fits a duel nearly unchanged and a boss fight badly — add an objective-shaped win condition rather than modelling "the boss died" as a player kill.

**Milestone:** two clients join, land in the lobby with no combat HUD, pop a practice block, and walk to different portals. One fights the boss solo while the other waits at a full duel pad **and can see why**. Both return to the lobby when their round ends, and the server never had more than one session per slot.

**Open:** mid-round leave/forfeit rules, duel disconnect handling, spectating. The progression board is deferred to Phase 5.5 — leave wall space.

## Phase 7 — Structural refactor (from the 2026-09 audit)

Added 2026-09-08 from [[design/system-audit-2026-09]]. Full tickable plan with owns / must-not-touch / done condition / risk / playtest / dependencies per chunk in [[design/refactor-plan-2026-09]] — sessions claim a chunk there, tick its items and record the commit. **Done 2026-09-15** — all twelve chunks landed between 2026-09-08 and 2026-09-15; the plan page's per-chunk notes and § Divergence log hold what differed.

**Why a phase and not a backlog:** two of the chunks are hard prerequisites for Phase 6 — a spell kill never fires `PlayerEliminated` (chunk 4), so stage 6 duels cannot credit a win, and `ScoreTracker`/spawn threat/boss targeting are still server-wide (chunks 8–9), so stage 5 cannot run a round in one arena without zeroing the other's. The rest is sequenced in front of them so the risky work lands on a harness that can catch a regression.

| Chunk | Item | Risk | Playtest | Depends on | Phase 6 gate |
|---|---|---|---|---|---|
| 0 | Lights off — dead scripts/utilities/HUD builders, unread `GameConfig` keys, `DEV_COUNT_POP_VFX` off, stale comments | L | boot smoke | — | — |
| 1 | Test harness — wire the 7 unwired `__tests`, delete the 3 dead Multiplayer suites, normalise return shapes, rewrite [[systems/Tests]] | L | one `all` run | 0 | — |
| 2 | Constants — one `Core/Colors`, Skills defaults into `SkillConstants`, one `RESPAWN_TIME`, one auto-target range | L | boot smoke | 1 | — |
| 3 | HUD ownership — DeathScreenGui stops writing the gated property (HudGate reveal), TopRight stacking, `_G` removal, Builder→Config extraction | M | yes | 0 | — |
| 4 | **One damage path** — `applyDamage` becomes the only `Health` writer; cause id; PvP gate per session | H | yes | 1, 2 | **stage 6** |
| 5 | One respawn owner — GameModeService only; `CharacterAutoLoads` off; stale `pendingRespawns` fixed | M | yes | 4 | — |
| 6 | Economy — ledger resets on round start; tile cap; measured `ENFORCE` flip | M | yes | 1 | stage 6 (soft) |
| 7 | One VFX lane — delete client-originated `BroadcastSpellVfx`; authoritative run broadcasts cast+impact; `SpellCastController` out of the HUD | H | two clients | 4 | — |
| 8 | **Sessions own scores** — `SessionRegistry` module, per-session `ScoreTracker`, roster-scoped spawns, team plumbing out, round/PvP flags → mode config | H | two sessions | 5, 6 | **stage 5** |
| 9 | **Arena-aware world** — `ArenaId` on blocks + `ConsumeBlock` check; one `Hittables` helper; boss/NPC per session | H | two arenas | 8 | **stage 5** |
| 10 | Presentation dedupe — attribute watcher, mote path, telegraph, controllers gain `disable/destroy` | M | yes | 7 | — |
| 11 | Boss ownership — `baseWalkSpeed`, `AlignOrientation` facing, AI primitives to `server/AI`, laser/melee leftovers | M | yes | 9 | — |
| 12 | HUD ports — six hand-built ScreenGuis to Builder+Config; settings menu decision | L–M | yes | 3 | — |

**Milestone:** `grep -rn "\.Health\s*=" src` hits `applyDamage` only; two sessions with disjoint rosters run rounds without touching each other's scores, spawns or targets; every `__tests.luau` is reachable from the autorunner; the boundary page lists no client-trusted gameplay remote.

**Decisions:** Q1–Q11 answered 2026-09-08 (recommended option on every one); recorded in [[design/refactor-plan-2026-09]] § Decisions. No chunk is blocked on input. All chunks done as of 2026-09-15; remaining loose ends live on the plan page (chunk 9's two-arena client check, tracker BRA.21 settings surface; `RoundTimerGui` was ported in Phase 6 stage 6). Phase 6 stages 5 and 6 shipped 2026-09-19.

## Phase 8 — Boss arena layout

Added 2026-11-13 at the user's request. Full design, measured arena, layout table and the tag/attribute contract in [[design/boss-arena]]; top-down sketch beside it. The shipped arena is a bare disc where a 200-stud reach makes position meaningless, so the layout adds a permanent rim, three value rings, cover the boss destroys when it misses, regenerating gates in front of wildcard balconies and two vaults opened by baiting the boss.

| Stage | Item | Parallel? | Status |
|---|---|---|---|
| 1 | `BreakableWalls` system (server health/regen/reset, client visuals, `WorldImpact` / `AoeImpact` events out of `SkillDelivery`, suite) | with 2 | **built 2026-11-13**, suite 7/7 — [[systems/BreakableWalls]] |
| 2 | `BlockSpawner` letter zones (`LetterTable` / `ColorOnly` / `BlockQuota` per volume, suite) | with 1 | **built 2026-11-13** — [[systems/BlockSpawner]] § Letter zones |
| 3 | Studio greybox of the layout | no, with the user | **staged 2026-11-13** as `Workspace.Arena.IslandGreybox` beside the old arena under `ArenaId = IslandStaging`; the swap waits on the user's walk-through. In the place file only |
| 4 | Playtest and tune | no, with the user | waits on 3 |
| 7 | Word kits: a `BlockSpawner` volume holding one ready-made word in one colour, re-rolled when its gate re-seals; the cave's reward (added 2026-11-13) | no | **built 2026-11-13**, 10 tests — [[systems/BlockSpawner]] § Word kits; cave tagged on the staged island |
| 8 | Fossil letters: a breakable rock hides a letter, shown when it cracks and freed for about 20 s when it breaks (added 2026-11-13 from the mechanics ideation) | no, after 7 | **built 2026-11-13**, 7 tests — [[systems/BlockSpawner]] § Fossil letters; island rocks tagged |
| 9 | Hungry brain: the boss eats the nearest letter on a timer and heals a little (added 2026-11-13 from the mechanics ideation) | no, after 8 | **built 2026-11-13**, 9 tests — [[systems/Boss]] § Hunger |
| 6 | Arrival beat: timed boss entrance from the first arrival, brief arrival protection (added 2026-11-13 after the user's first walk-through) | no | **built 2026-11-13**, 6 tests — [[systems/Boss]] § Entrance, [[systems/Health]] § Protection |
| 5 | Arena entry teleporter (one-way pad from the ready room to the island; the bridge is removed, so leaving means dying or quitting) | with 1 | **built 2026-11-13**, 3 tests — [[systems/ArenaEntry]] |
| 10 | Level art: replace the greybox look with art from native Roblox primitives (added 2026-11-18). 10a a reviewed asset kit in a showcase; 10b `BreakableWallVisuals` follows `Deco_` / `Seam_` children; 10c the swap onto the chosen island; 10d lighting | 10a with three artist agents | **10a built 2026-11-18**: 36 assets and a vignette in `Workspace.LevelArtShowcase`, [[design/boss-arena]] § Level art. **10b and 10c done 2026-11-18** on `IslandReview`: the wall visuals follow the art children and four dress passes put the kit on the island; the senior designer agreed after two fixes; waiting on the user's review — § The island dressed. **10d (lighting) built 2026-11-18**: an arena-only `BossDusk` preset applied by the client (`ArenaLighting`), six local lights as a dress pass, designer agreed with two conditions, both fixed — § Lighting; waiting on the user's review |
| 11 | Boss movement: a client puppet animates the Brain's body on Motor6Ds from intent attributes the server publishes; a rebuilt rig (lobes over a neon core), one tell per attack, vulnerability windows (added 2026-11-18). 11a puppet + rig; 11b attack tells; 11c vulnerability (x1.5, simulator first); 11d ceremony | 11a then 11b; 11c can run beside 11b | **11a built 2026-11-18** (body + client puppet, Arena 48/48, seen in a playtest without the AI); attack tells, vulnerability windows and ceremony code (11b–11d) committed with 045a575 — [[design/boss-movement]] |
| 12 | Scramble bomb: replaces the spore lob. One bomb with a scrambled 3- or 4-letter word; tapping the tiles in a spelling order defuses it and sends it back at the boss, a wrong tap costs fuse, a bomb left alone bursts (added 2026-11-21). 12a greybox bomb and tap path; 12b word credit; 12c landing guards; 12d phone-readable look; 12e bot and recorder; 12f retire spores | 12a, 12c, 12f one after another; 12b, 12d, 12e beside each other after 12a | **12a to 12e built and committed 2026-11-25** after three redesigns with the user: the puzzle rests on a timer and unsolved letters hatch into fireballs. Arena 69/69; the user has played and tuned it; two trial switches off (solving distance, boss damage); 12f (retire spores) not started — [[design/scramble-bomb]] § As committed |

**Sequenced before the unlisted publish** (user, 2026-11-13); see § Current focus step 1a. "Quit" from the arena is the `LobbyReturnPad` in the ready room, not an in-fight button.

## Phase 9 — AI playtest of the boss arena

Plan, metric matrix, personas, results and stages: [[design/ai-playtest]]. Tier 1 (a fight simulator in `src/playtest/Sim/`, run from Edit mode) and Tier 2 (a real in-Studio bot and a server recorder) are both built; Tier 2 has run one fight. Runs alongside Phase 8 stage 4, whose tuning it feeds.

## Phase 10 — Synthesized audio FX (in progress)

Plan, audit, constraints and the history of each round: [[design/audio-sfx-synthesis]]. The sound theme every cue follows: [[design/AudioDirection]]. It replaces the buy-or-free-sources question in § Current focus item 4: sounds are synthesized offline through a model of the 16-bit console sound chip (`tools/sfx/`) and uploaded to Roblox. **State 2026-11-25:** the pipeline is built (render, lint, audition page, measurement screening, packaging); eight sounds are chosen and packaged for a hand upload (Fireball explosion, Frost Nip cast, Burning loop, four collect cracks, collect stream). Nothing is uploaded or wired into the game yet. **2026-11-28:** the user moved the upload after tier A. Three audio-lane sessions (fire, nature, boss) produced every live stand-in; with the earlier eight, 49 sounds are reviewed and packaged in `build/sfx/upload/`, about half of them not yet heard by the user. The user uploaded all 49 the same day and they are wired in ([[systems/AudioSFX]]): one `VfxConfig.SFX` entry per file, own entries for borrowed events, a looping path, the slam warning, a preloader. Checked that each loads and plays on a client. Next: the user's listening playtest (about half are unheard), re-renders and a volume pass from it, then tier B. First note from it, same day: red, blue and green spells cannot be told apart by ear. A colour lab with four ways of adding a per-colour signature is rendered and waits for the user's pick ([[design/audio-sfx-synthesis]] § Colour lab). **2026-12-17:** the user picked green's bell-and-shimmer take and approved the director's picks for the rest; nine casts and three hits that carry their colour are uploaded and in the game. Next: the listening playtest and tweaks from it.

## Phase 11 — Bot duel (decided 2026-12-24; stages 1–7 and I4 built)

Plan, findings, architecture, stages and the open decisions: [[design/bot-duel]]. A new `PvPBotDuel` mode lets one player duel a server-owned bot on a dedicated pad, so versus mode can be tried without a second human. The roster stays human-only and the bot is a scored opponent; it pops, memorizes and casts through the real pipeline by way of one small seam per system; one bot of moderate difficulty reuses a Phase 9 persona. Eight stages, the first two code-only and independent of each other. **Decided by the user 2026-12-24:** start now, a dedicated arena planned by a senior level designer, one moderate bot (training before real duels, and internal balance testing), its own portal, kills kept off leaderstats; later the same day, cover blocks instant spells for everyone (a new stage, 1b) and arenas are cloned on demand so nobody waits, planned as five more stages on [[design/arena-instancing]] (about 4 days).

**Status 2026-12-24:** stages 1, 1b, 2–7 and I0–I4 built; each duel runs in a cloned arena, checked with one client on localhost. The place is saved as version 654 (not published). The two-client check and stage 8 (tuning) are open. A level-art pass after tuning has been raised by the user and not approved. The sight rule (1b) changes every mode.

## Phase 12 — No waiting (decided 2026-12-24; stages 1 and 2 built)

The user's criterion: "people should be able to start playing the game without waiting". Audit, plan and decisions: [[design/no-wait]]. A follow-on to Phase 11.

| Stage | Work | Status |
|---|---|---|
| 1 | Human duels fightable: auto-target picks the opponent (read from code, not played) | Built; two-client check open |
| 2 | Dead time: no empty-room intermission, intermission 10 s → 5 s, boss bar for late joiners | Built |
| 3 | A cloned arena per human pair, from a copy of the practice arena with pads on opposite sides | Not started; after 1 |
| 4 | Keep the duel queue place through a bot duel the player chose, then a 3 s "Opponent found" notice (interpretation awaiting the user) | Not started; after 3 |
| 5 | Play again on the result card | Not started; after 2 and 4 |
| 6 | Stream wait on every long move | Not started; after 3 |
| 7 | Hub: spawns nearer the portals, more letters, a second dummy (Studio) | Not started |

Not in the stages: the user is to set the server size to 20 in the Creator Dashboard.

## Phase 13 — Boss scaling, join vote and rewards (decided 2026-12-24; stages 1 and 2 built)

> **Changed 2026-12-25 (§ Release plan):** the join vote (stage 4) is cut, and four achievement badges replace the five team-size ones. Noted here 2026-12-30.

Boss health and time grow as players join, a vote admits late joiners once the boss is below 90%, and bigger winning teams earn badges. Plan, rules and decisions: [[design/boss-scaling]]. Starting values are from arithmetic; no group fight has been played or simulated.

| Stage | Work | Status |
|---|---|---|
| 0 | Commit the no-wait work; re-run the solo simulator baseline | Open |
| 1 | Boss damage measured against a fixed base of 1,500 | Built |
| 2 | Health (never falls) and time scale with fighters | Built; two-client check open |
| 3 | Refill, attack rate, ward letters, target rotation | After 2 |
| 4 | ~~Join vote; a refusal lasts the round~~ | Superseded 2026-12-25: cut; joining stays open |
| 5 | Team-size card and titles | After 2 |
| 6 | Four achievement badges, was five team-size ones (the user creates them; not created yet) | After 5; see § Release plan |
| 7 | Two-player simulator, group recorder | Later |

## Phase 14 — Duel spells (decided 2026-12-25; built except tuning, 2027-01-01)

One spell set, with higher damage and a few variants when the enemy is a duelist. The boss fight does not change. Rule, numbers, decisions and tests: [[design/pvp-spells]]. All numbers are from arithmetic.

| Stage | Work | Status |
|---|---|---|
| 0 | Chill and melt (Frost Nip slows duelists, red melts ice) | Built (`5d2e43e`) |
| 1 | Duel switch, duel damage, one defeat wins, bot handicap 1.5 | Built 2026-12-25; no person has played it |
| 1b | Blue swap: Shield is the 5-mana tap (25 for 4 s, taps add up), Frost Nip the 10-mana hold, in duels and the boss fight; duel shots spend their damage on a shield | Built 2026-12-26; no person has played it |
| 1c | Charging Wall: in a duel Stone Wall aims itself, stands 2 s, then slams at the rival for 25; the bot casts and dodges it | Built 2026-12-26; no person has played it |
| 2 | Blizzard replaces Stasis, Pootunia replaces Sanctuary, tap to target | Built 2026-12-31; no person has played it |
| 3 | On-screen warning for Inferno; server checks the hold | Built 2027-01-01; no person has played it |
| 4 | Frost Nip as a dodgeable shot | Cancelled by the user 2027-01-01: it stays instant |
| 5 | Shield's shockwave (15 studs since the blue swap) | Built 2027-01-01; no person has played it |
| 6 | Bot raises Shield, loss tips, portal panel text | Built 2027-01-01; no person has played it |
| 7 | Tuning, then the two-client duel | Next |
| 8 | Flame Cloak replaces Fireball, in duels and the boss fight ([[design/flame-cloak]]) | Stage 1 and the duel ram built 2027-01-01; cover, Pootunia, the bot, look and sound, and the simulator are left. Finish before tuning (stage 7), which it changes |

## Phase 15 — Spell VFX overhaul (decided 2026-12-25; stages 0 and 1 built)

Spells get solid low-poly shapes that read in the bright gym, one material per school. Audit, direction, target per spell, sound needs and team: [[design/spell-vfx]].

| Stage | Work | Status |
|---|---|---|
| 0 | Capture stage (`VfxStage`) | Built 2026-12-25 |
| 1 | Solid pieces in the effect engine; one effects file per school | Built 2026-12-25, on probe effects only |
| 2 | Readability pass on existing effects | First pass built 2026-12-25; stage captures only |
| 3 | Blue, with the ice shot and shockwave looks for Phase 14 | Hits, ice, shield, and the ice shot and shockwave looks built; Phase 14 wires the two looks |
| 4 | Green | Mend and Sanctuary built; Stone Wall dust open |
| 5 | Cast moments | Not started |
| 6 | Red polish | Fire grade and Firebolt hit built |

Five new sounds (melt, ice flight, shockwave, Stasis hit, ice shatter) were built and uploaded by the audio session on 2026-12-25 and wired the same day; unheard.

## Phase 16 — Background music (decided 2026-12-29; in the game since 2026-12-30, accepted for now 2026-12-31)

One looping track each for the lobby, the boss fight and versus, synthesized with the effects' chip model. Songs, tools and limits: [[design/music]]. In the game: [[systems/Music]].

| Stage | Work | Status |
|---|---|---|
| 1 | Sequencer, checks, listening page, six sketches | Built 2026-12-29 |
| 2 | The user picks a sketch per mode | Done 2026-12-29 |
| 3 | Full-length tracks, approved by ear | Done 2026-12-30; eight unchosen songs kept in reserve |
| 4 | Test upload, then the three tracks (ask before each) | Done 2026-12-30 |
| 5 | `MusicController`, Music slider, playtest | Built and measured 2026-12-30; accepted for now by the user 2026-12-31 |

## Phase 17 — Tech-debt audit batches (decided 2026-12-30; batches 1–5 built, 229/229; the big splits wait for a dedicated session)

Five batches from [[design/system-audit-2026-12]], each one session ending in a commit with the suites green. The audit found the September debt mostly paid and the live risk in the safety net: ungated dev tooling, a test runner that can drop tests, unsupervised yields in the transfer and round loops, refusals the client never hears. Decisions: all five batches; spores deleted; Patrollers kept but the `Test Area` marker removed; rock art archived under `tools/`; Frost Nip data kept; the big splits before launch as their own session.

| Batch | Work | Status |
|---|---|---|
| 1 | Studio gates on every dev hook; runner counts load failures and skips honestly; transfer rechecks the player after yields (`CharacterPlacement`); round loop supervised; `PlayerAdded` before the spawn loop; boss abort helper; six tests | Built 2026-12-30. Left: tests for the boss abort/retry and the Studio gates; a real client leaving mid-transfer needs a two-client check |
| 2 | Every refusal reaches the client: refund, or a resync to the ledger's balance when the cast was unaffordable; charge-tier validation in every phase; arena-scoped NPC/boss targeting and self-spell ignores a target (`TargetRules`); lobby cooldown stamps first; ledger tile cap; inert ice parts (`makeInert`); phone drag keeps its finger; pop on release; no dash while frozen, `LinearVelocity`; LaserBeam looked up lazily; projectile end cue on fuze; nine tests | Built 2026-12-30. Not played: near-miss fireball ending, dash feel, tapping through ice, the refusal sound, phone tap vs swipe. `LaserBeam` still lives only in the place file |
| 3 | Spores deleted (the lob is `BombLob`); `Test Area` marker and the orphaned Packages folder out of the place; dead code (S21, G14, G17, C15, S14, G20); wally Promise, aftman and the loadout plan removed; `.gitattributes` line endings; wiki drift W1–W10 and every spore/ForceField/BuffTray mention; 14 trackers; assists kept 1 s past `Died`; DeathHandler and DeathZone tests | Built 2026-12-30. Full run 220/222 then Arena 86/86 after a test fix; one honest skip |
| 4 | Tests and Sim out of ReplicatedStorage (`ServerStorage.Tests`, `ServerStorage.Playtest.Sim`); LevelArt (gym and rock) to `tools/levelart/` with its own project file; selene in rokit and the pre-commit hook; one colour list (`Colors`) and shared helpers (`RejectionLog`, `CharacterRefs`, `makeInert`, `isReducedVfx`, `FizzleSound`, shared analytics sink); constants moved to their owners; DeathHandler per-rig templates, template validation, round-cut-short tells the mode; HUD tween leak, Mind Full below the boss bar, BotDuelTip Builder/Config | Built 2026-12-30. Left: 53 selene warnings, bot-tuning mirror (T13), SkillVisuals tunables, the banner offset unseen in play |
| 5 | `--!strict` on every production file, luau-lsp type checker (`tools/typecheck.sh`); `enable`/`disable`/`destroy` on every listed controller and service, `ArenaInstancer.stop()`; client test runner (runs read N/N, no skip); VFX audience measured (0.47 remotes/s per bot duel, no change before launch) | Built 2026-12-30, 229/229. Left: the splits of SkillDelivery, VfxConfig, BlockSpawner, BossBombs, DuelBot and the three VFX files, pure core tested first, in a dedicated pre-launch session; 490 pre-existing type errors to burn down |

## Phase 18 — Localization (planned and built 2027-01-01)

Every player-facing line translatable, proven with one test language; the spelling game stays English. Plan, inventory (about 170 keys, 12 of them authored in the place), Roblox facts checked against the docs, the `Localization` system (`Strings.csv` in the repo, synced by Rojo, read through `GetTranslator`), the never-translate list, the coverage guards and the stages are in [[design/localization]].

| Stage | Work | Status |
|---|---|---|
| 0 | Plan and the user's decisions: test language, who writes the boss's jokes, spell names and PROFESSOR BRAIN, where translations live | Done 2027-01-01 (Spanish; jokes by a person; names translated; repo CSV) |
| 1 | End-to-end slice: one plain line, one with a number, one speech bubble in the test language | Done 2027-01-01 |
| 2 | Convert the rest in four parallel workers, no two on one file | Done 2027-01-01 (162 keys, Spanish draft column) |
| 3 | Guards: `extract.py --check` in the hook, `Hud/localization_coverage`, dialogue length per column | Done 2027-01-01 |
| 4 | Playtest in English and the test language, phone size | English 284/284, Spanish lobby, settings and coverage test; boss fight, practice duel, result card and phone in Spanish still owed |
| 5 | Wiki, conventions, hand-off | Done 2027-01-01 |

## Phase 19 — UI visual overhaul (decided 2027-01-02; built, last checks open)

The HUD is programmer art: ten dark greys, eight corner radii, two type voices, flat translucent fills that vanish on the gym's pale walls, no affordance hierarchy, no icons. The user chose **direction A, Toy Box, with the scoreboard accent** from [[design/ui-visual-direction]]: one rounded display face (Fredoka One, which Roblox ships) with an ink stroke, navy bevelled panels with a bottom edge, glossy spell spheres, gold for the one thing to press, cream cards; an LED scoreboard look for the round timer and the duel score only. Rule from the user: the screen must not crowd, the player has to see and tap the letter blocks, so the centre of the screen stays clear and every element keeps or shrinks its footprint.

| Stage | Work | Status |
|---|---|---|
| 0 | Audit, three mockups, the user's pick | Done 2027-01-02 (A + scoreboard accent) |
| 1 | `HudTheme` (palette, type, radii, strokes, edge) and `HudKit` (panel, button, label, scoreboard) read by every config; a unit suite | Built 2027-01-02 |
| 2 | The fight HUD: buffer, health, ABSORB, spell circles, DASH, mind-full, timer, boss bar, warnings, bomb strip | Built 2027-01-02 |
| 3 | Cards and modals: results, death, scoreboard, bot duel tip, settings, portal panel, place prompt, leave (a door icon, the user's pick) | Built 2027-01-02; all seen in a playtest except the Tab scoreboard, the place prompt and the bot duel tip |
| 4 | World-anchored and cutscene: nameplates, portal signs, speech bubble and intro on the theme, kill feed | Built 2027-01-02; nameplates and kill feed not yet seen in a fight between two players |
| 5 | Phone pass in the Device Simulator, captures on the gym wall and the duel floor, Spanish widths, the user's look | Phone (736 x 414) fits with the door clear of the mana circles; suites 286/286. Left: a human duel, the Spanish widths in the new font, a tablet, the user's look |
| 6 | Letter orbs restyled to match: ink rim, Fredoka One, the glow kept; bomb, wall and charge letters on the same face ([[systems/LetterBlock]] § The Toy Box restyle) | Built 2027-01-02 from the user's pick of three; suites 287/287, seen in the lobby, a boss fight and the phone simulator. Left: a duel, a real phone, O against Q at range |

## Phase 20 — Blender meshes for props and the boss (decided and built 2027-01-02)

The user saw that the training cones were visibly stacked from primitives. Small props and the boss's brain move to meshes modelled by script in headless Blender ([`tools/meshart`](../../tools/meshart/README.md)); architecture stays primitives ([[design/ArtDirection]] § Level art). The main gain is looks; frame rate was not the bottleneck on desktop and a phone is unmeasured ([[design/performance-plan]]).

| # | Stage | Status |
|---|---|---|
| 1 | Pipeline, and every training cone: 2 meshes (458 triangles) in place of 20 parts. Lobby and boss island 5,950 to 5,286 parts | ✅ built 2027-01-02, lobby seen in play, island in Edit only |
| 2 | Giant pencils' sharpened ends (113, 8 parts to 2 each) and the lobby's rope pile (53 to 2). Dumbbell and potted plant meshes were tried and dropped: the primitive ones are rounder and crisper. The plant got a new mesh, an agave, later the same day at the user's request (64 art parts to 5 each) | ✅ built 2027-01-02. Lobby and boss island: 5,950 parts before Phase 20, 4,557 after |
| 3 | Professor Brain's two halves and folds: about 6 meshes in place of 162 parts. Joints, eyes and hitboxes unchanged | ✅ built 2027-01-02 after the user approved the renders: 6 meshes, 8,780 triangles. Seen in a bot boss round: idle, laser, frozen, burning, exposed, phase 2, death burst. Frame time and a phone not measured ([[systems/Boss]] § The professor look) |
| 4 | Every other prop whose shape primitives could only fake, after the user asked for a pass over all level objects: 25 props for the lobby, boss island, duel, bot duel and tutorial rooms, listed in `ART.MESHES`. Lobby 1,421 to 1,223 parts, island 3,175 to 3,051 | ✅ built 2027-01-02. Lobby and tutorial room seen in play; island and both duel floors in Edit only. Suites 295/295 in a later run the same day. Left: a phone and the island's frame time; further changes wait for the user's playtest feedback |
| 5 | Pootunia and its bomb, which showed a lumpy step where two spheres met in each layer. A kit of 9 meshes, since it peels and squashes: your plant 30 parts to 21, about 6,200 triangles ([[systems/SkillPipeline]] § Pootunia) | ✅ built 2027-01-02 after the user approved the renders and chose full detail over a trimmed version. Every stage seen live in Studio, suites 313/313. Left: a real fight, a phone, frame time |

**Left as primitives on purpose (stage 4):** walls, floors, doors, windows, trusses, benches, cabinet, reception, rack and cart frames, easel, goal frame, wall bars, clock and clock tower, grandstand, paper planes, podiums and the breakable cover stacks. Their real shapes are boxes and bars, or the game breaks them part by part. Dumbbells stay from stage 2.

## Phase 21 — Tutorial room (built 2027-01-02)

A private practice room for each player, where they spell FIRE, absorb it and hit a dummy with the Firebolt. New players start in it; a fourth hub door replays it. Brings the minimal `PlayerData` forward with the tutorial flag only. Design, contract, stages and what is still unchecked: [[design/tutorial]].

## Phase 22 — Lobby leaderboards (decided 2027-01-02; stages 1–5 built, live check left)

Two class noticeboards in the lobby, as Japanese schools post exam results: this week's and all-time top tens for the best solo Brain score, best team Brain score and duels won, all-time champions named on the trophy cups, and a ribbon for players on the board. Saved personal bests come first. The Brain score also gets a breakdown on the victory screen. Counting rules, storage and stages: [[design/leaderboards]].

## Phase 23 — Sudden death in the boss fight (decided and built 2027-01-02; playtest and two-player check left)

The boss fight loses its hard time limit. When the clock runs out, meteors rain on the players faster and faster, and a player who falls stays out. Rules, numbers, what was checked and risks: [[design/sudden-death]].

## Phase 24 — Solo boss fight (built 2027-01-02; two-player check left)

The Boss Fight door offers Solo or Team up; Solo opens a private copy of the boss island, so nobody can walk in and spoil a run for the solo ranking. The load test passed with 20 copies. Facts, rules, stages and what is unchecked: [[design/solo-boss]].

## Phase 25 — Team gathering (decided and built 2027-01-03; two-player check left)

The Boss Fight door gathers a team: two ready start a 10 s countdown, then everybody enters a private copy of the island together and nobody joins later. Copies are built over frames, so opening one no longer freezes the server. Rules, numbers and what is unchecked: [[design/team-gathering]].

## Plan changelog

- **2027-01-03** (boss teams): **Phase 25 added and built** — reviewing the way into a team fight, the user asked for a countdown once at least two are ready, dropped joining in progress, and asked that opening an arena not freeze the server. Replaces the "boss fight stays shared" decision of Phase 12 and the joining half of Phase 13.
- **2027-01-02** (meshes): **Phase 20 stage 5 added and built** — the user asked whether Pootunia should be a bespoke model; it became a kit of posed meshes, not one model, so that it can still peel, squash and open.
- **2027-01-02** (solo boss): **Phase 24 added** — the user asked how a player gets a solo high score when anyone can join the boss fight, and chose a private copy of the arena. The live server size is confirmed as 20 ([[design/solo-boss]]).
- **2027-01-02** (boss): **Phase 23 added** — asked whether the boss still needs a time limit now that the score rewards speed, the user chose sudden death by meteors over a fixed limit ([[design/sudden-death]]).
- **2027-01-02** (leaderboards): **Phase 22 added** — the user asked for player rewards, starting with a physical leaderboard in the lobby, and chose three rankings, weekly plus all-time, a ribbon as the reward, and shipping before the public listing rather than after launch ([[design/leaderboards]]). Later the same day the user added an all-time board, replaced fastest time with a score (speed, deaths, different words) shown on the victory screen, and replaced the words ranking with a team one.
- **2027-01-02** (meshes): **Phase 20 stage 4 added and built** — the user still saw props made of primitives (bell, lockers, coats, shoes), so every level object was audited and 25 more became meshes.
- **2027-01-02** (textures): **uploaded textures are allowed** — the user dropped the "no uploaded textures" rule: use one where a model needs it, it looks better and it fits ([[design/ArtDirection]] § Level art). Professor Brain is the first: grey baked shading, coloured in code ([[systems/Boss]] § The professor look). A review of the other uploaded models runs in its own session.
- **2027-01-02** (tutorial): **Phase 21 added and built** — the user asked for the tutorial now rather than after the first outside playtest, and chose a private room with its own hub door over prompts in the shared hub ([[design/tutorial]]).
- **2027-01-02** (monetization): **launch sells nothing; one optional supporter pass may follow** — never sell power, randomness or pressure, and mastery cosmetics stay earned-only ([[design/monetization]]). Relaxes the "no Robux" line of Phase 5.5.
- **2027-01-02** (meshes): **Phase 20 stage 3 built** — the user approved the refined brain renders, so Professor Brain's halves and folds are meshes now.
- **2027-01-02** (meshes): **Phase 20 added, stage 1 built** — small props may be Blender meshes, replacing the primitives-only rule of 2026-11-18; all training cones swapped.

- **2027-01-02** (letter orbs): **Phase 19 stage 6 added and built** — the user asked whether the letter orbs should change with the UI and picked the glow ball from three variants: an ink rim in place of the halo and the HUD's font, same size and tap area ([[systems/LetterBlock]] § The Toy Box restyle).

- **2027-01-02** (UI): **Phase 19 added and started** — the user asked for the programmer-art UI to reach the standard of the top Roblox games and picked, from three mockups, Toy Box with the gym-scoreboard accent for the timer and duel score; Fredoka One is an engine font so nothing is baked; the centre of the screen stays clear for the letter blocks ([[design/ui-visual-direction]]).
- **2027-01-01** (localization, evening): **Phase 18 built** — every player-facing line in code is an `L(key, English)` line, 162 keys with a Spanish draft; the hook and a client suite refuse new raw text; English 284/284 unchanged. Owed: a boss fight, a practice duel, the result card and a phone in Spanish; a native reader for the Spanish ([[design/localization]]).
- **2027-01-01** (localization, later): **the reader is a package** — the user asked that the language system drop into the next Roblox game and that the idea transfer to other engines. `packages/localization/` holds the game-agnostic reader, the extractor and `FRAMEWORK.md`; the game keeps a thin adapter ([[design/localization]] § Design).
- **2027-01-01** (localization): **Phase 18 added, awaiting decisions** — the user asked for the game to be ready for other languages and proven with one test language. Inventory done (about 170 keys), Roblox's localization docs checked, design chosen: keys everywhere, English stays in the configs, a repo CSV synced by Rojo, a client `Locale` reader, letters and names marked never-translate, a hook check and a client suite as the guards. Decided the same day: Spanish, jokes written by a person, spell names and the boss's name translated, translations in the repo ([[design/localization]] § Decisions).
- **2027-01-01** (Flame Cloak): **Phase 14 stage 8 added; its first stage built the same day** — the user found Fireball too like Firebolt. Their idea replaces it: catch fire, run fast, jump higher, hurt the boss by running through it (two passes a cast), ram a duel rival once. [[design/flame-cloak]]
- **2026-12-31** (bot duel): **the arena is twice as big and a duel opens face to face** — the user's playtest: too small, and "spawning into an empty room by myself". Layout "Face-Off", both held for the countdown, the bot runs for cover at GO. Saved, not published. Open: the user's playtest, duel length in the bigger room. [[design/bot-duel]] § The bigger arena
- **2026-12-30** (camera): **the camera no longer clips** — the user's playtest found it inside walls and under the floor. The stock occlusion step is replaced, level art in the way goes see-through, zoom is capped at 40. 231/231. Open: the user's feel check, a phone. [[systems/Camera]]
- **2026-12-30** (audit, batch 5): **Phase 17 batch 5 built** — strict everywhere with a real type checker, a teardown for every controller and service, the first client test run, the VFX audience measured and left alone. 229/229 with no skip. The big splits stay for a dedicated session before launch ([[design/system-audit-2026-12]] § Status batch 5).
- **2026-12-30** (audit, batch 4): **Phase 17 batch 4 built** — tests and the fight simulator no longer replicate to clients, LevelArt archived under `tools/`, selene lints every commit, one colour list and five shared helpers replace the copies, two test-fixture races fixed on the way. 226/227 with one honest skip ([[design/system-audit-2026-12]] § Status batch 4).
- **2026-12-30** (audit, later): **Phase 17 batches 1–3 built** — Studio gates on every dev hook, an honest test runner, a transfer that survives a leaver, a supervised round loop, a reply for every refused cast, arena-scoped targeting, phone tap and drag rules, inert ice, the fireball that ends where it detonated; then spores, the ForceField and the dead code gone and the wiki brought back in line with the code. Batches 4 and 5 (shipped-tree hygiene, the big splits) remain before launch ([[design/system-audit-2026-12]]).
- **2026-12-30** (audit): **Phase 17 added** — the user asked for an engineering team to find accumulated tech debt before it hardens. Five read-only auditors covered the whole of `src/`; the September debt is mostly paid and the risk sits in the safety net around the code. Decided: all five batches, spores deleted, Patrollers kept dark, rock art archived, Frost Nip data kept, big splits before launch ([[design/system-audit-2026-12]]).

- **2026-12-30** (level art): **Duel arenas dressed, arena props and cover polished** — the user asked for a team to polish the existing level art after mistaking a training cone for "robot poop". Both 1v1 pads went from greybox to a school match court ([[design/lobby]] § Decision 1); cones, dumbbells, centre emblem and padded cover on the island ([[design/boss-arena]] § Prop and cover polish). Left: the user's look, a two-player duel in the new hall.
- **2026-12-30** (music): **Phase 16 built to stage 5** — the user picked "Closing in" for the boss, approved it at full length and approved the uploads. The three tracks play in their modes with a Music slider. Left: the user listens in the game ([[systems/Music]]).
- **2026-12-30** (polish): **Letter blocks became glass orbs** — the user found the cubes jarring and too large on screen. Orbs with a glowing core and one upright letter, a soft hover glow in place of the outline, and sticky aim to make up for the smaller target. Still to see: a boss fight, a duel, a phone ([[systems/LetterBlock]] § The orb, [[systems/BlockShoot]] § Sticky aim).
- **2026-12-30** (polish): **Boss ready room removed** — the user asked for it to go unless it had a good design reason. Decided: land and respawn on the island, a quiet Leave button in place of the return pad's pop-up, mana and letters cleared on every arena change. A party system was raised as the right home for group waiting; it is not planned ([[systems/ArenaEntry]], [[systems/Lobby]] § Leaving an arena).
- **2026-12-29** (music): **Phase 16 added** — the user asked for background music for the lobby, boss fight and versus. Decided: short tunes with gaps, one boss track for now, "Warm and curious" for the lobby, "Playful rivalry" for versus, a mix of "Heavy and looming" and "Heroic battle" for the boss ([[design/music]]).
- **2026-12-26** (Charging Wall): **Phase 14 stage 1c added and built** — the user found Stone Wall lame against a thinking player and was open to a different spell. Decided: green in duels is "defence that bites back"; the wall launches by itself, hits for 25, and one Fireball breaks it. The boss fight keeps today's wall. A Letter Garden spell was set aside as its own project ([[design/pvp-spells]] § The Charging Wall).
- **2026-12-25** (release plan): **Release-readiness review** — the user asked for the list of work before the game opens to the public. Four read-only reviewers reported; the merged list is § Release plan. Decided: target under-16s from the start (age check, rating, fee and Roblox's evaluation), first outside test on PC, no console, minimal saved data before the listing, the tutorial as contextual prompts, four achievement badges, and the join vote (Phase 13 stage 4) cut. Not taken: a feature freeze, and turning scramble-bomb defuse damage back on.

- **2026-12-25** (spell VFX): **Phase 15 added** — the user asked for a session to improve spell visuals with an art director and a team. An audit in the gym found the effects wash out. Decided: "chunky toy magic", readability first then blue, green, casts and red; image uploads approved for this work; this team also makes the two duel looks ([[design/spell-vfx]]).

- **2026-12-25** (duel spells): **Phase 14 added** — the user asked whether PvP needs different spells. Decided: one spell set with duel variants, one defeat wins in about 60–90 s, Inferno held to 50 so the first to reach it does not win, a knock-back shockwave on Shield (the user's idea), and an on-screen warning for Inferno and Stasis. Duel-only spells are parked ([[design/pvp-spells]]).
- **2026-12-24** (end of day): **No-wait stages 1–2 and boss-scaling stages 1–2 built; bot duel tuned once and its arena shell dressed.** Kill limit 1 and a word blocklist followed; final gate 197/197. See § Pick up here.
- **2026-12-24** (level art): **Phase 8 stage 10f added** — the boss island is re-themed as a school sports hall. The user liked the bot duel arena's look and asked for the boss arena to follow it, as a complete overhaul of the level objects by an art team. The layout and every greybox part stay; the rock art is replaced. Rules and translation table: [`gym/README.md`](../../src/server/Dev/LevelArt/gym/README.md); record: [[design/boss-arena]] § School-gym re-theme.

- **2026-12-24** (boss scaling): **Phase 13 added** — the user asked for the boss to scale with joiners, a join vote and rewards. Decided: health never falls, vote only below 90% with friends and party skipping, a refusal locks out until the round ends, credit by players who helped, five badges, stage 1 now ([[design/boss-scaling]]).
- **2026-12-24** (no waiting): **Phase 12 added** — the user's criterion that people can start playing without waiting. An audit found the duel queue, the post-round flow and dead time break it, and that from the code a human duel cannot be fought. Stages 1 and 2 started ([[design/no-wait]]).
- **2026-12-24** (evening): **Phase 11 stage 9 added** — level art for the bot duel arena, at the user's request: its own lighter "practice room" look. Shell pass now (floor, walls, lighting, signage; no colliding or queryable decoration, since visible collidable parts block instant spells); cover, pads and letter zones wait for tuning ([[design/bot-duel]] § Stages).
- **2026-12-24** (later): **Phase 11 stage 7 and I4 built** — the bot duel runs in an arena cloned per player, a lost duel shows a tip, and analytics events are sent. The bot now hunts for sight and aims with a 3-stud error. As tuned it cannot win a round against a passive player. The place was then saved as version 654 (not published). Next: two-client check, tuning ([[design/bot-duel]] § Pick up here).

- **2026-12-24**: **Phase 11 built to stage 6** — the bot duel is playable on one fixed arena; the arena cloner (I1–I3) is built but not live. Instant spells now need line of sight in every mode, and return pads work in duels and the boss arena again. Next: stage 7, I4, tuning ([[design/bot-duel]] § Pick up here).

- **2026-12-24** (wiki lint): the wiki was re-linted against `d897799`: 75 pages, 0 orphans, 2 broken relative links fixed, stale code claims fixed on the system pages, index entries cut to what each page is and its state. No phase or plan changed.

- **2026-12-24**: **Phase 11 proposed** — a bot duel mode ([[design/bot-duel]]). The user asked for a way to try versus mode against a bot and for a team to plan it. A designer, a systems architect and a bot engineer (agents, read-only) reported; the merged plan is a new `PvPBotDuel` mode with a scored bot opponent beside a human-only roster. Two findings matter beyond this phase: by the designer's arithmetic a Novice cannot score a kill in a 3-minute duel, and the respawn `ForceField` does not stop spells. The user decided the same day: start now, one moderate bot instead of three tiers, a dedicated arena planned by a senior level designer, its own portal. Nothing is built.

- **2026-11-25**: **Phase 10 under way.** The user approved the outline (tiers A and B first, musical spelling, start now, uploads by hand), chose the 16-bit console style after a bake-off, and picked the first eight sounds. The style rules became [[design/AudioDirection]].
- **2026-11-23**: **Phase 10 proposed** — synthesized audio FX. The user asked to replace the stand-in sounds and fill the silent events with sounds synthesized from scratch, so the game has one style. Plan in [[design/audio-sfx-synthesis]]; not approved, five decisions open. It would replace the deferred pack-versus-free-sources decision in § Current focus item 4.
- **2026-11-21**: **Phase 8 stage 12 added** — the scramble bomb replaces the spore lob. The user found spores carry no risk; a design pass showed every way of making the pop harder costs the novice its win, and the user chose a letter-puzzle bomb from five ideas and released the 3% a pop rule ([[design/scramble-bomb]]). The starting numbers are the session's, from the simulator, and wait for real fights.
- **2026-11-18**: **Phase 8 stage 11 added** — boss movement, at the user's request: the Brain's body should telegraph its attacks and show when it is vulnerable, using only native Roblox tools. The user chose both vulnerability windows (after Ground Slam, on ward break, x1.5), a separate spore-lob tell and a rebuilt rig ([[design/boss-movement]]).
- **2026-11-19**: **Phase 8 stage 10e added** — points of interest. The user asked for landmark level pieces; ten were built on the showcase with their own collision proxies and placement classes ([[design/boss-arena]] § Points of interest). Placing any on `IslandReview` (the designer proposed five) is a separate, undecided step.
- **2026-11-19**: **10e placed on the island.** The user asked for the POIs to be placed with the designer. Five were placed, out of reach and without collision, as the `Dress_POI` pass: beacon, broken arch, geode, colonnade, colossus head. The designer agreed. Five stay hub-only. Waiting on the user's review ([[design/boss-arena]] § Placed on IslandReview).
- **2026-11-18**: **Phase 8 stage 10 added** — level art for the boss island, at the user's request: native Roblox shapes and built-in materials, built by a team of artist agents in a showcase beside the level, greybox not replaced. A senior-designer session ruled on collision, breakables, colour and air space first ([[design/boss-arena]] § Level art); its own-judgment rulings are not yet confirmed by the user.
- **2026-11-17**: **Phase 9 added** — an automated playtest of the boss arena ([[design/ai-playtest]]). The user asked for an AI-driven playtest with metrics that stand for fun before any human playtest, and is open to new boss moves, phases and minions destroyed by letter gathering. A designer pass fixed six pillars, eighteen metrics and six personas; the simulator's first run found the novice cannot win, the strong speller wins in under 50 s, and the overlook is a complete safe spot. No tuning has been changed.

- **2026-11-13**: **Phase 8 stages 8 and 9 added** — fossil letters and the hungry brain, picked by the user from a mechanics ideation session ([[design/boss-arena]] § Mechanics ideation). They run one after the other behind stage 7, because all three edit `BlockSpawner`. The toppling spire and the riddle stone went to [[ideas]].
- **2026-11-13**: **Phase 8 added** — boss arena layout ([[design/boss-arena]]). User decisions: value rings + cover + jackpot ledges; keep the 200-stud reach and rely on line of sight; boss attacks that miss destroy walls, including walls hiding reward areas; most walls are gone for the round and some regenerate; Ground Slam cracks cover in its radius. Stages 1 and 2 are parallel code builds against a contract fixed on the design page; the greybox is done with the user.

- **2026-11-04**: **Status review after a six-week pause** (last gameplay commit 2026-09-23). The user set the goal to the 5.4 soft launch and recorded the order in § Current focus. The tutorial's persistence flag pulls a minimal `PlayerData` forward from 5.5. The audio sourcing decision is deferred until before the public listing. The re-baseline suite run passed 43/43 once the Studio MCP reconnected. Housekeeping in the same pass: the two SCOWL-80 plan trackers were closed (the dictionary shipped as SCOWL 60 + supplements), and [[systems/AudioSFX]] lost its firearm, melee and loadout rows.

- **2026-09-22**: **Phase 5.4 analytics built** — the onboarding funnel and six loop-health events on Roblox `AnalyticsService` ([[systems/Analytics]]). The shape decision: gameplay domains fire their own server BindableEvents on the branch that accepted the thing (`BlockConsumed`, `WordMemorized`, `MemorizeFizzled`, `SpellCast` — the first server-side signals those domains expose), and one reporter listens; funnel steps are logged once and strictly in order (a gap is reported, not filled), sends are token-bucketed under Roblox's 120/min. Verified by a new Analytics suite (2/2), the engine's own `event fired` acknowledgements, and a live pop + cast probed through the real remotes. 5.4 now has two items open: game-page upload (drafts on [[design/game-page]]) and the rollout itself.
- **2026-09-20** (later): **Settings surface built** (BRA.21) — the user chose to build all three rather than defer: SFX volume through one `SoundGroup` every Sound is routed into, Reduced effects read at draw time by `spawnEffect` and `ScreenImpact`, and a letter palette that also closed the "colour type dedup ×4" debt (blocks, buffer tiles, spell-menu discs all draw through `Colors.tint`; Okabe–Ito high-contrast option). Gear + panel are `LobbyOnly`, the first users of that policy. Pure `Settings` module with a Unit suite; verified client-side in one playtest. Filed under Phase 5.3. [[systems/Settings]].
- **2026-09-20**: Phase 6 stage 7 done and **Phase 6 closed** — [[systems/Lobby]] written; the rest of stage 7 had landed with chunk 8. Same day: [[design/arena-instancing]] records the decision to stay single-server with fixed pads; [[design/game-page]] drafts the 5.4 store assets; the BRA.20 wiki lint re-ran (60 pages, 0 orphans, 0 real broken links; 3 live-page stale citations fixed, 9 `updated:` bumps, the 12 audit drifts cross-checked — all closed by Phase 7 except #11, which is code). BRA.21 (settings surface) re-judged: nothing reads a setting today; scope recorded on the tracker, not built.
- **2026-09-19**: Phase 6 stage 6 done — the PvP duel, gated on Phase 5.4's affordability check and judged by the user to be met by validated memorize with `ENFORCE = true`. Three user calls: leaving mid-duel is a forfeit (the survivor wins), the kill limit and clock are designer tunables on the Workspace, and every round starts at full health. Duel pads are scene-authored slots, so a third pad is Studio work. Loose ends left from Phase 7: chunk 9's two-arena client check, BRA.20 wiki lint, BRA.21 settings surface — `RoundTimerGui` is no longer one of them. Next: Phase 5.4's remaining release-gate items (game page assets, analytics, rollout), the `wiki/systems/Lobby.md` page (stage 7), and the charge-tier hold check (Q4(a)) now that duels are playable.
- **2026-09-19**: Phase 6 stage 5 done — the PvE boss mode. Four calls made with the user: the PvE arena is the shipped `Default` slot (no new geometry until a second slot is wanted); the objective is a Boss-domain Bindable, not a player kill; the fail state is a clock with respawns, not a wipe; back-to-lobby is a session-registry hook, not mode code. Stage 6 (duels) is next and still gated on Phase 5.4's affordability check being judged good enough for a 1v1.

- **2026-09-15**: Phase 7 done — chunk 12 (HUD ports, settings cut) closed with the user's 720p check; chunks 4 and 8–9 landed earlier, so the Phase 6 stage 5/6 gates are open.

- **2026-09-08**: Phase 7 added — structural refactor from [[design/system-audit-2026-09]]. The audit re-verified the June, UI and boundary audits against `src/`: the Skills leak, BossAdapter, template stack, Skills tests and boundary stages 1–6 are closed; the split-brain damage path is not, and it has become the blocker for Phase 6 stage 6 (a spell kill fires no `PlayerEliminated`, so nothing credits a duel). Stage 5 is likewise blocked on the server-wide `ScoreTracker`/spawn threat/boss targeting that Phase 6 stages 1–4 consciously deferred — the audit's position is that these are prerequisites of stage 5, not part of it. Twelve one-session chunks, cheap de-risking work in front of the four authority/session chunks; eleven questions for the user, recorded on the audit page.

- **2026-08-20** (follow-up): Phase 6 stage 1 shipped (`b38a99c`) and **the plan gained a stage**. Auditing the remaining `FireAllClients` sites after the refactor found seventeen (9 HUD / 8 VFX; first written up as "eleven / six" from a miscount, corrected same day), not the one `RoundManager` owned — so the broadcast audience was a *class* of bug the original stage table had mistaken for a detail. New stage 3 covers the six that matter; hub/PvE/duel/wiki renumbered 3–6 → 4–7 (stages 1 and 2 unmoved). The useful split turned out not to be by system but by **what the consumer does with the payload**: HUD remotes (`BossHealthChanged`/`BossPhaseChanged`/`ScoreUpdate`/`KillFeed`) are screen-space and genuinely break — a duellist would get the boss's health bar — while the VFX lane (`VfxBroadcast`, `SkillDelivery`, boss windup) is world-positioned, so a player in another arena never sees it and only pays to instantiate it. That half stays with [[systems/VisualEffects]]' existing `PERF` guardrails rather than gaining a roster lookup on the hottest path in the game. Stage 1 also diverged once: `task.cancel` was removed, not preserved — the old `stop()` never cleared `roundThread` on natural exit, so a second `stop()` would have thrown.

- **2026-08-20**: Phase 6 added — lobby & mode selection ([[design/lobby]]). Planning the PvP mode surfaced that the welcome lobby is a session-container refactor, not UI: `RoundManager`/`GameModeService` are a server-wide singleton and `BlockSpawner` pools all volumes globally, so no two groups of players can be in different modes at once. Decided: hub place with in-place arena zones (multi-place blocked on unbuilt 5.5 persistence; whole-server vote makes PvE hostage to PvP), co-op queued PvE so solo players never wait, 1v1 duels on a 2-pad pool, diegetic portals over a menu screen. Also pinned the thing most likely to be assumed away: **`PLAYER_VS_PLAYER_ENABLED` does not gate spell damage** — spells bypass `applyDamage` entirely, so the 5.1 split-brain deferral is a Phase 6 prerequisite, alongside 5.4's client-trusted affordability and the two disabled round-timing flags. Stage 5 is explicitly gated behind 5.4; stages 1–4 are not.

- **2026-08-12** (follow-up): the 5.8 cast panels **became circles**. Mana fills a disc outward from the centre, the tier thresholds are concentric rings, the reserve is an annulus off the fill's outer edge, and the ceiling pulse is a rim halo. The argument is affordance, not decoration: a bar reads as a meter you watch, which was right while a tap fired whatever you could afford, and press-and-hold needs a panel that reads as something you push and keep pushing. It also matches the DASH button below it in the same column, already a circle, and echoes the charge orb. Costs: the spell name is gone (no room in a disc — a *second* bite out of the legend problem 5.8 already took one out of, and the replacement idea is filed in [[ideas]] with its weakness recorded), and under `FILL_RADIUS_EXPONENT = 1` the disc looks emptier than its numeral says while the T1/T2 rings are small enough to sit under it. That exponent is one lever with two documented settings; which reads better is a feel question. The arc gauge that would keep linear encoding *and* readable tick spacing is filed rather than built — Roblox has no radial fill, so it needs the two-half rotation mask, where the disc is nearly free.

- **2026-08-12**: Phase 5.8 added **and complete** — hold-to-charge tier selection ([[systems/ChargeCast]]). Supersedes the drag-from-reservoir tier menu that [[design/gameplay-loop]] has specified since the first design pass and that was never built: it costs a mode, and hiding the arena behind a panel to pick a tier is the wrong trade in a game whose other verbs are single taps. What is genuinely lost is the menu's *legend* — it named every tier and its price, and a hold does not; notches, a reserve band and a persistent numeral are weaker at teaching that to a first-time player, and the tutorial will have to carry it. Two secondary problems fixed alongside: a 0–60 reservoir bar moved 8% for a whole T1 cast (notches + saturate-at-castable), and there was no mid-charge feedback anywhere (reserve band, numeral, ceiling pulse, orb). The orb is deliberately a PvP tell — the same information leak as the collect stream in Phase 5.7.

- **2026-08-10**: Phase 5.7 **complete**, with two documented divergences. The planned in-range glow became a single hover outline (Highlight render budget, and the question is only ever about the block under the cursor). Reach was raised 7× and reverted to LetterBlaster's original 200 once the "range is too short" report turned out to be a screen/viewport coordinate mismatch capping effective reach at ~30 studs — a raise that changes nothing a player can feel is evidence about the cause, not an argument for raising further. Also closed the two-client verification carried since Phase 5.6, as far as one client can: the receive path is confirmed, a stream aimed at another player is not.
- **2026-08-10**: Phase 5.4's energy-ceiling ledger **redesigned into validated memorize** before any of it was built. The ledger's bound is informationally weak rather than badly tuned — `LENGTH_MULTIPLIER_EPIC` is the smallest multiplier that cannot reject real play, so the bound is already as tight as its inputs allow, and it still saturates at the 60 cap within ~8 s of shooting. The reframe: the useful question is whether the server ever learns a word was spelled. Validated memorize answers yes for roughly 2× the work, closes the shoot-but-never-spell cheat, hands Phase 5.5 the word its personal-best stats need, and is a stepping stone to a full authoritative economy rather than throwaway work. Ships in shadow mode first. Two couplings to Phase 5.7: the consume-rejection rollback from stage 4 keeps the client buffer and the server held-set in sync by construction, and PvP promotes this from a self-cheat to griefing — see [[systems/SpellCastService]].
- **2026-08-10**: Phase 5.7 amended for PvP — collect stream added as the replacement attribution cue (new `VfxBroadcast.collect` kind, userId destination so it tracks a running collector), and a new Stage 4 for contested blocks. Planning PvP surfaced a latent bug: the `WordBuffer` append is optimistic and unacknowledged, so the loser of a same-frame race for a block keeps a phantom letter for the round. Present in the current staff build; unreachable in solo play. Stage count 5 → 6.
- **2026-08-10**: Phase 5.7 added — tap-to-pop ([[design/tap-to-pop]]). Retires the Spelling Staff Tool and `LetterBlaster` in favour of direct click/tap on blocks, with a client-local in-range glow so the reach limit is legible. Input + presentation only; the `ConsumeBlock` trust surface is untouched. Cosmetic hand prop deferred.
- **2026-08-04**: Phase 5.6 added — client/server boundary refactor ([[design/client-server-boundary]]). Root-cause follow-up to the four VFX replication bugs; audit found the dual-VM simulation is confined to the Skills chain. Six stages, each independently shippable; stages 1–2 are pre-launch safe, 3–5 post-launch. Recommendation: server-only delivery as the destination, explicit `mode` field as the scaffold.
- **2026-08-03**: Phase 5.2 shield/wall/buff design pass + implementation landed. `shield` (40 HP absorb pool, no expiry, reusing Health's `_shield` modifier) and `buff` (timed `damageAmp`, first consumer Stasis) are real; `wall` deleted as a decoy handler; Stone Wall implemented as a server-only collidable barrier via `world_spawn`; Sanctuary restored to heal + shield; self-target identification moved from a colour heuristic to `SpellRegistry.selfTarget` / `needsEnemyTarget`, and the cast relay extended to target-less casts. 5.2 remains open on SFX assets + VFX gaps. Placement reticle and shield HUD explicitly deferred to 5.3.
- **2026-07-27**: Phase 5.1 complete — Skills leak fix (Died/HealthChanged/Destroying purge), stub-spell refunds (`unimplemented` failures incl. `world_spawn`), damage-path split documented (unify in 5.4), Skills test suite added (4/4 in playtest). Sanctuary temporarily heal-only. Next: friends-playtest checkpoint, then 5.2 + hardening.
- **2026-07-27**: Persistence & progression decided ([[design/persistence-progression]]) — mastery-first, ProfileStore-backed PlayerData, added as Phase 5.5 (first post-launch). One change to the 5.4 bar: AnalyticsService funnel + custom events pulled into the release gate so the soft launch can measure retention.
- **2026-07-27**: Release bar set — public soft launch. Added Phase 5.4 (release gate): server trust hardening un-deferred, game page assets added, rollout sequence pinned (5.1 → friends checkpoint → 5.2 + hardening → tutorial/tuning → listing). R-5..R-9 and Tier 3 debt explicitly excluded from the bar.
- **2026-07-15**: Phase 5 split into 5.1 (correctness sprint: Skills leak, stub-spell refund, damage-path unification), 5.2 (content: shield/wall/buff, real SFX, VFX gaps), 5.3 (tuning, UI R-5..R-9, tutorial). Server trust hardening explicitly deferred. Audit items re-verified live against `src/` before scheduling.
- **2026-06-05**: Phase 4.8 (UI architecture review) re-audited + complete — R-1..R-4 cleanup landed and verified by playtest; GO for Phase 5. R-5..R-9 (2 Medium / 3 Low) deferred.
- **2026-06-05**: Phase 4.7 (letter slot drag/tap-to-swap) confirmed complete — both interactions implemented in `BufferDisplayBuilder.luau`, mouse + touch supported.
- **2026-05-20**: added Phase 4.8 (UI architecture review) as a gate before Phase 5 polish.
- **2026-05-20**: HUD coordinator refactor landed — `PlayerHud` is now a ModuleScript; `GameplayHudGui` is the sole BottomCenter coordinator with a single `LAYOUT` table.
- **2026-05-15**: added Phase 4.7 (letter slot drag/tap-to-swap reorder).
- **2026-05-15**: added Phase 4.5 (bug sprint) and Phase 4.6 (LetterBlaster Tool) between Phase 4 and Phase 5.
- **2026-05-14**: initial plan written; 18 trackers created; Phase 1 spawn batch (Dictionary, EnergyEconomy, SpellRegistry) kicked off.

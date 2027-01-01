---
type: system
description: Server-side letter-block populator — one instance per arena, maintaining that arena's target count of floating LetterBlocks with Scrabble-weighted letter distribution, configurable color weights, and a per-block respawn cooldown.
updated: 2026-12-31
---

# BlockSpawner

Server-side populator that keeps a target count of [[systems/LetterBlock|LetterBlock]] Models alive in **one arena**. When a block is destroyed (consumed by [[systems/BlockShoot|BlockShoot]], despawned, etc.), the spawner schedules a single replacement via the CollectionService removed signal, after a `GameConfig.BLOCK_RESPAWN_DELAY` cooldown.

**One pool per arena since Phase 6 stage 2** (2026-08-20). It was a file-local singleton that treated every tagged `BlockSpawnVolume` in the world as one pool — see § Arena binding below. The shipped game runs exactly one pool, `Default`, so nothing about it looks different yet.

## Files

- `src/shared/BlockSpawner/init.luau` — the pool class: `new` / start / disable / destroy / rerollAll / getActiveBlocks / pickers / tunables.
- `src/shared/BlockSpawner/LetterTables.luau` — the named letter tables (`Standard`, `Common`, `Premium`, `Wildcard`) and the weighted pick. See § Letter zones.
- `src/shared/BlockSpawner/WordKits.luau` — the curated 5- and 6-letter word lists and the kit shuffle. See § Word kits.
- `src/server/BlockSpawner/WordKitWatcher.luau` — tells the pools when a kit must be replaced: its gate wall re-sealed, or a round started.
- `src/shared/BlockSpawner/FossilConstants.luau`, `src/server/BlockSpawner/FossilWatcher.luau` — fossil letters: the attribute names and tuning, and the watcher that rolls a wall's letter and frees it on a break. See § Fossil letters.
- `src/server/BlockSpawner/BlockSpawnerService.server.luau` — server bootstrap that starts one pool per arena, threading the `GameConfig` tunables; also opens and destroys the pools of arenas cloned at runtime. Since 2026-12-30 it has `enable()` / `disable()` / `destroy()` (`destroy` bound to `game:BindToClose`): `disable()` pauses the pools and the word-kit and fossil watchers and gives a newly opened arena no pool, but still hears arenas close so their pools are destroyed.
- `src/server/BlockSpawner/BlockVolumes.luau` — reads `BlockSpawnVolume` parts into box lists, for the boot scan and for a runtime arena alike.
- `src/shared/GameMode/Arena.luau` — the shared `ArenaId` / `Default` vocabulary, also used by [[systems/GameMode]].
- `src/tests/Suites/Phase3/blockspawner_respawn_delay.luau` — asserts the arena stays short mid-cooldown and returns to *exactly* target after, catching a refill-to-target regression.

## API

`require(ReplicatedStorage.Shared.BlockSpawner)` returns the class table; `BlockSpawner.new(opts?)` returns a pool.

| Member | Type | Notes |
|---|---|---|
| `.new(opts?)` | `(Opts?) -> BlockSpawner` | Resolves opts and the volume-weighted box table. Spawns nothing until `:start()`. |
| `:start()` | `() -> ()` | Fills this arena to target count **immediately** (the cooldown applies to replacements, not the initial fill), hooks CollectionService removed signal for auto-refill. No-ops if already running or destroyed. |
| `:disable()` | `() -> ()` | Reversible halt. Disconnects the refill listener; existing blocks remain standing and in-flight respawn timers no-op on their `_running` check. A later `:start()` tops the surviving set back up to target. |
| `:destroy()` | `() -> ()` | `:disable()`, then destroys this pool's blocks and clears its state. Permanent. |
| `:rerollAll()` | `() -> ()` | Destroys this pool's blocks. Each queues its own replacement, so the field returns one cooldown later. **No callers** as of 2026-08-08 — it is a documented escape hatch from [[design/gameplay-loop]], not a shipped mechanic. |
| `:getActiveBlocks()` | `() -> { Model }` | Snapshot of the blocks *this pool* tracks. Another arena's blocks are never included. |
| `:getArenaId()` / `:getTargetCount()` | `() -> string` / `() -> number` | Identity and resolved target, for logging and assertions. Since letter zones the target is the density target **plus** every quota **plus** every kit's word length. |
| `:getDensityTarget()` / `:getQuotaTotal()` / `:getKitTotal()` | `() -> number` | The three parts of the target. |
| `:rerollKitsForGate(gate)` / `:rerollKits()` | `(string) -> number` / `() -> number` | Replace whole every kit gated on `gate`, or every kit. Return how many were rolled; 0 on a pool that is not running. |
| `:rollLetter(table)` | `(string) -> (string, string)` | A letter and colour drawn as a volume would draw them (wildcards gold), spawning nothing. |
| `:spawnTimedBlock(letter, color, cframe, lifetimeSec)` | `-> Model?` | A poppable block of this arena that sits in no box: not in the target, never refilled, left alone by `rerollAll()`. Removes itself after the lifetime. |
| `:getTimedBlocks()` / `:clearTimedBlocks()` | `() -> { Model }` / `() -> number` | The live timed blocks, and remove them all. `destroy()` clears them too. |
| `:beginTow(point, radius)` / `:advanceTow(...)` / `:cancelTow(block)` / `:isTowed(block)` | see § Tows | Pull one ordinary block toward a moving point. Replaced `takeNearestEligible` on 2026-11-14. `:scheduleTow(block, schedule)` publishes a hold-then-snap timetable (`TowFrom` / `TowBeganAt` / `TowSnapAt` / `TowArriveAt` / `TowPausedAt`) the client draws from server time. |
| `:getKitGates()` / `:getKitWords()` | `() -> { string }` | The gate ids the pool's kits listen for, and the word each kit currently shows. |
| `.LETTER_FREQUENCIES` | `{ [string]: number }` | Scrabble-standard 98-tile distribution used for weighted letter picks. Module-level: derived from constants, so it is built once at require rather than per pool. |

### Opts type

```luau
type BoxDef = {
    boxMin: Vector3, boxMax: Vector3,
    letterTable: string?,  -- LetterTables name; default Standard
    colorOnly: string?,    -- "red" | "green" | "blue"
    quota: number?,        -- holds exactly this many blocks, outside the density pool
    label: string?,        -- part name, for warnings
}

type Opts = {
    arenaId: string?,            -- which arena slot this pool is; default Arena.DEFAULT_ID

    -- Target count: explicit > density-computed > hardcoded default (24)
    targetCount: number?,        -- explicit override; ignores density. Means the DENSITY target: quota boxes add on top
    density: number?,            -- blocks per 1000 cubic studs (see GameConfig.BLOCK_SPAWN_DENSITY)

    -- Spawn volumes: prefer boxes array; fall back to single-box shorthand
    boxes: { BoxDef }?,          -- multiple regions; volume-weighted distribution
    boxMin: Vector3?,            -- single-box shorthand, default (-20, 8, -20)
    boxMax: Vector3?,            -- single-box shorthand, default (20, 16, 20)

    colorWeights: {              -- default uniform (1, 1, 1)
        red: number?,
        green: number?,
        blue: number?,
    }?,
    parent: Instance?,           -- default workspace
    minSpacing: number?,         -- minimum studs between block centers; 0 disables. BlockSpawnerService derives it from LetterBlocks.tumbleDiameter() × GameConfig.BLOCK_SPACING_CLEARANCE
    respawnDelay: number?,       -- seconds before a consumed block is replaced; 0 refills next frame (see GameConfig.BLOCK_RESPAWN_DELAY)
}
```

`respawnDelay` resolves with `~= nil` rather than `or`, so an explicit `0` means "next frame" instead of silently falling back to the module default. The module default is `0` — the shipped value lives in `GameConfig.BLOCK_RESPAWN_DELAY` and is threaded through by `BlockSpawnerService`.

## Studio setup

Tag any `BasePart` in Workspace with the `BlockSpawnVolume` CollectionService tag to define a spawn region, and give it an `ArenaId` string attribute to say which arena it belongs to. Volumes sharing an id are one pool; you can have as many as you want, and all are active simultaneously.

**A volume with no `ArenaId` belongs to `Default`.** The attribute is how you opt a volume *out* of the default arena, never how you opt one in — the shipped arena's eight volumes carry no attribute at all.

**Circular boss arena example**: place 4–8 rectangular parts arranged in a ring around the boss, each tagged `BlockSpawnVolume` and attributed with the same `ArenaId`. Blocks distribute across them weighted by volume, so equal-sized parts produce equal density.

Density is controlled by `GameConfig.BLOCK_SPAWN_DENSITY` and applies **per arena**: a pool's target is density × *that arena's* volume / 1000. The count auto-adjusts as you add or resize that arena's volumes, and resizing one arena never changes another's count.

## Letter zones (Phase 8 stage 2, 2026-11-13)

Built for [[design/boss-arena]], which needs different letters in different places. A
`BlockSpawnVolume` part takes three optional attributes; `BlockSpawnerService` reads
them and the pool validates them. **A volume with none of them behaves exactly as
before**: the shipped arenas still resolve to `Default=40, Duel1=5, Duel2=5, Lobby=8`.

| Attribute | Type | Meaning |
|---|---|---|
| `LetterTable` | string | Which table the volume rolls letters from. `Letter_A` to `Letter_Z` hold one letter each (the tutorial room) |
| `ColorOnly` | string | `red`, `green` or `blue`: every block is that colour. A wildcard stays gold |
| `BlockQuota` | number | The volume holds exactly this many blocks and refills itself |

| Table | Letters | Wildcard weight |
|---|---|---|
| `Standard` | The full bag, as always | 4 (about 3.9%) |
| `Common` | Letter value 2 or less: A E I O U L N S T R D G | none |
| `Premium` | Letter value 4 or more: F H V W Y K J X Q Z | 3 (about 17% of rolls) |
| `Wildcard` | Wildcard only | all |

`Common` and `Premium` are derived from `EnergyEconomy.letterValue` against two named
thresholds, so a retuned letter value moves the letter between tables. Weight within a
table is still Scrabble frequency. `Premium` has no vowels, so the inner ring cannot
spell a word on its own.

**Why a quota.** Distribution is volume-weighted, so a small vault or ledge would get
almost nothing, and blocks sealed in a vault would thin the open arena. A quota volume
is counted apart: the density target comes from the non-quota volumes only, each block
remembers its box, and a consumed quota block comes back in the same volume on its own
`respawnDelay` timer. A pool made only of quota volumes has a density target of 0.

**Spacing.** A quota volume measures clearance against its own blocks only, because a
sealed room's neighbours across the wall are irrelevant. A quota too large for its
volume warns once per volume and places blocks as best it can; it is not clamped.
Density volumes still measure against every block in the arena.

**Bad values.** An unknown table or colour, a quota below 1, or an attribute of the
wrong type logs a warning naming the part and falls back to the default.

Verified by five new Phase 3 tests in a 55/55 run. Not yet exercised: reading the
attributes off a real Studio volume, since none carries them until the greybox.

## Word kits (Phase 8 stage 7, 2026-11-13)

The reward in the boss island's cave ([[design/boss-arena]] § Word kits): a volume that
holds the letters of **one ready-made word in one colour**, shuffled.

| Attribute | On | Meaning |
|---|---|---|
| `WordKit` | a `BlockSpawnVolume` | number: the word length, 5 or 6. Another length warns and uses the nearer of the two |
| `KitGate` | the same volume | string: replace the kit when a `BreakableWall` with this `GateId` re-seals |
| `GateId` | a `BreakableWall` | string: names the wall. Read by the spawner side only; the walls system does not know it |

**Layout.** The letters sit in equal cells along the part's **local X axis**, centred
on the part. This is the one place a volume's rotation counts. If the cells are
narrower than the block spacing (about 10.4 studs), the row **zig-zags**: alternate
letters move front and back along local Z so neighbours stay a full spacing apart on
the diagonal. A zig-zag needs `Size.X` of at least half a straight row and enough
`Size.Z`; when neither layout fits, the pool warns once naming the part and what it
needs. A straight 5-letter row needs 52 studs; the cave uses a 26.5 x 10 zig-zag.

**Word and colour.** Words come from `WordKits.luau`: 69 five-letter and 76 six-letter
common words, each accepted by the dictionary and worth 15 to 30 energy. A roll never
repeats the previous word, never reads as the word forwards or backwards, and (without
`ColorOnly`) never repeats the previous colour.

**Replaced whole, never refilled.** A consumed kit letter does not come back. The kit
is replaced when:

- its gate re-seals (`WordKitWatcher` sees `WallState` go `broken` to `intact` on a
  wall of the same arena with a matching `GateId`);
- its arena's round starts (the watcher re-rolls every kit, so a half-eaten word never
  carries over);
- it has no `KitGate` and its last letter was consumed, one `respawnDelay` later;
- `rerollAll()` is called.

`BlockQuota` and `LetterTable` on a kit volume are ignored with a warning. Kit blocks
count toward `getTargetCount()` and stay out of the density pool. The watcher starts
only when some pool has a kit, so the shipped arenas never create one.

**Also fixed in this build:** `start()` now forgets blocks that were destroyed while
the pool was disabled. They used to stay in the counts, so the refill after a
disable/start came up short.

**Energy.** A single-colour kit word averages about 18 energy at either length, against
a top-tier cast at 20. About a third of the words clear 20; the rest pay for a T2 plus
a T1. Tightening the lists is the lever if a kit should always buy a T3.

Verified 2026-11-13: ten Phase 3 tests in a clean 74/74 run, the shipped arenas still
at `Default=40, Duel1=5, Duel2=5, Lobby=8`, and on the staged island the cave rolled
WATCH in red, then JOLLY in blue and YUMMY in green on two re-seals. The re-seals were
driven by setting `WallState` by hand; a real boss breaking the real plug is not yet
seen.

## Fossil letters (Phase 8 stage 8, 2026-11-13)

A breakable rock can hide a letter ([[design/boss-arena]] § Fossil letters). The letter
shows when the rock cracks and floats free when it breaks.

| Attribute | On | Meaning |
|---|---|---|
| `FossilTable` | a `BreakableWall` | authored: a letter-table name. Absent means no fossil |
| `FossilLetter`, `FossilColor` | the same wall | published by `FossilWatcher`; read by the wall-visuals client |
| `FossilExpiresAt` | the freed block | when it disappears, in `workspace:GetServerTimeNow()` seconds |

- **Roll.** At start-up, on each `RoundStarted` of the wall's arena, and when
  `FossilTable` or `RegenSec` is edited. An unknown table, or a wall with
  `RegenSec > 0`, warns once naming the part and holds nothing.
- **Break.** `WallState` moving into `broken` frees one timed block of that letter and
  colour at the wall's centre, `HEIGHT_ABOVE_BASE_STUDS` (8) above its base, for
  `LIFETIME_SEC` (20). A wall pays once per roll, so once per round.
- **Round start** removes leftover fossil blocks, then re-rolls.
- **Glyph.** `BreakableWallVisuals` draws the letter on the wall's two broad faces
  while the state is `cracked` or `critical`. A wildcard shows as a star. Look
  constants are in `FossilConstants.Glyph`.
- `FossilWatcher` is a sibling of `WordKitWatcher`: that one acts per pool, this one
  per wall. `BlockSpawnerService` starts it only when some wall carries `FossilTable`
  at boot.
- **A watcher leaves alone any wall whose arena it has no pool for.** Found when the
  island's rocks were tagged: the game's watcher and the tests' watchers then ran side
  by side and each cleared the other's published letters, failing four tests. One
  watcher must never write on another's walls.

On the staged island 15 low rocks carry `Standard`, 2 tall rocks `Premium` and 3 spires
`Wildcard`.

Verified 2026-11-13: seven Phase 3 tests (the seventh pins the rule above; Phase3 ran 29/29 with it); `RunTests=all` gave 79/80 with only the known
intermittent `NPC_deals_damage` failing. On the island all 20 walls published a letter,
and a low rock and a spire each freed the letter they published when their state was
set to `broken` by hand; shipped counts unchanged. The build session saw the glyph on
its own client on a test wall.

Not built or not verified: the fade tell on a freed block (the block just disappears on
time; `FossilExpiresAt` is published for `LetterBlockAnimator` to use); popping a freed
block through the real remote; the glyph on the island's own rocks; any of it under
real boss fire.

## Pool registry and tows (Phase 8 stage 9, 2026-11-13; tows 2026-11-14)

`src/server/BlockSpawner/BlockPoolRegistry.luau` is how another server system reaches
an arena's pool. The pools are built inside `BlockSpawnerService`, a Script that cannot
be required, so the service registers each pool here. It is a module and not a
BindableFunction, following `SessionRegistry`: typed calls, no yield when nothing is
bound, and a test can register a pool under its own arena id. It holds references and
forwards questions; it owns no block state. The askers are the boss's hunger and word ward
([[systems/Boss]] § Hunger).

### Tows

A tow pulls one block toward a point that may move. The pool knows nothing about
bosses: the target is just a point.

- `beginTow(point, radius)` picks the nearest eligible block within `radius` measured
  horizontally and marks it towed. Kit letters, timed blocks (freed fossil letters) and
  blocks already in tow are never eligible; quota-zone blocks are.
- `advanceTow` moves it toward the given target by speed times dt and reports whether
  it is still moving, has arrived within the given reach (and was removed), or is gone.
- `cancelTow` removes the block. However a towed block ends, it leaves through the
  normal removal path, so its zone refills as after a pop and the counts stay right.
- `rerollAll()` leaves a block in tow alone.
- **The pool is the one writer of a towed block's position.** It moves the model on
  the server, so the pop's server-side range check reads the current position, and
  publishes `Block.TowPosition` and `Block.TowTarget` with the tag `LetterBlockTowed`
  (`TowConstants.luau`). `LetterBlockAnimator` rewrites a block's pivot every frame,
  so for a towed block it follows the published position instead of its spawn point.
- `isTowed(block)` is false for a block that has left the world, even before its
  deferred `Destroying` handler clears the entry.

## Spores (2026-11-17, removed 2026-12-30)

**Removed 2026-12-30** with the boss's spore lob; the pool no longer spawns, tracks
or clears spores. They were timed, marked, poppable blocks the boss asked for,
replaced by the scramble bomb ([[design/scramble-bomb]], [[systems/Boss]] § Spore
letters).

## Key kits and pop reach (2026-11-18)

A gate's key letters ([[design/ai-playtest]] § Gate redesign; [[systems/BreakableWalls]]
§ Key letters) are a word kit hung in front of the gate, with two new volume attributes:

| Attribute | On | Meaning |
|---|---|---|
| `KitOpensGate` | a `WordKit` volume that also has `KitGate` | boolean. The kit holds a **key word** and popping its last letter opens the walls named by `KitGate` |
| `PopReach` | any spawn volume | number. The volume's blocks can only be popped from within this many studs of the character's root |

- **Key words are their own lists** (`WordKits.keyWords`, lengths 3 and 4, 37 and 43
  words), worth 8 to 14 energy: a small reward for walking up, not the prize behind
  the gate. `WordKit` on a key volume is read against these lengths (5 becomes 4, with a
  warning). `keykit_words_valid` asserts the band.
- A key kit behaves as a gated kit otherwise: shuffled, one colour, not refilled letter
  by letter, re-rolled whole when its gate re-seals and on a round start.
- **The pool only announces.** When the last letter of a key kit is popped it calls the
  listeners of `pool:onGateKitEmptied(fn)` with the gate id. A kit cleared for a re-roll
  is not a pop and announces nothing. `WordKitWatcher` listens on every pool that exists
  when it starts and fires the walls' `OpenGate(arenaId, gateId)` event; the pool knows
  nothing about walls.
- `KitOpensGate` without both `WordKit` and `KitGate` warns and is ignored.
- Every block of a `KitOpensGate` volume is marked `Block.KeyLetter`
  (`shared/BlockSpawner/KeyConstants`). `client/Vfx/KeyLetterVisuals` draws a gold outline
  on it, and [[systems/BlockShoot]] lets it be popped **from any distance** (2027-01-01).
- `PopReach` is stamped on each block as `Block.PopReach`, for the tap and the server's
  range check. A key letter that has one also gets a fill, brighter inside the reach.
  **No volume in the place uses it since 2027-01-01**: the user did not want a range limit
  on the gate puzzles. The feature and its test stay.

On `IslandReview` (place file, 2026-11-18): `Key_Stones`, `Key_Overhang`, `Key_Spit`
(3 letters, 20 x 4 x 12, a zig-zag row 11 studs in front of the gate) and `Key_CaveRidge`
(4 letters, 21 long). All had `PopReach` 40 until 2027-01-01. From 2026-11-18 to
2027-01-01 the ledge zones held **4 wildcards a ledge** (`Zone_Overhang` quota 4, `Zone_Spit`
quota 4, `Zone_Stone_3` quota 3 with `Zone_Stone_2`'s 1). **Since 2027-01-01 every exit holds a
word kit instead**, like the cave: the user found four free stars behind a gate a cheap win.
`Zone_Overhang` (26 x 5 x 10, yaw 168, over the slab), `Zone_Spit` (26 x 5 x 8, yaw 11, along
the tongue) and `Zone_Stones` (16 x 5 x 12 on the last stone, a zig-zag; `Zone_Stone_2` is
gone) carry `WordKit = 5` and `KitGate` = their gate, so each re-rolls when its gate re-seals.
No zone on the island rolls the `Wildcard` table any more; stars still turn up from the
Standard and Premium tables. The staging island has none of this. **The place has to be
saved to keep it.**

Tests: `keykit_words_valid`, `keykit_pool_announces` (Phase3), `keygate_opens_and_reseals`
(Arena), `keyreach_range_check` (Hardening).

## Ward letters (2026-11-18)

A ward letter is a marked, poppable block with no lifetime that the boss asks for and
moves ([[systems/Boss]] § Word ward). Same standing as a freed fossil letter: outside the density
pool and every quota, never refilled, never towed, and taken by the round-start clear.

- `pool:spawnWardLetter(letter, color, position)` returns the block, carrying the
  `Block.Ward` mark (`shared/BlockSpawner/WardConstants.luau`).
- `pool:moveWardLetter(block, position)`: the pool stays the one writer of a block's
  position; the boss only says where. It also publishes it as `Block.WardPosition`,
  because `LetterBlockAnimator` rewrites every block's pivot and would otherwise draw
  the letter where it spawned (it did until 2026-12-31).
- `pool:getWardLetters()` and `pool:clearWardLetters()`. The boss reaches all of them
  through `BlockPoolRegistry`, by arena id.
- `getWardLetters` leaves out a block that has left the world. The signal that
  forgets a popped letter is deferred, and the first test run caught the list still
  holding one in the frame of its pop (the lag `isTowed` had).

## Runtime pools (2026-12-24)

`BlockSpawnerService` subscribes to `ArenaLifecycle`
([[systems/ArenaInstancer]]). On opened it reads the volumes inside the arena's
Model, hides them and starts a pool; on closing it unregisters and destroys the
pool, which takes the arena's blocks with it (they are parented to `workspace`,
not to the Model). The boot scan now reads only volumes under `Workspace`,
because `GetTagged` also returns a template's parts in `ServerStorage`.
`BlockPoolRegistry` gained `poolFor`, and `setBootScan` / `runBootScan` for the
tests. The bot duel is the one mode that opens runtime arenas.

## Design decisions

### Arena binding (Phase 6 stage 2, 2026-08-20)

The spawner held its state — `running`, `resolvedOpts`, `activeCount`, the box and letter tables — in file-locals, so the module *was* the arena. `BlockSpawnerService` collected every part tagged `BlockSpawnVolume` anywhere in the world into one array and called `start()` once. With the hub place of [[design/lobby]] that breaks in three ways at once: two arenas would draw spawn positions from each other's boxes, share a single target count, and refill each other's consumed blocks.

It is now one instance per arena, following the idiom [[systems/GameMode]]'s `RoundManager` established in stage 1 — `new(deps)` plus the project's `disable()` / `destroy()` pair. `BlockSpawnerService` groups the tagged volumes by `Arena.idOf(part)` and starts one pool per group.

**Density was the subtle half.** `targetCount = density × total_volume / 1000` summed *all* tagged volumes. Per-arena it has to be that arena's volume, and the difference is invisible while one arena exists — the single-arena case gives the right answer either way, so the bug would have shipped and surfaced only when the second arena over- or under-filled. Verified live by building two pools over disjoint boxes of 100k and 50k cu studs: they resolved to 10 and 5 blocks, where the summed-volume bug gives 15 each.

**Absence means default, not error.** The shipped arena's volumes are tagged but carry no `ArenaId`. Requiring the attribute — or treating unattributed parts as their own slot — would have silently stopped the shipped arena spawning while every log stayed clean. `Arena.idOf` resolves absent or blank to `Arena.DEFAULT_ID`; see the note in that module.

**Isolation is structural, not conventional.** The `LetterBlock` CollectionService tag is global, so every pool's removed handler fires for every pool's blocks. What separates them is the `_active` set lookup that was already there for O(1) "one of ours?": a pool ignores a removal it doesn't recognise, so it cannot count or refill another arena's block.

**Verified 2026-08-20** by playtest — the shipped arena boots to one `Default` pool, 8 boxes, 397,600 cu studs, target 40, spawned 40, all inside tagged volumes; a client-fired `ConsumeBlock` popped a block and the pool refilled to 40. Two probe pools then confirmed disjoint targets, independent refill, blocks confined to their own boxes, and no movement in the live arena's count.

**Blocks carry the pool's id (refactor chunk 9, 2026-09-10).** `_spawnOne` stamps every block it spawns with `ArenaId = self.arenaId`, so a block can answer "whose are you?" on its own. [[systems/BlockShoot]]'s `ConsumeBlock` reads it (`checkArena`) and refuses a player whose session is in a different arena — the range check alone let a hub player at the boundary pop arena blocks. `Suites/Phase3/blockspawner_fills_to_target` asserts the stamp on every block of its pool.

A side effect worth knowing: the Phase 3 suites no longer have to stop the live spawner to isolate themselves. Under the singleton each fixture called `BlockSpawner.stop()` in `setup` and never restarted it, so running a block test left the real arena frozen for the rest of the playtest. They now build their own pool in their own arena id.

### Letter distribution: Scrabble-frequency soft heuristic

Letters are picked from the standard English Scrabble bag (98 tiles). Vowels and common consonants dominate, so a random sample of ~24 blocks will almost always contain spellable words without an explicit "must be spellable" guarantee. This avoids the complexity of a dictionary-bag scan while keeping the arena feel natural.

The frequency table is intentionally separate from `EnergyEconomy.letterValue` — frequency is "how often does this letter appear" while value is "how many points is it worth." They correlate inversely (common letters = low value) but are distinct concepts.

### Color distribution: independently weighted

Color is picked independently from letter, defaulting to uniform 33/33/33. A per-level designer can bias a color scarce (e.g. `{ red = 1, green = 1, blue = 0.3 }`) to make blue spells harder to charge — without touching letter frequencies.

### Auto-refill via CollectionService removed signal

When any tagged `LetterBlock` is removed from CollectionService, the spawner checks if it was one of ours (`active` set lookup, O(1)) and schedules a replacement. This means the arena self-heals regardless of what destroys the block — BlockShoot consumption, admin cleanup, or a rerollAll call.

### Respawn cooldown: one timer per block, not one refill to target

Before 2026-08-08 the refill was `task.defer(maintainCount)`, and `maintainCount` loops until the arena is back at target. Instant refill made a replacement appear in the player's face the moment they shot something, so the refill is now delayed by `respawnDelay`.

Delaying that same call would have been wrong. `_maintainCount` fills *every* missing slot, so with three blocks shot a second apart, the first expiring timer would refill all three at once — two of them a full cooldown early, arriving as a burst. The delayed path therefore calls `_spawnOneIfBelowTarget`, which replaces exactly one block. One destroy queues one timer which produces one spawn, so replacements stay on the clock their own destruction started.

`_maintainCount` is still used, but only by `start()` for the initial fill — the cooldown is about *replacing* blocks, and an empty arena at round start should populate immediately.

The `_activeCount >= targetCount` bound is what makes a stale timer harmless: one surviving a `disable()` / `start()` cycle finds the arena already full and no-ops, so it cannot push the count over target.

**Measured** (2026-08-08 playtest, `BLOCK_RESPAWN_DELAY = 3`): blocks destroyed at t = 0.00 / 1.02 / 2.02 were replaced at t = 3.08 / 4.05 / 5.06 — each 3.03–3.08 s after its own destruction, staggered rather than bursting, ending back at exactly the target count.

Raising the delay thins the arena under sustained fire: steady-state missing blocks ≈ delay × kills-per-second. At 3 s and roughly one kill per second, that is ~3 blocks short of target — barely visible against ~40. A much longer cooldown is a scarcity mechanic, not just polish, and should be tuned against [[design/gameplay-loop]]'s spellability heuristic.

### Spacing (fixed 2026-08-20)

> **Numbers updated 2026-12-30.** Since `2ebbed1` a block is a small orb (`GameConfig.BLOCK_STYLE = "orb"`), and `LetterBlocks.tumbleDiameter()` returns the orb's hitbox: `OrbConstants.HITBOX_DIAMETER_STUDS` 3.4 × `BLOCK_SCALE` 1.5 = **5.1 studs**. The text and table below record the cube fix; their 10.39 is the figure for `BLOCK_STYLE = "cube"`.

Blocks were visibly interpenetrating, and worsening as the arena churned. Two bugs compounded.

**The threshold was smaller than a block.** `GameConfig.BLOCK_MIN_SPACING` was a literal `4` studs while `BLOCK_SCALE = 1.5` made blocks 6 studs wide, so the check passed on pairs that were plainly overlapping. `BLOCK_SCALE`'s own comment asked whoever changed it to update the spacing by hand — a coupling that broke silently the first time it moved.

Spacing is now **derived from the prefab's geometry**: `LetterBlocks.tumbleDiameter()` returns the cube's circumsphere, `edge × BLOCK_SCALE × √3` (10.39 studs at the shipped scale). Two blocks that far apart cannot intersect at *any* orientation. `BLOCK_MIN_SPACING` is retired; `GameConfig.BLOCK_SPACING_CLEARANCE` is a **multiplier** on that diameter, which cannot drift out of step with block size the way a stud literal did.

Why the circumsphere and not the 6-stud edge: [[systems/LetterBlock]]'s animator tumbles blocks on a tilted axis, so a block sweeps a sphere rather than a cylinder. The tumble change raised the required clearance from ~8.5 studs to 10.39 and is what made the latent bug visible.

**The retry loop failed silently in the worst way.** After `MAX_SPAWN_ATTEMPTS` collisions it fell through and spawned at the *last rejected* position — an arbitrary failing candidate, not the least-bad one — with no log. A too-dense arena was indistinguishable from a healthy one until you could see the overlap. `pickSpacedCFrame` now keeps the roomiest candidate seen and warns on exhaustion, naming `BLOCK_SPAWN_DENSITY` as the lever.

Headroom was never the constraint: the shipped arena is 397,600 cu studs holding 40 blocks — 6% fill even at full tumble clearance.

**Verified 2026-08-20** on the server VM, all 780 pairs measured, then 60 blocks churned through the refill path (destroy half, wait out the 3 s cooldown, re-survey ×3):

| | blocks | pairs closer than 10.39 | closest pair |
|---|---|---|---|
| initial fill | 40 | 0 | 10.96 |
| after 20 refills | 40 | 0 | 10.63 |
| after 40 refills | 40 | 0 | 11.04 |
| after 60 refills | 40 | 0 | 11.51 |

No density warnings fired across all 60 spawns.

### Random yaw on spawn

Each block spawns with a random initial Y-axis rotation so a cluster doesn't look grid-aligned before the client animator's per-block phase offset kicks in.

## Tunables (defaults from gameplay-loop)

| Parameter | Default | Source |
|---|---|---|
| Target count | density-computed **per arena** — 40 in the shipped `Default` arena | `GameConfig.BLOCK_SPAWN_DENSITY` × that arena's volume ÷ 1000 |
| Density | 0.1 blocks per 1000 studs³ | `GameConfig.BLOCK_SPAWN_DENSITY` |
| Arena box | shipped: 8 volumes, 397,600 studs³, spanning 219×20×248 and holding 40 blocks · module fallback: 40×8×40, Y 8–16 | `BlockSpawnVolume` tagged parts, grouped by `ArenaId` |
| Color weights | uniform (1, 1, 1) | gameplay-loop § Spawner |
| Min spacing | derived — 5.1 studs for the orb, 10.39 for the cube, at `BLOCK_SCALE = 1.5` | `LetterBlocks.tumbleDiameter()` × `GameConfig.BLOCK_SPACING_CLEARANCE` |
| Respawn cooldown | 3 s per consumed block | `GameConfig.BLOCK_RESPAWN_DELAY`; `0` refills next frame |
| Wildcard frequency | `4` → 4/102 ≈ 3.9% | `STANDARD_WILDCARD_FREQUENCY` in `BlockSpawner/LetterTables.luau`; `0` disables |

### Wildcard rolls

The wildcard (see [[systems/Wildcard]]) is rolled as a **27th letter** against the same cumulative table as the Scrabble bag — weight `4` against the bag's total of `98`. Its color is then **fixed** to `"wild"` rather than rolled, so a star can never masquerade as a reservoir color the player is hunting for.

Scrabble's own ratio is 2 blanks per 98 tiles (≈2%), but blocks here recycle continuously as they're consumed, and that rate left too many arenas with no star visible at all.

## Consumers

- **BlockSpawnerService** (`src/server/BlockSpawner/`) — the server bootstrap.
- **[[systems/BlockShoot]]** (Phase 3) — destroys blocks on hit, triggering auto-refill; since chunk 9 it reads the block's `ArenaId` stamp to refuse cross-arena pops.

## See also

- [[systems/LetterBlock]] — the entity this spawner creates.
- [[systems/EnergyEconomy]] — letter point values (distinct from spawn frequency).
- [[design/gameplay-loop]] — the "Spawner" section that defines density and distribution targets.

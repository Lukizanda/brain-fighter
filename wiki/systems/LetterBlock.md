---
type: system
description: Floating letter prefab — since 2026-12-30 a small glowing orb with one camera-facing letter, restyled 2027-01-02 to match the Toy Box UI (ink rim, Fredoka One); the earlier tumbling cube is still there behind GameConfig.BLOCK_STYLE. Spawn API, color tints, CollectionService tag for the animator, and the spawn-in intro.
updated: 2027-01-02
---

# LetterBlock

The in-world entity the player pops to spell words. In the cube style (see the orb section below for the current look) it is a small Model with a `Cube` BasePart, six SurfaceGuis (one glyph per face), and a colored ParticleEmitter. Two attributes drive everything: `Block.Letter` (the glyph) and `Block.Color` (`"red" | "green" | "blue" | "wild"`). Spawned by [[systems/BlockSpawner]] and consumed by [[systems/BlockShoot]] ([[design/build-plan|Phase 3]] pipeline, shipped).

`"wild"` is the gold wildcard block, whose `Block.Letter` is the ASCII `*` and whose faces render `★`. See [[systems/Wildcard]].

## The orb (2026-12-30)

The user found the cubes jarring and too big on screen. A block is now a sphere, chosen by `GameConfig.BLOCK_STYLE = "orb"`; `"cube"` brings back everything the sections below describe. The code, the tag and the attributes still say "block".

`OrbBody` turns a fresh clone of the cube Template into the orb at spawn, so nothing in the `.rbxl` changed. Numbers live in `OrbConstants` (studs at model scale 1; the arena multiplies by `BLOCK_SCALE` 1.5).

| Part | In the arena | Job |
|---|---|---|
| `Cube` (kept name, now a ball drawn as a flat lens) | 3.6 studs, clear Glass (0.55) | the shell; the animator, tow tether and tests find a block's body by this name |
| `Core` (also a lens) | 3.2 studs, Neon | carries the mana colour |
| `Rim` | 4.1 studs, a 0.08-stud-thin disc part in HUD ink through the ball's middle | the outline every HUD piece has; the ball hides all but its edge. Kept parallel to the screen every frame |
| `Hitbox` | 5.1 studs, invisible | takes the raycast, and is what `tumbleDiameter()` reports, so orbs may stand 5.1 studs apart where cubes needed 10.4 |
| `LetterPlate` (invisible part with the `Glyph` SurfaceGui) | one white Fredoka One letter with an ink stroke, and one hard-edged shine | always upright, so N/Z and M/W cannot be confused |
| `Mana` motes | from the glass, near white to tint | rate and size still follow the letter's value |

**What we learned building it:**
- A letter at a fixed offset along the camera's look direction slides off the ball away from screen centre. `OrbBody.faceCamera` puts it on the line from the ball to the camera every rendered frame, after the camera moves.
- Under streaming the tag arrives before the parts. Looking the glyph up once in `track` missed every orb; the animator now looks until it finds it.
- **Letters stream whole (2026-12-31).** `LetterBlocks.spawn` sets `ModelStreamingMode = Atomic`. Before, 175 of 283 new letters in a stress test reached the client in pieces; a part landing while the spawn-in had the block shrunk (`ScaleTo`) was regrown up to 12.5 times too large. The user saw huge orbs with no letter by the cave doors; oversized invisible tap areas were as common. After: none of 314. Test `letter_streams_whole`.
- A see-through shell without a solid core washes out on the gym's cream walls. Glass also hides particles behind it, hence the motes' `ZOffset`.
- The letter grows with distance (0.78 of its box within 30 studs, 1.1 past 90). At the near size throughout, letters were hard to read at 125 studs.

**Checked:** a reader who had not seen the answers named 54 of 54 letters and colours at about 65 and 125 studs, unsure of six at the far one (Q, G, D, J, I, ★). (This paragraph is about the 2026-12-30 look.) The high-contrast palette, hover, gate-key and spore looks were checked by screenshot. The shell, core and halo cost about 15 draw calls in one lobby view (91 against 76). Phase3 suite 31/31. **Not checked:** a boss fight, a duel, a phone, and the spawn-in fade of the new layers.

### The Toy Box restyle (2027-01-02)

With the HUD rebuilt as Toy Box ([[design/ui-visual-direction]]), the orb was the odd one out: Gotham letter, tinted outline, soft halo. From captures of today's orb and three variants beside it, near and at 124 studs, the user picked **B, the glow ball**: same size, same hitbox, the glowing core kept, the ForceField halo replaced by an ink rim, and the letter in Fredoka One. Font and ink come from `HudTheme`, so the orb and the buffer tile it becomes stay the same letter.

Turned down: **A, a solid glossy ball**, because red and gold go dull in the gym's shade (only Neon ignores the light); **C, an ink plate behind the letter** like the tile's, because it leaves only a ring of mana colour, the same fault a plate had on 2026-12-30.

- **The rim is a part, not a gui.** It first shipped as a BillboardGui disc fitted to the ball's outline by math. The user saw it come loose from orbs toward the sides of the screen, with the ball jittering inside it: the engine does not draw a billboard exactly where the math says. It was then turned square to the line of sight; since the lens change below it is parallel to the screen instead.
- **The ball is a lens, so it stays round near the sides (2027-01-02).** The user saw orbs go slanted and long toward the screen edges. That is the camera's perspective: at the default 70 degree field of view a true sphere is drawn 1.6 times longer at the side edge of a 16:9 screen, 1.7 in the corner. A flat circle parallel to the screen is not stretched at all. So shell and core carry a `SpecialMesh` sphere squashed to `LENS_DEPTH_SCALE` 0.2, and `OrbBody.faceCamera` pivots the whole block to the camera's rotation each frame (not toward the camera's position, which would stretch again). Worst stretch now 1.04. The parts are still balls and the hitbox is unchanged. Turned down: a narrower field of view, which zooms the whole game in and only softens it. Test `orb_round_on_screen`; it checks the math, not the screen. The animator no longer spins an orb, so `faceCamera` is the only writer of its rotation. Seen in the lobby: an orb 11 studs away in the corner of the screen is a round disc with an even rim, and 2,295 readings with the camera turning stayed parallel to it. **Not checked:** a boss fight, a duel, a phone.
- **The letter is on a part too (2027-01-02).** The user saw letters jitter in their orbs. Roblox draws a `BillboardGui` only at whole pixels, so the letter waited and jumped while the ball glided: recorded with the camera still, the old letter was drawn at 24 heights in 239 frames, the new one at about 160. A billboard no code moves jumped the same. The letter and shine are now a SurfaceGui on an invisible plate, `LetterPlate`. Its canvas density, `GLYPH_PIXELS_PER_STUD` 40, is not free to raise: `TextScaled` stops at text size 100, and at 100 per stud every letter came out a third too small. Side by side with the old label at 125 studs it is at least as readable, and better centred; near by its edges are slightly softer. With 40 orbs on screen: 90 draw calls instead of 130, and 0.63 ms of script a frame instead of 0.36 (desktop). **Not checked:** a boss fight, a duel, a phone.
- **An inside-out sphere does not work as an outline.** A `SpecialMesh` of type Sphere with a negative scale still draws its outside and hides the ball.
- **Every round Frame is one draw call per orb**, so there is one highlight and not two (40 fewer with 40 orbs on screen). The rim part costs no measurable draw calls: 40 orbs add 162 with it and without it. The old look added 166 (measured in Edit, the new one in play).
- **Fredoka One against Gotham Heavy:** about as readable at 65 and 124 studs. Weakest is Q, whose tail is smaller, so far away it is closer to an O.
- **Gate keys:** the halo used to show the colour around a key's gold fill. Without it a red key in reach read as orange, so `KeyConstants.FILL_TRANSPARENCY_NEAR` went from 0.45 to 0.75.
- Bomb letters, the letter on a cracked wall and the charge label moved to the same face.

**Checked 2027-01-02:** full suite 287/287; lobby on desktop and an iPhone in the Device Simulator; a boss fight with its gate keys; the high-contrast palette; popping into the buffer. The arena haze mutes far orbs, the old look as much as the new. **Not checked:** a duel, a real phone, the restyled bomb and wall letters in play, a blind reading test of Q and O.

## Anatomy (cube)

`ReplicatedStorage.Shared.LetterBlocks.Template` is the canonical Model every block is cloned from:

```
Template (Model)         ← src/shared/LetterBlocks/Template/init.meta.json (Rojo)
└── Cube (Part)          ← MCP-managed (persisted in BrainFighter.rbxl)
    ├── Face_Front       ← SurfaceGui + TextLabel "Letter"
    ├── Face_Back        ← SurfaceGui + TextLabel "Letter"
    ├── Face_Top         ← SurfaceGui + TextLabel "Letter"
    ├── Face_Bottom      ← SurfaceGui + TextLabel "Letter"
    ├── Face_Left        ← SurfaceGui + TextLabel "Letter"
    ├── Face_Right       ← SurfaceGui + TextLabel "Letter"
    └── Mana (ParticleEmitter)
```

The Cube + its 6 SurfaceGuis + ParticleEmitter are MCP-managed: they were created via `execute_luau` in Studio, persist in `BrainFighter.rbxl`, and survive Rojo sync because `Template/init.meta.json` sets `ignoreUnknownInstances: true` (see [[reference/rojo]]).

Why a single Part instead of a multi-part Model? The cube IS the block — no rig, no socketed accessories. One Part is the cheapest possible representation, and SurfaceGuis live on it directly (no Adornee plumbing needed when the GUI's parent is the BasePart it adorns).

The Cube properties: `Size = 4×4×4`, `Anchored = true`, `CanCollide = false`, `CanTouch = false`, `CanQuery = true` (raycasts hit it — BlockShoot relies on this), `Massless = true`, `Material = Plastic`, `TopSurface/BottomSurface = Smooth`. `Template.PrimaryPart = Cube` so `Template:PivotTo(...)` (used by `spawn`) targets the visible body.

## Files

- `src/shared/LetterBlocks/init.luau` — module: spawn / applyVisualState / constants.
- `src/shared/LetterBlocks/Template/init.meta.json` — Template Model, `ignoreUnknownInstances`, default attributes (`Block.Letter = "A"`, `Block.Color = "red"`).
- `src/client/LetterBlockAnimator.client.luau` — CollectionService Heartbeat loop: bob 0.5 studs / 1.5 s period, tumble 28 deg/s about an axis tilted 20° off vertical, per-block phase offset and tilt bearing, distance-bucketed culling, and the spawn-in intro. Blocks outside the camera's view (`Shared/Vfx/ViewCone`) hold still and their letters are not turned, unless they are spawning, towed or ward letters. A block the server moves must publish its position (`Block.TowPosition`, `Block.WardPosition`): the animator owns the pivot on the client; numbers in [[design/performance-plan]].
- `BrainFighter.rbxl` (not under Rojo) — holds the MCP-created Cube + SurfaceGuis + ParticleEmitter children of `Template`. Saving the `.rbxl` is what persists them.

## Behavioural verification (2026-05-14 playtest — superseded)

> The yaw figures below are **historical**. The animator span the block about Y at 6 deg/s until 2026-08-20; it now tumbles at 28 deg/s about a tilted axis. See § Face treatment and tumble.


Spawned a block at `(0, 12, 0)` via MCP `execute_luau`, sampled `block:GetPivot()` at three timestamps:

| t (s) | Y position | Yaw |
|---|---|---|
| 0.0 | 12.000 | 0° |
| 0.5 | 12.046 | 3° |
| 1.0 | 12.408 | 6° |

Yaw advances at exactly **6°/s**, matching `ROTATION_DEGREES_PER_SECOND`. Y bobs sinusoidally around the spawn baseline — the first 1 s captured climbs from `12.000` toward the wave's peak at `12 + 0.5 = 12.500`. Edit-mode spot check earlier confirmed the cube tint, the 6 face SurfaceGuis with white-stroked letters, and the PrimaryPart wiring read correctly across red/green/blue colors.

## API

`require(ReplicatedStorage.Shared.LetterBlocks)` returns the module table.

| Member | Type | Notes |
|---|---|---|
| `.spawn(letter, color, cframe, parent?)` | `(string, "red"\|"green"\|"blue"\|"wild", CFrame, Instance?) -> Model` | Clones Template, sets attributes (letter via `Wildcard.normalize`), applies tint to `Cube`, updates SurfaceGui TextLabels + ParticleEmitter color, tags with `"LetterBlock"`, parents. |
| `.applyVisualState(block)` | `(Model) -> ()` | Re-runs the visual pass from current attributes. Idempotent. |
| `.TAG` | `string` | `"LetterBlock"` — the CollectionService tag the animator listens for. |
| `.LETTER_ATTRIBUTE` | `string` | `"Block.Letter"`. |
| `.COLOR_ATTRIBUTE` | `string` | `"Block.Color"`. |
| `.COLOR_TINTS` | `{ [string]: Color3? }` | Alias of `Colors.PALETTES.default` since 2026-09-20 — red `#dc2626`, green `#16a34a`, blue `#2563eb`, wild `#eab308`. Server-side readers only; `applyVisualState` draws through `Colors.tint`, which follows the player's palette on the client ([[systems/Settings]]). |
| `.Template` | `Instance` | The Template Model under the module script. |

Since 2026-12-30 a colour outside the palette types as `nil` from
`COLOR_TINTS`, and `applyVisualState` uses the default letter or colour when the
attribute is missing or not a string. `LetterBlockAnimator` has `enable()` /
`disable()` / `destroy()` (bound to `script.Destroying`); `disable()` settles any
intro still playing.

## Color tints

> **2026-09-20:** the tints moved to `Colors.PALETTES` so the block faces, buffer tiles and spell-menu discs share one table, switchable to a colour-blind-safe (Okabe–Ito) palette from the settings panel. `applyVisualState` reads `Colors.tint(color)`; `SettingsController` re-applies it to every tagged block on a switch, and to blocks arriving later while a non-default palette is active. Everything below about *value* vs *hue* still holds for both palettes. See [[systems/Settings]] § Letter palette.

The three reservoir values used everywhere color is rendered in the game, plus gold for the wildcard:

| Color | Hex | Notes |
|---|---|---|
| red | `#dc2626` | matches HUD reservoir bar, spell-roster color split |
| green | `#16a34a` | same |
| blue | `#2563eb` | same |
| wild | `#eab308` | [[systems/Wildcard]] — **not** a reservoir color; deliberately off-palette so a ★ is spottable in a field of blocks |

Wired into the Cube's `Color`, every SurfaceGui-driven label tint, and the ParticleEmitter's `ColorSequence`. If you ever expand the palette, change `COLOR_TINTS` here in one place — [[systems/EnergyReservoirs]] enforces the same set on its side (reservoir colors only; it never sees `wild`).

The face label goes through `Wildcard.toDisplay(letter)`, so a wildcard's stored `*` renders as `★` while every other letter passes through uppercased.

**These tints are not usable as an outline colour on the block itself.** The Phase 5.7 hover affordance tried it and the highlight was invisible: an outline drawn in the block's own tint has no contrast against the block, and it fails for all four tints simultaneously because each tint *is* the colour of the block wearing it. Anything that has to read *against* a block needs an off-palette colour — the hover outline uses white. See [[systems/BlockShoot]] § Hover affordance.

Refined 2026-08-20: the constraint is on *value*, not on hue. A tint driven far enough toward black (72 % for the face border, 84 % for the panel) reads fine against its own block and keeps colour identity — a red block's edge is deep maroon, not the same black as a blue one's. What is unusable is the tint at full saturation. Note the remaining budget: white and grey are spoken for by the hover and out-of-reach cues, so any *permanent* mark on a block has to be dark, or it steals the hover cue's only channel.

## Face treatment and tumble (2026-08-20)

Blocks read as flat floating swatches: a saturated cube has no silhouette against the skybox, and a white glyph on a saturated fill loses to the fill. Four changes, all driven from `applyVisualState` so they are versioned in Rojo rather than authored into the `.rbxl` Template.

**Border.** A `UIStroke` inside each face SurfaceGui, coloured with the block's tint driven 72 % to black. *Not* a `Highlight` per block — the engine renders a bounded number (~31) and the arena holds 40, the same budget that makes [[systems/BlockShoot|BlockTapController]]'s hover highlight a reused singleton. A face the camera cannot see is not drawn, so what renders is exactly the visible silhouette (confirmed by measurement — see § Costs).

Thickness is **not** a constant — see § Border thickness is distance-scaled. It shipped as one on 2026-08-20 and did not work.

**Panel + glyph inversion.** A dark plate (tint → 84 % black) inset in each face, with the glyph lightened toward white by 75 % instead of plain white — a red block's letter reads hot red, a blue one's icy blue. The cube body deliberately stays saturated: darkening it would collapse body and border to the same value, and the border cannot be lightened to compensate because white and grey are the hover and out-of-reach cues. The surviving colour ring between panel and border is what still reads once the glyph is too small to resolve.

**Value tell.** The `Mana` emitter's rate (6 → 26) and spark size (0.24 → 0.62) scale continuously with `EnergyEconomy.letterValue`, so a Q looks worth ten times an E. Continuous rather than banded into rarity tiers — the Scrabble values already are the scale, and a threshold here would invent a second one free to drift. `letterValue` returns **0** for a wildcard (it has no fixed value); `tellValueFor` pins it to the maximum instead, or the most valuable block in the arena would render as the dullest.

**Tumble.** 6 deg/s → **28 deg/s**, about an axis tilted 20° off vertical with a per-block bearing. A vertical spin sweeps the same four side faces past the camera forever and keeps top and bottom permanently hidden; a tilted one gives every face a turn. The bearing is rolled once at track time, like the bob phase, so a field does not turn as one mechanism.

### Two engine facts this depends on

`Model:ScaleTo` treats these properties differently, and the difference is load-bearing:

| Property | Scaled by `ScaleTo`? | Consequence |
|---|---|---|
| `SurfaceGui.PixelsPerStud` | yes, **inversely** (50 → 33.3 at 1.5×) | face canvas is a constant 200×200 px at any `BLOCK_SCALE` |
| `UIStroke.Thickness`, `UDim` offsets | no | border thickness needs no scale correction — and combined with the row above, `BLOCK_SCALE` cancels out of `borderThicknessFor` entirely |
| `ParticleEmitter.Size` | yes (it is a length) | spark size **must** be multiplied by the current scale |

`spawn()` applies the visual state *before* scaling, so `applyValueTell` takes `block:GetScale()`: at spawn it is 1 and `ScaleTo` multiplies afterwards; on an idempotent re-apply the block is already scaled and nothing multiplies again. Writing the bare constant would make a re-applied block's sparks shrink by `BLOCK_SCALE` against a freshly spawned one.

`LetterBlocks.tumbleDiameter()` (`edge × BLOCK_SCALE × √3` = 10.39 studs shipped) exists because [[systems/BlockSpawner]] needs the sweep radius for spacing. It lives here because it is a fact about the prefab's geometry — see that page for the overlap bug the old hand-set constant caused.

## Border thickness is distance-scaled (2026-08-20)

A canvas pixel is a fixed fraction of the face, so a constant `UIStroke.Thickness` has a width **on screen** that falls off with distance like everything else. Measured at 1536×660, FOV 70, against a 12 px stroke on the 200 px canvas:

| Camera distance | Face height | Border width |
|---|---|---|
| 40 studs | 70.7 px | 4.24 px |
| 90 studs | 31.4 px | 1.89 px |
| 130 studs | 21.8 px | 1.31 px |
| 180 studs | 15.7 px | **0.94 px** |
| 250 studs | 11.3 px | **0.68 px** |

Below ~1 px a line is sub-pixel and renders intermittently on subpixel coverage — and these blocks tumble at 28°/s, which changes each face's projected angle every frame. So the border flickered in and out on distant blocks. **That is the "one frame showed a face without its border" observation: reproducible, not a stray frame, and not a render budget.**

The severity came from the arena being 219×20×248 studs, not the 40×8×40 in the config comments (that is only the fallback; real bounds come from tagged `BlockSpawnVolume` parts). Profiled by viewer position, the fraction of blocks with a solid (≥2 px) border was **8 % from the arena centre and 0 % from the player spawn**. The border's stated job is the silhouette at distance, and distance was exactly where it stopped drawing.

**The fix.** `LetterBlocks.borderThicknessFor(distance, pixelsPerStud, fov, viewportHeight)` returns the canvas thickness that renders as `BORDER_TARGET_SCREEN_PIXELS` (5.5 — what the old 12 px measured at ~30 studs, so near blocks are unchanged). `LetterBlockAnimator` drives it per block from **camera** distance, rounded and only written on change, on the same rolling bucket as the transform but deliberately *not* behind the transform's cull gate — that gate freezes distant blocks, which are precisely the ones needing correction as the camera approaches.

The cube edge cancels out of the derivation, so neither the cube size nor `BLOCK_SCALE` appears in it: `ScaleTo` drives `PixelsPerStud` inversely to the part and the two exactly offset. That is deliberate — a hand-maintained coupling to `BLOCK_SCALE` in this very system is what produced the [[systems/BlockSpawner]] overlap bug.

**Clamped [6, 20], and the ceiling is geometry, not taste.** The stroke spans 0..T from the canvas edge and the panel starts at 26 px, so T ≥ 26 buries the panel — and the ring of block colour between border and panel is the only thing carrying red/green/blue once the glyph is too small to read, which is *which reservoir the letter feeds*. 20 keeps a 6 px ring. The cost: the target width only holds to ~51 studs, beyond which the border still thins — but from 20 px instead of 12, a 67 % wider edge at every range past it. Solid range goes **85 → 141 studs**; 180 and 250 come back out of sub-pixel. A block at 314 studs is still 0.90 px, which is only reachable from outside the arena.

`applyBorderThickness` writes thickness and the frame's inset together because they are one setting: the stroke is centred on the frame's edge, so the frame must be inset by exactly the thickness or the stroke lands half outside the canvas and gets clipped.

### Costs — measured 2026-08-20

Measured with `Stats.RenderBreakdown` and `Stats.FrameRateManager`, which report per-frame **counts** and so are immune to Studio's frame pacing. 40 blocks, all on screen, quality pinned to Level21:

| | faces on | faces off | cost |
|---|---|---|---|
| UI draw calls | 121 | 1 | **+120** |
| Batches | 233 | 113 | +120 |
| UI triangles | 7,598 | 10 | +7,590 |
| Render thread | 3.65 ms | 3.37 ms | ~0.3 ms *(below the instrument's noise)* |

**The cost metric is visible faces, not instances.** 121 draws ÷ 40 blocks = 3.0, exactly the most faces of a cube a camera can see: culling is already exact and complete, and the 1,200-instance figure is not what the renderer charges for. Hiding any *single* element (border, panel, or glyph) left draws at 121 — a face's contents batch into one draw call, so the decoration is nearly free and only the face count matters. Per visible face: ~36 triangles of border, ~22 of glyph, ~4 of panel.

Draw count is flat across camera distance out to 350 studs and flat across every quality level from Level01 to Level21. **Verdict: not a performance concern**, and the previously-proposed lever ("decorate fewer faces per block") would not have helped.

Two corrections to the record this replaces. The earlier A/B that "read 15.0 fps in every condition" was not floor-limited — 15.0 was a *ceiling*: `RenderAverage` sat at exactly 66.668 ms (1/15 s) while `RenderThreadAverage` was 2.4 ms, i.e. the renderer did 2.4 ms of work and slept for 64. All three conditions were above the cap, which is why they tied. And SurfaceGui culling is **not** quality-dependent: an apparent 88 → 119 draw jump when quality was raised turned out to be a camera move made in the same step.

**Still open:** `borderThicknessFor` is pure and would suit a `__tests` suite, but `LetterBlocks` has none and adding one means wiring a new suite into the TestRunner. The live animator path (Heartbeat driving thickness in a running game) is verified by construction and by an Edit-mode replay of the same computation, not by a playtest — Studio's play mode was wedged in the MCP proxy during the session that made the change.

## CollectionService tag → animator

`spawn` calls `CollectionService:AddTag(block, "LetterBlock")` before parenting. The client animator (`LetterBlockAnimator.client.luau`) listens via `CollectionService:GetInstanceAddedSignal("LetterBlock")` and tracks each block in a Heartbeat loop. Each block draws a random phase offset on track so a cluster doesn't bob in unison — looks more organic.

This is a one-way contract: blocks tag themselves, the animator just watches the tag. No direct require, no init-order coupling.

A *read-only* observer (analytics, an audio cue) can safely add its own `GetInstanceAddedSignal` with no edits here. Anything that **writes** a block's transform, scale, or transparency must go inside the animator instead — it already writes all three every frame, and a second writer would fight it. See [[concepts/SingleOwnership]].

## Spawn-in intro

The spawner refills the instant a block is consumed, so before 2026-08-08 a replacement snapped into existence at full size next to the one the player had just shot. It read as a pop-in glitch rather than an arrival.

The animator now plays a ~0.45 s intro on every block that arrives *after* the client has started:

| Channel | Curve | Range |
|---|---|---|
| `Model:ScaleTo` | damped spring — overshoot, dip under, settle | 8 % of final scale → final (peaks ~21 % over, dips ~4 % under) |
| `Cube.Transparency`, `TextTransparency`, `TextStrokeTransparency` | `Quad` / `Out` | 1 → the value the block replicated in with |
| `Mana` ParticleEmitter | — | `Enabled = false` for the intro, restored on settle |

### The spring curve

Scale rides an explicit damped harmonic rather than a built-in easing style:

```
y(t) = 1 - e^(-decay*t) * cos(omega*t)
omega = pi * INTRO_SPRING_HALF_CYCLES
decay = -ln(INTRO_SPRING_OVERSHOOT) * omega / pi
```

`y(0) = 0` and `y(1)` lands on ~1. Two tunables:

- **`INTRO_SPRING_OVERSHOOT`** (0.20) — how far the first peak goes past the settle point. The `decay` derivation solves the envelope at `omega*t = pi` for exactly this value, so the constant means what it says instead of being whatever the math happened to produce.
- **`INTRO_SPRING_HALF_CYCLES`** (3) — how many times the curve crosses the settle point. 1 degenerates to a single Back-style overshoot; 5+ reads as rubber rather than weight.

`Enum.EasingStyle.Back` was the first cut and does overshoot, but its magnitude is a fixed engine constant (~10 %) and it crosses once. Neither is tunable, and springiness needs both dials — hence the explicit curve.

Two consequences worth knowing:

- The realized overshoot is slightly under `INTRO_SPRING_OVERSHOOT` because scale lerps *from* `startScale`, not from zero. At the shipped constants that's 20.9 % measured against a 20 % nominal.
- `y(1)` carries a residual envelope of about +0.7 %, so the curve approaches the settle point from above. That is 0.012 studs at the shipped block scale, and `settleIntro` writes the exact final value anyway.

Details that matter:

- **Duration is jittered ±15 %.** One consumption triggers one refill, but a joining player can receive a whole arena at once; identical durations would read as a single synchronised inflate.
- **Blocks already tagged when the script starts do not intro.** They're a settled arena, not an arrival — introing them would inflate the whole field in a joining player's face.
- **Frame zero is applied synchronously in `track`**, not on the next Heartbeat. One frame at full size and full opacity is exactly the snap the intro exists to remove.
- **The intro opts out of distance culling.** Holding a pivot still for whole frames is invisible on a settled block and very visible on one mid-pop.
- **Final values are captured per instance**, not assumed zero, so the intro restores whatever the prefab authored.
- **Scale is clamped on the low end only.** The spring is *supposed* to exceed 1; `Model:ScaleTo` rejects zero and negatives.
- **Opacity resolves at 45 % of the duration**, just past the spring's first peak — the block is solid by the time it is at its biggest, so the ring-down reads as weight rather than as the block still arriving.
- **Purely cosmetic.** The server knows nothing about the intro, so a mid-intro block is shootable like any other. Gating `CanQuery` would desync client and server on a block the player can see but not hit.

### Verification (2026-08-08 playtest)

Client-VM sampling via `execute_luau` with `datamodel_type = "Client"`, destroying blocks server-side on a timer and reading the replacement's local property values each Heartbeat. Server logs cannot verify this — the scale and transparency writes happen only on the local VM (see the VFX rule in `CLAUDE.md`).

| t (s) | scale | vs. final | cube T | text T |
|---|---|---|---|---|
| 0.015 | 0.422 | −71.8 % | 0.839 | 0.839 |
| 0.132 | **1.813** | **+20.9 %** (peak) | 0.138 | 0.138 |
| 0.215 | 1.566 | +4.4 % | 0.000 | 0.000 |
| 0.299 | **1.438** | **−4.1 %** (dip) | 0.000 | 0.000 |
| 0.483 | **1.500** | 0.0 % (settled) | 0.000 | 0.000 |

Against a `GameConfig.BLOCK_SCALE` of 1.5, the measured curve peaks at +20.9 % and dips to −4.1 % before landing exactly on 1.500 — matching the offline prediction of +20.6 % / −4.1 % to within a fifth of a percent. All three transparency channels move in lockstep and reach zero at t ≈ 0.215, just past the peak. The emitter re-enables on the settle frame.

Two dials worth reaching for when tuning: `INTRO_SPRING_OVERSHOOT` for how hard it pops, `INTRO_SPRING_HALF_CYCLES` for how much it rings. Both are cheap to predict offline — the curve is 3 lines of math — so check the shape numerically before spending a playtest on it.

Two dead ends worth not repeating: MCP `execute_luau` calls issued in one message **serialize rather than run concurrently**, and a `task.delay`-scheduled trigger fires before a follow-up Client call can arm its listener. Schedule a *repeating* server-side trigger, then arm the client sampler.

## Why the animator runs on the client

Blocks are server-spawned but their motion is purely cosmetic. Animating server-side would replicate every CFrame update across the wire 60 times a second per block — pure waste. The client animator is deterministic from the block's identity, so every player sees a slightly different phase but the same wobble shape, which is fine.

## Consumers

- **[[systems/BlockShoot]]** (Phase 3 / NIM-12) — the shoot/click handler that detects a hit on a tagged block, reads `Block.Letter` + `Block.Color`, calls `:append(letter, color)` on the player's [[systems/WordBuffer]], and destroys the block.
- **[[systems/BlockSpawner]]** (Phase 3 / NIM-9) — picks letters from Scrabble-weighted letter tables (not from [[systems/Dictionary]]; word kits use a curated list) and places blocks in the arena.

## See also

- `wiki/design/build-plan.md` — Phase 3 sequencing (LetterBlock template → BlockSpawner → BlockShoot).
- [[reference/rojo]] — why the Template uses `init.meta.json` with `ignoreUnknownInstances` rather than declaring children in JSON.
- [[systems/WordBuffer]] — where `(letter, color)` pairs flow once a block is consumed.
- [[systems/EnergyReservoirs]] — same color vocabulary on the receiving side.

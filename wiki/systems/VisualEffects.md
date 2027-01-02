---
type: system
description: Visual effects — particle effects for spell casts/impacts (the caster's client predicts the cast cue off SpellResolved; the authoritative run broadcasts cast + impact cues over the one VfxBroadcast → WorldVfxEvent lane), projectile bodies and trails, persistent status visuals (shield / freeze / burn / charge orb) bound by one shared CharacterAttributeWatcher, boss windup telegraphs, UI feedback animations, and per-color theming. Core and the block-pop collect stream are shipped; most of the planned PERF guardrails are not (unenforced budget keys removed 2026-12-30, work open).
status: implemented
updated: 2027-01-02
---

# Visual Effects

> **Implementation status (2026-06-05).** The world-VFX core shipped — but with different module names than the plan below describes. Read this banner first; treat the rest of the page as the original design plan, accurate in intent but stale on specifics.
>
> **What exists on disk:**
> - `src/shared/Vfx/VfxConfig.luau` — `COLORS`, `SFX` (sound asset ids), `EFFECTS` (cast t1–t4 red, t1–t3 blue, **t1–t3 green**, `impact_damage/heal/freeze/shield/knockup/wall/buff`, **`shield_block`**, **`shield_break`**, **`impact_damage_t2`/`impact_damage_t3`**, `projectile_red_t1/t2/t4`, **`projectile_boss_fireball`**, **`projectile_boss_bolt`/`projectile_boss_arcane_bolt`**, **`aoe_boss_groundslam`**, **`projectile_destroy`**, **`wall_rise_rumble`/`wall_rise_dust`** — 2026-08-04: every `EFFECTS` entry now carries an audible `sound`, none left `UNSET`; 2026-11-28: those sounds are the synthesized ones, and `boss_*`, `scramble_*`, `teleport_*`, `dash`, `roll`, `collect_stream` entries were added, see [[systems/AudioSFX]]), and a `PERF` table.
> - `src/shared/Vfx/LoopSound.luau` — a looping sound that lasts as long as a status (burning, shield); `src/client/Vfx/SfxPreloader.client.luau` fetches every `SFX` id at client start.
> - `src/shared/Vfx/spawnEffect.luau` — **the shared spawn engine** (cast/impact/projectile), used by *both* the client `VfxController` and `SkillDelivery`. The plan's inline `VfxController.spawnCast/spawnImpact` methods were never built that way.
> - `src/client/Vfx/VfxController.client.luau` — **the prediction layer**: listens on the `CastAction/Remotes/SpellResolved` BindableEvent (no `CastAction` require) and draws the caster's cast cue on the frame they cast, via `SkillVisuals.spawnCastCue`. Nothing at the target. (Refactor chunk 7, 2026-09-08; it used to also predict impact bursts and relay both through a client-trusted remote — see § Architecture below.)
> - `src/shared/Vfx/VfxBroadcast.luau` + `src/client/Vfx/WorldVfxController.client.luau` — **the server's only legal way to make a player see or hear something** (2026-08-04), and since chunk 7 the *only* cross-client VFX lane. Kinds: `point`, `attached`, `beam`, `collect`, `shockwave`, `projectile`, `lob`, `telegraph` (`telegraph` added by chunk 10, 2026-09-11, which retired `BossWindupEvent`). See § "Nothing player-facing runs on the server" below.
> - `src/shared/Vfx/Remotes/WorldVfxEvent.model.json` — the one remote. `BroadcastSpellVfx`, `SpellVfxEvent`, `ProjectileVfxEvent` and `server/Vfx/VfxBroadcastService` were deleted 2026-09-08; `Boss/BossEvents/BossWindupEvent` and `client/BossWindupClient` followed on 2026-09-11 (refactor chunk 10) — the windup telegraph is now a `telegraph` payload on this lane.
> - `src/shared/Vfx/CharacterAttributeWatcher.luau` — **the binding half of every attribute-driven status visual** (chunk 10). One factory the five status controllers share (Freeze, Inferno, Shield, ChargeOrb, and `ArrivalProtectionVfxController` — the gold bubble driven by the `_protectedUntil` attribute, owned by [[systems/Health]]): rig table keyed by Model, cached Humanoid, both exits (`Humanoid.Died` + `AncestryChanged`), the `initial` refresh a late joiner needs, and the tagged-rig retry for a rig tagged before its Humanoid is parented. `enable()` / `disable()` / `destroy()`; `disable()` detaches every rig so the handlers take their geometry off. It holds the **one** `Skills` require left in `src/shared/Vfx` (`SkillConstants`, for `DAMAGEABLE_TAGS`) — see § "The Vfx layer does not depend on the Skills layer".
> - `src/shared/Vfx/MotePath.luau` — the curved flight of a mote toward a *moving* destination (quadratic Bézier, bowed control point in a random roll, per-mote flight jitter), shared by `ChargeOrbVfx` and `collectStream`, which each had their own drifting copy. The numbers (ring radius, size, curve amount, flight length) stay with the callers: the two effects are not supposed to look the same.
> - `src/shared/Vfx/CosmeticProjectile.luau` — the *seen* projectile, launched by `WorldVfxController`'s `projectile` handler (the former `ProjectileVfxController` was folded in). The authoritative shot is server-simulated and invisible; each client replays the broadcast launch parameters locally so a blocked shot dies on the shield bubble rather than ~12 studs short of it. See [[systems/SkillPipeline]] § "Projectile visuals are client-local". Since 2026-08-10 it also builds the shot's *body* (sphere or stretched comet head, Trail, light) from **`VfxConfig.PROJECTILE_BODIES`** — see § "Projectiles" below.
> - `src/shared/Vfx/StatusVisuals/FreezeVfx.luau` — the freeze ice-shard status visual (see [[systems/SkillPipeline]] § VFX Layers).
> - `src/shared/Vfx/StatusVisuals/InfernoVfx.luau` + `src/client/Vfx/InfernoVfxController.client.luau` — the burning-rig flames (2026-08-08). Attribute-driven off `_burning`, like ShieldVfx. Parents `ParticleEmitter`s straight onto every limb over `MIN_PART_VOLUME` rather than welding Parts, which is what makes the fire *engulf* the rig instead of being a bonfire it stands in — a ParticleEmitter parented to a BasePart inherits that part's volume for its Sphere/Surface emission shape.
> - `src/shared/Vfx/ScreenImpact.luau` — the screen-space lane (2026-08-08): warm `ColorCorrectionEffect` + `BlurEffect` in `Lighting`, plus a camera shake via `Humanoid.CameraOffset`. Deliberately **not** `Camera.CFrame` — the default Roblox camera scripts own that and rewrite it every frame. **Skipped outright when the player's Reduced-effects setting is on** (2026-09-20, [[systems/Settings]]); `spawnEffect` honours the same flag by dropping lights and scaling every `emitCount` by `PERF.reducedVfxEmitScale` (0.5).
> - `src/shared/Vfx/StatusVisuals/ShieldVfx.luau` + `src/client/Vfx/ShieldVfxController.client.luau` — the absorb-shield bubble. Unlike FreezeVfx it is **attribute-driven**: the controller watches `_shield` on each player character rather than being called from an effect handler, which is what gets it cross-client replication without a broadcast. See [[systems/SkillPipeline]] § "Shield — the bubble reads the attribute, not the cast".
> - `src/shared/Vfx/StatusVisuals/ChargeOrbVfx.luau` + `src/client/Vfx/ChargeOrbController.client.luau` — the hold-to-charge orb (2026-08-12, [[systems/ChargeCast]]). Copies ShieldVfx's `start`/`update`/`stop` shape and its `_chargeColor` / `_chargeTier` attribute wire, and is the first persistent visual that must be *grown* while it runs. **It cannot be a `spawnEffect` entry**, and the reason is worth pinning: `spawnEffect` returns nothing, hands every instance it makes to `Debris` with a duration fixed at author time, and its only sustained branch is a `task.delay` that flips `Enabled = false`. A charge has no author-time duration and needs a handle. The mote halo's *look* still lives in `VfxConfig` as `charge_motes_<colour>` (rate-based `EmitterSpec`, resolved by `VfxConfig.resolveChargeMotesId`); only its lifetime is owned by the module. The converging mote Parts fly `MotePath`'s quadratic-Bézier curve — shared with `collectStream` since chunk 10 rather than copied from it — with the orb as the destination and a ring around the caster as the source. Since chunk 10 the module also takes its two gameplay facts as **inputs** (`ChargeInputs`: the roster's top tier, and this colour's spell name per tier) instead of requiring `SpellRegistry`; `SpellMenuGui` builds them for the caster's own orb and `ChargeOrbController` for everyone else's. A third layer arrived the same day: a `BillboardGui` **name label** over the orb, popping in on each tier crossing and dissipating on release — parented to the head rather than the orb, because its dissipate has to outlive the orb's release flash. It is the project's only world-space text and its `AlwaysOnTop` is deliberately off (see [[systems/ChargeCast]] § The name label).
>
> **The only *sustained* emitter in the project.** Every other `EFFECTS` entry is a burst. `ChargeOrbVfx` therefore budgets explicitly rather than leaning on a global emitter cap (`PERF.maxEmitters = 32` was never enforced; key removed 2026-12-30): `MOTE_EMITTER_CAP = 6` concurrent halos and `MOTE_PART_CAP = 48` live mote Parts across every charging player on the client. Past either cap the orb keeps drawing and the layer degrades — flavour is lost, the tell is not. Measured 0 orphaned orbs / motes / halo attachments after 20 charge cycles.
>
> **Does NOT exist (fictional in the plan below):** `UiVfxController` (UI VFX live inline inside the HUD builders, not a standalone module), `src/shared/Vfx/init.luau` barrel, and `src/shared/Vfx/Templates/` (the `VfxTemplates` folder is Studio/MCP-managed, not Rojo `.model.json`).
>
> **Corrected contract facts:** the `impactEffectIds` / `MAX_TIER` / `MAX_IMPACT_EFFECT_IDS` relay contract described below went with `VfxBroadcastService` in refactor chunk 7 — `VfxBroadcast` messages carry one `effectId` per `kind` (`point` / `attached` / `beam` / `collect` / `shockwave` / `projectile` / `telegraph`), and the cast tier is validated by [[systems/SpellCastService]] through `SpellRegistry.getSpell` (`MAX_ENABLED_TIER = 3` since T4 was parked 2026-09-23). Lifetime cleanup is **`Debris:AddItem` only** today — the §"PERF guardrails" cap/evict/throttle table and the `"VfxInstance"` Heartbeat sweep are **not implemented**. Of `PERF`, only `allowLights` (read by `spawnEffect`, `CosmeticProjectile`, `ChargeOrbVfx`, `InfernoVfx`), `reducedVfxEmitScale` (read by `spawnEffect` when Reduced effects is on) `maxBlockPops` (the stream cap in `collectStream`) and `maxSolidPieces` (`SolidBurst`) are read anywhere; `maxEmitters`, `maxBeams`, `maxLights`, `maxVfxInstances` and the three fps fields have no reader, and nothing ever writes `allowLights = false` (the frame-budget throttle does not exist; the comments in `spawnEffect`, `CosmeticProjectile`, `InfernoVfx` and `VfxConfig` that implied one were corrected 2026-11-17). **2026-12-30:** the unread keys (`maxEmitters`, `maxBeams`, `maxLights`, `maxVfxInstances` and the three fps fields) were removed from `VfxConfig.PERF` as unenforced; the guardrail work is open ([[design/system-audit-2026-12]] batches 4/5). The LetterBlock collect-pop is built differently from §2.5: the server fires `block_pop_<colour>` via `VfxBroadcast.playAt` and a `collect` stream via `VfxBroadcast.collect` (`BlockShootService`), drawn by `collectStream`; `LetterBlockAnimator`'s `onRemoved` does not spawn an emitter. Green cast entries **were** unbuilt until 2026-08-03 — `cast_green_t1..t3` now exist, and `spawnEffect` plays `EffectSpec.sound` (it previously consumed only `emitters`, so every spell was silent). **`.light` is implemented as of 2026-08-08** — a `PointLight` at full brightness on the landing frame, tweened to 0 over `durationSec` and honouring `PERF.allowLights`; `impact_damage_t3` was its first consumer; `impact_damage_t2` also sets `light` now, and `CosmeticProjectile` bodies (Fireball) have their own `light`. `.beam` is still ignored.

## Solid pieces and school files (2026-12-25)

`EffectSpec.solids` draws solid low-poly pieces through `Vfx/SolidBurst` (client only, refuses on the server like `spawnEffect`): shards, chunks, balls, leaves and modelled flames, crystals and snowflakes (`Vfx/VfxMesh`, loaded once per client; 2027-01-02) that burst, form a crown or rise, plus a growing ground ring. Pieces are anchored, never collide, are never queried and cast no shadow; `PERF.maxSolidPieces` (120) caps them per client. Types moved to `Vfx/VfxTypes` and are re-exported by `VfxConfig`. `Vfx/Effects/Red|Green|Blue.luau` return entries that replace the inline entry of the same id; `Effects/Probe.luau` holds Studio-only examples. Audition effects with the `VfxStage` dev tool. Direction, limits and measurements: [[design/spell-vfx]].

> **2026-12-25:** the fire impacts, ice, shield and heal looks described further down this page were reworked in the Phase 15 first pass. Fire impact bodies are no longer additive (drawn on `FireSmoke` with `lightInfluence = 0`), the peak sizes quoted below are out of date, and blue and green hits are solid pieces. Current state: [[design/spell-vfx]] § First pass.

**Cosmetic parts** across `shared/Vfx` and `client/Vfx` are made with `shared/Vfx/makeInert(part, anchored?)` (2026-12-30): `CanCollide`, `CanQuery`, `CanTouch` and `CastShadow` off, `Massless` on. Welded status geometry (`FreezeVfx`, `ShieldVfx`, the charge orb) stays unanchored; free-standing cosmetics (projectiles, rings, lobs, debris, telegraphs) pass `anchored = true`. `CanQuery` off is what keeps ice and the shield bubble out of targeting, projectile and block-tap rays.

## VfxTemplates and the third-party texture trap

`ReplicatedStorage.VfxTemplates` holds seven `ParticleEmitter` templates, Studio/MCP-managed and **not** Rojo-tracked — they live only in `BrainFighter.rbxl` and must be re-created after a fresh place open.

| Template | Texture | Notes |
|---|---|---|
| `BurstSmall` / `BurstMedium` / `ImpactBurst` / `HealBurst` / `FireEmber` | `rbxasset://textures/particles/sparkles_main.dds` | The engine's own default sparkle — soft, round, always present, no asset lookup. **Was `1913819781` until 2026-08-12**, which is the Roblox *shirt template*; see § The shirt-template texture below. |
| `FireFlame` | `17703243127` | 8×8 flipbook, `FlipbookMode = OneShot`, additive (`LightEmission` 1 / `LightInfluence` 0), `Acceleration` (0, 12, 0) + `Drag` 4, Sphere/Surface/Outward. |
| `FireSmoke` | `17703243127` | Same sheet, charcoal-tinted, `LightInfluence` 1, slower and larger. |

**Why Inferno looked flat for so long, and the lesson.** Every template shared one texture (believed at the time to be a round blob; it was in fact the shirt template — the conclusion below survives that correction and is only strengthened by it), so no particle count could make anything read as fire — the pre-2026-08-08 `impact_damage_t3` was already the biggest entry in the table at 86 particles and still looked like a firework. The fix was the *texture*, not the count: a flipbook sheet animates each particle through a full flame birth-and-dissipate over its lifetime. Reach for `FlipbookLayout` before reaching for a bigger `emitCount`.

**The red school's impacts share one vocabulary (2026-08-09).** `impact_damage_t2` (Fireball) was rebuilt on the same three flipbook layers as `impact_damage_t3` — flame / ember / smoke, same `VfxConfig.FIRE` gradients — for the reason above: its 38-particle `ImpactBurst` splash was a firework at any count, and a fire school whose tiers draw from unrelated effects doesn't read as a ladder. **What separates the tiers is scale and how long the fire lasts**, not which templates they use. T3 is a detonation that hands off to a 3 s burn (`StatusVisuals/InfernoVfx`); T2 has no burn lane, so every lifetime is roughly halved and the smoke tail is cut hardest — `totalDurationSec` 1.25 against T3's 2.5. Fireball also lands far more often, so a long plume would leave the arena permanently hazed. The audio ladder is deliberately *not* shared: T2 keeps the pitched-down `impactDamage` hit rather than T3's `impactHeavy` boom.

**Dropping the ground disc is what forced the scale-up.** The same day, Fireball set `impactRing = false` (see [[systems/SkillPipeline]] § `impactRing`) and stopped drawing the 14-stud neon shockwave under its hit. That disc was the only thing communicating the blast's exact reach, so the fire had to grow to imply it — the growth is as much in `spreadAngle` (130°/160°/140°, against T3's 70° column) as in `size`. **Watch the tier headroom here**: the T2 flame now peaks at 7.0 against T3's 7.5, so footprint barely separates them any more and the ladder rests on duration, ember/smoke volume and the light. If Fireball starts reading as interchangeable with Inferno, scale T3 up rather than pulling T2 back down.

**Third-party Creator Store images do not load in this universe.** Every "free" fire/smoke flipbook decal found via `search_asset` on `creator_store` — sixteen of them, including all the top hits for "fire flipbook" and "smoke flipbook" — failed to load. `17703243127` works *only* because it is already in the universe inventory.

Verify before building on an asset, and verify correctly:
- `ContentProvider:PreloadAsync(ids, callback)` reports `Enum.AssetFetchStatus.Failure` for these. **Use the callback form** — the argument-less call succeeds silently either way and tells you nothing.
- The cheapest reliable probe is an `ImageLabel` and a read of `IsLoaded` after a few seconds. A `Decal` on a Part plus a screenshot is *not* reliable.
- Always include a known-good id as a control. **Use `rbxasset://textures/particles/sparkles_main.dds`** — it ships with the engine, so it cannot fail for inventory reasons. Do **not** use `1913819781`: this page recommended it as the control for months and it is the shirt template, which means it loads fine and tells you nothing about whether it is the image you wanted.
- `IsLoaded` answers "did bytes arrive", not "is this the right picture". For anything you have not seen with your own eyes, render it large on a dark backing and **look at it**. That is the step that would have caught the bug below years earlier.

When a needed texture has no usable owned equivalent, the path is to author one and upload it to the universe — not to ship an id that renders for nobody.

### The shirt-template texture (2026-08-12)

`rbxassetid://1913819781` is **the Roblox shirt template** — the clothing UV guide, with "Torso", "Left Arm" and "Right Arm" printed on it. Five of the seven templates were textured with it: `ImpactBurst`, `BurstMedium`, `BurstSmall`, `FireEmber` and `HealBurst`. Every impact, heal and burst effect in the game was drawing tiny opaque rectangles of a clothing template, tinted by the emitter colour.

**Why it survived this long.** Every one of those five is used by *bursts* — `speed = 10–18`, `emitCount ≈ 22`, dead inside 0.3 s. Little hard-edged rectangles thrown outward at that speed read as sparks, and the tint hides the artwork. [[systems/ChargeCast]]'s halo is the project's first **sustained** emitter (`speed = 1–4`, ~108/sec, ~48 alive at once), which is the first case that holds them still and stacked long enough to see what they are: a solid square patch at the centre of the charge orb.

**How it was pinned**, since "the orb looks wrong" has many candidate causes:
1. Disabled *only* the halo emitter on a live orb → clean sphere. Rules out the mote Parts, the `PointLight` blowout and the name label.
2. Switched `Shape` from `Box`/`Volume` to `Sphere`/`Surface` → square unchanged. Rules out the emission volume, which was the obvious suspect.
3. Rendered the texture at 256 px on a dark `Frame` → the shirt template, unmistakably.

Fixed by pointing all five at `rbxasset://textures/particles/sparkles_main.dds`, the engine default (confirmed by reading `Texture` off a freshly constructed `ParticleEmitter` rather than trusting a remembered path). Applied under a `ChangeHistoryService` waypoint. **`VfxTemplates` is not Rojo-tracked**, so this fix lives in `BrainFighter.rbxl` only and does not appear in any commit — a fresh clone will not have it.

**The lesson is the one directly above.** `1913819781` was this page's recommended known-good control, and it was serving that role correctly in the narrow sense: it always loads. It just was not the image anyone thought it was, and no `IsLoaded` check will ever reveal that.

## A rate-based entry must state its `rate`

**Every template in `VfxTemplates` ships `Rate = 0`.** That is correct for the overwhelming majority of `EFFECTS`, which are one-shot bursts reaching `spawnEffect` through `emitCount`. It is a silent kill switch for the minority that use `durationSec`.

`spawnEffect`'s `durationSec` branch only sets `Enabled = true`. It does not supply a rate, and `applyEmitterOverrides` writes one only when the spec has a `rate` field. So an entry with `durationSec` and no `rate` enables an emitter that emits nothing, logs nothing, and warns nothing — it looks authored and does not exist.

This shipped in all three delivery cosmetics (`projectile_red_t1/t2/t4`) and went unnoticed for months: **every fire projectile in the game was a bare neon cube with no trail at all**, and the "make the projectiles nicer" task turned out to be mostly "make them appear". Fixed 2026-08-10; all rate-based entries now state `rate` explicitly.

If you author a `durationSec` entry, set `rate`. If a trail is invisible, check `rate` before touching anything else — count and size are the wrong place to look, because the emitter never ran.

## Projectiles (2026-08-10)

Fire projectiles were the last thing in the red school still speaking the pre-flipbook vocabulary — `BurstSmall`'s round blob, on top of the dead-`rate` bug above. They now draw from the same `FireFlame`/`FireEmber`/`FireSmoke` layers and `VfxConfig.FIRE` gradients as the impacts, so the school reads as one thing from muzzle to blast.

**`VfxConfig.PROJECTILE_BODIES` is a second table keyed by the same `cosmeticEffectId`.** It owns the *solid* of a drawn shot — shape, stretch, core colour, trail ribbon, light — while the `EFFECTS` entry under that key owns the particles. Deliberately not a field on `EffectSpec`: `spawnEffect` deals in emitters, sound and light and has no business knowing a shot has a shape, and a projectile-only field would be dead weight on every cast burst. `CosmeticProjectile` reads it; nothing else does. **A key with no entry still flies** — as the old axis-aligned neon cube — which is what keeps it optional for a future non-fire projectile.

| id | body | notes |
|---|---|---|
| `projectile_red_t1` (Firebolt) | bolt, 3.4× | short sheath; flame gone ~a body-length behind it |
| `projectile_red_t2` (Fireball) | orb | three layers, flame *grows* after birth, smoke tail, the only body with a light |
| `projectile_red_t4` (Volley) | bolt, 3.0× | wider than T1 so three at 12° spread stay three shots — **unreachable since T4 was parked** (2026-09-23); kept, like the spec it dresses |
| `projectile_boss_bolt` (Brain) | bolt, 2.8× | first in-flight trail the boss has ever had |
| `projectile_boss_arcane_bolt` (Wizard) | bolt, 3.2× | violet, ember-only — the shot *freezes*, so no flame layer |

Four things that had to be found by looking, not by reading:

- **`Shape = Ball` with a non-uniform `Size` does not render an ellipsoid.** The engine draws a round sphere and ignores the other two axes. The first pass set `Size.Z` to 3.4× and every bolt still came out a circle. Elongation needs a `SpecialMesh` of `MeshType = Sphere`, whose `Scale` *is* per-axis. Caught only by stripping the flame off and looking at the bare silhouette — with a sheath on, a comet and a ball are indistinguishable.
- **Neon clips a near-white tint to pure white.** Cores were first set to `FIRE.flame`'s white-hot birth colour, reasoning the sheath should be what is hotter; on screen every shot was a flat white disc with the silhouette lost inside the blowout. The core carries the *orange* and the particles carry the white — the opposite split, and the one that reads as molten. A colour this close to clipping cannot be judged from the hex.
- **A Trail's gradient runs along its length, not over a lifetime.** Reusing `FIRE.flame` (built for a particle cooling as it ages) put the white end at the shot and dragged a wide pale band behind everything. Fire trails use their own `FIRE_TRAIL_GRADIENT`, start at the core's orange, and sit below `LightEmission` 1 so the colour survives the blend.
- **Particle density must be judged at the real speed.** Fireball at rate 95 and 3-stud sprites, moving 55 studs/s, stacked ~5 additive layers at every point of its path and saturated to white cotton (now 40). A probe at an artificially slow speed piles every particle on one spot and is worthless for this — it will tell you a correct entry is broken.

**One death is told by the server** (2026-12-30). `VfxBroadcast.projectile` returns a `shotId`; `CosmeticProjectile` keeps a registry of shots in flight, and `CosmeticProjectile.finish(shotId, position)` ends one. Only the splash proximity fuze uses it ([[systems/SkillPipeline]]); every other death the client still finds itself.

**Death no longer erases the trail.** Destroying the Part on the impact frame took its `Attachment` with it, and killing an Attachment kills every particle already emitted from it — so a shot stopped by a wall 0.2 s into a 2 s flight deleted its own streak back to the muzzle. `CosmeticProjectile.retire()` hides the core, switches the emitters and Trail off, drops the light, and lets `Debris` collect the shell ~1.6 s later. Impact cues are unaffected: they spawn on their own throwaway anchors.

**Rendered size is never gameplay size.** `girth`/`stretch` scale only the drawn body; the shield-contact padding in the flight loop reads `params.size`, the size the server launched the real shot with. Keep it that way — a 3× longer body that also padded the shell test would block where the server does not, which is the class of divergence [[systems/SkillPipeline]] § "Projectile visuals are client-local" exists to prevent.

## Nothing player-facing runs on the server

*Added 2026-08-04, after the same bug shipped three times in a row (eb0e579, a6b94b3, b14a8c2).*

The server has no screen and no speakers. Every visual and every sound a player is meant to perceive is drawn on each client.

This page has said "Server creates NO Parts/Emitters" since the design landed, and it still went wrong three times — because the engine only fails at it *partially*:

| Called on the server | Reaches players? |
|---|---|
| `ParticleEmitter:Emit()` | **No** — not replicated. This is most of `EFFECTS`. |
| Emitter with `Enabled = true` (rate-based) | Yes — it's a property write, not a method call |
| `Sound:Play()` on a workspace Part | Yes |
| Creating the anchor / cosmetic Part | Yes, a replication frame late |

A server-spawned effect therefore gives you the anchor, the ring and the audio but not the burst. It reads as ~80% correct in a playtest, 100% correct in Studio's server view, and leaves clean server logs. That combination is what let it survive three fix attempts.

**How it's prevented now — three layers:**

1. **`spawnEffect` refuses on the server** with a throttled `debug.traceback()` warning. There is no silent-degrade path left.
2. **`VfxBroadcast` gives the server a legal alternative** — the missing piece, and the actual root cause. Before it existed, `VfxBroadcastService` only relayed *client → server → clients* for spell casts, so server-owned code (boss fire, Stone Wall) had nothing correct to reach for.
   - `VfxBroadcast.playAt(effectId, position, drawnLocallyBy?)` — one-shot at a point
   - `VfxBroadcast.playOn(effectId, target, drawnLocallyBy?)` — one-shot on an existing Instance
   - `VfxBroadcast.shockwave(center, radius, opts)` — ground ring + burst
3. **The VM branch lives in `SkillVisuals`, not at call sites.** `spawnEffectAtPoint` / `spawnEffectOn` / `spawnShockwave` broadcast on the server and draw on a client. Handlers say *what* should happen; the routing is one decision in one module rather than a guard to remember twelve times.

**The one thing a caller still decides: `drawnLocallyBy`.** Delivery handlers that run on **both** VMs (`projectile`, `aoe`) pass the casting player's UserId — that player's client runs the same code and already drew the effect frame-perfectly, so the broadcast must skip them or they see two. Server-only paths (`world_spawn`, boss fire) pass nothing, so everyone receives it. Since chunk 7 the only cue that carries it is the cast cue (`SkillVisuals.spawnCastCue`, raised by `SpellExecutor.cast` with `drawnLocallyBy = ctx.predictedBy`), because the caster's `VfxController` already drew that one from `SpellResolved`.

**Gameplay objects are the exception, and they split rather than move.** A Stone Wall slab is collidable — it must be one server-owned object or it blocks the boss on one machine and not another. So `spawnBarrier` creates the Part server-side as before and broadcasts only its cosmetic overlay.

That split has a limit worth naming: **moving a gameplay Part is not a cosmetic, so it stays server-side too.** The wall's rise (2026-08-08) is a per-frame `CFrame` write on the server, not a client-side animation over an already-placed slab — collision has to follow the visual, and `CFrame` writes on an anchored Part replicate as ordinary property changes anyway. Only the dust coming off the base goes over the wire, as `wall_rise_rumble` / `wall_rise_dust`. See [[systems/SkillPipeline]] § Stone Wall.

**Destroying a replicated object is itself a broadcast.** The Stone Wall's crumble (2026-08-08) adds no remote and no payload: `spawnBarrier` tags the slab, `Debris` deletes it server-side when its duration expires, and every client's `GetInstanceRemovedSignal` fires with a Part whose CFrame, Size and Color are still readable. Each client builds its own rubble from that. Worth reaching for whenever the cue *is* an object's death — it is the attribute-driven pattern (`ShieldVfx`, `FreezeVfx`) with "gone" as the state. See `client/Vfx/BarrierCrumbleController` and [[systems/SkillPipeline]] § the crumble.

**A new Part cannot move on the frame it is created.** The corollary that cost a shipped-and-rejected attempt at that rise. *Initial* instance replication is slower than the property updates that follow it, so a Part created and immediately animated has already travelled by the time any client first sees it — the client's first frame is the animation's middle, which reads exactly like a pop. Anything server-animated from birth needs a beat of stillness first (`BARRIER_TELL_SEC`). Note this is a *different* failure from the `playAt`-by-position rule below: there the Instance reference arrives `nil`, here it arrives correctly but late.

**Broadcast fresh Parts by position, not by reference.** An Instance argument the receiving client hasn't replicated yet arrives as `nil`, and the barrier overlay fires on the same frame the Part is created — squarely inside that window. `playOn` is for long-lived targets (a character's HumanoidRootPart); `playAt` is for anything just created.

**Verification standard.** A VFX/SFX change is **not** verified by server logs, `[Server]` console output, or Studio's server view. Only by what a client renders — a client-side count, a client screenshot, or the effect appearing for a second player. All three prior bugs had clean server logs while players saw nothing. a6b94b3's own commit message names it: *"the bug was only visible by measuring what the client renders."*

**The other lane is fixed too (2026-08-04).** `StatusVisuals/FreezeVfx` was never *invisible* — welded Parts and tweens do replicate — but `SkillEffects.handlers.freeze` runs on both VMs and called `FreezeVfx.start` directly, so a player-cast freeze built one set of shards on the server (replicating down) and another locally on the caster, welded to the same limbs. Two overlapping ice shells read as "slightly too opaque", which is why it went unnoticed.

It's now attribute-driven like `ShieldVfx`: `SkillEffects` writes `SkillConstants.FROZEN_ATTRIBUTE` (`_frozen`) on the character Model and draws nothing; `client/Vfx/FreezeVfxController` watches that flag and owns every Instance. `FreezeVfx.start` refuses on the server with a traceback, matching `spawnEffect`.

Both VMs deliberately still *write* the flag. The server's write is the one that replicates, so everyone sees a frozen rig; the caster's local write never leaves that machine but paints its shards on the cast frame rather than after the round trip. When the server's value lands it matches, so no second signal fires.

### Who each status watches (refactor chunk 10, 2026-09-11)

The controllers (four in the table; `ArrivalProtectionVfxController`, reading `_protectedUntil`, is a fifth that is not tabulated) are now handler pairs over one `CharacterAttributeWatcher`, so "which rigs" is a flag rather than forty duplicated lines each. The flags are not uniform, and the asymmetry is the design:

| Controller | Attribute(s) | Tagged rigs? | Local player? | Why |
|---|---|---|---|---|
| `FreezeVfxController` | `_frozen`, `_chilled`, `_meltedAt` | **yes** | yes | Freeze is aimed at the boss more often than at anything else. |
| `InfernoVfxController` | `_burning` | **yes** | yes | Same; plus the edge-triggered screen punch on ignition. |
| `ShieldVfxController` | `_shield` | **yes** | yes | The pool comes from selfTarget spells, and the duel bot casts them. The bubble and both shell tests must cover the same holders: `SkillDelivery` scans `Hittables` server-side, and `WorldVfxController`'s `shieldedRoots` takes its rigs from `Hittables` too, for the shooter's arena (2026-12-30), so a drawn boss or NPC shot stops at any shielded rig there. |
| `ChargeOrbController` | `_chargeColor`, `_chargeTier` | **yes** | **no** | The caster's own orb is drawn by `SpellMenuGui` on the press frame; a second writer would fight it with round-trip-late values. Tagged rigs are watched for the duel bot (2026-12-24); a boss winding up has its own lane (`SkillVisuals.spawnTelegraph`). |

Boss shields would need no change to the client shell scan, since `Hittables` already lists tagged rigs. The block-pop collect stream also resolves a duel bot: an id with no Player goes to the `DuelBot` rig carrying that `ActorId`.

Measured: freezing the boss draws **15** shards on the client — one set, where the old path gave 30 — and **0** on the server. Expiry (then `purgeFreeze`, now `release`) clears the flag, the shards, and restores WalkSpeed.

### Chilled and melted looks (2026-12-25)

`FreezeVfx` has two looks: **frozen** encases every limb; **chilled** is thin
frost on the legs plus a cold tint (an occluded `Highlight`, so cover still
hides the player). A freeze is drawn over a slow. When `_meltedAt` changes the
ice slides off as drips and `status_melt` plays chips and steam; a stamp already
present when a rig is first seen is not replayed. `impact_chill` is
`impact_freeze`, so Frost Nip lands as before. The "both VMs write the flag"
paragraph above dates from before predicted runs stopped writing gameplay state.
Chilled against frozen at duel distance has not been judged.

## The Vfx layer does not depend on the Skills layer

`grep "require(.*Skills" src/shared/Vfx` returns exactly one line: `CharacterAttributeWatcher` requiring `SkillConstants` for the damageable-tag list. That is the gate chunk 10 put in place, and it is worth stating as a rule rather than a grep: **Skills may require Vfx; Vfx must not require Skills.** Presentation is the lower layer and cannot be allowed to ask gameplay questions.

Three modules used to break it, and each was fixed by taking the gameplay fact as a parameter rather than reading it:

- `ShieldVfx` drew its bubble at `SkillBuffs.SHELL_RADIUS_STUDS * 2`. `update`/`start` now take `diameterStuds`; `ShieldVfxController` supplies it, so the drawn bubble and the sphere `SkillDelivery` stops projectiles against still cannot drift.
- `ChargeOrbVfx` queried `SpellRegistry` for the top tier and the spell names. Both arrive as `ChargeInputs` at `start`.
- `CosmeticProjectile` required `SkillBuffs`, `Hittables` and `SkillVisuals`. Its `LaunchParams` gained three injected functions — `drawAt` (play an effect at a point), `shellContactFor` (where a step meets a shield shell) and `rigWithin` (the server's proximity rule) — all wired by `WorldVfxController`, which is a client script and may require whatever it likes. The ray-sphere maths stayed in `SkillBuffs.shellEntry`, shared with the authoritative block: duplicating it would be a desync waiting to happen.

Measured: freezing the boss draws **15** shards on the client — one set, where the old path gave 30 — and **0** on the server. Expiry (then `purgeFreeze`, now `release`) clears the flag, the shards, and restores WalkSpeed.

## Controller lifecycle (2026-12-30)

`VfxController`, `WorldVfxController`, `BombVisuals`,
`BarrierCrumbleController`, `KeyLetterVisuals`, `LetterTowTether` and
`BossPuppet` have `enable()` / `disable()` / `destroy()`, with `destroy` bound to
`script.Destroying`. For the two spell-VFX controllers `disable()` only stops
listening; an effect already playing ends by itself. The others also take down
what they drew (`BossPuppet` restores the bodies).

## Broadcast audience: measured cost (2026-12-30, audit S5)

`VfxBroadcast` still uses `FireAllClients`, and `WorldVfxController` has no
distance cull. In one bot duel a client received 46 world-VFX remotes in 99 s
(0.47/s, about 30 B/s; `point` 22, `collect` 22, `attached` 2; none farther than
400 studs, because the player was in that arena). With N concurrent arenas each
client gets (N-1) times that from arenas it cannot see, and instantiates the
effects anyway. **Decision: no change before launch**; the fix options are in
[[design/lobby]] § Broadcast audience.

## Scope

Two categories:
1. **World VFX** — particle/beam effects for spell casts and impacts in 3D space.
2. **UI VFX** — reactive animations on HUD elements (buffer fill, energy charge, memorize feedback, spell fire).

## Color System

All VFX are themed to one of three spell colors: **Red**, **Green**, **Blue** (matching EnergyReservoirs and `LetterBlocks.COLOR_TINTS`).

Base palette (placeholder — ArtDirection approval needed; the **Tile** column is the existing `BufferDisplayConfig.TILE_COLORS` value, used as the canonical UI hue so HUD tweens and world VFX agree):

| Color | World hue (ParticleEmitter) | Glow halo | Accent / spark | UI Tile (existing) |
|---|---|---|---|---|
| Red | `#FF3030` | `#FF8080` | Orange spark `#FFB060` | `Color3.fromRGB(210, 65, 65)` |
| Green | `#30FF60` | `#80FFB0` | White leaf `#FFFFFF` | `Color3.fromRGB(60, 175, 80)` |
| Blue | `#3080FF` | `#80C0FF` | Cyan arc `#80FFFF` | `Color3.fromRGB(65, 125, 220)` |

Final palette goes into `VfxConfig.COLORS` so both `VfxController` (world) and the HUD builders can pull from one source of truth. Until ArtDirection signs off, the world-hue / glow / accent column is provisional; the Tile column is locked.

---

## Architecture Overview

> **Rewritten 2026-09-08 (refactor chunk 7).** The "R2 two-event flow" this section used to describe — caster client draws cast + impact, then `BroadcastSpellVfx:FireServer` → `VfxBroadcastService` → `SpellVfxEvent:FireAllClients` — was a client-trusted relay (audit F6) that also drew impact bursts before the server had accepted the cast (F7). It is deleted. One lane remains.

```
┌─── Caster Client ── prediction ─────────────────────────────────────────────┐
│  SpellCastController → CastAction.castSpecific (predicted run)               │
│       │  fires CastAction/Remotes/SpellResolved (BindableEvent)              │
│       ├──▶ VfxController — SkillVisuals.spawnCastCue on the caster's HRP,    │
│       │    this frame, nothing at the target                                 │
│       └──▶ SpellCastServer:FireServer(color, tier, target)                   │
└──────────────────────────────────────────────────────────────────────────────┘
                              │
┌─── Server ── authority ─────────────────────────────────────────────────────┐
│  SpellCastService validates (spell, caster, ledger, target, rate)            │
│  SpellExecutor.cast(authoritative, predictedBy = caster)                     │
│     ├── SkillVisuals.spawnCastCue(…, drawnLocallyBy = predictedBy)           │
│     └── SkillDelivery: instant → spawnImpactCues on the struck rig;          │
│         projectile → VfxBroadcast.projectile + impact on hit;                │
│         aoe → shockwave; world_spawn → barrier overlay   (no exclusion)      │
│  every cue = VfxBroadcast.* → WorldVfxEvent:FireAllClients(payload)          │
└──────────────────────────────────────────────────────────────────────────────┘
                              │
┌─── Every Client ── presentation ────────────────────────────────────────────┐
│  WorldVfxController — skips payload.drawnLocallyBy == LocalPlayer.UserId,    │
│  then SkillVisuals / spawnEffect / CosmeticProjectile.launch                 │
└──────────────────────────────────────────────────────────────────────────────┘

┌─── All Clients ──────────────────────────────────────────────────────────────┐
│  UI VFX — TweenService on existing HUD, inline inside each HUD Builder       │
│  (NOT a standalone UiVfxController module); no RemoteEvent needed            │
└──────────────────────────────────────────────────────────────────────────────┘

spawnEffect.luau (shared) ── the spawn engine, client-only (refuses on the server)
VfxConfig (shared)  ── effect specs keyed by effectId
VfxTemplates folder (ReplicatedStorage) ── ParticleEmitter / Beam / Attachment templates (Studio/MCP-managed, not Rojo)
```

- **Prediction draws the cast cue only.** The caster sees their cast burst ~0.4 ms after the tap and the impact one round trip later, like everyone else (Q9(a) in [[design/refactor-plan-2026-09]]). A cast the server rejects (rate limit, ledger, dead target) draws the cast cue on the caster and nothing anywhere else — measured 2026-09-08: caster `cast_green_t1` local, `impact_heal` +63 ms from the server, one of each; rejected cast → cast cue only.
- **`drawnLocallyBy` is carried by exactly one cue** — the cast cue — because it is the one thing the prediction layer draws. Passing it on an impact would leave the caster the one player who sees nothing.
- **Client-side spawn**: every client looks up `VfxConfig.EFFECTS[effectId]`, clones the template, parents to a runtime Attachment, schedules destruction. The server never creates an emitter.
- **UI VFX**: pure client. Lives next to / inside existing HUD builders — uses TweenService on the same instance handles, no remote events. Triggered off the same signals the HUD already binds (`wordBuffer.changed`, `energyReservoirs.changed`, `result.ok`).
- **No magic numbers**: every duration, easing, count, lifetime, color lives in `VfxConfig` or an existing `*Config.luau`. The controller code reads it; never declares a literal in logic.

---

## 1. VfxConfig Schema

Single shared ModuleScript at `src/shared/Vfx/VfxConfig.luau`. Exports a typed table of effect entries keyed by `effectId: string`.

### Entry shape

```lua
export type Color3Triplet = { r: number, g: number, b: number } -- 0..1 floats

export type ColorPalette = {
    primary: Color3,   -- main particle hue
    glow: Color3,      -- inner halo / light tint
    accent: Color3,    -- spark / secondary
}

export type EmitterSpec = {
    -- ParticleEmitter properties (Roblox names, 1:1 with the instance)
    template: string,           -- key into VfxTemplates (e.g. "BurstSmall")
    color: ColorPalette | nil,  -- nil = use template's authored color
    rate: number?,              -- emit rate (particles/s); nil = use template
    lifetime: NumberRange?,     -- particle lifetime
    size: NumberSequence?,      -- size over lifetime
    speed: NumberRange?,
    spreadAngle: Vector2?,
    rotation: NumberRange?,
    transparency: NumberSequence?,
    -- One-shot vs duration
    emitCount: number?,         -- if set, use ParticleEmitter:Emit(emitCount)
    durationSec: number?,       -- if set, enable rate-based emit for N seconds
}

export type BeamSpec = {
    template: string,
    color: ColorPalette?,
    lifetimeSec: number,
    width0: number?,
    width1: number?,
    segments: number?,
}

export type SoundSpec = {
    soundId: string,            -- "rbxassetid://..." | "" to skip
    volume: number?,            -- 0..10
    pitchRange: NumberRange?,   -- randomize PlaybackSpeed within range
}

export type EffectSpec = {
    -- Discriminator on which lists to consume
    emitters: { EmitterSpec }?,        -- 0..N
    beam: BeamSpec?,                   -- 0..1
    light: { color: Color3, brightness: number, durationSec: number }?,
    sound: SoundSpec?,
    -- Lifetime / cleanup
    totalDurationSec: number,          -- effect-scope lifetime; cleanup at end
    -- Attachment policy
    anchor: "caster" | "targetRoot" | "targetHumanoidRootPart"
          | "targetHead" | "worldPosition",
    -- Optional gameplay-linked duration (e.g. shield/freeze): when set,
    -- VfxController re-reads totalDurationSec from the spell spec instead
    -- of this default.
    durationFromSpec: boolean?,
}

export type Config = {
    COLORS: { red: ColorPalette, green: ColorPalette, blue: ColorPalette },
    EFFECTS: { [string]: EffectSpec },   -- effectId → spec
    -- Effect id resolution: VfxController calls
    --     VfxConfig.resolveCastId(color, tier)         → "cast_red_t1" etc.
    --     VfxConfig.resolveImpactId(effectKind, tier?) → "impact_damage" etc.
    -- resolveImpactId takes an OPTIONAL tier: when an "impact_<kind>_t<N>"
    -- entry exists it wins, otherwise the shared per-kind entry is used.
    -- Authoring a tiered variant is how you say "this tier should land
    -- differently" (see Inferno, 2026-08-03).
    resolveCastId: (color: string, tier: number) -> string,
    resolveImpactId: (effectKind: string, tier: number?) -> string,
    -- "charge_motes_red" etc, the sustained halo on a hold-to-charge orb.
    -- Falls back to red for an unrecognised colour: a silently haloless orb
    -- would read as the charge having failed. Consumed by ChargeOrbVfx, which
    -- instantiates the emitter itself rather than going through spawnEffect.
    resolveChargeMotesId: (color: string?) -> string,
}
```

### Example entries

#### 1. Cast burst — Red Tier 1

```lua
EFFECTS["cast_red_t1"] = {
    emitters = {
        {
            template = "BurstSmall",
            color = COLORS.red,
            emitCount = 14,
            lifetime = NumberRange.new(0.20, 0.32),
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0.0, 0.35),
                NumberSequenceKeypoint.new(0.4, 0.55),
                NumberSequenceKeypoint.new(1.0, 0.0),
            }),
            speed = NumberRange.new(6, 10),
            spreadAngle = Vector2.new(35, 35),
            rotation = NumberRange.new(-180, 180),
            transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0.0, 0.0),
                NumberSequenceKeypoint.new(1.0, 1.0),
            }),
        },
    },
    sound = { soundId = "rbxassetid://0", volume = 0.8, pitchRange = NumberRange.new(0.95, 1.10) },
    totalDurationSec = 0.45,
    anchor = "caster",
}
```

#### 2. Cast burst — Blue Tier 3 (with beam)

```lua
EFFECTS["cast_blue_t3"] = {
    emitters = {
        {
            template = "BurstLarge",
            color = COLORS.blue,
            emitCount = 60,
            lifetime = NumberRange.new(0.45, 0.85),
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0.0, 0.6),
                NumberSequenceKeypoint.new(0.5, 1.4),
                NumberSequenceKeypoint.new(1.0, 0.0),
            }),
            speed = NumberRange.new(14, 22),
            spreadAngle = Vector2.new(55, 55),
        },
        {
            template = "RingRipple",
            color = COLORS.blue,
            emitCount = 1,
            lifetime = NumberRange.new(0.6, 0.6),
        },
    },
    beam = {
        template = "ChannelBeam",
        color = COLORS.blue,
        lifetimeSec = 0.55,
        width0 = 0.4,
        width1 = 0.05,
        segments = 8,
    },
    light = { color = Color3.fromHex("#80C0FF"), brightness = 6, durationSec = 0.4 },
    sound = { soundId = "rbxassetid://0", volume = 1.0 },
    totalDurationSec = 0.85,
    anchor = "caster",
}
```

#### 3. Impact — damage (target Humanoid hit)

```lua
EFFECTS["impact_damage"] = {
    emitters = {
        {
            template = "ImpactBurst",
            -- color is unset: VfxController patches it in at runtime from the
            -- caster's spell color so one impact entry serves R/G/B.
            emitCount = 22,
            lifetime = NumberRange.new(0.30, 0.55),
            size = NumberSequence.new({
                NumberSequenceKeypoint.new(0.0, 0.5),
                NumberSequenceKeypoint.new(1.0, 0.0),
            }),
            speed = NumberRange.new(10, 18),
            spreadAngle = Vector2.new(180, 180),
        },
        {
            template = "ShockwaveRing",
            emitCount = 1,
            lifetime = NumberRange.new(0.40, 0.40),
        },
    },
    sound = { soundId = "rbxassetid://0", volume = 0.85, pitchRange = NumberRange.new(0.92, 1.08) },
    totalDurationSec = 0.65,
    anchor = "targetHumanoidRootPart",
}
```

Heal / freeze / shield / wall / buff follow the same shape; `freeze` and `shield` set `durationFromSpec = true` so they survive for the full spell duration rather than a flat number.

---

## 2. World VFX — Implementation Detail

### 2.1 Cast burst anchor — ~~Spelling Staff tip~~ the caster (Phase 5.7)

> **Superseded 2026-08-10.** The staff and its `Tip` attachment were deleted in
> Phase 5.7 ([[design/tap-to-pop]]). `resolveCastAnchor` now returns the caster's
> `HumanoidRootPart` directly — the documented fallback became the only path, so
> the Tool walk was removed rather than left to miss three `FindFirstChild` calls
> per cast. **Casts now originate at the caster's chest, not a staff tip.** If the
> deferred cosmetic prop lands, give it an attachment and re-add the lookup.
>
> The original design is kept below as the record of why the fallback existed.

- **Folder-with-init layout** ("Spelling Staff Tip"; implemented, then deleted with the staff, so nothing in this list exists in `src/`): `Handle.model.json` was converted to:
  - `src/StarterPack/Spelling Staff/Handle/init.model.json` — same MeshPart props (MeshId + Size).
  - `src/StarterPack/Spelling Staff/Handle/Tip.model.json` — `Attachment` className, CFrame placeholder at `(0, 2.877, 0)` (top of staff, Y/2 of the MeshPart height).
  - See [[reference/rojo]] for the folder-with-init convention (sibling `.model.json` files parent to the init instance, not to the Tool).
  - **Fallback**: if Tip CFrame iteration drags, anchor v1 cast VFX to `caster.HumanoidRootPart` and defer Tip to v1.1. *(This is what shipped, and then became permanent.)*
- `VfxController.spawnCast(playerOrCharacter, effectId)`:
  1. ~~Resolves the character → finds the equipped Tool → `Tool.Handle.Tip` Attachment.~~ Resolves the character → `HumanoidRootPart`.
  2. For each `EmitterSpec`, clones the template ParticleEmitter from `ReplicatedStorage.VfxTemplates`, applies overrides (color, rate, size, etc.), parents to the `Tip` Attachment.
  3. If `emitCount` is set: call `:Emit(emitCount)` and immediately mark for cleanup at `totalDurationSec`.
  4. If `durationSec` is set: leave `Enabled = true`, schedule `Enabled = false` at the duration, destroy at `totalDurationSec`.

### 2.2 Impact effect attachment to target

Two cases, both handled via runtime Attachments — never pre-placed:

| Anchor | How |
|---|---|
| `targetHumanoidRootPart` | Create a transient Attachment on the target's `HumanoidRootPart`. Tag with `CollectionService:AddTag(att, "VfxAttachment")` so a single sweep job can prune leftovers. |
| `targetHead` | Same, parented to `Head` (e.g. crown-style heal sparkles). |
| `worldPosition` | Spawn an invisible anchor `Part` at the position (Anchored, CanCollide=false, Transparency=1, Size 0.1), parent the emitter to it. |
| `caster` | The caster's `HumanoidRootPart`, directly. Was `casterStaffTip` — walk `caster.Character.<EquippedTool>.Handle.Tip`, falling back to the HumanoidRootPart when no tool was equipped. Phase 5.7 deleted the Spelling Staff, so the fallback became the only path and `VfxController.resolveStaffTip` collapsed into `resolveCastAnchor`. |

We **clone emitters to the target** rather than pre-placing because:
1. Targets vary (NPCs, the Boss rig, future props). Pre-placing wastes memory on every potential target.
2. NPCs respawn — pre-placed emitters would die with the original rig.

### 2.3 Choosing Roblox instance type per effect

| Need | Roblox class | When to pick |
|---|---|---|
| Sparks, smoke, dust, sparkles, debris | `ParticleEmitter` parented to `Attachment` | Default for every emitter spec. |
| Persistent beam between two points (channel ray, shield outline, beam from staff to target) | `Beam` between two `Attachment`s | When the effect's authoritative shape is a line/curve over time (cast channel, freeze tether, shield dome edge). |
| Always-readable label / damage number / "+15 HP" | `BillboardGui` parented to an Attachment | Reserved for damage numbers and gameplay-readability text — **not** general VFX. Out of scope for v1; logged in Open Tasks. |
| Brief volumetric flash | `PointLight` or `SurfaceLight` child of the cast Attachment | Sparingly — never more than 1 light per cast. Disable on low-end via `VfxConfig.PERF.allowLights`. |

### 2.4 Lifetime management

One ownership rule: **`VfxController` owns every instance it spawns**. Cleanup must not rely on `ParticleEmitter:Emit` "finishing on its own" because the parent Attachment outlives the particles.

Three combined mechanisms:

1. **`Debris:AddItem(instance, totalDurationSec)`** — primary. Both for the runtime Attachment and for any beams/lights.
2. **Local cleanup table** — `VfxController` stores `{ inst, expiresAt }` for everything it spawned; an `RBXScriptConnection` to `RunService.Heartbeat` (throttled to 10 Hz) checks the front of the queue. Backstop in case Debris service isn't available in playtest mocks.
3. **CollectionService sweep** — every active emitter / attachment is tagged `"VfxInstance"`. On `Players.PlayerRemoving` (for the caster) and on character respawn, sweep tagged items that point at the dead character and destroy them. This handles the edge case of a 4-second freeze beam outliving the caster.

### 2.5 LetterBlock collect pop

Already partly built — the block has a `ParticleEmitter` (Phase 3). For collect:

- Server destroys the block (`BlockShootService.server.luau`). Clients hear via `CollectionService:GetInstanceRemovedSignal(LetterBlocks.TAG)`.
- `LetterBlockAnimator.client.luau` is the existing client that owns block visuals (see `src/client/LetterBlockAnimator.client.luau`). **Extend it** with an `onRemoved(block)` handler that:
  1. Reads the block's spawn position from **`trackedBlocks[block].basePosition`** (already cached at track time). Do NOT call `block:GetPivot()` — the server `:Destroy()` may have propagated `Parent = nil` before the signal fires.
  2. Spawns a one-shot anchor Part at `basePosition`, clones the block's `ParticleEmitter` onto it, sets `emitCount` from `VfxConfig.EFFECTS.block_collect_pop`, calls `:Emit()`, `Debris:AddItem(anchor, 0.5)`.
  - Note: `basePosition` is the spawn position, not the live-bobbed position. For a 0.5 s pop this is visually acceptable. If pop-at-visual-position is needed later, augment the Heartbeat loop to write `state.currentPosition` each tick.

Adding this to `LetterBlockAnimator` keeps single-ownership: the block animator already owns block visuals. No new module needed.

---

## 3. UI VFX — Implementation Detail

All UI VFX are pure-client TweenService animations on existing HUD instances. They live **inside the relevant builder** (so the tween cancel/cleanup pairs naturally with `handle:destroy`) and are exposed as new methods on the existing handle interface. Spec values live in the matching `*Config.luau`.

> Note: all `TweenInfo` lines below are the spec to use; the actual `Enum` references go in `*Config.luau`.

### 3.1 BufferDisplay (`src/shared/Hud/BufferDisplayBuilder.luau` + `BufferDisplayConfig.luau`)

The builder already does a snap-flash on reorder (`snapFlash`, line 144). The new tweens slot in next to it.

| Event | Spec | Handle method to add |
|---|---|---|
| Letter added to slot `i` | Scale `cell.Size` from `1.20×` of TILE_SIZE back to base over **100 ms**, `EasingStyle.Back, EasingDirection.Out`. Implement via `UIScale` child (avoid mutating `Size` UDim2 which lays out neighbors). | `:popTile(idx)` — call from inside `:setTiles` when comparing old vs new tile count. |
| Buffer full (MindFull) | Loop pulse on **every** tile: `UIStroke.Transparency` 0 ↔ 0.5 over **600 ms** each way (`Sine, InOut`), repeat ∞, reversing. Stroke color = `Color3.fromRGB(255, 215, 0)` (gold). | `:setMindFullPulse(active: boolean)` — wires through to `MindFullIndicatorBuilder`'s existing setActive; the indicator and the tile pulse share one source of truth. |
| Word accepted (Memorize ok) | All tiles: `BackgroundTransparency` 0 → 1 + `TextTransparency` 0 → 1 over **220 ms** (`Quad, Out`). Then call `:setTiles({})` to clear. Tied to MemorizeButton green flash already at `flashResult(true)`. | `:playMemorizeOk()` — invoked from `GameplayHudGui` on `result.ok`. |
| Word rejected | Horizontal shake on container: `Position.X.Offset` ±4 px, 3 cycles, **180 ms** total (manual interpolation in a coroutine — TweenService doesn't loop position oscillation cleanly). + tile background tween to `Color3.fromRGB(220, 60, 60)` and back, **160 ms** (`Quad, Out`). | `:playMemorizeFail()` — invoked from `GameplayHudGui` on `result.ok == false`. |

Add to `BufferDisplayConfig.luau`:
```lua
POP_TWEEN          = TweenInfo.new(0.10, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
POP_SCALE          = 1.20,
PULSE_TWEEN        = TweenInfo.new(0.60, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
PULSE_STROKE_COLOR = Color3.fromRGB(255, 215, 0),
MEMORIZE_FADE      = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
SHAKE_OFFSET_PX    = 4,
SHAKE_CYCLES       = 3,
SHAKE_DURATION_SEC = 0.18,
REJECT_COLOR       = Color3.fromRGB(220, 60, 60),
REJECT_TWEEN       = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
```

### 3.2 Energy bars (`src/shared/Hud/AttributeBarBuilder.luau` + `AttributeBarConfig.luau`)

> **Stale — do not build as written.** `AttributeBarBuilder` itself was deleted 2027-01-02 ([[systems/HUD]] § The health heart). Every trigger below hangs off `ReservoirBarsBuilder:setEnergy`, and `ReservoirBarsBuilder` / `ReservoirBarsConfig` were **deleted** in Phase 4.8 R-2. The mana fill has belonged to [[systems/ChargeCast]]'s circular spell panels since; a gain sweep and a drain ripple on a disc that fills from the centre are different effects, not the same ones re-pointed. Kept for the timings and the delta thresholds.

The builder **already tweens fill width** on `:setValue` (line 162) using `Defaults.FILL_TWEEN`. Two additions:

| Event | Spec | Where |
|---|---|---|
| Fill sweep on big gain (≥ 8 energy delta) | One-shot bright overlay frame (sibling of `Fill`, transparency 0.5, child of `Track`) tweens `Position.X.Scale` from `0` → `1` over **350 ms** while widening to current fill fraction. Then fades to transparency 1 over **200 ms**. | New child instance in `AttributeBarBuilder.build`; new method `:playGainSweep()`. Triggered from `ReservoirBarsBuilder:setEnergy` when a per-color delta crosses the threshold. |
| Drain ripple on Cast (decrease ≥ 10 energy) | Three radial rings emitted from the right edge of the live fill: tiny `Frame` (8×8 px, UICorner.CornerRadius 0.5 of size) that tweens `Size` ×3 + transparency 0→1 over **300 ms**, then destroys. Stagger by 80 ms. | New method `:playDrainRipple()`. `ReservoirBarsBuilder` detects the drop and invokes per affected color. |
| Full cap (60) reached | Endless edge glow: `UIStroke.Thickness` 1 ↔ 3 over **800 ms** (`Sine, InOut`, repeat ∞, reversing). Stroke color = bar's `config.color`. | New method `:setCapGlow(active)`. `ReservoirBarsBuilder:setEnergy` watches `energy >= MAX_ENERGY`. (Note: ReservoirBars is currently unused — SpellMenu owns the mana fill.) |

Add to `AttributeBarConfig.luau`:
```lua
GAIN_SWEEP_TWEEN     = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
GAIN_SWEEP_FADE      = TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
GAIN_SWEEP_DELTA_MIN = 8,
DRAIN_RIPPLE_TWEEN   = TweenInfo.new(0.30, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
DRAIN_RIPPLE_COUNT   = 3,
DRAIN_RIPPLE_STAGGER = 0.08,
DRAIN_DELTA_MIN      = 10,
CAP_GLOW_TWEEN       = TweenInfo.new(0.80, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
CAP_STROKE_MIN       = 1,
CAP_STROKE_MAX       = 3,
```

> **2026-12-30:** `ReservoirBarsBuilder` does not exist, and nothing calls `playGainSweep`, `playDrainRipple` or `setCapGlow`.

Delta detection: `ReservoirBarsBuilder` keeps a `lastEnergy: { red, green, blue }` snapshot. On every `setEnergy`, compute deltas, route to the matching bar's new methods.

**Single-subscription invariant**: `:setEnergy` must be called from exactly one `changed` subscription per bar handle. The `lastEnergy` cache lives on the handle instance (not the builder module) so multiple bar instances in tests don't share state. Currently satisfied: one `changed` subscription drives the reservoir bars. If a second subscriber is added, it will compute incorrect deltas.

### 3.3 Spell menu (`src/shared/Hud/SpellMenuBuilder.luau` + `SpellMenuConfig.luau`)

> **Shipped**, with two drifts from this spec. `playFiredFlash` is called after `CastAction.castSpecific`, not `tapReservoir` (retired in 5.8), and the affordability treatment became a full grey-blend (`DESATURATED_*`) rather than a transparency swap — the panel now drains toward grey below T1 instead of dimming. The flash overlay is a disc, since the panels are circles.

Already does affordability via transparency. Add two micro-tweens:

| Event | Spec | Where |
|---|---|---|
| Spell becomes affordable (transition `disabled → active`) | One-shot `UIScale.Scale` 1.0 → 1.08 → 1.0 over **220 ms** total (`Back, Out`). Brighten panel background by tweening transparency: `Defaults.DISABLED_TRANSPARENCY → Defaults.ACTIVE_TRANSPARENCY` instead of an instant swap. | `:playAffordBounce(color)`; called from `setReservoirs` when `canCast` transitions from false to true for that color. |
| Spell fired | Flash overlay `Frame` (same size as panel, BackgroundColor3 = white, BackgroundTransparency 0) tweens transparency 0 → 1 over **140 ms** (`Quad, Out`). Plus apply a brief grayscale stub: drop `panel.BackgroundColor3` saturation by mixing 60 % with `Color3.fromRGB(80,80,90)` and tween back over **400 ms**. | `:playFiredFlash(color)`; called from `SpellMenuGui.client.luau` after `CastAction.tapReservoir` returns `ok = true`. |

Add to `SpellMenuConfig.luau`:
```lua
AFFORD_BOUNCE_TWEEN = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
AFFORD_BOUNCE_SCALE = 1.08,
FIRED_FLASH_TWEEN   = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
FIRED_DIM_COLOR     = Color3.fromRGB(80, 80, 90),
FIRED_DIM_TWEEN     = TweenInfo.new(0.40, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
```

Track affordability transitions per-color in `SpellMenuBuilder` via a local `wasAffordable: { [color]: boolean }` map updated at the bottom of `:setReservoirs`.

### 3.4 MemorizeButton (`src/shared/Hud/MemorizeButtonBuilder.luau`)

Existing `flashResult(ok)` already tweens to ACTIVE/DISABLED color. Keep it; no new method needed. The BufferDisplay's `:playMemorizeOk` / `:playMemorizeFail` already pair with this in `GameplayHudGui`.

### 3.5 MindFullIndicator

Existing `:setActive` already tweens transparency in/out. Wire it to also call `BufferDisplay:setMindFullPulse(active)` from `GameplayHudGui` so the two indicators feel like one effect. No builder change.

### 3.6 Cleanup contract

Every new method that creates Instances or Tweens must:
- Track them in a local list on the handle.
- Cancel tweens / destroy instances inside `:destroy()` (and a new `:disable()` where the system follows the project's `disable/destroy` convention — currently the HUD builders don't have `:disable`, so just `:destroy` is required, matching their existing pattern).

---

## 4. RemoteEvent Contract

> **Rewritten 2026-09-08 (refactor chunk 7).** `BroadcastSpellVfx` (client → server) and `SpellVfxEvent` (server → all) are deleted along with `VfxBroadcastService`; the old contract, its 4/s hand-rolled rate limiter and its `SpellVfxPayload` are gone. `ProjectileVfxEvent` is deleted too — its payload is now a `WorldVfxEvent` kind.

### `WorldVfxEvent` (RemoteEvent, server → all clients) — the only lane

- **Location**: `ReplicatedStorage.Shared.Vfx.Remotes.WorldVfxEvent` (`src/shared/Vfx/Remotes/WorldVfxEvent.model.json`).
- **Fired by**: `VfxBroadcast.*` only, and `VfxBroadcast` refuses (loudly) on a client. Callers are `SkillVisuals` (cast cue, impact cues, shockwave, barrier overlay, telegraph), `SkillDelivery` (`projectile`), `BlockShootService` (`collect`), plus the boss modules, `SpellExecutor` and `ArenaEntryService`.
- **Listened by**: every client's `WorldVfxController`, which drops the payload when `drawnLocallyBy == LocalPlayer.UserId` and otherwise dispatches on `kind`:

| `kind` | Built by | Drawn as |
|---|---|---|
| `point` | `VfxBroadcast.playAt` | `SkillVisuals.spawnEffectAtPoint` — throwaway anchor at a Vector3 |
| `attached` | `VfxBroadcast.playOn` | `spawnEffect` on an already-replicated Part/Attachment (a rig's HRP) |
| `beam` | `VfxBroadcast.beam` | `laserBeamEffect` + a named Sound on a replicated parent. Called by NPC `Actions.Shoot` since chunk 11 — before that the server drew the tracer itself. The `Shared.Weapon.Objects.LaserBeam` template (place file only) is looked up when a beam is drawn and warns once if missing, so `WorldVfxController` cannot fail to load on it (2026-12-30) |
| `collect` | `VfxBroadcast.collect` | `collectStream.play` onto a UserId (block-pop mana stream) |
| `shockwave` | `VfxBroadcast.shockwave` | `SkillVisuals.spawnShockwave` ground ring + optional burst |
| `projectile` | `VfxBroadcast.projectile` | `CosmeticProjectile.launch` — the seen copy of the invisible server shot |
| `projectile_ended` | `VfxBroadcast.projectileEnded` | `CosmeticProjectile.finish` — takes the drawn shot off screen at the given position; the blast is its own cue (2026-12-30) |
| `lob` | `VfxBroadcast.lob` | `CosmeticLob`: pods thrown over their landing points and dropped on them ([[concepts/HeavyArcs]]), with a filling ground marker (`CosmeticRing`) |
| `telegraph` | `VfxBroadcast.telegraph` | `SkillVisuals.spawnTelegraph` — a rig's windup warning: `aoe_indicator` (a ground disc covering the danger zone, pulsing faster as the window closes) or `charge_glow` (a ball over the rig that swells). Carries the rig as an Instance, which is safe because a boss is long-lived; no `drawnLocallyBy`, because nothing predicts a warning about someone else's attack. |

- **Trust model**: only the server fires it, so the payload is a wire boundary rather than a trust boundary — each handler type-checks its fields and drops one cosmetic on a malformed entry rather than throwing.

### `SpellResolved` (BindableEvent, client-local)

- **Location**: `ReplicatedStorage.Shared.CastAction.Remotes.SpellResolved` (`src/shared/CastAction/Remotes/SpellResolved.model.json`), fired by `CastAction.drainAndCast` with `(spec, caster, target)` after every accepted predicted cast. `CastAction.spellResolved` is still the same `.Event`.
- **Listened by**: `VfxController` on the casting client, which draws the cast cue and nothing else. The contract for a listener is on the signal in `CastAction/init.luau`. Being an Instance rather than a module field is what lets a presentation script listen without requiring the executor chain (audit F29).

### Why the casting client plays the cast cue locally

`SpellResolved` fires synchronously at the end of `CastAction.drainAndCast` — the cast burst lands in the same frame as the tap. The server's copy of that cue carries `drawnLocallyBy = predictedBy` so the caster is not shown it twice. The impact cue is *not* predicted: it is a claim about what happened, and one round trip (~60 ms in Studio) is the accepted cost of only ever showing impacts that did.

## 5. Performance Guardrails

> **2026-12-30:** the `PERF` keys no code read (emitter, beam, light and instance caps; fps thresholds) were removed. The table and throttle policy below are design intent only; the guardrail work is open ([[design/system-audit-2026-12]] batches 4/5).
>
> **Mostly unimplemented (checked against `src/` 2026-11-14).** Only `PERF.allowLights`, `PERF.reducedVfxEmitScale`, `PERF.maxBlockPops` and `PERF.maxSolidPieces` are read by code; the evict / drop / fps-EMA / sound-throttle behaviours below were never built. See the banner at the top.

Conservative defaults; tunable in `VfxConfig.PERF`.

| Guardrail | Cap | Behaviour at cap |
|---|---|---|
| Concurrent ParticleEmitters per client | 32 | New spawns evict oldest non-`durationFromSpec` emitter. |
| Concurrent Beams per client | 6 | New spawns evict oldest. |
| Concurrent PointLights from VFX | 2 | Drop the light from the new spawn (emitters still play). |
| Concurrent total `VfxInstance`-tagged Instances | 80 | Hard cap; over budget logs once per 5 s. |
| Letter block collect pops in flight | 16 | New collects skip the pop emitter (block still destroys); avoids the 10-block spam scenario from the wiki test plan. |

Throttle policy when the client falls behind:
- `VfxController` reads `RunService.Heartbeat` dt → maintains an EMA. If dt EMA > 1/45 s (i.e. < 45 FPS) for 2 s continuously, switch to **"reduced" mode**: cut `emitCount` in half on incoming specs, skip Beam spawn entirely (`beam = nil` override), and skip PointLight. Restore after dt EMA recovers below 1/55 s for 2 s.
- All thresholds in `VfxConfig.PERF`. No magic numbers in controller logic.

Sound throttling: the same `SpellVfxEvent` triggers cast sound. If two casts within 100 ms fire the same sound id, only the first plays (prevents stacking on rapid alt-fire).

---

## 6. Updated Task List

Ordered so each step is independently testable; **bold** items are blocking for the next step.

### Phase A — Foundation
1. ~~**Create `src/shared/Vfx/VfxConfig.luau`**~~ **Done** — config stub with full `COLORS` palette (R/G/B), `PERF` guardrails, and empty `EFFECTS` table.
2. ~~**Create `src/shared/Vfx/Remotes/SpellVfxEvent.model.json`**~~ **Done** — Rojo-versioned RemoteEvent stub exists at `src/shared/Vfx/Remotes/`. (Also covered by Phase B B0.)
3. **Create `src/shared/Vfx/init.luau`** — module barrel exporting `Config = VfxConfig`, `resolveCastId`, `resolveImpactId`, and a typed `getRemote()` helper.
4. **Create `ReplicatedStorage.VfxTemplates`** Folder + the initial templates (`BurstSmall`, `BurstLarge`, `RingRipple`, `ImpactBurst`, `ShockwaveRing`, `ChannelBeam`). Templates live on disk under `src/shared/Vfx/Templates/` as `.model.json` (`ParticleEmitter`, `Beam`). Color/rate set to "neutral white"; runtime patches the color.

### Phase B — World VFX infrastructure
**B0.** ~~Add `BroadcastSpellVfx.model.json` + `SpellVfxEvent.model.json`~~ **Done** — both files exist at `src/shared/Vfx/Remotes/`.

**B1.** ~~Create `VfxBroadcastService.server.luau`~~ **Deleted 2026-09-08** (noted 2026-12-30) — it was built, then removed in refactor chunk 7 with `SpellVfxEvent` and `BroadcastSpellVfx`. The one lane is `VfxBroadcast` → `WorldVfxEvent` (§4). Mentions of the service in B0, step 2, step 5 and step 6 are history too.

5. **Edit `src/shared/CastAction/init.luau`** **Done** — `CastAction.spellResolved: RBXScriptSignal` is a module-level BindableEvent. Fired in `drainAndCast` after `SpellExecutor.cast` succeeds. **Client-side-only meaningful**: server VM creates the same BindableEvent but `VfxBroadcastService` does NOT connect to it — the broadcast is triggered by the client's `BroadcastSpellVfx:FireServer` call, not by the server-side signal.

### Phase C — World VFX client-side
6. ~~**Create `src/client/Vfx/VfxController.client.luau`**~~ **Done** — local-player path implemented: listens to `CastAction.spellResolved`, spawns cast emitters at `Handle.Tip` (fallback HRP), spawns impact emitters at target HRP. Remote-player path (`SpellVfxEvent.OnClientEvent` + `BroadcastSpellVfx:FireServer`) and `_G.PlayerVfx` debug handle deferred to Phase C step 2.
7. ~~**`Tip` Attachment**~~ **Done, then deleted (Phase 5.7)** — was `src/StarterPack/Spelling Staff/Handle/Tip.model.json` (CFrame Y=2.877, half of Handle height 5.7549). Went with the staff; cast bursts anchor to the HumanoidRootPart. See §2.1.
8. **Populate `VfxConfig.EFFECTS`** — **Partial**: `cast_red_t1`, `cast_red_t2`, `impact_damage` implemented. Remaining: green/blue tiers, `impact_heal`, `impact_freeze`, `impact_shield`, `impact_wall`, `impact_buff`. Sound IDs `"rbxassetid://0"` — replaced by ArtDirection pass. VfxTemplates (`BurstSmall`, `BurstMedium`, `ImpactBurst`) created in Studio via MCP (not Rojo-tracked; re-create after fresh place open).
9. **Extend `src/client/LetterBlockAnimator.client.luau`** with the collect-pop emitter spawn (§2.5). The `onRemoved` handler already reads `state.basePosition` from cache — Phase C only needs to add the emitter clone + Debris call there.

### Phase D — UI VFX (parallelizable; each is independent of the other)
10. ~~**Edit `src/shared/Hud/BufferDisplayBuilder.luau`** + `BufferDisplayConfig.luau`~~ **Done** — `popTile`, `setMindFullPulse`, `playMemorizeOk`, `playMemorizeFail` implemented; constants in `BufferDisplayConfig.luau`.
11. ~~**Edit `src/shared/Hud/AttributeBarBuilder.luau`** + `AttributeBarConfig.luau`~~ **Done** — `playGainSweep`, `playDrainRipple`, `setCapGlow` implemented; constants in `AttributeBarConfig.luau`. (As of 2026-11-14 nothing outside `AttributeBarBuilder` calls them; the only `AttributeBarBuilder` consumer is `GameplayHudGui`'s health bar.)
12. ~~**Edit `src/shared/Hud/ReservoirBarsBuilder.luau`**~~ **Deleted** (noted 2026-12-30) — per-color delta tracking was built here, then `ReservoirBarsBuilder` was removed in Phase 4.8 (`8108d5d`). The mana fill is drawn by `SpellMenuBuilder`.
13. ~~**Edit `src/shared/Hud/SpellMenuBuilder.luau`** + `SpellMenuConfig.luau`~~ **Done** — `playAffordBounce`, `playFiredFlash`, `wasAffordable` map implemented; constants in `SpellMenuConfig.luau`.
14. **Edit `src/client/UI/GameplayHudGui.client.luau`** to wire `:playMemorizeOk/Fail` and `:setMindFullPulse` into the existing memorize / MindFull listeners. **Not done as of 2026-11-14** — the handle methods exist on `BufferDisplayBuilder`, but nothing in `src/` calls `popTile`, `playMemorizeOk`, `playMemorizeFail` or `setMindFullPulse` (`GameplayHudGui` only calls `setTiles`, `setValidWordGlow`, `setSparkle`).
15. **Edit `src/client/UI/SpellMenuGui.client.luau`** to call `menu:playFiredFlash(color)` on `result.ok`. **Done.**

### Phase E — Validation
17. **Playtest pass — 10-block spam**: spawn 10 blocks, shoot all in 2 s. Verify collect pops respect the per-frame cap and FPS stays > 50.
18. **Playtest pass — back-to-back T3 casts**: 5 T3 casts in 3 s, confirm no orphan emitters via a `print(#CollectionService:GetTagged("VfxInstance"))` debug dump.
19. **Playtest pass — freeze + shield overlap**: target is frozen and shielded; both `durationFromSpec` effects coexist without one cleanup nuking the other (each owns its own runtime Attachment).
20. **Wiki ingest**: update `wiki/log.md`, mark `status: implemented` here, append entries to relevant system pages (`SpellExecutor`, `CastAction`, `LetterBlock`, `HUD`).

### Phase F — Polish (out of v1 scope; deferred)
- Damage number BillboardGui (separate system in §2.3 table).
- ArtDirection palette finalization → swap placeholder hues.
- Per-spell-name overrides (some T3 spells may want unique signatures).
- Locale-aware sound packs.

---

## 7. Open Questions / Decisions Needed

- **Q1**: Should fizzle (failed cast / no target) get its own minimal client-only VFX? Currently scoped out — the refusal already plays `FizzleSound` (`src/client/FizzleSound.luau`). Recommend adding a small grey poof at the staff tip in v2.
- **Q2**: Tip Attachment CFrame — should the artist authored value live in `Tip.model.json` (versioned) or in `init.meta.json` props (locked to Handle's local space)? Default to `Tip.model.json`.
- **Q3**: Confirmation that `CastAction.spellResolved` as a module-level BindableEvent is acceptable (introduces side-channel state in an otherwise stateless module). Alternative: callback registration API. Default to BindableEvent — it's the lightest seam.
- **Q4**: Final ArtDirection sign-off on the palette. Until then, `VfxConfig.COLORS` holds the placeholder hues; UI tile colors are locked.

---

## Related Pages

- [[systems/SpellExecutor]]
- [[systems/CastAction]]
- [[systems/LetterBlock]]
- [[systems/HUD]]
- [[systems/EnergyReservoirs]]
- [[design/ArtDirection]]
- [[concepts/SingleOwnership]] — VfxController owns world VFX; each HUD builder owns its UI tweens.
- [[concepts/RojoJsonValidator]] — applies to new `.model.json` template files in `src/shared/Vfx/Templates/`.

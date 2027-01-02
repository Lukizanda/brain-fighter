---
type: design
description: Phase 15 plan (2026-12-25; direction decided by the user; capture stage, solid pieces and a first pass of all three schools built; unseen in a real cast) — the spell VFX overhaul. An audit in the gym found effects wash out on bright walls, green and blue share one sparkle, and most impacts are specks. Direction is "chunky toy magic": solid low-poly shapes first, particles second, one material per school. Holds the audit, the rules, a target per spell, the team and file ownership, and the stages.
updated: 2027-01-02
---

# Spell VFX Overhaul

How the nine spells should look, and how a team builds it. Companion to
[[systems/VisualEffects]] (how effects are drawn), [[design/ArtDirection]] and
[[design/pvp-spells]] (which needs two new looks from this work).

**Status (2026-12-25): stages 0–1 built; first pass of all three schools built
(hits, lasting effects, fire grade). Seen on the capture stage in the hub only.**
Not yet seen: a real cast, the boss or duel arena, the user's review. The five
new sounds are wired but unheard; the ice shot and shockwave looks exist but no
spell uses them yet (§ Second blue pass). The charge is a shroud of the school's
element since 2027-01-02 ([[systems/ChargeCast]] § The shroud).
See § First pass.

## The capture stage

`src/server/Dev/VfxStage.server.luau`, Studio only. In a playtest, from the
server, with the player standing still:

```lua
workspace:SetAttribute("VfxStageDistance", 20)             -- optional; also try 50
workspace:SetAttribute("VfxStageStatus", "frozen,shield")  -- optional: frozen, chilled, burning, shield
workspace:SetAttribute("VfxStage", "impact_freeze,impact_heal,impact_damage_t2,cast_blue_t3")
```

Wait 2–3 s, then take a plain client capture. The cream board is on the left
and the dark board on the right, with the same effects in the same order and a
rig wearing the statuses in the last slot. Clear `VfxStage` to remove it.

- About four ids at a time; more runs under the HUD.
- Point effects only: no projectiles, shockwaves, beams or lobs.
- Each effect plays on both boards, so its sound plays twice.
- Tested in the hub only. `burning`, `chilled` and `VfxStageInterval` were not
  tried.

## Why

The user asked for a session to improve the spells' visuals, with an art director
and a team. The director captured every effect in the hub before proposing
anything.

## The audit (2026-12-25, hub, client captures)

Effects were played through `VfxBroadcast.playAt` from the server and
captured on the client, 20–30 studs from the camera.

| Finding | Evidence |
|---|---|
| **Effects were tuned for the dusk island and wash out in the gym** | Fireball and Inferno impacts bleach to pale yellow-white on cream walls. Additive particles add light to a background that is already bright |
| **Only red has its own look** | All nine cast cues are one sparkle burst (`TIER_PROFILES`) that differs by hue. Heal, freeze, shield, buff and wall impacts are one sparkle emitter each |
| **Most impacts are specks at fighting distance** | Six impacts in a row at 24 studs showed as a few pixels each. The Firebolt hit barely shows beside Fireball |
| **Lasting effects are low-contrast** | The shield bubble is a faint circle. Ice is pale blue on a white door. Burning reads best |
| **Cast cues are confetti** | At 20 studs the nine cast bursts are a faint tinted haze |

Not captured: projectiles in flight, Stone Wall's rise and crumble, the charge
orb. The wiki records red projectiles and the wall as already reworked.

## Decisions (user, 2026-12-25)

| # | Question | Decision |
|---|---|---|
| 1 | The look | **Chunky toy magic**: solid shapes first, particles second |
| 2 | Order | Readability in the gym, then blue, green, cast moments, red polish |
| 3 | New particle images | **Uploads approved for this work**: the team may draw and upload a small image set without asking each time. This covers images for this overhaul only, not sounds |
| 4 | Other sessions' uncommitted work | The user commits the chill-and-melt work first. Until then this team only writes this page and builds the capture stage in new files |
| 5 | Duel looks | This team also makes the ice shot and the Shield shockwave that [[design/pvp-spells]] stages 4 and 5 need |

## The direction: chunky toy magic

The letter blocks are chunky, saturated solids with a dark face and a bright
rim, and they read in the gym at any distance. Spells should belong to the same
toy box.

1. **Solid first.** The main shape of every effect is a solid piece: a shard, a
   chunk, a ring, a shell. Particles are garnish: sparks, dust, steam.
2. **One material per school.**

   | School | Material | Shapes | Motion |
   |---|---|---|---|
   | Red | Fire | Round flame tongues, embers, dark smoke | Bursts outward and up, fast, then lingers as smoke |
   | Blue | Ice and glass | Hard-edged shards and facets, flat rings | Snaps into place, holds still, then shatters |
   | Green | Stone and growth | Rounded stone chunks, leaves, rising motes | Rises from the ground, slow and steady |

3. **Read on cream and on dark.** A shape must not depend on glow to be seen.
   Each effect has a saturated mid-tone body and a darker or lighter rim, as the
   blocks do. Additive light is kept for small sparks.
4. **Read at 50 studs.** The main shape of an impact is at least as wide as a
   character. Auto-target reaches 150 studs; 50 is where duels happen.
5. **Tiers differ in shape, not only size.** T1 is one piece, T2 a cluster, T3
   an event with a lasting part.
6. **The cast tells you the school before the colour does.** Red flares
   outward, blue snaps a ring of shards around the caster, green lifts from
   the floor.
7. **Reserved.** No readable letters or digits. Wildcard gold stays for
   wildcards. The boss's colours stay the boss's.
8. **Cheap.** Solid pieces are pooled or capped per effect, cast no shadows,
   never collide and are never queried. The Reduced-effects setting halves
   piece counts as it halves particles.

### Target per spell

| Spell | Today | Target |
|---|---|---|
| Firebolt | Flame bolt; weak sparkle hit | A hit with a small fire burst and one dark smoke puff |
| Fireball | Flame orb; impact bleaches white | Same layers, graded for the gym: deeper orange body, dark smoke behind it |
| Inferno (rebuilt 2027-01-02, below) | Eruption, then burning limbs | Same; the eruption keeps its colour on cream |
| Frost Nip | Sparkle hit; pale ice shell | A cluster of shards snapping onto the target; in duels an **ice shot** that can be dodged |
| Shield | Faint bubble; sparkle on cast | A faceted glass shell with a visible rim; in duels a **shockwave ring** on cast |
| Stasis (replaced by Blizzard 2026-12-31; its casing now shows on a frozen boss) | Same ice as Frost Nip | A full crystal casing, larger and darker than Frost Nip's shards, with a frost ring on the floor |
| Mend | Slow green sparkles | Leaves and motes rising round the caster |
| Stone Wall | Rise, dust, crumble (reworked 2026-08) | Check on the stage; change only what fails rules 3 and 4 |
| Sanctuary | Mend's sparkles plus the bubble | A ring of standing stones or a leaf dome that reads as bigger than Mend, with the shield shell |

## How it is built

### What the engine lacks

`spawnEffect` draws emitters, a sound and a light. It has no solid pieces. The
project already draws solids in separate modules (`CosmeticRing`, the wall's
rubble, the ice shards, the shield bubble). Rule 1 needs one shared way to
throw solid pieces from an effect entry, owned by the Vfx layer, so the three
schools do not each write their own.

### Solid pieces (stage 1, built 2026-12-25)

An effect entry may carry `solids`, drawn by `Vfx/SolidBurst` (client only).
Types are in `Vfx/VfxTypes`; worked examples are the three `probe_*` entries in
`Vfx/Effects/Probe.luau` (Studio only).

- **Shapes:** `shard` (wedge), `chunk` (block), `ball`, `leaf` (flattened sphere) are native parts; `flame`, `crystal`, `snowflake` and `frostShard` are modelled (`Vfx/VfxMesh`, 2027-01-02).
- **Motions:** `burst` (thrown outward, falls, shrinks), `crown` (snaps into a ring round the point, holds, shrinks), `rise` (drifts up with a sway), `ring` (a flat ground ring that grows, drawn by `CosmeticRing`).
- **Budget:** `PERF.maxSolidPieces = 120` live pieces per client; past it new pieces are dropped. Reduced effects thins pieces, not rings. Parts are pooled.
- **Pieces stay where they spawned.** A crown cast round a moving caster does not follow, and solids on a projectile fire once at launch.
- **One file per school:** `Vfx/Effects/Red.luau`, `Green.luau`, `Blue.luau` each return entries that replace the inline `VfxConfig` entry of the same id. An override of `impact_heal`, `impact_freeze` or `impact_wall` also changes the entries copied from it (`boss_eat`, `impact_chill`, `scramble_*`).
- **Measured:** peak 120 pieces, never above; 0 left after the stage clears; server-paced heartbeat 0.94 ms to 1.41 ms at about 100 pieces; Skills suite 16/16; existing effects draw as before. Render cost, phones and several casters are not measured.
- **Seen on the stage:** shards and standing stones read on both boards at 50 studs. Leaves are weak at 50, and shards read as one blue clump, not facets. Both are for the artists to fix.
- **Stage caution:** three heavy effects on both boards can pass the cap, and the dark board then looks empty. Capture one heavy effect at a time.

### Team and ownership

At most five agents at once, and one Studio: captures are taken in turn under
the playtest lock.

| Role | Owns | Runs |
|---|---|---|
| Art director (parent session) | This page, the briefs, review of every capture, commits, wiki | Throughout |
| Tools engineer | `src/server/Dev/VfxStage*` | Stage 0 |
| VFX engineer | The solid-pieces module, `spawnEffect`, `VfxConfig` types, the per-school file split | Stage 1 |
| Blue artist | Blue effect entries, `FreezeVfx`, `ShieldVfx`, the ice shot and shockwave looks | Stages 2–3 |
| Green artist | Green effect entries | Stages 2, 4 |
| Red artist | Fire entries and `VfxConfig.FIRE` | Stages 2, 6 |

Artists do not edit gameplay code. The ice shot and shockwave are delivered as
effect ids and a projectile body; [[design/pvp-spells]] stages 4 and 5 wire them.

### Stages

| Stage | Work | Done when |
|---|---|---|
| 0 | Capture stage: a dev tool that plays any effect on a bright and a dark backdrop at a set distance | An artist can capture an effect with one attribute |
| 1 | Solid pieces in the effect engine; effect entries split into one file per school | An entry can throw shards; existing effects look unchanged; suites pass |
| 2 | Readability pass on what exists: fire grade, ice and shield contrast, impact size | Every effect passes rules 3 and 4 on the stage at 20 and 50 studs |
| 3 | Blue: Frost Nip, Shield, Stasis, the ice shot, the shockwave | The user's review |
| 4 | Green: Mend, Sanctuary, Stone Wall check | The user's review |
| 5 | Cast moments for all nine | The school is clear from the cast in a greyscale capture |
| 6 | Red polish: Firebolt hit | The user's review |

Stage 1 waits for the chill-and-melt commit, because it edits `VfxConfig` and
`FreezeVfx`. Stages 3, 4 and 6 can run side by side after stage 1.

### How an effect is checked

- On the capture stage, client captures only, at 20 and 50 studs, on both
  backdrops ([[systems/VisualEffects]] § Verification standard).
- In a greyscale copy of the capture, the main shape is still visible.
- Client-side instance counts return to zero after the effect ends.
- Then once in a real cast, in the boss arena and in a duel arena.

## First pass (2026-12-25)

Three artists (agents), one school each, prototyped and captured on the stage
at 20 and 50 studs, cream and dark. The director reviewed the captures and ran
one playtest with all three schools loaded: they draw together, no pieces are
left behind, no new console errors.

### Red

- **Why fire bleached:** the `FireFlame` template is fully additive, so on a
  bright wall it summed to pale yellow. The flame body of all three impacts is
  now drawn on the `FireSmoke` template (same flipbook, not additive), with a
  small additive core, embers, darker smoke and solid flame drops.
- `EmitterSpec.lightInfluence` (new) is 0 on the flame body, so a dusk arena
  does not dim it. Seen in the hub only.
- `VfxConfig.FIRE` is deeper: less white at birth, darker smoke. It also colours
  boss fireballs, fire projectiles, the burn and the bomb visuals.
- Firebolt's hit is a small fire burst. `impact_damage` is also the boss
  fireball's impact and the bomb's refused-tap cue, so both show it.
- Inferno adds a burning floor ring for 1.6 s. Burning limbs are less additive
  (`LightEmission` 0.25) to match.

### Blue

- Frost Nip hit: a crown of 12 shards in three blues, 6 break off. Chill hit:
  smaller, with `freezeHit` pitched up and quieter. Since 2027-01-02 both draw
  `frostShard`, one jagged modelled blade (`tools/meshart/props/frost_shard.py`),
  not wedges. It is slimmer, so the chill pieces grew by about 30%. It is one blade
  on purpose: Blizzard's `crystal` is a cluster, too busy in a ring this small.
- Stasis hit (`impact_freeze_t3`): floor ring at 0 s, a dark casing 7–8 studs
  tall closed at 0.30 s. It hides the target for about 1.3 s.
- Lasting ice: deeper blue body with a pale outline. Ice ending:
  `status_freeze_end` (12 chunks) and `status_chill_end` (6), silent, played by
  `FreezeVfxController` when ice ends without a melt.
- Shield: a faceted shell of glass faces and blue struts (70 welded parts each,
  outside the solid-piece cap). Form, block and break throw thin panes.
- **Open:** the struts are heavy in front of the holder's own character; thin
  them for the local player. Stasis's buff plays the green
  `impact_buff` sparkle (cues are built per effect kind; Frost Nip's red burst
  was fixed 2026-12-29). Frost Nip freezes a boss but shows the smaller
  `impact_chill`; no code was found that plays `impact_freeze`. `teleport_depart` copies `impact_shield` and
  now throws glass panes. A rig still streaming in can get ice on only some limbs
  (existing behaviour).

### Green

- Mend: a ground ring, 8 leaves and 2 seeds rising, gone in about 1.5 s. At 50
  studs it is still a small knot.
- Sanctuary (`impact_heal_t3`): a ring of 8 rounded stones with moss, a wide
  ground ring and a few seeds. The artist's overhead leaf canopy was removed by
  the director: it filled the caster's screen and read as a second effect.
- `plain_heal` keeps the old sparkle for `boss_eat` and `scramble_defuse`.
- Stone Wall unchanged: the wall reads; its dust, settle burst and break are
  nearly invisible on the wooden floor, but `impact_wall` is also the boss's
  spore landing and ward, so changing it is a separate decision.
- **Open:** `CosmeticRing` draws level with the gym's painted floor, so these
  rings are raised 0.2 studs; the boss's lob markers use the same ring
  and are unchecked in the gym. Rings are hidden on the lobby spawn
  circle (since 2026-12-29 its art is bare boards apart from the 9-stud middle disc;
  not re-checked).

### Second blue pass (2026-12-25)

- **Sounds wired:** `iceMelt` on `status_melt`, `stasisHit` on
  `impact_freeze_t3`, `iceShatter` on both ice-ending effects (the chill one
  quieter and faster), `flightFrostNip` and `shieldShockwave` on the two looks
  below. `impact_buff` is silent and `impactBuffPlaceholder` is deleted. All
  five load on the client; nobody has heard them. Whether the Stasis thunk
  meets the casing closing needs an ear.
- **Own shield:** the holder sees their own shell far thinner (struts 0.76
  transparent against 0.05 for everyone else); it still thins as the pool
  drains. `ShieldVfxController` decides and passes `seeThrough`.
- **Ice shot look, `projectile_blue_t2`:** a long blue needle with a solid
  triangular wake and frost sparks. Weakest piece of the pass: the head is a
  smooth glowing ellipse, so it reads as a blue disc, not ice. A real ice bolt
  needs a hard-edged body shape in `CosmeticProjectile`.
- **Shockwave look, `shield_shockwave`:** a ground ring to 40 studs in 0.3 s,
  gone by 0.6 s, with 18 glass panes thrown low. Reads strongly at 50 studs. It
  is a flat sheet at the caster's floor height: it will not follow steps and may
  cut through cover.

**For [[design/pvp-spells]]:**

- Stage 4 (Frost Nip as a shot): set `cosmeticEffectId = "projectile_blue_t2"`
  (renamed from `_t1` on 2026-12-26, when Frost Nip became tier 2)
  and `impactEffectId = "impact_chill"`. The look assumed size 0.5 and speed 80.
  The flight sound plays out in full after a hit, as Firebolt's does;
  stopping it needs `CosmeticProjectile.retire()` to stop its sounds.
- Stage 5 (Shield's shockwave): play `shield_shockwave` once at the caster's
  root (`VfxBroadcast.playOn` or `playAt`). For it to replace `shieldForm`, the
  duel Shield must not also play `impact_shield`'s sound; no silent variant
  exists yet.

### Engine wants from the artists

- `rise` with an inner radius, so leaves climb round a player.
- A slow rise out of the floor for `crown` (stones can only pop in).
- `lightEmission` on `EmitterSpec`.
- A hard-edged projectile body shape, and flight sounds stopped on a hit.

## Inferno and Blizzard on modelled shapes (2027-01-02)

The user found both spells underwhelming, then too symmetrical, then plainly
built from primitives. Their shapes are now modelled in Blender by script
(`tools/meshart/props/flame.py`, `blizzard.py`) and loaded once per client by
`Vfx/VfxMesh`. Look only: damage, timing, range and sounds are unchanged.

- **Inferno:** one 17-19 stud flame on the target, seven smaller ones opening
  round it, thrown flames, a racing ring and a scorch. Each flame is one
  part coloured by an image, yellow at the foot to red at the tip (until later
  the same day it was two or three tinted parts). It shoots up, then climbs, thins
  and sways while it fades see-through. Its surface is matte (`Plaster`) and
  its width never grows back: shine and a pulse both made it look inflated. The
  cast is a ring of small flames. A spec asks for the image with
  `texture`; without it a flame takes its tints, as the charge shroud does. The
  impact's light is dim (0.8): at 2.5 it bleached the image to plain yellow.
- **Blizzard:** a layered cloud, wind ribbons, snowflakes, falling icicles and a
  crown of crystals on the edge (`client/Vfx/StormVfx`, `StormSky`). Cast, start
  and end use the same crystals and snow. The thaw (`status_freeze_end`,
  `status_chill_end`) drops crystals too, so Frost Nip's thaw changed with it.
- **Against symmetry:** `disorder` on a crown varies gaps, girth, lean and height.
- **Keeping the view:** `clearsCamera` and the storm's own fade hide pieces close
  to the camera.
- **Boss bombs** keep Inferno's old look as `bomb_burst`.
- **Assets:** "Inferno Flames" `105180164117019`, its image "Inferno Flames - Colour
  Fade" `126752254528006` (painted by `tools/meshart/texture_looks.py`), "Blizzard
  Storm" `97860996629793`.
- **Measured in Studio on the PC:** two storms and an Inferno every second ran at
  60 fps, worst frame 20.5 ms, before the cast, start, end and thaw moved to
  crystals.

**Open:** not seen in a real boss fight or duel, on a phone, or with Reduced
effects. A frozen target's limbs are still wrapped in box ice (`FreezeVfx`), and
the boss freeze casing (`impact_freeze_t3`) still uses wedge shards.

## Sound

Reviewed with the audio session on 2026-12-25 against [[design/AudioDirection]].
Reasoned from the theme, not heard. Nothing is synthesized or uploaded; sound
uploads need the user's yes as a separate batch.

| Moment | Verdict |
|---|---|
| Ice melting off a rig (`status_melt`) | **New**: dry crack, then a short high hiss, about 0.5 s |
| Ice shot in flight (duels) | **New**, quiet. `castFrostNip` covers the launch |
| Shield shockwave (duels) | **New**: a push of air with a glassy edge. In duels it should play in place of `shieldForm`, not on top |
| Stasis landing | **New**, heavier than `freezeHit`: crackle that grows, then a low thunk. `impact_buff` goes silent and the foreign placeholder sound is retired (only Stasis plays it) |
| Ice ending | **One new** dry shatter. Full size when a freeze ends; quieter and higher when a chill ends |
| Chill landing (`impact_chill`) | `freezeHit` faster and quieter, in code; a sixth sound only if a playtest says so |
| Sanctuary, Mend, Stone Wall, fire, all cast cues | Covered |

Timing rules the artists build to, so picture and sound stay in step:

- **The main solid shape is on screen within two frames of the hit.** A shape
  that grows in over 0.3 s looks late against its sound.
- Cast shapes appear at 0 s: blue's shard ring snaps on the cast, red flares on
  it, and green shows something at once even if it then rises slowly.
- Stasis: frost ring at 0 s, casing fully closed at 0.30 s, on the sound's thunk.
- Melt: first chip at 0 s, shells gone by 0.8 s.
- Shockwave: the ring reaches its 40 studs in about 0.3 s.
- Ice ending has two effect ids, `status_freeze_end` and `status_chill_end`.
- **The shield shell, ice and melting ice must break differently to the eye**:
  the shell bursts outward as thin panes with a puff of air, ice drops as
  lumps of crystal, melting ice slumps and steams.
- No sound per solid piece.

### Sounds built (2026-12-25, wired the same day, unheard)

The audio session built and uploaded five sounds on the user's go-ahead. Nobody has
heard them; volumes are first guesses; all were in moderation review when uploaded.
Sources: `tools/sfx/cues/lane_ice.py`; listening page `build/sfx/lanes/ice/audition.html`.

| Key | Asset id | Length | Lands on | Volume |
|---|---|---|---|---|
| `iceMelt` | `127518345919481` | 0.55 s | crack at 0 s | 0.7 |
| `flightFrostNip` | `136733784897336` | 1.24 s | launch; stop at the hit | 0.4, with jitter |
| `shieldShockwave` | `117755482929251` | 0.63 s | push at 0 s | 0.9; in duels in place of `shieldForm` |
| `stasisHit` | `89960361792242` | 0.93 s | strike at 0 s, thunk at 0.30 s | 0.9 |
| `iceShatter` | `114700906882378` | 0.40 s | break at 0 s | 0.8 freeze end; 0.45 at speed 1.2 for chill end |

- The Stasis casing therefore closes at **0.30 s**, not 0.25: the picture moves to the sound.
- `impact_buff` goes silent and nothing is folded in: the user ruled on 2026-11-28 "no sound wanted for now; keep the hook".
- The shatter and the melt may be thin on phone speakers.

Open: the ice shot's speed and range belong to [[design/pvp-spells]] stage 4,
and whether the push lands at once or as the ring arrives to its stage 5.

## Not verified

- That solid pieces at the counts this needs hold frame rate with several
  casters. Measure in stage 1.
- That uploaded images load in the universe; third-party ones do not
  ([[reference/roblox-engine]]). Images we upload ourselves have worked for
  sounds and decals.
- How projectiles, the wall and the charge orb look in the gym.

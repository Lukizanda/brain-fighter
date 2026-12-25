---
type: design
description: Phase 15 plan (2026-12-25; direction decided by the user; capture stage and solid pieces built, no spell changed yet) — the spell VFX overhaul. An audit in the gym found effects wash out on bright walls, green and blue share one sparkle, and most impacts are specks. Direction is "chunky toy magic": solid low-poly shapes first, particles second, one material per school. Holds the audit, the rules, a target per spell, the team and file ownership, and the stages.
updated: 2026-12-25
---

# Spell VFX Overhaul

How the nine spells should look, and how a team builds it. Companion to
[[systems/VisualEffects]] (how effects are drawn), [[design/ArtDirection]] and
[[design/pvp-spells]] (which needs two new looks from this work).

**Status (2026-12-25): stages 0 and 1 built; no spell looks different yet.**
The capture stage and solid pieces work on probe effects. The school artists
(stages 2–6) are next.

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
| Inferno | Eruption, then burning limbs | Same; the eruption keeps its colour on cream |
| Frost Nip | Sparkle hit; pale ice shell | A cluster of shards snapping onto the target; in duels an **ice shot** that can be dodged |
| Shield | Faint bubble; sparkle on cast | A faceted glass shell with a visible rim; in duels a **shockwave ring** on cast |
| Stasis | Same ice as Frost Nip | A full crystal casing, larger and darker than Frost Nip's shards, with a frost ring on the floor |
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

- **Shapes:** `shard` (wedge), `chunk` (block), `ball`, `leaf` (flattened sphere). Native parts, no uploads.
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

## Sound

Reviewed with the audio session on 2026-12-25 against [[design/AudioDirection]].
Reasoned from the theme, not heard. Nothing is synthesized or uploaded; sound
uploads need the user's yes as a separate batch.

| Moment | Verdict |
|---|---|
| Ice melting off a rig (`status_melt`) | **New**: dry crack, then a short high hiss, about 0.5 s |
| Ice shot in flight (duels) | **New**, quiet. `castFrostNip` covers the launch |
| Shield shockwave (duels) | **New**: a push of air with a glassy edge. In duels it should play in place of `shieldForm`, not on top |
| Stasis landing | **New**, heavier than `freezeHit`: crackle that grows, then a low thunk. It also carries the damage-amp buff, so `impact_buff` goes silent and the foreign placeholder sound is retired (only Stasis plays it) |
| Ice ending | **One new** dry shatter. Full size when a freeze ends; quieter and higher when a chill ends |
| Chill landing (`impact_chill`) | `freezeHit` faster and quieter, in code; a sixth sound only if a playtest says so |
| Sanctuary, Mend, Stone Wall, fire, all cast cues | Covered |

Timing rules the artists build to, so picture and sound stay in step:

- **The main solid shape is on screen within two frames of the hit.** A shape
  that grows in over 0.3 s looks late against its sound.
- Cast shapes appear at 0 s: blue's shard ring snaps on the cast, red flares on
  it, and green shows something at once even if it then rises slowly.
- Stasis: frost ring at 0 s, casing fully closed by 0.25 s (0.35 s at most).
- Melt: first chip at 0 s, shells gone by 0.8 s.
- Shockwave: the ring reaches its 40 studs in about 0.3 s.
- Ice ending has two effect ids, `status_freeze_end` and `status_chill_end`.
- **The shield shell, ice and melting ice must break differently to the eye**:
  the shell bursts outward as thin panes with a puff of air, ice drops as
  thick chunks, melting ice slumps and steams.
- No sound per solid piece.

Open: the ice shot's speed and range belong to [[design/pvp-spells]] stage 4,
and whether the push lands at once or as the ring arrives to its stage 5.

## Not verified

- That solid pieces at the counts this needs hold frame rate with several
  casters. Measure in stage 1.
- That uploaded images load in the universe; third-party ones do not
  ([[reference/roblox-engine]]). Images we upload ourselves have worked for
  sounds and decals.
- How projectiles, the wall and the charge orb look in the gym.

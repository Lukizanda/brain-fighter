---
type: system
title: Audio SFX
description: Sound effect inventory and wiring — since 2026-11-28 every played sound is a synthesized one (VfxConfig.SFX, one entry per uploaded file); loops, timed sounds, preloading, and the list of still-silent events
updated: 2027-01-01
---

# Audio SFX

Central reference for all in-game sound effects: what exists, where it's wired, what's silent, and how to add or replace sounds.

---

## Audio Backend

Every live sound effect uses the old `Sound` class (`Instance.new("Sound")`): BlockTapController, SpellMenuGui, GameplayHudGui, BombTapController, `Vfx/spawnEffect`, `Vfx/LoopSound` and `Vfx/SfxPreloader`. The new `AudioPlayer` + `Wire` + `AudioEmitter` API had two consumers, the firearm and melee replication scripts, and both were deleted with the weapon stack ([[systems/Weapon]]). Its wrappers `playSoundFromSource` / `playRandomSoundFromSource` went with them. Since 2026-12-30 the background music is the only user of `AudioPlayer` ([[systems/Music]]).

All `Sound`s that appear under `SoundService` or `workspace` on a client (`SettingsController`'s `DescendantAdded` hook) are routed into one `Sfx` `SoundGroup` under `SoundService`, which is how the SFX volume setting applies ([[systems/Settings]]).

---

## Sound Inventory

### Block tapping (Phase 5.7)

The three Spelling Staff Sounds (`FireSound` / `HitSound` / `FizzleSound`, children of the Tool's Handle) were **deleted with the staff** in Phase 5.7 — see [[systems/LetterBlaster]].

| Event | Where it lives now | Status | Notes |
|-------|-------------------|--------|-------|
| Tap refused (mind full, or buffer rejected) | `FizzleSound.play()` (`src/client/FizzleSound.luau`) | ✅ wired | One Sound shared by every refusal, so it sounds identical wherever it was triggered |
| Block popped | `VfxConfig.EFFECTS.block_pop_{red,green,blue,wild}` → `sound` field, ids `SFX.collectCrack{Red,Green,Blue,Gold}` | ✅ wired | Positional and replicated by construction, rather than a Sound on a Handle. One entry per block colour, resolved by `VfxConfig.resolveBlockPopId` |
| Tap attempt (the old `FireSound`) | — | ❌ dropped | There is no weapon to fire |
| Hit confirmation (the old `HitSound`) | folded into the block pop | ✅ wired | Was shooter-only; the pop is heard by everyone |
| Cooldown gate | — | ❌ silent | low priority — fast repeat tap |
| Raycast miss | — | ❌ silent | intentional — no target = no cue needed |

**The fizzle asset id is no longer duplicated.** It used to have a second copy in `src/StarterPack/Spelling Staff/Handle/FizzleSound.model.json`, because Rojo JSON cannot reference a Luau constant and every client needed the id on its own replicated copy of that Sound. That file is gone; `VfxConfig.SFX.fizzle` is now the only place it lives.

---

### Synthesized sounds (`VfxConfig.SFX` → `spawnEffect`), wired 2026-11-28

Every sound the game plays is now one synthesized for it ([[design/audio-sfx-synthesis]]; the style rules are [[design/AudioDirection]]). `VfxConfig.SFX` has one entry per uploaded file, named after it (`castFirebolt` is `BF_Firebolt_Cast`), and `tools/sfx/chosen.json` maps each asset id back to its render. One placeholder is left: `impactBuffPlaceholder`, for a buff landing, whose sound is deferred.

Roblox cannot replace an audio asset in place. Shipping a re-render means a new upload and a new id on that entry's line.

| What changed | Where |
|---|---|
| Each spell has its own cast sound (was one swoosh at three pitches) | `castEntry(palette, tier, soundId)` |
| Each block colour has its own crack (was one sound) | `blockPopEntry(palette, soundId)` |
| Events that borrowed another effect whole now have their own entry: the borrowed look with their own sound | `boss_ward_up`, `boss_ward_break`, `boss_entrance_start`, `boss_entrance_land`, `boss_eat`, `scramble_land`, `scramble_hatch`, `scramble_tap`, `scramble_defuse`, `teleport_depart`, `teleport_arrive` (built by `withSound` after the `EFFECTS` literal; named in `BossConstants`, `BombConstants`, `ArenaEntryConstants`) |
| Dash and roll are sound-only effects in code (were `Sound` instances kept in the place file) | `EFFECTS.dash`, `EFFECTS.roll`, played by `DashController:_playSound` |
| The collect stream has a sound, on the collector | `EFFECTS.collect_stream`, played by `collectStream.play` |
| Burning and a raised shield loop a sound for as long as they last | `Vfx/LoopSound` (`start` / `stop` with a fade), called by `InfernoVfx` and `ShieldVfx`; ids `SFX.burningLoop`, `SFX.shieldHumLoop` |
| The Ground Slam has a warning sound that ends as the slam lands | `EFFECTS.boss_slam_rise`, played by the client's `BossPoses/Telegraph` when it first sees a slam windup |
| The Ground Slam's sound is no longer cut off | `SkillVisuals.spawnShockwave` plays its effect on an anchor of its own. It used to parent the sound to the ring, which is destroyed after 0.5 s; the slam sound runs 1.8 s |
| The fizzle plays at its own speed | `SFX.FIZZLE_PLAYBACK_SPEED = 1` (was 0.55, to bend the cast swoosh into a buzzer) |

**Volume and pitch.** The files are balanced against each other and pitched as chosen, so a `SoundSpec`'s `volume` now only says how prominent the event is. `pitchRange` is absent, or `SFX_JITTER` (0.97 to 1.03) on sounds that repeat many times a minute. The old ranges went down to 0.28 because one stock sample was being bent into several roles.

**Timed sounds.** Two sounds must line up with the picture: the collect stream has its landing baked in at 0.4 s (`collectStream`'s `FLIGHT_SEC`), and the slam warning must end on the landing. Two things serve that:
- `client/Vfx/SfxPreloader` fetches every `VfxConfig.SFX` id at client start. Without it the first play of a sound started about 0.4 s late in Studio.
- `spawnEffect(effect, anchor, soundStartSec)` starts a sound part-way into its file. The Telegraph uses it when a client sees the slam windup late, so the sound still ends on the landing. If less than 0.5 s of warning is left, the sound is skipped.

**Colour, 2026-12-17.** The nine casts and the damage, freeze and heal hits were replaced by versions that open with their colour's signature (`BF_Red_…`, `BF_Blue_…`, `BF_Green_…`; see [[design/AudioDirection]]). `castEntry` takes an optional volume scale, used for the Shield and Blizzard (formerly Stasis) casts.

**Ice events, 2026-12-25 (commit `dc5d8f1`, wired by the spell VFX session).** Five sounds for the looks of [[design/spell-vfx]], all unheard:

| `VfxConfig.SFX` key | Plays on | Volume |
|---|---|---|
| `iceMelt` | `status_melt` | 0.7 |
| `stasisHit` | `impact_freeze_t3`, now Blizzard freezing a boss | 0.9 |
| `iceShatter` | `status_freeze_end`; `status_chill_end` quieter and pitched up | 0.8; 0.45 at speed 1.17–1.23 |
| `flightFrostNip` | `projectile_blue_t2` | 0.4, jittered |
| `shieldShockwave` | `shield_shockwave` | 0.9 |

- The last two are heard only once [[design/pvp-spells]] stages 4 and 5 use those looks. In duels the shockwave is meant to play in place of `shieldForm`, not on top.
- The flight sound is not cut when the shot lands (`CosmeticProjectile` leaves sounds playing, as for Firebolt); it was designed to be cut, so a short flight has a 1.2 s fading tail.
- `impact_buff` is silent and the placeholder asset is gone (the user, 2026-11-28: "no sound wanted for now; keep the hook").

**Not yet done:** the scramble tap was designed to climb the scale one step per letter (set `PlaybackSpeed` per tap); it plays at one pitch, because `VfxBroadcast.playAt` carries no pitch. The boss waking up reuses the old entrance rumble and landing thud ([[systems/Boss]] § Entrance); it has no snore or roar of its own. Volley (T4, parked) borrows Firebolt's cast and flight sounds.

How it was checked (2026-11-28, one Studio client): all 52 sound-carrying effects load; dash and roll play through the real input path; the slam sound is still playing after its ring is gone; both loops start, and are removed after their fade; the collect stream and the offset slam warning play. **Nobody has listened to them in a fight yet**, and about half were never heard by the user at all.

`spawnEffect` skips the `rbxassetid://0` placeholder rather than playing it,
which is what stopped the `Failed to load sound` spam. Sounds are parented to
the anchor (BasePart or Attachment) for 3D positional audio — deliberately
*not* to the emitter attachment, which is destroyed on `totalDurationSec` and
is routinely shorter than the sound. A `pitchRange` jitters `PlaybackSpeed`
per play so one asset reused every cast doesn't get repetitive.

---

### Two traps that make a world SFX inaudible

Both of these were live bugs, found when boss fire turned out to be silent
despite being correctly wired. Check them before concluding an id is wrong.

**1. A Sound is a child of its anchor, so it dies when the anchor dies.**
`spawnEffect` parents its Sound to the anchor part. Hanging a *one-shot* cue
on `cosmeticEffectId` therefore ties it to the projectile: destroy the shot
on impact and the sound is destroyed mid-play. (The same trap cut off the Ground Slam, whose
sound hung on a ring that lasts 0.5 s; fixed 2026-11-28.) `cosmeticEffectId` is for
trails, which are supposed to stop when the shot stops. One-shot cues want
`launchEffectId` (fired at the muzzle on its own throwaway anchor, via
`SkillVisuals.spawnEffectAtPoint`) or `destroyEffectId`.

**2. Roblox's default 3D attenuation is tuned for effects that happen on
top of you.** Default `EmitterSize` is 10 studs with Inverse rolloff, so a
sound roughly scales by `EmitterSize / distance`. Brain engages from up to
100 studs — that is about a tenth volume, i.e. inaudible, which is exactly
what boss fire did. `SoundSpec` takes `emitterSize` and `rollOffMaxDistance`
for this; both are left at engine defaults unless a spec sets them, so
tuning a long-range cue can't quietly re-balance every close-range spell.

Current long-range entries: `projectile_boss_fireball`,
`aoe_boss_groundslam` and every `boss_*` entry at `emitterSize = 120` / `rollOffMaxDistance = 400`
(past Brain's 100-stud engagement range, so attenuation stays flat across
the arena); `projectile_destroy` and the `scramble_*` entries at a more modest 40 / 300, since the wall a
player is hiding behind is right next to them anyway.

---

### Projectile death cue (`projectile_destroy`) — 2026-08-04

**Every projectile now makes a sound where it dies**, whatever killed it.
This is an audio-readability requirement, not decoration: a player in cover
with no line of sight to the boss needs to hear the volley land — and stop
landing — to know when it is safe to break out. The impact burst only ever
fired on a *direct hit*, so precisely the case where the listener can't see
the shot (it struck the wall they're hiding behind) was the silent one.

Wiring is `deliveryParams.destroyEffectId`, defaulted in `SkillDelivery` to
`DEFAULT_DESTROY_EFFECT_ID = "projectile_destroy"`, so it covers the whole
roster with no per-spell config. Two deliberate suppressions, both to avoid
double-cueing a single death:

| Case | Cue | Why |
|---|---|---|
| Splash shot (`impactRadius > 0`, e.g. Fireball) | none | `spawnShockwave` already fires on *every* detonation cause, server-side |
| Single-target direct rig hit **with** `impactEffectId` | none | the server's impact burst already covers it |
| Single-target direct rig hit **without** `impactEffectId` (player Volley — parked since 2026-09-23, so no live spell takes this branch today) | `projectile_destroy` | previously silent |
| Stopped on world geometry | `projectile_destroy` | previously silent — **the cover case** |
| Expired mid-air | `projectile_destroy` | previously silent |
| Died on a shield shell | `shield_block` | unchanged; already had its own cue |

**Which VM plays it** matters, because both VMs run the `projectile` handler
for a player cast (the server via `SpellCastService` → `SpellExecutor`) and
double-playing is the easy mistake here:

- `SkillDelivery.detonate()` plays it **client-VM only** — that covers the
  caster's own shot, which is the one client that skips the broadcast.
- Every *other* client hears it from its own `CosmeticProjectile`, which
  reproduces the cue from `destroyEffectId` / `hasImpactCue` on the launch
  payload.
- Boss fire is server-only, so it never reaches the `detonate` branch at all
  and the cosmetic is the sole source — which is what makes the boss audible
  through a wall.

`CosmeticProjectile` distinguishes wall-from-rig with a Humanoid-ancestor
walk (`hitARig`) so a body hit stays on the server's burst while a wall
still thuds.

**Tuning note**: Brain's `FireballVolley` is `count = 20`, so this plays up
to 20 times ~0.15 s apart. Kept quiet (`volume = 0.40`)
deliberately; if a volley reads as a machine-gun patter in playtest, drop
the volume further or add a rate cap rather than removing the cue.

---

### FizzleSound (SoundService, non-positional)

`src/client/FizzleSound.luau` (2026-12-30) owns the one refusal Sound:
`VfxConfig.SFX.fizzle` at `SFX.FIZZLE_VOLUME` (1) and
`SFX.FIZZLE_PLAYBACK_SPEED` (1), parented to `SoundService`. It replaced a
Sound per script. Callers: `BlockTapController`, `BombTapController`,
`SpellCastController`, `SpellMenuGui`, `GameplayHudGui`.

### SpellMenuGui

**Resolved 2026-08-03** — was `rbxassetid://0`, which failed to load on every
refused cast. Now reads `VfxConfig.SFX.fizzle`. Since 2026-11-28 that is a
synthesized fizzle of its own, played at its own speed.

| Event | Status | Notes |
|-------|--------|-------|
| No target in range (red/blue cast) | ✅ wired | `FizzleSound.play()` |
| CastAction failure (no mana / tier) | ✅ wired | `FizzleSound.play()` |
| Server refused the cast (played by `SpellCastController`) | ✅ wired | `FizzleSound.play()`, at volume 1 since 2026-12-30 |
| Successful cast | ❌ silent | no success chime yet |
| No character (edge case) | ❌ silent | intentional — unreachable in normal play |

---

### GameplayHudGui

**Resolved 2026-08-03** — same fix as SpellMenuGui, so a
refused action sounds identical wherever it was triggered from.

| Event | Status | Notes |
|-------|--------|-------|
| Memorize failure (empty buffer / invalid word) | ✅ wired | `FizzleSound.play()` |
| Memorize success | ❌ silent | no success chime yet |

---

### Player State

No sounds wired for any player lifecycle event. `CharacterSystemsLoader.client.luau` has no audio logic.

| Event | Status |
|-------|--------|
| Death | ❌ silent |
| Respawn | ❌ silent |

The firearm, melee and loadout-drop sections were removed 2026-11-04: those systems were deleted ([[systems/Weapon]], [[systems/Loadout]]), so they have no sounds left to wire.

---

## Gap Priority

| Priority | Gap | Effort |
|----------|-----|--------|
| ~~High~~ **Done 2026-11-28** | Every `VfxConfig.SFX` id was a stand-in (12 entries on 6 assets). Replaced by 49 synthesized sounds; see "Synthesized sounds" above. Left: a listening pass in real fights, and the buff sound. | done |
| ~~High~~ | ~~FizzleSound SoundId in Studio (LetterBlaster)~~ — **resolved 5.7**: the Studio-side Sound is gone; the cue is built from `VfxConfig.SFX.fizzle` in code | done |
| Medium | `EffectSpec.beam` is declared but still unimplemented in `spawnEffect` (`emitters`, `sound` and, since 2026-08-08, `light` are consumed) | moderate |
| ~~Medium~~ **Done 2026-11-28** | Projectile trails (`projectile_red_t1/t2/t4`) play a purpose-made flight sound, a one-shot at launch that rides the shot | done |
| **Done 2026-12-31** | Boss eye laser: charge, ignition, hum at the boss, cutting-torch burn where it lands, end (`SFX.bossLaser*`); the two loops are played by `BossPoses/EyeLaser` | done |
| **Done 2027-01-01** | Boss warnings (`SFX.bossWarn*`, played by `BossWarningGui`), death (`SFX.bossDeath*`) and mumble voice (`SFX.bossTalk*`, played by `BossDialogueGui`): 19 sounds, picked by the user by ear. All seen starting on time in a real round | done |
| ~~Medium~~ **Done 2026-11-28** | Boss `FireballVolley` launch (`SFX.bossVolleyShot`) and impact (`SFX.damageHit`) | done |
| ~~Medium~~ **Done 2026-11-28** | Boss `GroundSlam`: its own landing sound, a warning sound before it, and the cut-off fixed | done |
| ~~Low~~ **Done 2026-11-28** | `impact_knockup` has its own sound (`SFX.knockup`) | done |
| ~~Low~~ **Done 2026-08-04** | Single-target projectiles that hit a wall or expired mid-air were silent — `detonate()` only played `impactEffectId` on a direct victim hit. Now every projectile death is audible via `projectile_destroy`; see "Projectile death cue" below | done |
| Medium | Ice melt (`status_melt` in `VfxConfig`, silent today): a short crack and hiss. No wired sound fits; uploading one needs the user's approval | synthesize + upload |
| Medium | Memorize success chime | new Sound in GameplayHudGui |
| Medium | Spell cast success sound | new Sound in SpellMenuGui |
| Low | Death / respawn stings | CharacterSystemsLoader or DeathHandler |

---

## How to Add a New Sound

### Tool-child sound (removed pattern — do not reach for this)

The Spelling Staff hung named `Sound` children off its Handle and looked them up
via `FindFirstChild`. The pattern is recorded here because it is the obvious
thing to reinvent, and it has two traps:

- A Sound parented to anything that is **not a `BasePart`** is non-positional —
  full volume from anywhere on the map. That is why the staff's Sounds had to
  move from the Tool to the Handle before they could be replicated at all.
- The `SoundId` lives in `.model.json`, which cannot reference a Luau constant,
  so the id gets duplicated and drifts.

For a world sound, put it in a `VfxConfig.EFFECTS` entry instead (positional and
replicated by construction). For a refusal or UI cue, use a client-local Sound in
`SoundService` built from a `VfxConfig.SFX` constant.

### UI sound in SoundService (old Sound class)

```lua
local SoundService = game:GetService("SoundService")
local mySound = Instance.new("Sound")
mySound.SoundId = "rbxassetid://<ID>"
mySound.Volume = 1
mySound.Parent = SoundService
-- play it:
mySound:Play()
```

Create once at module level; call `:Play()` at every event site.

### Firearm / melee weapon sound (new AudioPlayer system)

> **Historical (2026-09-20 lint).** The weapon stack is gone ([[systems/Weapon]] REMOVED; melee in refactor chunk 11) and `playSoundFromSource.luau` / `playRandomSoundFromSource.luau` went with it. Kept as the record of how positional AudioPlayer sound was done; there is no live consumer and no replacement utility — spell audio goes through `spawnEffect` ([[systems/VisualEffects]]).

Use `playSoundFromSource(templateAudioPlayer, targetPart)` from
`src/shared/Weapon/Scripts/Utility/playSoundFromSource.luau`.
The template AudioPlayer must be an instance accessible to the caller (usually a child of the weapon model).

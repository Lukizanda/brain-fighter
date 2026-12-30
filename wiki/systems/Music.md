---
type: system
description: Background music on the client (built 2026-12-30) — `Music.trackFor` picks lobby, boss or versus from the player's state and arena mode; `MusicController` plays it through the AudioPlayer API with crossfades, a dip under the word ward, and its own Music slider. Asset ids, loop points and levels in `MusicConstants`.
updated: 2026-12-31
---

# Music

One looping track for the lobby, one for the boss fight, one for versus. The songs themselves (direction, sketches, checks, reserve): [[design/music]].

## Ownership

| Thing | Owner | Lives in |
|---|---|---|
| Which track a situation asks for (pure, tested) | `Music` | `src/shared/Music/init.luau` |
| Asset ids, loop regions, level, fades, the dip | `MusicConstants` | `src/shared/Music/MusicConstants.luau` |
| Playing it: everything under `SoundService.Music` | `MusicController` (LocalScript) | `src/client/MusicController.client.luau` |
| The Music slider's stored value | `Settings` | [[systems/Settings]] |

Nothing else plays music. The server is not involved.

## Which track

| Player | Track |
|---|---|
| No `PlayerState` yet | silence |
| In the lobby or queued | Lobby |
| In a `PvEBoss` arena (or the Default arena), boss alive | Boss |
| Same, boss not landed yet or defeated | silence |
| In a `PvPDuel` or `PvPBotDuel` arena | Versus |

- State and arena come from the player's attributes and the slot's `Mode`, as in `ArenaLighting`. A slot that streams in late re-resolves.
- **"Boss alive" comes from `BossHealthChanged`**, not the boss Model: the server sends it to the arena's roster and to anyone joining mid-fight, and it does not depend on streaming. It is cleared only when the player's state leaves `InArena`, because the message can arrive just ahead of that state.
- So the entrance rumble plays over silence, the music starts with the landing, and it stops on the defeat.

## Signal path

`AudioPlayer` (one per track, crossfade) → `Dip` fader → `Setting` fader → `AudioDeviceOutput`. Each volume has one job and one writer.

- **Loop:** the file has 1 s of the loop on each side. `LoopRegion` starts at 1 s and playback starts there, so silence added by re-encoding can't reach the loop.
- **Level:** `TRACK_VOLUME` 0.4, about 8 dB under the effects when both sliders are equal (both default to 80).
- **Dip:** -6 dB for 1.5 s when `WardUp` turns true on this arena's boss, the one effect the boss track nearly covers. The slam does not dip: it repeats, and the music would pump.
- The effects slider routes only `Sound` instances, so it never touches music.

## Adding or replacing a track

A song can't be updated in place. Render and approve it, `music_package.py <song>`, upload (ask the user first), then put the new id and loop region in `MusicConstants` and `tools/sfx/music/approved.json`. A new mode needs a line in `MODE_TRACK`.

## Verification (2026-12-30, one playtest, one client)

- Unit suite 12/12, including `music_tests` and the extended `settings_tests`.
- Lobby → boss → lobby → bot duel → lobby, measured at the `Setting` fader's output: silent from arrival to the landing, boss track at full level on the landing, dip 1.00 → 0.50 → 1.00 on the ward, faded out within 1.5 s of the defeat, versus crossfaded with the lobby. The lobby restarts from its first bar.
- Slider 80 → 0 → 40: level 0.018 → 0 → 0.012.
- The user, 2026-12-31: "music seems good for now". What to look at if it is reopened: [[design/music]] (top note).
- **Not checked:** joining a fight already under way; the human duel pads (same mode table, covered by the unit test only); a phone.

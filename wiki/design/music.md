---
type: design
description: Phase 16 (2026-12-29; all three tracks approved by ear, uploaded and playing in the game since 2026-12-30, accepted for now 2026-12-31) — background music for the lobby, boss fight and versus, synthesized with the effects' chip model. Direction per mode, the shared key, the rounds of sketches, how a loop is made seamless, uploads, Roblox limits, stages.
updated: 2026-12-31
---

# Background Music

> [!NOTE]
> **Pick up here (2026-12-31).** The user: "music seems good for now", to be iterated on in a later session if needed. Nothing is owed. If it is reopened:
> - **Quick changes, no upload:** level, fades, the ward dip and silence after a boss win are all in `MusicConstants` / `Music.trackFor` ([[systems/Music]]).
> - **Changing a tune:** edit `tracks.py`, render, the user approves by ear, then a new upload (ask first) and a new asset id.
> - **No specific verdict yet** on: level under real spells, a click at the loop point, the boss track starting on the landing, silence after the win.
> - **Untested:** joining a boss fight under way, a duel between two real players, a phone.
> - **Parked:** boss music that builds as the Brain weakens; the eight reserve songs, for future bosses or a rethink.

Three looping tracks, one each for the lobby, the boss fight and versus (1v1 and the bot duel). Asked for by the user on 2026-12-29. Style rules: [[design/AudioDirection]]. How sound work is done: [docs/agents/audio-sfx.md](../../docs/agents/audio-sfx.md).

## Decided by the user (2026-12-29)

- **Moods to sketch:** lobby "warm and curious" and "RPG town"; boss "heavy and looming" and "heroic battle"; versus "playful rivalry" and "tense showdown".
- **Tune:** short tunes with gaps while people are spelling.
- **One boss track for now.** Music that builds as the Brain weakens can come later.
- **Round 1 picks, by ear:** lobby "Warm and curious", versus "Playful rivalry", boss "Mix of both". No notes, and the music level was left at 8 dB under the effects.

The rest of this page is the agreed proposal; its numbers are the agent's judgement until the user has listened.

## Direction

- **Same chip model as the effects**, original tunes only.
- **One set of notes, three homes.** Every track uses only the notes of D major: lobby home D, boss home B (minor), versus home E. The word and reward chimes (D pentatonic) are in tune over all three. The boss voice (G#) and the attacks (D#) are outside the set, so they still sound foreign. `seq.py` refuses any other note.
- **Room for the spells.** Tunes sit around 250–660 Hz. Almost nothing is above 2,400 Hz, where blue spells live. No bells: they mean a green spell or a reward.
- Full loops: lobby 64 s (90 BPM), boss 75 s (129 BPM), versus 64 s (150 BPM).

## Round 2: full length

- Lobby and versus open with the approved sketch bar for bar (after levelling they differ from it by -44 and -64 dB), then add new parts and return to the first tune.
- "Mix of both" was ambiguous, so the boss has two takes at the looming sketch's tempo: **taking turns** (the two moods trade places) and **blended** (the heroic tune over the heavy drums).
- Over all four, only the ward going up over "blended" is not at least 6 dB clear of the music in some main band (-2 dB). The planned dip for big boss moments should include the ward.

## Round 3: the boss again

The user approved lobby and versus at full length and rejected both boss mixes: "The music sounds heroic like the protagonist is travelling in the open world rather than a boss fight". Three new sketches in `music/boss_round3.py`, with round 1's "Heavy and looming" as a comparison (`--set boss3`, page `music_boss3.html`):

- **Relentless** (150 BPM): a grinding bass riff and short brass stabs, no long tune.
- **Stomping giant** (113 BPM): a slow march with a villain's theme in the low brass.
- **Closing in** (129 BPM): a nagging figure that creeps higher, with dead stops.

Tune measurements (a proxy, not proof). Half steps are the clearest difference: 22% of moves in the rejected tune, 50-53% in the new ones. Notes average 0.25-0.47 s against 0.64 s.

**The user picked "Closing in" (2026-12-30)** and keeps the other three for later: "the other 3 we can keep to reuse for other bosses when we add them".

- The full boss track (`song_boss` in `tracks.py`, 75 s) opens with the sketch bar for bar, goes quiet and stalks, returns higher, then piles up to a dead stop. The user approved it at full length on 2026-12-30. The ward going up is its least clear effect (6 dB).
- **Reserve for future bosses:** Relentless, Stomping giant, Heavy and looming. They are 16-bar sketches and need extending before use.
- **Nothing unchosen is thrown away** (user, 2026-12-30: "keep a backup so we can revisit them if needed, i didnt think they were bad"). All eight unchosen songs are in `RESERVE` in `tracks.py`: those three, plus RPG town, Tense showdown, Heroic battle, Taking turns and Blended. `music_render.py --set reserve` rebuilds them on their own page, `music_reserve.html`.

`music/approved.json` holds a fingerprint of each approved and reserve song; `music_render.py` fails if a later change alters it.

## Tools

`python tools/sfx/music_render.py` renders the songs in `tools/sfx/music/tracks.py` (`--set sketches` for round 1), checks them, and writes `build/sfx/music/music.html`.

- `music/seq.py`: the sequencer. Time is in 60 Hz frames, so a bar is a whole number of samples.
- **Seam:** the song is rendered as a circle; notes ringing past the last bar line are added to the first bar. Proof: the file played twice is compared with the piece rendered twice as long. The six sketches differ by −180 dB, which is rounding.
- **Under spells:** each song is measured against a run of real effects at in-game volume, with music 8 dB down. In round 1 every effect but two stands at least 6 dB above the music in at least one of its main bands. The two are the ward going up over "heroic battle" (5 dB) and one red hit over "tense showdown" (1 dB). The thump of the letter cracks is often covered by the bass; their bright part is not.
- Songs have their own checks. The effects' 6 s lint is unchanged.

## Game side

Built 2026-12-30: [[systems/Music]]. Two choices made while building:

- The boss track also stops when the boss is defeated, so the win is not played over fight music.
- Only the ward going up dips the music. The entrance plays before the track starts, and the slam repeats too often to dip for.

## Upload test (2026-12-30)

`python tools/sfx/music_package.py <song>` writes the upload file: the approved loop with 1 s of itself on each side. The game must set `LoopRegion` to 1 s .. 1 s + loop length and start at `TimePosition = 1`. The user approved each upload.

| Track | Asset | Loop region | Roblox review |
|---|---|---|---|
| Lobby | `111523506623685` | 1–65 s | Approved |
| Boss | `80893342773836` | 1–75.667 s | Approved |
| Versus | `88857833155490` | 1–65 s | Approved |

Boss and versus: lengths match their files, and 0.4 s of sound one loop apart correlates above 0.999 after re-encoding. Lobby, measured in Edit mode with an `AudioPlayer` wired to an `AudioAnalyzer` (no speaker, no playtest):

- The asset is 66 s, the same as the file. Matching moments 64 s apart still line up after re-encoding.
- Over 5 s of playback across the join, mixer time and song position agree to about 1 ms, so nothing is inserted at the loop.
- The level goes straight from the end of the last bar to the first downbeat, with no silent window. Readings are 21 ms apart, so a shorter click is not ruled out; the user's ear in the game settles that.

## Roblox limits (docs read 2026-12-29)

- Under 7 minutes and 20 MB per file. A mono WAV reaches 20 MB at about 208 s.
- Upload quota: the docs still disagree. Audio assets page: 2,000 per 30 days if ID-verified. Open Cloud assets guide: 100 per month. About four uploads are needed.
- Audio can't be updated in place.
- Songs go through a copyright check. Forum reports say automatic copyright takedowns can't be reversed by support.

## Stages

| Stage | Work | Status |
|---|---|---|
| 1 | Sequencer, voices, checks, listening page, six sketches | Built 2026-12-29; heard by the user |
| 2 | The user picks | Done 2026-12-29 |
| 3 | Full-length tracks, approved by ear | Done: lobby and versus 2026-12-29, boss 2026-12-30 |
| 4 | Test upload, then the three tracks (ask before each) | Done 2026-12-30, all three passed Roblox's review |
| 5 | `MusicController`, Music slider, playtest | Built 2026-12-30, measured in a playtest; accepted for now by the user 2026-12-31 |

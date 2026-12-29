#!/usr/bin/env python3
"""Render the music, check it, and build the listening page.

    python tools/sfx/render.py        (once, so the effects exist)
    python tools/sfx/music_render.py  -> build/sfx/music/*.wav, music.html
    python tools/sfx/music_render.py --set sketches   (round 1; boss3 = boss round 3; reserve = kept backups)

Music has its own checks because the effects' lint is about one-shots (6 s cap,
edge clicks). What is checked here, per song:
  seam      the loop laid end to end twice, rendered as one long piece, must
            equal the file played twice (reported as the size of the difference)
  peak      no clipping at the shared loudness
  key       seq.py refuses any note outside D major
  spells    the song under a run of real effects at their in-game volumes: how
            far each effect's first 0.15 s stands above the music in the
            effect's own frequency bands
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from scipy.io import wavfile

sys.path.insert(0, str(Path(__file__).parent))

import metrics  # noqa: E402
from kit import SAMPLE_RATE  # noqa: E402
from music import seq  # noqa: E402
from music.boss_round3 import BOSS_ROUND_3  # noqa: E402
from music.sketches import SKETCHES  # noqa: E402
from music.tracks import RESERVE, TRACKS  # noqa: E402

BUILD = Path("build/sfx")
OUT = BUILD / "music"
CHOSEN = Path(__file__).parent / "chosen.json"
APPROVED = Path(__file__).parent / "music" / "approved.json"
TEMPLATE = Path(__file__).parent / "music" / "page.html"
INT16_MAX = 32767
SETS = {
    "sketches": (SKETCHES, "Music sketches, round 1"),
    "tracks": (TRACKS, "Full-length music, round 4"),
    "reserve": (RESERVE, "Music in reserve: not chosen, kept to revisit"),
    "boss3": (BOSS_ROUND_3, "Boss music, round 3"),
}

# Every song file has the same average loudness, so none wins by being louder.
SONG_RMS_DBFS = -20.0
PEAK_FAIL_ABOVE_DBFS = -0.5
SEAM_FAIL_ABOVE_DB = -60.0
# How far the page (and, to start with, the game) turns music down under
# effects. A judgement until the user has heard it.
MUSIC_UNDER_EFFECTS_DB = -8.0
# The mix of effects can stack up; this headroom is taken off effects and
# music alike on the page.
MIX_HEADROOM_DB = -5.0

SIGNATURE_SEC = 0.15         # a spell's colour is heard in this time
EFFECT_BAND_SHARE = 0.8      # compare in the bands holding this much of it
MAIN_BAND_SHARE = 0.05       # a third-octave band with this much of it is a main band
CLEAR_DB = 6.0               # judgement: this far above the music is clear
BAND_EDGES_HZ = 50.0 * 2.0 ** (np.arange(0, 26) / 3.0)

# (seconds, sound name, in-game volume from VfxConfig). Fast spelling is one
# letter every 0.3 s: the crack at once, the stream with it.
CRACKS = ("BF_Collect_Crack_Red", "BF_Collect_Crack_Blue", "BF_Collect_Crack_Green", "BF_Collect_Crack_Gold")


def spelling(start: float, letters: int) -> list[tuple[float, str, float]]:
    out = []
    for i in range(letters):
        at = start + 0.3 * i
        out += [(at, CRACKS[i % len(CRACKS)], 0.55), (at, "BF_Collect_Stream", 0.5)]
    return out


RUNS = {
    "lobby": spelling(1.0, 4) + [
        (3.6, "BF_Red_Firebolt_Cast", 0.8), (4.2, "BF_Red_Damage_Hit", 0.85),
    ] + spelling(6.5, 5) + [
        (9.5, "BF_Green_Mend_Cast", 0.8), (10.2, "BF_Green_Heal_Hit", 0.85),
        (12.5, "BF_Blue_FrostNip_Cast", 1.0), (13.0, "BF_Blue_Freeze_Hit", 0.85),
    ],
    "boss": spelling(1.0, 6) + [
        (3.8, "BF_Red_Fireball_Cast", 1.0), (4.8, "BF_Fireball_Explosion", 1.0),
        (6.0, "BF_Boss_Volley_Shot", 0.8), (6.3, "BF_Boss_Volley_Shot", 0.8), (6.6, "BF_Boss_Volley_Shot", 0.8),
        (7.2, "BF_Projectile_Death", 0.4), (7.5, "BF_Projectile_Death", 0.4),
    ] + spelling(8.5, 5) + [
        (10.6, "BF_Blue_Shield_Cast", 0.8), (11.5, "BF_Boss_Slam_Rise", 0.9), (13.3, "BF_Boss_GroundSlam", 1.0),
        (15.6, "BF_Green_Mend_Cast", 0.8), (16.3, "BF_Green_Heal_Hit", 0.85),
        (17.5, "BF_Boss_Ward_Up", 1.0), (19.5, "BF_Boss_Ward_Break", 1.0),
    ],
    "versus": spelling(1.0, 6) + [
        (3.6, "BF_Red_Firebolt_Cast", 0.8), (4.2, "BF_Red_Damage_Hit", 0.85),
        (5.0, "BF_Blue_Shield_Cast", 0.8), (6.0, "BF_Shield_Block", 0.9),
    ] + spelling(7.0, 6) + [
        (9.3, "BF_Blue_FrostNip_Cast", 1.0), (9.9, "BF_Blue_Freeze_Hit", 0.85),
        (11.2, "BF_Green_Mend_Cast", 0.8), (11.9, "BF_Green_Heal_Hit", 0.85),
        (13.2, "BF_Red_Fireball_Cast", 1.0), (14.2, "BF_Fireball_Explosion", 1.0),
    ],
}


def gain(db: float) -> float:
    return 10.0 ** (db / 20.0)


def db(ratio: float) -> float:
    return 20.0 * np.log10(max(float(ratio), 1e-9))


def rms(x: np.ndarray) -> float:
    return float(np.sqrt(np.mean(x ** 2)))


def write_wav(path: Path, x: np.ndarray) -> None:
    wavfile.write(path, SAMPLE_RATE, np.round(np.clip(x, -1.0, 1.0) * INT16_MAX).astype(np.int16))


def load_effects() -> dict[str, np.ndarray]:
    """The approved effect renders with their level balance applied."""
    out = {}
    for sound in json.loads(CHOSEN.read_text(encoding="utf-8"))["sounds"]:
        root = BUILD / "lanes" / sound["lane"] if sound.get("lane") else BUILD
        _, samples = wavfile.read(root / sound["kit"] / f"{sound['cue']}.wav")
        out[sound["name"]] = samples / 32768.0 * gain(sound.get("gainDb", 0.0))
    return out


def build_run(events, effects) -> np.ndarray:
    end = max(at + len(effects[name]) / SAMPLE_RATE for at, name, _ in events)
    out = np.zeros(int((end + 0.5) * SAMPLE_RATE))
    for at, name, volume in events:
        start = int(at * SAMPLE_RATE)
        x = effects[name] * volume
        out[start:start + len(x)] += x
    return out


def band_power(x: np.ndarray) -> np.ndarray:
    freqs, power = metrics.spectrum(x * np.hanning(len(x)))
    return np.array([power[(freqs >= a) & (freqs < b)].sum() for a, b in zip(BAND_EDGES_HZ[:-1], BAND_EDGES_HZ[1:])])


def spell_margins(song: np.ndarray, events, effects) -> list[tuple[float, float, float, str]]:
    """Per effect: how far it stands above the music over all its main bands
    together, and in its single clearest main band (a crack whose thump is
    covered can still be heard, and told apart, by its bright part)."""
    n = int(SIGNATURE_SEC * SAMPLE_RATE)
    margins = []
    for at, name, volume in events:
        fx = effects[name][:n] * volume
        start = int(at * SAMPLE_RATE)
        under = np.take(song, np.arange(start, start + len(fx)), mode="wrap") * gain(MUSIC_UNDER_EFFECTS_DB)
        fx_bands, song_bands = band_power(fx), band_power(under)
        order = np.argsort(fx_bands)[::-1]
        keep = order[: int(np.searchsorted(np.cumsum(fx_bands[order]) / fx_bands.sum(), EFFECT_BAND_SHARE)) + 1]
        together = 10.0 * np.log10(fx_bands[keep].sum() / (song_bands[keep].sum() + 1e-12))
        main = fx_bands >= MAIN_BAND_SHARE * fx_bands.sum()
        clearest = 10.0 * np.log10(np.max(fx_bands[main] / (song_bands[main] + 1e-12)))
        margins.append((together, clearest, at, name))
    return margins


def seam_difference_db(song: seq.Song, once: np.ndarray) -> float:
    """Compares the file played twice with the piece rendered twice as long."""
    twice = seq.render(song, passes=2)
    return db(rms(twice - np.concatenate([once, once])) / rms(once))


def tune_range(song: seq.Song) -> str:
    notes = [seq.hz(p) for t in song.tracks if t.name in ("tune", "brass") for _, _, p, _ in seq.parse_melody(t, song.bars)]
    return f"{min(notes):.0f}-{max(notes):.0f} Hz"


def stem_levels(song: seq.Song, scale: float) -> str:
    """Each part's own loudness while it sounds, to catch a buried tune."""
    out = []
    for part in song.tracks + song.drums:
        solo = seq.Song(song.id, "", song.mode, "", song.frames_per_step, song.bars,
                        *(([part], []) if isinstance(part, seq.Track) else ([], [part])))
        env = metrics.envelope_db(seq.render(solo) * scale)
        # A drum is a moment, so its loudest window; a line is judged as it holds.
        level = np.percentile(env[env > env.max() - 30.0], 75) if isinstance(part, seq.Track) else env.max()
        out.append(f"{part.name} {level:.0f}")
    return ", ".join(out)


def render_song(which: str, index: int) -> tuple[bool, str, dict]:
    song = SETS[which][0][index]()
    effects = load_effects()
    raw = seq.render(song)
    seam = seam_difference_db(song, raw)
    scale = gain(SONG_RMS_DBFS) / rms(raw)
    x = raw * scale
    peak = db(np.max(np.abs(x)))
    path = OUT / f"{song.id}.wav"
    write_wav(path, x)

    wrap = abs(float(x[0] - x[-1]))
    usual = float(np.percentile(np.abs(np.diff(x)), 99))
    margins = sorted(spell_margins(x, RUNS[song.mode], effects))
    covered = [m for m in margins if m[1] < CLEAR_DB]
    problems = []
    if peak > PEAK_FAIL_ABOVE_DBFS:
        problems.append(f"peak {peak:.1f} dBFS")
    if seam > SEAM_FAIL_ABOVE_DB:
        problems.append(f"seam {seam:.1f} dB")
    approved = json.loads(APPROVED.read_text(encoding="utf-8"))["songs"].get(song.id)
    if approved and hashlib.sha256(path.read_bytes()).hexdigest() != approved["sha256"]:
        problems.append("no longer the render the user approved")

    shares = [100 * metrics.band_share(x, a, b) for a, b in ((0, 150), (150, 600), (600, 2400), (2400, 24000))]
    report = "\n".join([
        f"{'FAIL ' + '; '.join(problems) if problems else 'ok'} {song.id}: {song.bpm:.1f} BPM, "
        f"{song.seconds:.1f} s, tune {tune_range(song)}, peak {peak:.1f} dBFS",
        f"     seam: differs from a true second pass by {seam:.0f} dB; wrap step {wrap:.4f} (99% of steps under {usual:.4f})",
        "     energy %: <150 {:.0f} | 150-600 {:.0f} | 600-2400 {:.0f} | >2400 {:.0f}".format(*shares),
        f"     part levels, dBFS: {stem_levels(song, scale)}",
        f"     effects over music: median {np.median([m[0] for m in margins]):.0f} dB; "
        f"{sum(m[0] < CLEAR_DB for m in margins)} of {len(margins)} under {CLEAR_DB:.0f} dB over all bands, "
        f"{len(covered)} under it even in their clearest band: "
        + (", ".join(f"{n[3:]} {c:.0f}" for _, c, _, n in covered[:8]) or "none"),
    ])
    entry = {
        "id": song.id, "title": song.title, "mode": song.mode, "note": song.note,
        "bpm": round(song.bpm), "wav": base64.b64encode(path.read_bytes()).decode("ascii"),
    }
    return not problems, report, entry


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--set", choices=SETS, default="tracks")
    which = parser.parse_args().set
    songs, heading = SETS[which]
    OUT.mkdir(parents=True, exist_ok=True)
    effects = load_effects()
    page = {"heading": heading, "set": which, "songs": [], "runs": {}, "musicUnderDb": MUSIC_UNDER_EFFECTS_DB, "headroomDb": MIX_HEADROOM_DB}
    failed = False

    for mode, events in RUNS.items():
        path = OUT / f"run_{mode}.wav"
        # Stored quieter so the stacked mix can't clip the file; the page undoes it.
        run = build_run(events, effects) * gain(MIX_HEADROOM_DB)
        if np.max(np.abs(run)) >= 1.0:
            print(f"WARN run_{mode} clips at {db(np.max(np.abs(run))):.1f} dBFS")
        write_wav(path, run)
        page["runs"][mode] = base64.b64encode(path.read_bytes()).decode("ascii")

    with ProcessPoolExecutor() as pool:
        for ok, report, entry in pool.map(render_song, [which] * len(songs), range(len(songs))):
            failed |= not ok
            print(report)
            page["songs"].append(entry)

    html = TEMPLATE.read_text(encoding="utf-8").replace("__MUSIC_DATA__", json.dumps(page))
    page_path = OUT / ("music.html" if which == "tracks" else f"music_{which}.html")
    page_path.write_text(html, encoding="utf-8")
    print(f"wrote {page_path} ({len(html) / 1e6:.0f} MB)")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())

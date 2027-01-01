#!/usr/bin/env python3
"""One listening page for the boss's new sounds (lanes boss_cues and
boss_talk), as three questions, and the measurements behind them.

    python tools/sfx/render.py --lane boss_cues
    python tools/sfx/render.py --lane boss_talk
    python tools/sfx/boss_page.py [--out build/sfx/audition.html] [--measure]

Rows from both lanes go in one index (build/sfx/lanes/boss_new/index.json).
The voice's single clips are left off the page: the user picks the voice first.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from scipy.io import wavfile

sys.path.insert(0, str(Path(__file__).parent))

import audition  # noqa: E402
import metrics  # noqa: E402
from cues import lane_boss_cues as cues  # noqa: E402
from cues import lane_boss_talk as talk  # noqa: E402
from kit import SAMPLE_RATE  # noqa: E402

LANES = Path("build/sfx/lanes")
JOINED = LANES / "boss_new"
GROUPS = {
    "demo_boss_warnings": "Question 1: the attack warnings. Pick a set here",
    "boss_warn_": "Question 1, optional: swap one warning (leave blank to keep the set's)",
    "demo_boss_death": "Question 2: the boss's death. Pick a set here",
    "boss_death_": "Question 2, optional: swap one death sound (leave blank to keep the set's)",
    "demo_boss_voice": "Question 3: the boss's mumble voice. Pick a voice",
}
BAND_EDGES_HZ = 50.0 * 2.0 ** (np.arange(0, 25) / 3.0)
MAIN_BANDS_SHARE = 0.8
WINDOW_SEC = 0.15


def join() -> None:
    index = {"sampleRate": SAMPLE_RATE, "kits": cues.TAKES, "cues": [], "files": {t["id"]: {} for t in cues.TAKES}}
    for lane in ("boss_cues", "boss_talk"):
        part = json.loads((LANES / lane / "index.json").read_text(encoding="utf-8"))
        for cue in part["cues"]:
            group = next((g for prefix, g in GROUPS.items() if cue["id"].startswith(prefix)), None)
            if group is None:
                continue
            index["cues"].append({**cue, "group": group})
            for take, files in part["files"].items():
                index["files"][take][cue["id"]] = f"../{lane}/{files[cue['id']]}"
    JOINED.mkdir(parents=True, exist_ok=True)
    (JOINED / "index.json").write_text(json.dumps(index, indent=2), encoding="utf-8")


def load(lane: str, take: str, cue: str) -> np.ndarray:
    return wavfile.read(LANES / lane / take / f"{cue}.wav")[1] / 32768.0


def bands(x: np.ndarray) -> np.ndarray:
    """Power in each third-octave band."""
    f = np.fft.rfftfreq(len(x), 1.0 / SAMPLE_RATE)
    p = np.abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2 / len(x) ** 2
    return np.array([p[(f >= lo) & (f < hi)].sum() for lo, hi in zip(BAND_EDGES_HZ[:-1], BAND_EDGES_HZ[1:])]) + 1e-15


def loudest(x: np.ndarray) -> np.ndarray:
    n = int(WINDOW_SEC * SAMPLE_RATE)
    starts = range(0, max(1, len(x) - n), n // 6)
    return max((x[i:i + n] for i in starts), key=lambda w: float(np.sum(w ** 2)))


def over_music_db(x: np.ndarray, music_bands: np.ndarray) -> float:
    """How far the loudest 0.15 s stands above the music's loud moments (90th
    percentile), in the bands that hold most of the sound."""
    mine = bands(loudest(x))
    order = np.argsort(mine)[::-1]
    keep = order[: int(np.searchsorted(np.cumsum(mine[order]) / mine.sum(), MAIN_BANDS_SHARE)) + 1]
    return float(10 * np.log10(mine[keep].sum() / music_bands[keep].sum()))


def alike(x: np.ndarray, y: np.ndarray) -> float:
    """0..1: how much two sounds' spectra overlap."""
    a, b = bands(loudest(x)), bands(loudest(y))
    return float(np.minimum(a / a.sum(), b / b.sum()).sum())


def pitch_track(x: np.ndarray) -> np.ndarray:
    """Pitch in Hz every 20 ms where the voice is loud, by autocorrelation."""
    n, out = int(0.04 * SAMPLE_RATE), []
    floor = np.max(np.abs(x)) * 0.12
    for i in range(0, len(x) - n, n // 2):
        w = x[i:i + n] - np.mean(x[i:i + n])
        if np.sqrt(np.mean(w ** 2)) < floor:
            continue
        ac = np.correlate(w, w, "full")[n - 1:]
        lo, hi = SAMPLE_RATE // 600, SAMPLE_RATE // 70
        out.append(SAMPLE_RATE / (lo + int(np.argmax(ac[lo:hi]))))
    return np.array(out) if out else np.zeros(1)


def measure() -> None:
    song = cues.music(70.0, 1.0)
    n = int(WINDOW_SEC * SAMPLE_RATE)
    music_bands = np.percentile([bands(song[i:i + n]) for i in range(0, len(song) - n, n)], 90, axis=0)
    takes = [t["id"] for t in cues.TAKES]
    print("cue take sec | punch clarity centroid above4k phone | over music dB")
    for cue in cues.WARNING_IDS + cues.DEATH_IDS:
        for take in takes:
            x = load("boss_cues", take, cue)
            d = metrics.describe(x)
            print(f"{cue:18s} {take} {len(x) / SAMPLE_RATE:.2f} | {d['punch_db']:5.1f} {d['pitch_clarity']:.2f} "
                  f"{d['centroid_hz']:5d} {d['above_4k']:.2f} {d['phone_band']:.2f} | {over_music_db(x, music_bands):5.1f}")
    print("\nwarnings: spectrum overlap laser/bomb, bomb/slam, laser/slam (0 = nothing shared)")
    for take in takes:
        z, g, m = (load("boss_cues", take, c) for c in cues.WARNING_IDS)
        print(f"  {take}: {alike(z, g):.2f} {alike(g, m):.2f} {alike(z, m):.2f}")
    print("\nstrain: level (dB) at each heave, the dip before it, and the end")
    for take in takes:
        x = load("boss_cues", take, "boss_death_strain")
        env = metrics.envelope_db(np.concatenate([x, np.zeros(SAMPLE_RATE // 2)]))
        at = lambda t: float(np.max(env[int(t / metrics.WINDOW_SEC):int(t / metrics.WINDOW_SEC) + 4]))  # noqa: E731
        heaves = [round(at(h + 0.1), 1) for h in (cues.H1, cues.H2, cues.H3)]
        print(f"  {take}: {heaves}, dips {[round(at(h - 0.08), 1) for h in (cues.H2, cues.H3)]}, "
              f"last 0.1 s {at(cues.STRAIN_SEC - 0.1):.1f}, ends {len(x) / SAMPLE_RATE:.2f} of {cues.STRAIN_SEC:.2f} s")
    print("\nscene: level (dB under the burst) every 0.1 s from the last hit to the burst")
    for take in takes:
        env = metrics.envelope_db(load("boss_cues", take, "demo_boss_death"), 0.1)
        print(f"  {take}: " + " ".join(f"{v - env.max():.0f}" for v in env[1:int(cues.BURST_AT / 0.1) + 2]))
    print("\nvoice clips: sec, median pitch, pitch start -> end, centroid, over music")
    for take in takes:
        for name in talk.CLIPS:
            x = load("boss_talk", take, f"boss_talk_{name}")
            p = pitch_track(x)
            print(f"  {take} {name:12s} {len(x) / SAMPLE_RATE:.2f} {np.median(p):4.0f} {np.median(p[:4]):4.0f}->{np.median(p[-4:]):4.0f} "
                  f"{metrics.centroid_hz(x):5.0f} {over_music_db(x, music_bands):5.1f}")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", default="build/sfx/audition.html")
    ap.add_argument("--measure", action="store_true", help="print the measurements; write no page")
    args = ap.parse_args()
    if args.measure:
        measure()
        return 0
    join()
    return audition.main(["--dir", str(JOINED), "--out", args.out])


if __name__ == "__main__":
    raise SystemExit(main())

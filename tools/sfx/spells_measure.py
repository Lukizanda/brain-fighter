"""Measure the Blizzard and Pootunia takes (cues/lane_spells.py).

    python tools/sfx/spells_measure.py

Reads the rendered lane in build/sfx/lanes/spells. Prints, per file, the
measurements of metrics.py, and how loud each plays in the game beside sounds
already there. Then: whether the storm loop covers a letter crack, whether a
loop has a pitch or a steady pulse, and how much four plants add up to.
Numbers only; none of this says how anything sounds.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

sys.path.insert(0, str(Path(__file__).parent))

import metrics as m  # noqa: E402
import synth as s  # noqa: E402
from cues import lane_spells as lane  # noqa: E402
from kit import SAMPLE_RATE  # noqa: E402

BUILD = Path(__file__).resolve().parents[2] / "build" / "sfx" / "lanes" / "spells"
EPS = 1e-12

LOUD_WINDOW_SEC = 0.1
# The ear is less sensitive to lows: a high-pass and a presence lift, close
# to the broadcast loudness weighting.
WEIGHT_HIGHPASS_HZ = 60.0
WEIGHT_SHELF_HZ = 1700.0
WEIGHT_SHELF_GAIN = 0.58     # +4 dB above the shelf

POP_WINDOW_SEC = 0.02
THIRD_OCTAVES = [100.0 * 2.0 ** (i / 3.0) for i in range(20)]   # 100 Hz to 8 kHz


def weighted(x: np.ndarray) -> np.ndarray:
    y = s.highpass(x, WEIGHT_HIGHPASS_HZ)
    return y + WEIGHT_SHELF_GAIN * s.highpass(y, WEIGHT_SHELF_HZ, order=1)


def loudest_db(x: np.ndarray) -> float:
    """The loudest 100 ms, weighted, dB."""
    w = s.n_samples(LOUD_WINDOW_SEC)
    p = np.concatenate([weighted(x), np.zeros(w)]) ** 2
    c = np.concatenate([[0.0], np.cumsum(p)])
    return float(10.0 * np.log10(np.max(c[w:] - c[:-w]) / w + EPS))


def bands_db(x: np.ndarray, window_sec: float) -> np.ndarray:
    """Level per third-octave (rows) in consecutive windows (columns), dB."""
    w = s.n_samples(window_sec)
    rows = []
    for hz in THIRD_OCTAVES:
        y = s.bandpass(x, hz / 2 ** (1 / 6), hz * 2 ** (1 / 6))
        n = len(y) // w
        rows.append(10.0 * np.log10(np.mean(y[: n * w].reshape(n, w) ** 2, axis=1) + EPS))
    return np.array(rows)


def pop_over_loop(take: str) -> dict:
    """How far each letter crack stands above the storm loop, in the crack's
    three clearest bands, against the loop's loudest moments (90th
    percentile). Both at the level they play at, same distance."""
    loop = np.percentile(bands_db(lane.played(take, "storm_loop"), 0.05), 90, axis=1)
    out = {}
    for c in lane.COLOURS:
        pop = np.max(bands_db(np.concatenate([lane.existing(f"pop_{c}"), np.zeros(960)]), POP_WINDOW_SEC), axis=1)
        out[c] = float(np.mean(np.sort(pop - loop)[-3:]))
    return out


def tone_db(x: np.ndarray) -> float:
    """Largest spectral peak over the local median, 80 Hz to 2 kHz. Plain
    noise is about 10 dB; the rejected 'lawn mower' burn had a steady pitch."""
    f, p = signal.welch(x, SAMPLE_RATE, nperseg=8192)
    keep = (f > 80.0) & (f < 2000.0)
    db = 10.0 * np.log10(p[keep] + EPS)
    return float(np.max(db - signal.medfilt(db, 41)))


def pulse_score(x: np.ndarray) -> float:
    """0..1: how evenly the loudness pulses (2 to 25 times a second). An
    engine is near 1; uneven wind is low."""
    env = np.sqrt(np.convolve(x ** 2, np.ones(480) / 480, "same"))[::240]
    env = env - np.convolve(env, np.ones(100) / 100, "same")
    env = env[50:-50]
    ac = np.correlate(env, env, "full")[len(env) - 1:]
    ac = ac / ac[0]
    lo, hi = 8, 100      # 200 values a second: 25 Hz to 2 Hz
    seg = ac[lo:hi]
    dips = np.nonzero(seg < 0)[0]
    return float(np.max(seg[dips[0]:])) if len(dips) else 0.0


def read(rel: str) -> np.ndarray:
    rate, x = wavfile.read(BUILD / rel)
    assert rate == SAMPLE_RATE
    return x / 32768.0


def main() -> int:
    index = json.loads((BUILD / "index.json").read_text(encoding="utf-8"))
    demo = {c["id"] for c in index["cues"] if c.get("demo")}

    print("file                 ms  punch clarity mid-pitch centroid >4k  phone  ring  peak-at  plays-at")
    for cue in [c["id"] for c in index["cues"] if c["id"] not in demo]:
        for take in lane.TAKES:
            rel = index["files"][take["id"]].get(cue)
            if not rel:
                continue
            x = read(rel)
            d = m.describe(x)
            # The standard clarity looks at 50-250 Hz; voices and bells sit higher.
            high = m.pitch_clarity(x, 250.0, 1200.0)
            peak_at = int(np.argmax(m.envelope_db(x))) * m.WINDOW_SEC
            level = "" if take["id"] == "now" else f"{loudest_db(lane.played(take['id'], cue)):6.1f}"
            print(f"{take['id']}/{cue:16s} {len(x) / 48:5.0f} {d['punch_db']:5.1f}  {d['pitch_clarity']:5.2f}   {high:5.2f}   "
                  f"{d['centroid_hz']:6d}  {d['above_4k']:.2f}  {d['phone_band']:.2f}  {d['ring_sec']:.2f}  {peak_at:.2f}   {level}")

    print("\nalready in the game, played at:")
    for name in ("cast", "cast_lower", "green_cast", "pop_blue", "pop_red", "pop_green", "pop_wild", "chill", "casing", "red_hit", "chill_end",
                 "freeze_end", "now_land", "now_arm"):
        print(f"  {name:11s} {loudest_db(lane.existing(name)):6.1f}")

    print("\nstorm loop: letter crack above the loop in its 3 clearest bands (dB), tone peak, pulse, seam step")
    for take in ("a", "b", "c"):
        loop = read(f"{take}/storm_loop.wav")
        over = pop_over_loop(take)
        edge = np.abs(loop[0] - loop[-1])
        typical = np.percentile(np.abs(np.diff(loop)), 99)
        print(f"  {take}  " + "  ".join(f"{c} {v:5.1f}" for c, v in over.items())
              + f"   tone {tone_db(loop):4.1f}   pulse {pulse_score(loop):.2f}   seam {edge:.4f} (99% of steps under {typical:.4f})")
    burn = lane.base.burn_roar()
    print(f"  chosen burning loop, for scale:   tone {tone_db(burn):4.1f}   pulse {pulse_score(burn):.2f}")

    print("\nfreeze over the storm: casing level minus the loop's loudest 100 ms (dB)")
    for take in ("a", "b", "c"):
        print(f"  {take}  {loudest_db(lane.existing('casing')) - loudest_db(lane.played(take, 'storm_loop')):.1f}")

    print("\nseed shots: one, then four together (within 40 ms), against a letter crack (dB)")
    pop = np.mean([loudest_db(lane.existing(f"pop_{c}")) for c in lane.COLOURS])
    rng = np.random.default_rng(1)
    for take in ("a", "b", "c", "d"):
        shot = lane.played(take, "seed_shot")
        four = lane.timeline(0.4, *[(rng.uniform(0.0, 0.04), shot) for _ in range(4)])
        print(f"  {take}  one {loudest_db(shot) - pop:+5.1f}   four {loudest_db(four) - pop:+5.1f}   peak of four {np.max(np.abs(four)):.2f}")

    print("\nloudness through each sequence, 50 ms steps (dB, weighted)")
    rows = [("cast alone", lane.existing("cast_lower"))]
    rows += [(f"{t}/blizzard", lane.demo_blizzard_duel(t)[: s.n_samples(1.6)]) for t in ("now", "a", "b", "c")]
    rows += [(f"{t}/{cue}", lane.played(t, cue)) for cue in ("plant_sprout", "plant_hurt", "plant_die", "plant_wilt")
             for t in ("a", "b", "c", "d") if cue in lane.BUILD[t]]
    for name, x in rows:
        print(f"  {name:15s} " + " ".join(f"{v:4.0f}" for v in m.envelope_db(weighted(x), 0.05)))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

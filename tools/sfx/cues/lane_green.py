"""Green lab: a magical twinkle for the green spells.

User, 2026-12-04, after hearing the colour lab: "I think the green spell
sounds need more work, can we try to make it more distinct? give it more of a
magical twinkle sound, like chimes or bells".

This overrules a director's ruling from the 2026-11-28 review, which buried
the lane's tinkles under the rustle ("healing is physical; any chime sits far
underneath"). The user had not heard that ruling's result until now.

Red and blue are unchanged from the colour lab's material take; only the green
signature changes. The bells are the chip's TINK patch (lane_nature), on the
game's pentatonic key: green is support, so it may sit on the key, where the
attacks sit a semitone off it.

  mat      last round: a wooden knock-knock and a leaf rustle (comparison)
  glint    two bells in front, a rising fifth, over the rustle
  run      a quick rising run of four small bells (a sparkle sweep)
  shimmer  one bell on the start, then twinkles scattered through the whole
           cast and trailing a little after it

    python tools/sfx/render.py --lane green
    python tools/sfx/lint.py --dir build/sfx/lanes/green
    python tools/sfx/audition.py --dir build/sfx/lanes/green --out build/sfx/lanes/green/audition.html
"""

from __future__ import annotations

import numpy as np

import synth as s
from cues import lane_colour as colour
from cues import lane_nature as nature
from cues import pilot_md as base
from kit import SAMPLE_RATE

LANE = {"id": "green", "label": "Green lab: a magical twinkle"}

TAKES = [
    {"id": "mat", "label": "Last round (wooden knock)"},
    {"id": "glint", "label": "Two bells"},
    {"id": "run", "label": "Sparkle run"},
    {"id": "shimmer", "label": "Bell + shimmer throughout"},
]

GREEN = ["cast_green_t1", "cast_green_t2", "cast_green_t3"]
norm = colour.norm
place = colour.place

# ── bells ──────────────────────────────────────────────────────────────
# TINK sounds an octave above the octave asked for. BELL_OCTAVE gives
# bells around 1.2 to 2 kHz; TWINKLE_OCTAVE the small ones above them.

BELL_OCTAVE = 1
TWINKLE_OCTAVE = 2
BELL_RING_SEC = 0.32
TWINKLE_RING_SEC = 0.16

GLINT_STEPS = [0, 3]               # root, then the fifth above
GLINT_TIMES = [0.0, 0.07]
RUN_STEPS = [0, 2, 3, 5]           # a rising pentatonic sweep
RUN_GAP_SEC = 0.038

SHIMMER_PER_SEC = 20.0
SHIMMER_TAIL_SEC = 0.25
SHIMMER_FLOOR = 0.35               # twinkles never fall below this share of level

LEAF_GAIN = 0.2
BELL_GAIN = 1.0


def bells(times, steps, octave: int, ring: float, seed: int, spread_db: float = 0.0) -> np.ndarray:
    """Chip bell pings at 48 kHz, one per time, on the given scale steps."""
    return norm(base.out(nature.tinkles(times, octave=octave, seed=seed, gain_db=0.0,
                                        spread_db=spread_db, steps=steps, ring=ring)))


def rustle() -> np.ndarray:
    return colour.burst(0.15, colour.GREEN_LEAF_BAND, 0.05, seed=4303, attack=0.02)


def stamp_glint() -> np.ndarray:
    ring = bells(GLINT_TIMES, GLINT_STEPS, BELL_OCTAVE, BELL_RING_SEC, seed=6101)
    return norm(place(len(ring) / SAMPLE_RATE, (ring, BELL_GAIN, 0.0), (rustle(), LEAF_GAIN, 0.0)))


def stamp_run() -> np.ndarray:
    times = [i * RUN_GAP_SEC for i in range(len(RUN_STEPS))]
    ring = bells(times, RUN_STEPS, TWINKLE_OCTAVE, TWINKLE_RING_SEC, seed=6201)
    return norm(place(len(ring) / SAMPLE_RATE, (ring, BELL_GAIN, 0.0), (rustle(), LEAF_GAIN, 0.0)))


def shimmer(body: np.ndarray, seed: int) -> np.ndarray:
    """One bell on the start, then twinkles through the cast and a little
    past it, louder where the spell is louder."""
    seconds = len(body) / SAMPLE_RATE + SHIMMER_TAIL_SEC
    times = [0.0] + nature.scatter_times(seconds - 0.05, SHIMMER_PER_SEC, seed, start=0.05)
    rng = np.random.default_rng(seed + 1)
    steps = [0] + [int(rng.integers(0, 7)) for _ in times[1:]]
    first = bells([0.0], [0], BELL_OCTAVE, BELL_RING_SEC, seed=seed + 2)
    cloud = bells(times[1:], steps[1:], TWINKLE_OCTAVE, TWINKLE_RING_SEC, seed=seed + 3, spread_db=6.0)
    env = colour.envelope(np.concatenate([body, np.zeros(len(cloud))]))[:len(cloud)]
    # Hold the level through the tail instead of following the spell to silence.
    env = np.maximum(env, SHIMMER_FLOOR)
    env[-s.n_samples(SHIMMER_TAIL_SEC):] *= np.linspace(1.0, 0.0, s.n_samples(SHIMMER_TAIL_SEC))
    total = max(len(first), len(cloud)) / SAMPLE_RATE
    return norm(place(total, (first, 1.0, 0.0), (cloud * env, 0.8, 0.0), (rustle(), LEAF_GAIN, 0.0)))


# ── assembling ─────────────────────────────────────────────────────────

BODY_GAIN = colour.BODY_GAIN
STAMP_GAIN = colour.STAMP_GAIN
# Held under the bells for their first moment, as the colour lab's "light"
# take does, so the spell's own start does not bury them.
DUCK_SEC = 0.12
DUCK_FLOOR = 0.4


def green_cast(cue_id: str, take: str) -> np.ndarray:
    shipped = norm(colour.SHIPPED[cue_id]())
    body = norm(colour.tilt(shipped, "green"))
    n = min(s.n_samples(DUCK_SEC), len(body))
    body = body.copy()
    body[:n] *= np.linspace(DUCK_FLOOR, 1.0, n)
    if take == "glint":
        top = stamp_glint()
    elif take == "run":
        top = stamp_run()
    else:
        top = shimmer(shipped, 6300 + 10 * GREEN.index(cue_id))
    total = max(len(body), len(top)) / SAMPLE_RATE
    return place(total, (body, BODY_GAIN, 0.0), (top, STAMP_GAIN, 0.0))


def _builders(take: str) -> dict:
    out = {c: (lambda c=c: colour.coloured(c, "mat")) for c in colour.CASTS}
    if take != "mat":
        for c in GREEN:
            out[c] = lambda c=c: green_cast(c, take)
    return out


def signatures(take: str) -> np.ndarray:
    """Red, blue, green, then again: each colour's opening on its own."""
    green = {"mat": colour.stamp_green, "glint": stamp_glint, "run": stamp_run,
             "shimmer": lambda: shimmer(np.zeros(s.n_samples(0.3)), 6390)}[take]
    stamps = {"red": colour.stamp_red, "blue": colour.stamp_blue, "green": green}
    order = ["red", "blue", "green", "red", "blue", "green"]
    step = 0.7
    return place(len(order) * step + 0.4, *[(stamps[c](), 1.0, i * step) for i, c in enumerate(order)])


# ── sheet ──────────────────────────────────────────────────────────────

def _cue(cid, label, group, note_text, **extra):
    return {"id": cid, "label": label, "group": group, "band": "gameplay", "note": note_text, **extra}


TEST = "Start here (demos, not uploaded)"
CASTS_GROUP = "Green casts"

SHEET = [
    _cue("demo_mixed", "Six casts, colours shuffled", TEST,
         "Order: blue (Shield), red (Firebolt), green (Mend), red (Inferno), green (Stone Wall), blue (Frost Nip). "
         "Red and blue are the same in every column; only green changes.", demo=True),
    _cue("demo_signatures", "The three openings alone", TEST,
         "Red, blue, green, then again. Does green now stand apart from blue's glass ticks?", demo=True),
    _cue("demo_green", "All three green casts in a row", TEST, "Mend, Stone Wall, Sanctuary.", demo=True),
    _cue("cast_green_t1", "Mend cast", CASTS_GROUP, "A quick heal on yourself."),
    _cue("cast_green_t2", "Stone Wall cast", CASTS_GROUP,
         "Check this one most: do bells suit a wall of stone, or should Stone Wall keep a heavier opening?"),
    _cue("cast_green_t3", "Sanctuary cast", CASTS_GROUP, "The big heal and shield."),
]


def _with_demos(take: str) -> dict:
    b = _builders(take)
    out = {c: b[c] for c in GREEN}
    out["demo_mixed"] = lambda: colour.in_a_row(b, colour.MIXED_ORDER)
    out["demo_green"] = lambda: colour.in_a_row(b, GREEN)
    out["demo_signatures"] = lambda: signatures(take)
    return out


CUES: dict[str, dict] = {take["id"]: _with_demos(take["id"]) for take in TAKES}

# Nothing chosen yet: the user picks by ear.
CHOSEN: dict = {}

"""Production lane: the Brain's mumble voice, for its speech bubbles.
Rules: wiki/design/AudioDirection.md; method: docs/agents/audio-sfx.md.

    python tools/sfx/render.py --lane boss_talk
    python tools/sfx/boss_page.py        (the listening page, with lane boss_cues)

Gibberish, never words. World layer: no voice sits on a note of the game's
key. Three voices (takes a, b, c) say the same clips, so the user picks the
character first and the clips follow.

The voice is a throat model (a buzz through four moving resonances), then
played as an 8-bit sample through the console model, which is how consoles of
the period spoke. letter_lab's FM vowels put one sine on each harmonic near a
formant; at this low a pitch that needs more than its eight sines.

Unheard by anyone until the user has listened.
"""

from __future__ import annotations

from dataclasses import dataclass, replace
from functools import lru_cache

import numpy as np

import synth as s
import ym
from cues import lane_boss as boss           # read-only: BOSS_HZ, mixing
from cues.letter_lab import VOWEL_FORMANTS   # read-only
from kit import SAMPLE_RATE, TRITONE_SEMITONES, semitones

LANE = {"id": "boss_talk", "label": "The Brain's mumble voice"}

TAKES = [
    {"id": "a", "label": "Take A"},
    {"id": "b", "label": "Take B"},
    {"id": "c", "label": "Take C"},
]

# The throat runs at this rate: its resonances are all under 4 kHz.
THROAT_RATE = 16000
EDGE = 0.9                # 0 dull, 1 thin
SMOOTH_HZ = 22.0          # how fast the mouth can move
FOURTH_FORMANT_HZ = 3400.0
BANDWIDTHS_HZ = (80.0, 110.0, 170.0, 260.0)


@dataclass(frozen=True)
class Voice:
    hz: float             # resting pitch; never a note of the key
    tract: float          # formants scaled by this: under 1 is a bigger head
    bounce: float         # how far the pitch swings, as a share of the script's
    pace: float           # lengths scaled by this
    rough: float          # every other throat pulse is this much weaker
    breath: float         # air mixed into the buzz
    partner: float        # level of a second throat a tritone up (the boss growl)
    wet: float            # gargle and bubbles
    nose: float           # 0..1: pulls the low resonance down and narrows it
    dac_rate: float
    seed: int


VOICES = {
    # G#2, the boss's own note: the growl it already has, given a mouth.
    "a": Voice(hz=boss.BOSS_HZ, tract=0.8, bounce=1.0, pace=1.08, rough=0.35, breath=0.10,
               partner=0.22, wet=0.0, nose=0.0, dac_rate=11000.0, seed=8100),
    # D#3, a semitone off the key's root: a small, pompous professor.
    "b": Voice(hz=boss.BOSS_HZ * semitones(7), tract=1.02, bounce=1.5, pace=0.88, rough=0.06, breath=0.06,
               partner=0.0, wet=0.0, nose=0.7, dac_rate=14000.0, seed=8200),
    # C3: talking through jelly.
    "c": Voice(hz=boss.BOSS_HZ * semitones(4), tract=0.9, bounce=1.15, pace=1.0, rough=0.15, breath=0.14,
               partner=0.0, wet=1.0, nose=0.0, dac_rate=11000.0, seed=8300),
}

# --- Mouth shapes ------------------------------------------------------------
# Where the mouth is while a consonant is held: three resonances, loudness,
# air, and how long it is held (seconds).
CONSONANTS = {
    "":  None,
    "m": ((250.0, 950.0, 2200.0), 0.45, 0.0, 0.06),
    "n": ((260.0, 1450.0, 2400.0), 0.45, 0.0, 0.05),
    "w": ((300.0, 650.0, 2150.0), 0.55, 0.0, 0.05),
    "l": ((350.0, 1050.0, 2500.0), 0.6, 0.0, 0.04),
    "r": ((380.0, 1100.0, 1550.0), 0.6, 0.0, 0.05),
    "h": (None, 0.08, 0.9, 0.05),
    "b": ((220.0, 750.0, 2100.0), 0.05, 0.0, 0.035),
    "d": ((230.0, 1650.0, 2600.0), 0.05, 0.0, 0.035),
    "g": ((230.0, 1750.0, 2100.0), 0.05, 0.0, 0.04),
}
STOPS = "bdg"
BURST_SEC = 0.012


@dataclass(frozen=True)
class Syl:
    """One syllable: a consonant, a vowel moving to another, seconds, pitch in
    semitones from the resting pitch (start, end), loudness."""
    onset: str
    vowel: str
    to: str
    sec: float
    semis: tuple
    level: float = 1.0


@dataclass(frozen=True)
class Mood:
    lift: float = 0.0       # semitones on top of the script
    rough: float = 0.0      # added to the voice's own
    breath: float = 0.0
    growl: float = 0.0      # depth of an uneven flutter, for anger
    shake: float = 0.0      # semitones of wobble, for pain
    open: float = 1.0       # the low resonance scaled: an open mouth is higher
    drive: float = 1.5


MOODS = {
    "smug": Mood(open=0.92, drive=1.3),
    "angry": Mood(lift=3.0, rough=0.3, growl=0.55, open=1.15, drive=3.0),
    "surprised": Mood(lift=4.0, breath=0.05, open=1.1, drive=1.5),
    "hurt": Mood(lift=2.0, rough=0.12, breath=0.12, shake=0.9, open=1.0, drive=1.7),
}


def _smooth(curve: np.ndarray, hz: float = SMOOTH_HZ) -> np.ndarray:
    """Moving average, twice: no overshoot, edges held."""
    w = max(1, int(THROAT_RATE / hz / 2))
    for _ in range(2):
        padded = np.concatenate([np.full(w // 2, curve[0]), curve, np.full(w - 1 - w // 2, curve[-1])])
        curve = np.convolve(padded, np.ones(w) / w, "valid")
    return curve


def _wander(n: int, hz: float, rng) -> np.ndarray:
    """-1..1, uneven, about `hz` turns a second."""
    points = max(4, int(n / THROAT_RATE * hz * 2) + 3)
    return np.interp(np.linspace(0, points - 1, n), np.arange(points), rng.uniform(-1.0, 1.0, points))


def _buzz(pitch: np.ndarray, rough: float) -> np.ndarray:
    """The throat: a skewed pulse per cycle, sharpened. `rough` weakens every
    other pulse, which the ear hears as a creak an octave down."""
    phase = np.cumsum(pitch) / THROAT_RATE
    p = phase % 1.0
    opening, closing = 0.42, 0.16
    pulse = np.where(p < opening, 0.5 - 0.5 * np.cos(np.pi * p / opening),
                     np.where(p < opening + closing, np.cos(0.5 * np.pi * (p - opening) / closing), 0.0))
    weak = np.where(np.floor(phase) % 2 == 1, 1.0 - rough, 1.0)
    return np.diff(pulse * weak, prepend=0.0) * 4.0


def _resonate(x: np.ndarray, centre: np.ndarray, width: np.ndarray) -> np.ndarray:
    """One moving resonance (Klatt's two-pole section, unity gain at 0 Hz)."""
    c = -np.exp(-2.0 * np.pi * width / THROAT_RATE)
    b = 2.0 * np.exp(-np.pi * width / THROAT_RATE) * np.cos(2.0 * np.pi * centre / THROAT_RATE)
    a = 1.0 - b - c
    out = []
    y1 = y2 = 0.0
    for xi, ai, bi, ci in zip((x * a).tolist(), a.tolist(), b.tolist(), c.tolist()):
        y = xi + bi * y1 + ci * y2
        out.append(y)
        y2, y1 = y1, y
    return np.array(out)


def _bubbles(amp: np.ndarray, rng, per_sec: float) -> np.ndarray:
    """Little rising blips while it speaks."""
    out = np.zeros(len(amp))
    t = 0.02
    while t < len(amp) / THROAT_RATE - 0.05:
        sec = rng.uniform(0.018, 0.045)
        n = int(sec * THROAT_RATE)
        start = rng.uniform(260.0, 620.0)
        hz = np.linspace(start, start * rng.uniform(1.6, 2.4), n)
        blip = np.sin(2 * np.pi * np.cumsum(hz) / THROAT_RATE) * np.sin(np.linspace(0, np.pi, n)) ** 1.5
        at = int(t * THROAT_RATE)
        out[at:at + n] += blip * amp[at] * rng.uniform(0.4, 1.0)
        t += rng.exponential(1.0 / per_sec)
    return out


def throat(voice: Voice, mood: Mood, script, seed: int = 0) -> np.ndarray:
    """A script of syllables, spoken: THROAT_RATE samples, peak 1."""
    rng = np.random.default_rng(voice.seed + seed)
    keys = []                # (time, (f1, f2, f3), level, air, semitones)
    bursts = []
    t = 0.0
    for syl in script:
        start, end = (VOWEL_FORMANTS[v] for v in (syl.vowel, syl.to))
        held = CONSONANTS[syl.onset]
        if held:
            shape, level, air, sec = held
            sec *= voice.pace
            shape = shape or start
            keys += [(t, shape, level * syl.level, air * syl.level, syl.semis[0]),
                     (t + sec, shape, level * syl.level, air * syl.level, syl.semis[0])]
            t += sec
            if syl.onset in STOPS:
                bursts.append((t, shape[1], syl.level))
        sec = syl.sec * voice.pace
        keys += [(t + 0.02, start, syl.level, 0.0, syl.semis[0]),
                 (t + sec * 0.75, end, syl.level * 0.9, 0.0, syl.semis[1]),
                 (t + sec, end, syl.level * 0.45, 0.0, syl.semis[1])]
        t += sec
    total = int((t + 0.07) * THROAT_RATE)
    when = np.arange(total) / THROAT_RATE
    at = [k[0] for k in keys]

    def curve(pick) -> np.ndarray:
        return np.interp(when, at, [pick(k) for k in keys])

    level = curve(lambda k: k[2])
    level = _smooth(np.where(when > t - 0.01, 0.0, level) * np.clip(when / 0.012, 0.0, 1.0), 45.0)
    air = _smooth(np.where(when > t, 0.0, curve(lambda k: k[3])), 45.0)
    semis = _smooth(curve(lambda k: k[4])) * voice.bounce + mood.lift
    semis = semis + mood.shake * np.sin(2 * np.pi * 7.3 * when + 1.2 * _wander(total, 3.0, rng))
    semis = semis + 0.25 * _wander(total, 14.0, rng)
    pitch = voice.hz * semitones(semis)

    rough = min(0.9, voice.rough + mood.rough)
    source = _buzz(pitch, rough)
    if voice.partner:
        source = source + voice.partner * _buzz(pitch * semitones(TRITONE_SEMITONES) * 1.0105, rough)
    flutter = 1.0 - mood.growl * (0.5 + 0.5 * _wander(total, 27.0, rng))
    if voice.wet:
        flutter = flutter * (1.0 - 0.5 * voice.wet * (0.5 + 0.5 * _wander(total, 13.0, rng)))
    hiss = rng.uniform(-1.0, 1.0, total)
    x = source * level * flutter + hiss * ((voice.breath + mood.breath) * level * 0.6 + air * 0.35)
    for where, hz, loud in bursts:
        n = int(BURST_SEC * THROAT_RATE)
        i = int(where * THROAT_RATE)
        x[i:i + n] += rng.uniform(-1.0, 1.0, n)[:max(0, total - i)] * np.linspace(1.0, 0.0, n) * loud * 0.9

    low = 1.0 - 0.25 * voice.nose
    for index in range(3):
        centre = _smooth(curve(lambda k, i=index: k[1][i])) * voice.tract
        if index == 0:
            centre = np.maximum(centre * mood.open * low, pitch * 1.02)
        if voice.wet and index == 1:
            centre = centre * (1.0 + 0.16 * voice.wet * _wander(total, 9.0, rng))
        width = np.full(total, BANDWIDTHS_HZ[index] * (1.0 - 0.3 * voice.nose * (index > 0)))
        x = _resonate(x, np.clip(centre, 150.0, 6500.0), width)
    x = _resonate(x, np.full(total, FOURTH_FORMANT_HZ * voice.tract), np.full(total, BANDWIDTHS_HZ[3]))
    # Lift the upper resonances, which tell the vowels apart; the console's
    # output filter takes some of this back.
    x = x - EDGE * np.concatenate([[0.0], x[:-1]])
    x = s.drive(x / max(1e-9, np.max(np.abs(x))), mood.drive)
    if voice.wet:
        x = x + 0.5 * voice.wet * _bubbles(level, rng, 15.0)
    return x / np.max(np.abs(x))


def spoken(voice: Voice, mood: Mood, script, seed: int = 0) -> np.ndarray:
    """A script as a chip-rate layer, through the 8-bit DAC."""
    return ym.dac_sample(throat(voice, mood, script, seed), THROAT_RATE, voice.dac_rate)


# --- The clips ---------------------------------------------------------------
# Spelled as they sound. Smug strolls and sinks at the end; angry is quick,
# hard-fronted and high; surprised leaps up and stops; hurt falls and shakes.

CLIPS = {
    "smug_1": ("smug", "mwuh-huh-hohh", [
        Syl("m", "oo", "u", 0.19, (2.0, 4.0), 0.8), Syl("h", "u", "uh", 0.13, (3.0, 1.0), 0.75),
        Syl("h", "o", "oo", 0.30, (1.0, -4.0))]),
    "smug_2": ("smug", "blurble-ohm", [
        Syl("b", "u", "er", 0.14, (0.0, 1.0), 0.8), Syl("b", "uh", "oo", 0.13, (3.0, 5.0), 0.9),
        Syl("l", "o", "oo", 0.26, (4.0, -2.0)), Syl("m", "oo", "oo", 0.10, (-3.0, -4.0), 0.6)]),
    "smug_3": ("smug", "nyoh-muh", [
        Syl("n", "ee", "o", 0.26, (5.0, 1.0)), Syl("m", "u", "uh", 0.20, (-1.0, -4.0), 0.8)]),
    "angry_1": ("angry", "grah-buh-GAHR", [
        Syl("g", "a", "er", 0.13, (0.0, 1.0), 0.85), Syl("b", "u", "uh", 0.08, (1.0, 1.0), 0.8),
        Syl("g", "a", "er", 0.25, (5.0, 0.0))]),
    "angry_2": ("angry", "BRUH-duh-guh-rahr", [
        Syl("b", "er", "u", 0.12, (4.0, 3.0)), Syl("d", "u", "u", 0.07, (2.0, 2.0), 0.85),
        Syl("g", "u", "u", 0.07, (3.0, 3.0), 0.85), Syl("r", "a", "o", 0.25, (5.0, -2.0))]),
    "angry_3": ("angry", "RRAH-gub", [
        Syl("r", "er", "a", 0.25, (2.0, 6.0)), Syl("g", "u", "oo", 0.11, (1.0, -2.0), 0.9)]),
    "surprised_1": ("surprised", "hwuh-OOP", [
        Syl("h", "oo", "u", 0.12, (-3.0, 0.0), 0.7), Syl("w", "o", "oo", 0.19, (4.0, 11.0))]),
    "surprised_2": ("surprised", "buh-buh-WAH", [
        Syl("b", "u", "u", 0.07, (0.0, 0.0), 0.8), Syl("b", "u", "u", 0.07, (1.0, 2.0), 0.85),
        Syl("w", "oo", "a", 0.26, (4.0, 9.0))]),
    "hurt_1": ("hurt", "nngh-oohh", [
        Syl("n", "uh", "er", 0.12, (6.0, 6.0), 0.9), Syl("", "o", "oo", 0.36, (6.0, -5.0))]),
    "hurt_2": ("hurt", "GWUH-uh-uh", [
        Syl("g", "oo", "u", 0.16, (8.0, 4.0)), Syl("h", "uh", "uh", 0.10, (2.0, 0.0), 0.65),
        Syl("h", "uh", "oo", 0.18, (-1.0, -4.0), 0.6)]),
    "hurt_3": ("hurt", "blehhr", [
        Syl("b", "e", "er", 0.20, (7.0, 3.0)), Syl("l", "er", "oo", 0.26, (2.0, -5.0), 0.8)]),
}
# One of each mood, for choosing the voice.
FIRST = ("smug_1", "angry_1", "surprised_1", "hurt_1")
DEMO_GAP_SEC = 0.45


@lru_cache(maxsize=None)
def clip(take: str, name: str) -> np.ndarray:
    mood, _, script = CLIPS[name]
    layer = spoken(VOICES[take], MOODS[mood], script, seed=10 * list(CLIPS).index(name))
    return boss.finish(boss.mix_chip(len(layer) / ym.CHIP_RATE + 0.02, layer))


def strip(take: str, names) -> np.ndarray:
    return s.sequence([clip(take, n) for n in names], DEMO_GAP_SEC)


def _clip_cue(name: str) -> dict:
    mood, said, _ = CLIPS[name]
    return {"id": f"boss_talk_{name}", "label": f"Boss voice: {mood} ({said})", "group": "Boss voice clips",
            "band": "boss", "note": "Plays as a speech bubble opens."}


SHEET = [
    {"id": "demo_boss_voice", "label": "THE VOICE: smug, angry, surprised, hurt", "group": "Boss voice",
     "band": "boss", "demo": True,
     "note": "Plays as a speech bubble opens. One clip of each mood, in that order. "
             "A: deep grumbler, the growl the boss already has, with a mouth. "
             "B: smaller and higher, a pompous professor talking through his nose. "
             "C: wet and gargling, as if speaking through jelly."},
    {"id": "demo_boss_voice_all", "label": "The same voice, every clip", "group": "Boss voice",
     "band": "boss", "demo": True,
     "note": "Only for a longer listen: 3 smug, 3 angry, 2 surprised, 3 hurt."},
] + [_clip_cue(name) for name in CLIPS]

CUES = {
    take: {
        "demo_boss_voice": lambda take=take: strip(take, FIRST),
        "demo_boss_voice_all": lambda take=take: strip(take, CLIPS),
        **{f"boss_talk_{name}": (lambda take=take, name=name: clip(take, name)) for name in CLIPS},
    }
    for take in VOICES
}

# The user picked voice A by ear, 2027-01-01.
CHOSEN = {f"boss_talk_{name}": "a" for name in CLIPS}

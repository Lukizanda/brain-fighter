"""Two new top spells: Blizzard (blue tier 3) and Pootunia (green tier 3).

User, 2026-12-31, asked for new sounds for both. What the spells do and their
timings: wiki/design/pvp-spells.md § Ideas: new top spells. Nothing here has
been heard by the user; CHOSEN at the end holds the lane's own picks.

Blizzard is world layer: wind and ice, noise-led, no melody. It opens with
blue's two glass ticks, like every blue cast and hit.

Pootunia is a creature on the player's side. Its body is world layer (soil,
stem, leaves). Its voice is the chip singing vowels (letter_lab's formant
voice), kept to moments that happen once a plant: sprouting, being hurt,
dying, wilting. That follows what the theme does with the boss's voice
("sparingly, on presence moments"). It is a proposal, not a user decision.
Its seeds are attacks, so they carry wood and never a bell (theme rule 5).

  now  what the game plays today (Blizzard borrows two other sounds)
  a b c  the new takes; a cue with one take has it in column a

    python tools/sfx/render.py --lane spells
    python tools/sfx/lint.py --dir build/sfx/lanes/spells
    python tools/sfx/audition.py --dir build/sfx/lanes/spells --out build/sfx/audition.html
    python tools/sfx/spells_measure.py
"""

from __future__ import annotations

from functools import lru_cache

import numpy as np

import kit
import synth as s
import ym
from cues import collect_lab as collect
from cues import lane_colour as colour
from cues import lane_green as green
from cues import lane_hits as hits
from cues import lane_ice as ice
from cues import lane_nature as nature
from cues import letter_lab as letters
from cues import pilot_md as base
from kit import SAMPLE_RATE, scale_hz, semitones

LANE = {"id": "spells", "label": "Blizzard and Pootunia"}

TAKES = [
    {"id": "now", "label": "In the game today"},
    {"id": "a", "label": "Take A"},
    {"id": "b", "label": "Take B"},
    {"id": "c", "label": "Take C"},
    {"id": "d", "label": "Whoopee flower"},
]

F = nature.F
norm = nature.norm
dac = nature.dac
chip = nature.chip
place = colour.place

GLASS_RATE = nature.GLASS_RATE
STONE_RATE = nature.STONE_RATE
AIR_RATE = nature.AIR_RATE
GLASS_BAND = nature.GLASS_BAND
LEAF_BAND = nature.LEAF_BAND
WOOD_BAND = nature.WOOD_BAND

# --- Timings, from the design page and SpellRegistry -------------------------

WARN_SEC = 0.6           # the ring shows before the storm acts
STORM_SEC = 4.0
BOSS_DWELL_SEC = 1.0     # from the landing, so 0.4 s after the storm acts
BOSS_FREEZE_SEC = 5.0
SLOW_AFTER_SEC = 1.0     # the slow outlasts the storm
SEED_EVERY_SEC = 1.5
PLANT_LIFE_SEC = 10.0

# How loud the lane suggests each sound plays (a SoundSpec's `volume`), as
# (take A, B, C). Sung takes are fuller than cracks at the same peak, so each
# take has its own value and the takes of one cue play about equally loud
# (spells_measure.py, "plays-at"). The demos use these.
VOLUME = {
    "storm_land": (0.45,), "storm_arm": (1.0, 0.8, 0.95), "storm_loop": (0.35, 0.35, 0.38), "storm_end": (0.4,),
    "plant_sprout": (1.0, 0.55, 0.6), "seed_shot": (0.28, 0.28, 0.14), "seed_hit": (0.35,), "plant_heal": (0.25, 0.25),
    "plant_hurt": (0.6,), "plant_die": (0.8, 1.0), "plant_wilt": (0.28, 0.6), "target_mark": (1.0, 0.5),
}
# Take D, the whoopee flower.
VOLUME_D = {"seed_shot": 0.13, "plant_hurt": 0.6, "plant_die": 0.8}
BANDS = {"storm_loop": "loop", "target_mark": "ui"}


# --- Blizzard ----------------------------------------------------------------

BLUE_STAMP_GAIN = 0.6
WARN_AIR_HZ = (500.0, 2200.0)
WARN_TAIL_SEC = 0.06


def storm_warn() -> np.ndarray:
    """Two glass ticks, then cold air gathering for 0.6 s: its band opens
    upward, frost ticks thicken, and it stops where the landing begins."""
    sec = WARN_SEC + WARN_TAIL_SEC
    n = s.n_samples(sec)
    rise = np.minimum(np.arange(n) / s.n_samples(WARN_SEC), 1.0)
    fall = np.clip((n - np.arange(n)) / s.n_samples(WARN_TAIL_SEC), 0.0, 1.0)
    env = (0.12 + 0.88 * rise ** 1.6) * fall
    rush = norm(s.swept_bandpass(s.noise(sec, 7101), s.glide(*WARN_AIR_HZ, sec), q=1.1, blocks=80)) * env
    frost = nature.grains(WARN_SEC, 70.0, GLASS_BAND, 7102, length=(0.002, 0.005),
                          density=lambda p: 0.2 + 2.0 * p ** 2, level=lambda p: 0.2 + 0.8 * p)
    body = norm(chip(sec, dac(rush, GLASS_RATE), dac(frost, GLASS_RATE) * 0.35))
    return place(sec, (body, 0.8, 0.0), (colour.stamp_blue(), 0.8, 0.0))


def _shards(sec: float, per_sec: float, seed: int) -> np.ndarray:
    return dac(nature.grains(sec, per_sec, GLASS_BAND, seed, length=(0.002, 0.006),
                             density=lambda p: 1.6 * (1.0 - p) + 0.1, level=lambda p: (1.0 - p) ** 1.3), GLASS_RATE)


def _with_blue(body: np.ndarray, sec: float) -> np.ndarray:
    return place(sec, (norm(body), 1.0, 0.0), (colour.stamp_blue(), BLUE_STAMP_GAIN, 0.0))


def land_slam() -> np.ndarray:
    """Take A: a hard ice strike on a deep crack, then the wind let loose."""
    sec = 0.85
    strike = base.ice_hit(nature.LOW_ICE_HZ, gain_db=-3.0)
    wind = nature.air(sec, 1300.0, 0.03, 0.13, 7202, low_hz=200.0)
    return _with_blue(chip(sec, nature.ice_boom(7201), strike, (dac(wind, AIR_RATE) * 0.45, 0.03),
                           (_shards(0.45, 60.0, 7203) * 0.35, 0.03)), sec)


def land_gust() -> np.ndarray:
    """Take B: a wall of wind. One wide crack, a muffled push, then a gust
    bursting outward and falling away. No strike note."""
    sec = 0.9
    crack = dac(nature.snap(0.05, (900.0, 6500.0), 7301, half_life=0.009), GLASS_RATE)
    push = dac(nature.thud(0.3, cut_hz=650.0, half_life=0.04, sub=0.15, start_hz=130.0, end_hz=55.0,
                           seed=7302, drive=1.5), STONE_RATE)
    centre = s.glide(1500.0, 420.0, sec, curve=1.4)
    gust = norm(s.swept_bandpass(s.noise(sec, 7303), centre, q=0.9, blocks=90)) * nature.swell_env(sec, 0.02, 0.14, power=1.0)
    return _with_blue(chip(sec, crack * 0.8, push, dac(gust, GLASS_RATE) * 0.6,
                           (_shards(0.3, 45.0, 7304) * 0.25, 0.03)), sec)


SPIKE_CRACKS = 7
SPIKE_SPREAD_SEC = 0.24


def land_spikes() -> np.ndarray:
    """Take C: the ring of ice bursting up. The first crack is the landing,
    with weight under it; more run round the ring, each smaller."""
    sec = 0.75
    rng = np.random.default_rng(7401)
    first = dac(nature.snap(0.05, (1200.0, 7000.0), 7402, half_life=0.01), GLASS_RATE)
    weight = dac(nature.thud(0.3, cut_hz=500.0, half_life=0.045, sub=0.25, start_hz=110.0, end_hz=45.0,
                             seed=7403, drive=1.8), STONE_RATE)
    layers = [first, weight]
    for i in range(1, SPIKE_CRACKS):
        at = SPIKE_SPREAD_SEC * (i / (SPIKE_CRACKS - 1)) ** 1.1 + rng.uniform(-0.008, 0.008)
        low = rng.uniform(900.0, 2200.0)
        crack = dac(nature.snap(0.035, (low, low * 3.2), 7410 + i, half_life=0.005), GLASS_RATE)
        layers.append((crack * 0.5 * 0.85 ** i, max(at, 0.03)))
    wind = dac(nature.air(0.6, 1000.0, 0.05, 0.11, 7420, low_hz=200.0), AIR_RATE) * 0.3
    return _with_blue(chip(sec, *layers, (wind, 0.04), (_shards(0.4, 40.0, 7421) * 0.25, 0.1)), sec)


LOOP_PREROLL_SEC = 0.3
LOOP_SEAM_SEC = 0.5
LOOP_RAW_SEC = LOOP_PREROLL_SEC + STORM_SEC + LOOP_SEAM_SEC
LOOP_DRIVE = 1.3
# Letter cracks live from about 450 Hz to 7.5 kHz and are over in 40 ms, so
# the wind's weight stays below that and it never clicks at their level.
WIND_BED_BAND = (110.0, 480.0)


def _seamless(raw: np.ndarray) -> np.ndarray:
    """48 kHz render -> a loop of exactly STORM_SEC, its end cross-faded into
    its start at equal power. Saturated before the seam is built."""
    raw = base.hot(raw[s.n_samples(LOOP_PREROLL_SEC):], LOOP_DRIVE)
    body, seam = s.n_samples(STORM_SEC), s.n_samples(LOOP_SEAM_SEC)
    raw = np.concatenate([raw, np.zeros(max(0, body + seam - len(raw)))])
    loop = raw[:body].copy()
    fade = np.linspace(0.0, np.pi / 2.0, seam)
    loop[:seam] = raw[:seam] * np.sin(fade) + raw[body:body + seam] * np.cos(fade)
    return loop


def _wind(seed: int, low_hz: float, high_hz: float, q: float, breath_hz: float) -> np.ndarray:
    """A band of wind whose pitch and strength wander together, unevenly."""
    gust = base.breath(LOOP_RAW_SEC, breath_hz, seed)
    x = s.swept_bandpass(s.noise(LOOP_RAW_SEC, seed + 1), low_hz * (high_hz / low_hz) ** gust, q=q, blocks=240)
    return norm(x) * (0.4 + 0.6 * gust)


def _bed(seed: int) -> np.ndarray:
    x = norm(s.bandpass(s.noise(LOOP_RAW_SEC, seed), *WIND_BED_BAND))
    return x * (0.6 + 0.4 * base.breath(LOOP_RAW_SEC, 0.6, seed + 1))


def _loop(*layers) -> np.ndarray:
    return _seamless(chip(LOOP_RAW_SEC, *layers))


def loop_low() -> np.ndarray:
    """Take A: a low, heavy wind that swells and drops. Nothing on top."""
    return _loop(dac(_bed(7501), AIR_RATE), dac(_wind(7510, 260.0, 620.0, 1.3, 0.9), AIR_RATE) * 0.8)


def loop_snow() -> np.ndarray:
    """Take B: driven snow. The same kind of wind, thinner, with a soft hiss
    that follows the gusts and a few faint ice flecks."""
    gust = base.breath(LOOP_RAW_SEC, 1.1, 7530)
    hiss = norm(s.bandpass(s.noise(LOOP_RAW_SEC, 7531), 2600.0, 6000.0)) * (0.25 + 0.75 * gust)
    flecks = nature.grains(LOOP_RAW_SEC, 9.0, GLASS_BAND, 7532, length=(0.002, 0.004), sigma=0.3)
    return _loop(dac(_bed(7521), AIR_RATE) * 0.8, dac(_wind(7525, 300.0, 800.0, 1.2, 1.1), AIR_RATE) * 0.7,
                 dac(hiss, GLASS_RATE) * 0.16, dac(flecks, GLASS_RATE) * 0.12)


def loop_howl() -> np.ndarray:
    """Take C: a howl. Two narrow winds wander past each other over the low
    bed, so it moans. The most weather, and the nearest to having a pitch."""
    return _loop(dac(_bed(7541), AIR_RATE) * 0.7, dac(_wind(7550, 330.0, 760.0, 5.0, 0.8), AIR_RATE) * 0.8,
                 dac(_wind(7560, 520.0, 1150.0, 6.0, 0.6), AIR_RATE) * 0.35)


def storm_end() -> np.ndarray:
    """The wind drops: its band closes as it falls away, a few last flecks.
    No crack: the slow or the freeze ending has its own shatter."""
    sec = 0.8
    wind = norm(s.swept_bandpass(s.noise(sec, 7601), s.glide(750.0, 200.0, sec), q=0.9, blocks=80))
    wind = wind * nature.swell_env(sec, 0.05, 0.15, power=1.0)
    flecks = nature.grains(0.5, 16.0, GLASS_BAND, 7602, length=(0.002, 0.004), level=lambda p: 1.0 - p)
    return chip(sec, dac(wind, AIR_RATE), (dac(flecks, GLASS_RATE) * 0.12, 0.05))


# --- Pootunia: the voice -----------------------------------------------------

# A small creature: sung around A4 on the game's key, since it is on your side.
VOICE_STEP = 3


def syllable(vowel: str, hz: float, bend, frames_on: int, ring: float = 0.06) -> np.ndarray:
    """One sung vowel. `bend` is semitones per 60 Hz frame (the last value
    holds). Chip-rate, peak 1."""
    return norm(letters.voice_note(hz, vowel, ym.frames([hz * semitones(b) for b in bend]), frames_on, ring))


def lips(seed: int) -> np.ndarray:
    return letters.noise_shape(0.03, *letters.PLOSIVE_BAND["lips"], seed, 0.0005, 0.006)


def tongue(seed: int) -> np.ndarray:
    return letters.noise_shape(0.03, *letters.PLOSIVE_BAND["tip"], seed, 0.0005, 0.004)


def says_its_name() -> np.ndarray:
    """"Poo-TOO-nia!": three sung syllables, the middle one highest."""
    low, high, end = scale_hz(1), scale_hz(VOICE_STEP), scale_hz(2)
    poo = syllable("oo", low, [-3, -1, 0], 6)
    too = syllable("oo", high, [-2, 0, 0, 0, 0.5, 0.5, 0, 0], 8)
    nee = syllable("ee", end, [0, 0], 4, ring=0.03)
    ah = syllable("a", end, [0, 0, 0, -0.5, -1, -2], 7, ring=0.08)
    return ym.place(ym.chip_samples(0.62), lips(7701) * 0.6, (poo, 0.015), (tongue(7702) * 0.4, 0.15), (too, 0.165),
                    (nee * 0.8, 0.335), (ah * 0.9, 0.40))


# --- Pootunia: the body ------------------------------------------------------

def soil(sec: float, seed: int) -> np.ndarray:
    """Earth pushed aside: a soft thump and crumbs. Chip-rate."""
    crumbs = dac(nature.rubble(sec, 130.0, seed, level=lambda p: 1.0 - 0.7 * p, size=(0.003, 0.012)), STONE_RATE)
    push = dac(nature.thud(0.2, cut_hz=450.0, half_life=0.03, sub=0.15, start_hz=130.0, end_hz=65.0,
                           seed=seed + 1, drive=1.4), nature.EARTH_RATE)
    return ym.place(max(len(crumbs), len(push)), crumbs * 0.4, push * 0.8)


def stem(sec: float, seed: int, rate) -> np.ndarray:
    """The stem stretching (rate rising) or sagging (falling): a creak of
    small uneven slips. Chip-rate."""
    return dac(nature.groan(sec, seed, rate=rate, band=(400.0, 1800.0), level=lambda p: 0.4 + 0.6 * np.sin(np.pi * p)),
               GLASS_RATE)


def leaves(sec: float, seed: int, per_sec: float = 150.0, late: bool = False) -> np.ndarray:
    """A handful of leaves moving. Chip-rate."""
    shape = (lambda p: np.sin(np.pi * p) ** 0.7) if not late else (lambda p: (1.0 - p) ** 1.2)
    return dac(nature.grains(sec, per_sec, LEAF_BAND, seed, length=(0.006, 0.02), attack_frac=0.3, sigma=0.5,
                             density=lambda p: 1.2 - p, level=shape), GLASS_RATE)


def flop(seed: int) -> np.ndarray:
    """Something soft and light landing. Chip-rate."""
    return dac(nature.thud(0.14, cut_hz=600.0, half_life=0.02, sub=0.12, start_hz=150.0, end_hz=80.0, seed=seed, drive=1.2),
               STONE_RATE)


def bloom(seed: int) -> np.ndarray:
    """The flower popping open: a hollow wooden pop. Chip-rate."""
    pop = norm(s.bandpass(s.noise(0.06, seed), 380.0, 1500.0)) * s.decay(0.06, 0.01, attack=0.0008)
    return dac(pop, GLASS_RATE)


SPROUT_STEM_SEC = 0.32
BLOOM_AT_SEC = 0.36
OPENING_BELL_GAIN = 0.55


def _opening_bell() -> np.ndarray:
    """Green's signature, the same first bell as the green casts."""
    return green.bells([0.0], [0], green.BELL_OCTAVE, green.BELL_RING_SEC, seed=7800)


def sprout_grow() -> np.ndarray:
    """Take A, no voice: soil pushed up, the stem creaking as it stretches,
    the flower popping open, leaves settling."""
    sec = 0.85
    body = norm(chip(sec, soil(0.28, 7801) * 0.6, (stem(SPROUT_STEM_SEC, 7803, (35.0, 150.0)) * 1.1, 0.05),
                     (bloom(7804) * 1.3, BLOOM_AT_SEC), (leaves(0.4, 7805) * 0.7, BLOOM_AT_SEC + 0.01)))
    return place(sec, (body, 0.9, 0.0), (_opening_bell(), OPENING_BELL_GAIN, 0.0))


def sprout_name() -> np.ndarray:
    """Take B: soil and a quick stretch, then it says its own name."""
    sec = 0.95
    voice_at = 0.28
    body = norm(chip(sec, soil(0.22, 7811), (stem(0.2, 7813, (45.0, 150.0)) * 0.45, 0.05),
                     (says_its_name() * 0.75, voice_at), (leaves(0.35, 7815) * 0.3, voice_at)))
    return place(sec, (body, 0.9, 0.0), (_opening_bell(), OPENING_BELL_GAIN, 0.0))


SPRING_FRAMES = 14


def sprout_spring() -> np.ndarray:
    """Take C: a springy slide up, as a console game grows a vine, wobbling
    at the top, then the pop and three small rising bells."""
    sec = 0.95
    up = np.linspace(-14.0, 0.0, SPRING_FRAMES)
    wobble = 1.6 * np.sin(np.arange(10) * 1.5) * np.linspace(1.0, 0.0, 10)
    hz = scale_hz(0, 0)
    slide = norm(base.note(base.ROUND, ym.frames(hz * semitones(np.concatenate([up, wobble]))), 20, ring_sec=0.1))
    body = norm(chip(sec, soil(0.22, 7821), (slide * 0.6, 0.04), (bloom(7824) * 0.9, BLOOM_AT_SEC + 0.02),
                     (leaves(0.35, 7825) * 0.35, BLOOM_AT_SEC + 0.03)))
    run = green.bells([0.0, 0.05, 0.10], [0, 2, 3], green.TWINKLE_OCTAVE, 0.2, seed=7826)
    return place(sec, (body, 0.9, 0.0), (_opening_bell(), OPENING_BELL_GAIN, 0.0), (run, 0.4, BLOOM_AT_SEC + 0.05))


def shot_puff() -> np.ndarray:
    """Take A: a pea-shooter puff. One soft breath of air, nothing tuned."""
    sec = 0.11
    puff = norm(s.bandpass(s.noise(sec, 7901), 350.0, 1500.0)) * s.decay(sec, 0.014, attack=0.004)
    return chip(sec, dac(puff, GLASS_RATE))


def shot_pop() -> np.ndarray:
    """Take B: a hollow stalk popping, like a cork from a small bottle."""
    sec = 0.10
    tube = s.sine(s.glide(620.0, 380.0, sec)) * s.decay(sec, 0.009, attack=0.001)
    pop = norm(s.bandpass(s.noise(sec, 7911), *colour.GREEN_KNOCK_BAND)) * s.decay(sec, 0.008, attack=0.0008)
    return chip(sec, dac(pop + 0.35 * tube, GLASS_RATE))


def shot_ptoo() -> np.ndarray:
    """Take C: "ptoo!" Lips, then a scrap of the plant's voice dropping."""
    sec = 0.15
    oo = syllable("oo", scale_hz(VOICE_STEP), [2, 0, -3, -6], 2, ring=0.05)
    fade = np.linspace(1.0, 0.0, len(oo))
    return chip(sec, lips(7921), (tongue(7922) * 0.35, 0.012), (oo * fade * 0.5, 0.02))


def seed_hit() -> np.ndarray:
    """A dry nut knocking on the target, its husk crackling off. No bell:
    a hit must not sound like a prize."""
    sec = 0.15
    tok = norm(s.bandpass(s.noise(0.05, 7931), *WOOD_BAND)) * s.decay(0.05, 0.006, attack=0.0004)
    husk = nature.grains(0.09, 70.0, WOOD_BAND, 7932, length=(0.002, 0.005), level=lambda p: 1.0 - p)
    return chip(sec, dac(tok, GLASS_RATE), dac(nature.thud(0.06, cut_hz=700.0, half_life=0.01, sub=0.1, seed=7933,
                                                             drive=1.2), STONE_RATE) * 0.5,
                (dac(husk, GLASS_RATE) * 0.3, 0.02))


def heal_bell() -> np.ndarray:
    """Take A: a warm breath with one soft low bell inside it."""
    sec = 0.5
    breath = chip(sec, dac(nature.air(sec, 900.0, 0.09, 0.08, 8001, low_hz=200.0), AIR_RATE))
    bell = green.bells([0.0], [0], 0, 0.3, seed=8002)
    rise = s.n_samples(0.02)
    bell[:rise] *= np.linspace(0.0, 1.0, rise)
    return place(sec, (norm(breath), 0.8, 0.0), (bell, 0.4, 0.05))


def heal_leaf() -> np.ndarray:
    """Take B: a small stir of leaves on a warm breath, no note at all."""
    sec = 0.45
    stir = nature.grains(0.35, 130.0, (1200.0, 3600.0), 8011, length=(0.008, 0.022), attack_frac=0.4, sigma=0.4,
                         level=lambda p: np.sin(np.pi * p))
    return chip(sec, dac(nature.air(sec, 800.0, 0.1, 0.07, 8012, low_hz=200.0), AIR_RATE), dac(stir, GLASS_RATE) * 0.4)


def _snap_stem(seed: int) -> np.ndarray:
    """The stem taking a blow: a green, woody crack with a little weight."""
    crack = norm(s.bandpass(s.noise(0.06, seed), *WOOD_BAND)) * s.decay(0.06, 0.009, attack=0.0004)
    weight = nature.thud(0.12, cut_hz=600.0, half_life=0.02, sub=0.15, start_hz=150.0, end_hz=70.0, seed=seed + 1, drive=1.4)
    return ym.place(ym.chip_samples(0.13), dac(crack, GLASS_RATE), dac(weight, STONE_RATE) * 0.6)


def plant_hurt() -> np.ndarray:
    """A thwack on the stem, leaves shaking, and a tiny "eep!"."""
    eep = syllable("ee", scale_hz(VOICE_STEP), [0, 3, 5, 5, 4], 4, ring=0.05)
    return chip(0.36, _snap_stem(8101), (eep * 0.5, 0.05), (leaves(0.25, 8103, late=True) * 0.4, 0.03))


def die_uh_oh() -> np.ndarray:
    """Take A: the stem snaps, a small falling "uh-oh", leaves scatter and
    it lands softly."""
    uh = syllable("u", scale_hz(VOICE_STEP), [0, 0, 0, -1], 4, ring=0.03)
    oh = syllable("oo", scale_hz(1), [1, 0, 0, 0, -0.5, -1, -2, -3, -4, -5], 10, ring=0.1)
    return chip(0.9, _snap_stem(8111), (uh * 0.34, 0.09), (oh * 0.34, 0.23), (leaves(0.6, 8113, late=True) * 0.45, 0.05),
                (flop(8114) * 0.5, 0.52))


def die_snap() -> np.ndarray:
    """Take B, no voice: two cracks, the stem creaking over, leaves
    bursting, and it lands."""
    return chip(0.85, _snap_stem(8121), (_snap_stem(8123) * 0.55, 0.07), (stem(0.3, 8125, (110.0, 30.0)) * 0.45, 0.1),
                (leaves(0.6, 8126, per_sec=200.0, late=True) * 0.55, 0.04), (flop(8127) * 0.7, 0.4))


def wilt_yawn() -> np.ndarray:
    """Take A: a sleepy "aaah-ooh" sinking, leaves dropping. No snap, so it
    can't be taken for being killed."""
    ah = syllable("a", scale_hz(2), np.linspace(0.0, -3.0, 16), 16, ring=0.05)
    oo = syllable("oo", scale_hz(2), np.linspace(-3.0, -9.0, 14), 14, ring=0.12)
    n = len(ah)
    ah = ah * np.minimum(1.0, np.arange(n) / ym.chip_samples(0.06)) * np.clip((n - np.arange(n)) / ym.chip_samples(0.09), 0.0, 1.0)
    oo = oo * np.minimum(1.0, np.arange(len(oo)) / ym.chip_samples(0.08)) * np.linspace(1.0, 0.3, len(oo))
    return chip(0.85, ah * 0.6, (oo * 0.6, 0.24), (leaves(0.7, 8201, per_sec=60.0) * 0.35, 0.1), (flop(8202) * 0.45, 0.62))


def wilt_sag() -> np.ndarray:
    """Take B, no voice: the stem sagging slowly, leaves dropping, a soft
    flop."""
    return chip(0.85, stem(0.5, 8211, (90.0, 22.0)), (leaves(0.65, 8212, per_sec=80.0) * 0.6, 0.08),
                (flop(8213) * 0.35, 0.55))


# --- The whoopee flower ------------------------------------------------------
# User, 2026-12-31: the plant is a squishy whoopee-cushion bulb that squashes
# and toots its seeds out, leaks when hurt, and flies off like a let-go balloon.
# A toot is a rubber neck clapping shut: evenly shaped narrow pulses. It stays
# dry and comic, not gross, by leaving out everything wet: no noise in the
# buzz, no bubbling, nothing under about 180 Hz, and it is over at once.

RUBBER_RATE = 12000.0
RUBBER_DUTY = 0.2


def rubber(semis, hz: float, levels, band=(350.0, 2200.0)) -> np.ndarray:
    """The rubber neck buzzing. `semis` and `levels` hold one value per 60 Hz
    frame, as a sound driver would step them. Chip-rate, peak about 1."""
    n = s.n_samples(len(semis) * F)
    frame = np.minimum((np.arange(n) / SAMPLE_RATE / F).astype(int), len(semis) - 1)
    pitch = hz * semitones(np.asarray(semis, dtype=float))[frame]
    buzz = s.bandpass(s.pulse(pitch, duty=RUBBER_DUTY) - (2.0 * RUBBER_DUTY - 1.0), *band)
    level = s.lowpass(np.asarray(levels, dtype=float)[frame], 120.0, order=1)
    fade = s.n_samples(0.004)
    x = norm(buzz) * level
    x[-fade:] *= np.linspace(1.0, 0.0, fade)
    return dac(x, RUBBER_RATE)


def shot_toot() -> np.ndarray:
    """A tiny dry toot: the bulb squashes ("p"), five frames of buzz hopping
    up at the end as the seed leaves."""
    return chip(0.115, lips(8501) * 0.45, (rubber([0, 0, 1, 3, 6], 262.0, [1.0, 0.9, 0.7, 0.45, 0.2]), 0.006))


def hurt_leak() -> np.ndarray:
    """A soft bop on the bulb, then a pinched squeak of air getting out,
    wavering and giving up."""
    frames_on = 14
    k = np.arange(frames_on)
    squeal = np.array([-5, -1, 2, 3, 2, 4, 3, 1, 2, 0, -1, -3, -5, -8], dtype=float)
    level = np.clip(1.0 - k / frames_on, 0.0, 1.0) ** 0.8
    neck = rubber(squeal, 980.0, level, band=(800.0, 3600.0))
    air = norm(s.bandpass(s.noise(0.26, 8512), 1800.0, 5000.0)) * s.decay(0.26, 0.07, attack=0.02)
    bop = nature.thud(0.12, cut_hz=700.0, half_life=0.018, sub=0.2, start_hz=210.0, end_hz=110.0, seed=8513, drive=1.4)
    return chip(0.34, dac(bop, STONE_RATE), (neck * 0.9, 0.045), (dac(air, GLASS_RATE) * 0.22, 0.045))


FLIGHT_FRAMES = 27
SNAP_AT_SEC = 0.47


def die_balloon() -> np.ndarray:
    """A let-go balloon: the buzz swoops up and over in two loops, thinning
    as it empties, then the rubber snaps and a few leaves come down."""
    p = np.linspace(0.0, 1.0, FLIGHT_FRAMES)
    loops = 5.0 * np.sin(2.0 * np.pi * 2.2 * p ** 1.2) + 9.0 * p
    level = (0.75 + 0.25 * np.sin(2.0 * np.pi * 3.1 * p)) * (1.0 - 0.55 * p)
    air = norm(s.bandpass(s.noise(0.45, 8522), 1500.0, 4500.0)) * (0.6 + 0.4 * np.linspace(0.0, 1.0, s.n_samples(0.45)))
    snap = norm(s.bandpass(s.noise(0.05, 8523), 700.0, 4200.0)) * s.decay(0.05, 0.007, attack=0.0003)
    weight = nature.thud(0.12, cut_hz=700.0, half_life=0.018, sub=0.15, start_hz=170.0, end_hz=80.0, seed=8524, drive=1.4)
    return chip(0.85, lips(8521) * 0.5, (rubber(loops, 235.0, level) * 1.1, 0.01), (dac(air, GLASS_RATE) * 0.1, 0.02),
                (dac(snap, GLASS_RATE), SNAP_AT_SEC), (dac(weight, STONE_RATE) * 0.7, SNAP_AT_SEC),
                (leaves(0.32, 8525, per_sec=90.0, late=True) * 0.3, SNAP_AT_SEC + 0.02))


# --- Tap to target -----------------------------------------------------------

def mark_ticks() -> np.ndarray:
    """Take A: two dry ticks closing in, the second firmer. No note."""
    tick = norm(s.bandpass(s.noise(0.02, 8301), 1300.0, 4200.0)) * s.decay(0.02, 0.003, attack=0.0003)
    lock = norm(s.bandpass(s.noise(0.04, 8302), 800.0, 3200.0)) * s.decay(0.04, 0.006, attack=0.0003)
    return chip(0.13, dac(tick, GLASS_RATE) * 0.6, (dac(lock, GLASS_RATE), 0.055))


def mark_blip() -> np.ndarray:
    """Take B: a two-note menu blip on the key, a fourth up."""
    parts = [(base.note(base.BLIP, scale_hz(step, 0), 2, ring_sec=0.07, gain_db=g), i * 3 * F)
             for i, (step, g) in enumerate(((VOICE_STEP, -4.0), (5, 0.0)))]
    return chip(0.18, *parts)


# --- What the game already plays, for the demos ------------------------------

def at_speed(x: np.ndarray, speed: float) -> np.ndarray:
    """A sound at another PlaybackSpeed."""
    n = int(len(x) / speed)
    return np.interp(np.arange(n) * speed, np.arange(len(x)), x)


# chosen.json `gainDb` of the letter cracks, over the kit's own trim.
POP_FILE_GAIN_DB = 5.5
POP_VOLUME = 0.55
CAST_BLIZZARD_VOLUME = 1.7       # castEntry's QUIET_CAST_VOLUME_SCALE
# Suggested instead: its deep crack is at 0.05 s, and at 1.7 it is louder
# than the storm's own landing 0.6 s later.
CAST_BLIZZARD_SUGGESTED = 0.8
DAMAGE_HIT_VOLUME = 0.85
FAST_SPELL_SEC = 0.3


def now_storm_land() -> np.ndarray:
    return at_speed(ice.flight(), 0.74)


def now_storm_arm() -> np.ndarray:
    return at_speed(ice.shove(), 0.72)


@lru_cache(maxsize=None)
def existing(name: str) -> np.ndarray:
    """A sound already in the game, at the level it plays at."""
    def lane_file(x, volume):
        return norm(x) * 10.0 ** (kit.BAND_GAIN_DB["gameplay"] / 20.0) * volume
    if name.startswith("pop_"):
        x = collect.physical_pop(name[4:], seed=collect.CHOSEN_CRACK_SEED)
        trim = kit.BAND_GAIN_DB["gameplay"] + base.KIT["trimDb"] + POP_FILE_GAIN_DB
        return norm(x) * 10.0 ** (trim / 20.0) * POP_VOLUME
    return {
        "cast": lambda: lane_file(colour.coloured("cast_blue_t3", "mat"), CAST_BLIZZARD_VOLUME),
        "cast_lower": lambda: lane_file(colour.coloured("cast_blue_t3", "mat"), CAST_BLIZZARD_SUGGESTED),
        "green_cast": lambda: lane_file(green.green_cast("cast_green_t3", "shimmer"), 1.0),
        "chill": lambda: lane_file(at_speed(hits.coloured_hit("impact_freeze"), 1.33), 0.55),
        "chill_end": lambda: lane_file(at_speed(ice.shatter(), 1.2), 0.45),
        "casing": lambda: lane_file(ice.stasis_hit(), 0.9),
        "freeze_end": lambda: lane_file(ice.shatter(), 0.8),
        "red_hit": lambda: lane_file(hits.coloured_hit("impact_damage"), DAMAGE_HIT_VOLUME),
        "now_land": lambda: lane_file(now_storm_land(), 0.9),
        "now_arm": lambda: lane_file(now_storm_arm(), 0.75),
    }[name]()


# --- Takes -------------------------------------------------------------------

BUILD: dict[str, dict] = {
    "now": {"storm_land": now_storm_land, "storm_arm": now_storm_arm},
    "a": {
        "storm_land": storm_warn, "storm_arm": land_slam, "storm_loop": loop_low, "storm_end": storm_end,
        "plant_sprout": sprout_grow, "seed_shot": shot_puff, "seed_hit": seed_hit, "plant_heal": heal_bell,
        "plant_hurt": plant_hurt, "plant_die": die_uh_oh, "plant_wilt": wilt_yawn, "target_mark": mark_ticks,
    },
    "b": {
        "storm_arm": land_gust, "storm_loop": loop_snow,
        "plant_sprout": sprout_name, "seed_shot": shot_pop, "plant_heal": heal_leaf,
        "plant_die": die_snap, "plant_wilt": wilt_sag, "target_mark": mark_blip,
    },
    "c": {"storm_arm": land_spikes, "storm_loop": loop_howl, "plant_sprout": sprout_spring, "seed_shot": shot_ptoo},
    "d": {"seed_shot": shot_toot, "plant_hurt": hurt_leak, "plant_die": die_balloon},
}


@lru_cache(maxsize=None)
def played(take: str, cue: str) -> np.ndarray:
    """A new sound at its suggested level. A take without its own version of
    a cue uses take A's; the whoopee flower uses the uploaded pick."""
    source = take if cue in BUILD[take] else CHOSEN[cue] if take == "d" else "a"
    build = BUILD[source][cue]
    band = BANDS.get(cue, "gameplay")
    return norm(build()) * 10.0 ** (kit.BAND_GAIN_DB[band] / 20.0) * (VOLUME_D[cue] if source == "d" else VOLUME[cue]["abc".index(source)])


# --- Demos (not uploaded) ----------------------------------------------------

LOOP_FADE_SEC = 0.15
COLOURS = ("blue", "red", "green", "wild")


def timeline(total_sec: float, *events) -> np.ndarray:
    """(start_sec, samples) pairs summed at their own levels."""
    return place(total_sec, *[(x, 1.0, t) for t, x in events])


def held_loop(take: str, seconds: float) -> np.ndarray:
    loop = played(take, "storm_loop")
    n, fade = s.n_samples(seconds), s.n_samples(LOOP_FADE_SEC)
    x = np.tile(loop, int(np.ceil(n / len(loop))))[:n].copy()
    x[:fade] *= np.linspace(0.0, 1.0, fade)
    x[-fade:] *= np.linspace(1.0, 0.0, fade)
    return x


def storm_events(take: str) -> list:
    if take == "now":
        return [(0.0, existing("cast")), (0.0, existing("now_land")), (WARN_SEC, existing("now_arm"))]
    return [(0.0, existing("cast_lower")), (0.0, played(take, "storm_land")), (WARN_SEC, played(take, "storm_arm")),
            (WARN_SEC, held_loop(take, STORM_SEC)), (WARN_SEC + STORM_SEC - LOOP_FADE_SEC, played(take, "storm_end"))]


def demo_blizzard_duel(take: str) -> np.ndarray:
    """Cast, warning, landing on a duelist who stays in, the end, and the
    slow wearing off a second later."""
    end = WARN_SEC + STORM_SEC
    return timeline(end + SLOW_AFTER_SEC + 0.6, *storm_events(take), (WARN_SEC, existing("chill")),
                    (end + SLOW_AFTER_SEC, existing("chill_end")))


def demo_blizzard_boss(take: str) -> np.ndarray:
    """The same storm on a boss: it freezes 1 s after the landing."""
    thaw = BOSS_DWELL_SEC + BOSS_FREEZE_SEC
    return timeline(thaw + 0.7, *storm_events(take), (BOSS_DWELL_SEC, existing("casing")), (thaw, existing("freeze_end")))


def pops(start: float, count: int, step: float = FAST_SPELL_SEC) -> list:
    return [(start + i * step, existing(f"pop_{COLOURS[i % len(COLOURS)]}")) for i in range(count)]


def demo_storm_pops(take: str) -> np.ndarray:
    """Letters popped fast before, then inside, the storm's loop."""
    return timeline(6.2, *pops(0.1, 4), (1.6, held_loop(take, STORM_SEC)), *pops(2.2, 4), *pops(4.0, 4))


def demo_loop(take: str) -> np.ndarray:
    return np.tile(norm(BUILD[take]["storm_loop"]()), 3)


SEED_FLIGHT_SEC = 0.45           # assumed: about 25 studs at 55 studs/s
HEAL_PULSE_SEC = 2.0             # suggested, not the heal's own tick


def shot_run(take: str, first: float, count: int, rng, lands: bool = True) -> list:
    """One plant's shots, each at a slightly different speed (SFX_JITTER)."""
    out = []
    for i in range(count):
        t = first + i * SEED_EVERY_SEC
        out.append((t, at_speed(played(take, "seed_shot"), rng.uniform(0.97, 1.03))))
        if lands:
            out.append((t + SEED_FLIGHT_SEC, at_speed(played(take, "seed_hit"), rng.uniform(0.97, 1.03))))
    return out


def demo_plant_life(take: str) -> np.ndarray:
    """One plant's ten seconds with nobody attacking it."""
    rng = np.random.default_rng(8401)
    heals = [(t, played(take, "plant_heal")) for t in np.arange(1.0, PLANT_LIFE_SEC - 0.5, HEAL_PULSE_SEC)]
    return timeline(PLANT_LIFE_SEC + 1.1, (0.0, played(take, "plant_sprout")), *shot_run(take, SEED_EVERY_SEC, 6, rng),
                    *heals, (PLANT_LIFE_SEC, played(take, "plant_wilt")))


def demo_plant_killed(take: str) -> np.ndarray:
    """A rival's side: tap to target, one Firebolt hurts it, a second kills."""
    return timeline(3.8, (0.0, played(take, "target_mark")), (1.0, existing("red_hit")), (1.02, played(take, "plant_hurt")),
                    (2.5, existing("red_hit")), (2.52, played(take, "plant_die")))


def demo_four_plants(take: str) -> np.ndarray:
    """Four plants in a boss fight while someone spells: two volleys fired
    together (within 40 ms), then the four out of step."""
    rng = np.random.default_rng(8411)
    events = []
    for _ in range(4):
        events += shot_run(take, 0.2 + rng.uniform(0.0, 0.04), 2, rng)
    for k in range(4):
        events += shot_run(take, 3.4 + k * SEED_EVERY_SEC / 4.0 + rng.uniform(-0.08, 0.08), 3, rng)
    heals = [(t, played(take, "plant_heal")) for t in np.arange(1.0, 7.5, HEAL_PULSE_SEC)]
    return timeline(8.6, *events, *heals, *pops(2.0, 4), *pops(5.0, 4))


def demo_heal(take: str) -> np.ndarray:
    """The heal cue once a second, eight times: the worst case for nagging."""
    return timeline(8.6, *[(0.1 + i, played(take, "plant_heal")) for i in range(8)])


def demo_sprout_cast(take: str) -> np.ndarray:
    """Today's green tier 3 cast with the sprout on top, a gap, then the
    sprout alone standing in for the cast."""
    gap = 2.8
    return timeline(gap + 1.1, (0.0, existing("green_cast")), (nature.SHIELD_CONFIRM_SEC, played(take, "plant_sprout")),
                    (gap, played(take, "plant_sprout")))


DEMOS = {
    "demo_blizzard_duel": (demo_blizzard_duel, "now a b c"),
    "demo_blizzard_boss": (demo_blizzard_boss, "now a b c"),
    "demo_storm_pops": (demo_storm_pops, "a b c"),
    "demo_loop": (demo_loop, "a b c"),
    "demo_plant_life": (demo_plant_life, "a b c d"),
    "demo_four_plants": (demo_four_plants, "a b c d"),
    "demo_plant_killed": (demo_plant_killed, "a b d"),
    "demo_heal": (demo_heal, "a b"),
    "demo_sprout_cast": (demo_sprout_cast, "a b c"),
}

CUES: dict[str, dict] = {
    take["id"]: {
        **BUILD[take["id"]],
        **{cid: (lambda b=build, t=take["id"]: b(t)) for cid, (build, takes) in DEMOS.items() if take["id"] in takes.split()},
    }
    for take in TAKES
}


# --- The sheet ---------------------------------------------------------------

def _cue(cid, label, group, note_text, **extra):
    return {"id": cid, "label": label, "group": group, "band": BANDS.get(cid, "gameplay"), "note": note_text, **extra}


START = "Start here: each spell in sequence, real timings (demos, not uploaded)"
STORM = "Blizzard (blue)"
PLANT = "Pootunia (green)"
MORE = "Closer checks (demos, not uploaded)"

SHEET = [
    _cue("demo_blizzard_duel", "Blizzard on a duelist who stays in", START,
         "Cast, 0.6 s warning, landing, 4 s of storm, the end, the slow wearing off 1 s later. Column 1 is today's borrowed sounds. In A to C the cast is the same sound turned down, so the landing is the big moment.",
         demo=True),
    _cue("demo_blizzard_boss", "Blizzard on a boss", START,
         "The same storm. The boss freezes 1 s after the cast lands, with the freeze sound the game already has, and thaws 5 s later.",
         demo=True),
    _cue("demo_plant_life", "Pootunia's whole life", START,
         "Sprouts, six seeds 1.5 s apart, each hitting, a heal every 2 s, wilts at 10 s.", demo=True),
    _cue("demo_four_plants", "Four plants at once, with someone spelling", START,
         "Two volleys all together, then out of step. Letters pop at 2 s and 5 s. Is it tiring? Can you still hear the letters?",
         demo=True),
    _cue("demo_plant_killed", "A rival targets it and kills it", START,
         "Tap to target, a Firebolt hurts it, a second one kills it.", demo=True),

    _cue("storm_land", "The warning (0.6 s)", STORM,
         "Two glass ticks, then cold air gathering and opening upward until the storm lands."),
    _cue("storm_arm", "The storm lands", STORM,
         "A: a hard ice strike on a deep crack, then wind. B: a wall of wind, one crack and a gust. C: the ring of ice bursting up, cracks running round."),
    _cue("storm_loop", "The storm (loop, 4 s)", STORM,
         "A: low heavy wind, nothing on top. B: driven snow, a soft hiss and a few ice flecks. C: a howl.", loop=True),
    _cue("storm_end", "The storm ends", STORM, "The wind drops away. No crack, because the ice breaking has its own sound."),

    _cue("plant_sprout", "It sprouts", PLANT,
         "A: soil, a creaking stem, the flower pops open. B: the same start, then it says its name, 'Poo-TOO-nia'. C: a springy slide up, then small bells."),
    _cue("seed_shot", "It shoots a seed", PLANT,
         "A: a soft puff of air. B: a small hollow pop. C: 'ptoo!', with a scrap of voice. Whoopee flower: a tiny dry toot. Uploaded: B."),
    _cue("seed_hit", "A seed hits", PLANT, "A dry nut knock and a little husk."),
    _cue("plant_heal", "It heals you", PLANT, "A: a warm breath with one soft low bell. B: a stir of leaves, no note."),
    _cue("plant_hurt", "It is hurt", PLANT, "A: a thwack, leaves shaking, a tiny 'eep!'. Whoopee flower: a soft bop and a squeak of leaking air. Uploaded: A."),
    _cue("plant_die", "It is killed", PLANT, "A: snap, a falling 'uh-oh', leaves scatter. B: no voice, two cracks and it falls over. Whoopee flower: a let-go balloon, then a snap. Uploaded: A."),
    _cue("plant_wilt", "Its time runs out", PLANT, "A: a sleepy sigh sinking, leaves dropping. B: no voice, the stem sags. Neither has a snap, so it does not sound killed."),
    _cue("target_mark", "Tap to target", PLANT, "A: two dry ticks closing in. B: a two-note menu blip."),

    _cue("demo_storm_pops", "Letters popped fast, outside then inside the storm", MORE,
         "Four pops in the clear, then eight inside the loop. Are the ones inside as easy to hear?", demo=True),
    _cue("demo_loop", "The storm loop three times", MORE, "Listen for the join every 4 s. In the game the storm ends before the first join.",
         demo=True),
    _cue("demo_heal", "The heal once a second, eight times", MORE, "The worst case for nagging. The suggestion is once every 2 s.", demo=True),
    _cue("demo_sprout_cast", "Sprout with today's green cast, then alone", MORE,
         "First Sanctuary's cast with the sprout on top, then the sprout by itself. Is the cast still needed?", demo=True),
]

# Picked by this lane, unheard by anyone. User, 2026-12-31: "just choose the
# sound yourself, i'll play it in build and come back to you if i needs work".
# The other takes stay here so a swap is one render away. Why each won:
CHOSEN = {
    "storm_land": "a",    # only take
    "storm_arm": "c",     # clear impact (14 dB); it is the ice ring the game draws; its cracks do
                          # not double the ice strike of the slow or freeze landing beside it
    "storm_loop": "a",    # nothing on top (theme rule 4); letters stand 16 dB clear, B only 12; C is nearest a pitch
    "storm_end": "a",     # only take
    "plant_sprout": "b",  # says its name: the plant's one big moment, and the joke is the user's
    "seed_shot": "b",     # shortest, and four together stay furthest under a letter crack (-4 dB)
    "seed_hit": "a",      # only take
    "plant_heal": "a",    # the user asked for bells on green ("chimes or bells"); one, soft
    "plant_hurt": "a",    # only take
    "plant_die": "a",     # the same voice as the sprout
    "plant_wilt": "a",    # the same voice, and no snap, so it is not taken for being killed
    "target_mark": "a",   # it marks an attack, so no reward note (theme rule 5)
}

# The plant's look became a whoopee flower after those were uploaded (user,
# 2026-12-31). These replace the picks above in chosen.json, which keeps the
# old ones under `replaces`; the user approved the upload the same day.
# Sprout and wilt stay: a stretch and a sinking sigh fit it.
WHOOPEE = {"seed_shot": "d", "plant_hurt": "d", "plant_die": "d"}

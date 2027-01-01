"""Production lane: the Brain's attack warnings and its death cutscene.
Rules: wiki/design/AudioDirection.md; method: docs/agents/audio-sfx.md.

    python tools/sfx/render.py --lane boss_cues
    python tools/sfx/boss_page.py        (the listening page, with lane boss_talk)

Each take is a set, so the user can answer once for the three warnings and
once for the whole death, then swap single sounds.
  Warnings  A physical, B the boss's own voice, C told apart by rhythm.
  Death     A cartoon voice, B heavy creature, C rubber and jelly.
All are world layer except boss_death_sting, a reward: on the key.

Unheard by anyone until the user has listened.
"""

from __future__ import annotations

from functools import lru_cache

import numpy as np

import synth as s
import ym
from cues import lane_boss as boss         # read-only
from cues import lane_boss_talk as talk
from cues import lane_laser as laser       # read-only: the chosen beam and arcs
from cues import pilot_md as base          # read-only
from cues.lane_boss_talk import Mood, Syl
from kit import SAMPLE_RATE, scale_hz, semitones

LANE = {"id": "boss_cues", "label": "The Brain's warnings and death"}

TAKES = [
    {"id": "a", "label": "Take A"},
    {"id": "b", "label": "Take B"},
    {"id": "c", "label": "Take C"},
]

# --- Game timings (read 2027-01-01) -------------------------------------------
GULP_BEATS = (0.0, 0.45)      # BossWarningConfig BombLob beats: one file, played twice
# Seconds after the last hit (BossDeathConstants, DeathMotionConstants).
HEAVES_AT = (1.85, 2.55, 3.1)
SQUEEZE_AT = 3.5
BURST_AT = 3.8
CARD_AT = 4.6
# The cap is thrown up at 62 studs/s under gravity 78 from about 15 studs over
# its resting height: hover 7, cap board 9.2 above the root, lift 1, less the
# 1 it rests at, and some for the squeezed body. 13 to 17 studs moves this 0.03 s.
CAP_LANDS_AT = BURST_AT + (62.0 + np.sqrt(62.0 ** 2 + 2 * 78.0 * 15.0)) / 78.0
SCENE_SEC = 7.6

GROAN_AT = 0.15
STRAIN_AT = 1.65              # under the end of the groan, which fades until about 1.9
STRAIN_SEC = BURST_AT - STRAIN_AT
FLUTTER_SEC = 0.36            # take C's cap is heard this long before it lands

BEAM_HZ = laser.BEAM_HZ


def _dac48(x: np.ndarray, rate: float = 14000.0) -> np.ndarray:
    return boss.dac(x, rate)


def _shape(sec: float, points) -> np.ndarray:
    return np.interp(s.times(sec), *zip(*points))


def _fit(x: np.ndarray, env: np.ndarray) -> np.ndarray:
    n = min(len(x), len(env))
    return x[:n] * env[:n]


def _chip_env(layer: np.ndarray, points) -> np.ndarray:
    return layer * np.interp(np.arange(len(layer)) / ym.CHIP_RATE, *zip(*points))


# =============================================================================
# Warning: eye laser. High, electric, going up. The chosen beam and arcs.
# =============================================================================

def _chirp(sec: float, low: float, high: float, edge: float = 0.8) -> np.ndarray:
    tone = laser._beam_voice(s.glide(low, high, sec, curve=0.8), edge=edge)
    return _fit(tone, _shape(sec, [(0, 0), (0.006, 0.7), (sec * 0.8, 1.0), (sec, 0)]))


def laser_zip() -> np.ndarray:
    """A: two electric zips upward, the second higher, each with a snap."""
    layers = []
    for i, (at, low) in enumerate(((0.0, 3.0), (0.2, 4.5))):
        layers.append((_dac48(_chirp(0.17, BEAM_HZ * low, BEAM_HZ * low * 2.2), 20000.0) * 0.8, at))
        layers.append((_dac48(laser._zap(0.07, 3200.0, 500.0, 6.0, 7010 + i), 20000.0) * 0.8, at))
    fizz = laser._sparks(0.3, 50.0, 12.0, seed=7012) * 0.35
    return boss.finish(boss.mix_chip(0.62, *layers, (fizz, 0.28)), 1.5)


def laser_voice() -> np.ndarray:
    """B: the boss hisses a rising 'eee' with arcs crackling in it."""
    script = [Syl("h", "i", "ee", 0.42, (9.0, 21.0))]
    cry = talk.spoken(talk.VOICES["a"], Mood(lift=5.0, rough=0.1, growl=0.3, drive=2.6), script, seed=7020)
    arcs = _dac48(_fit(laser._zaps(0.5, 26.0, 7021), _shape(0.5, [(0, 0.3), (0.4, 1.0), (0.5, 0)])), 20000.0)
    edge = _dac48(_chirp(0.44, BEAM_HZ * 2.0, BEAM_HZ * 8.0, 0.6), 20000.0)
    return boss.finish(boss.mix_chip(0.6, cry * 0.55, (arcs * 0.8, 0.03), (edge * 0.75, 0.05)), 1.5)


def laser_triple() -> np.ndarray:
    """C: three quick, hard, identical beam stabs, the last one held."""
    layers = []
    for i, (at, sec) in enumerate(((0.0, 0.065), (0.1, 0.065), (0.2, 0.28))):
        pitch = np.full(s.n_samples(sec), BEAM_HZ * 5.0)
        tone = laser._beam_voice(pitch, edge=1.0) + 0.5 * laser._beam_voice(pitch * semitones(6) * 1.01, edge=0.8)
        tone = _fit(tone, _shape(sec, [(0, 0), (0.003, 1.0), (sec * 0.7, 0.75), (sec, 0)]))
        layers.append((_dac48(tone, 20000.0), at))
        layers.append((boss.crack(0.025, 1500.0, 6000.0, seed=7030 + i) * 0.7, at))
    return boss.finish(boss.mix_chip(0.52, *layers), 1.5)


# =============================================================================
# Warning: word bomb. ONE gulp per file; the game plays it at GULP_BEATS.
# =============================================================================

def _gulp(seed: int, depth: float) -> np.ndarray:
    """lane_boss.glk's idea made for a big throat heard over music: a deeper,
    longer swallow with a tone in it, saturated so phones carry it."""
    sec = 0.17
    centre = s.glide(900.0 * depth, 210.0 * depth, sec, curve=1.4)
    wet = boss._norm(s.swept_bandpass(s.noise(sec, seed), centre, q=5.0, blocks=20))
    tone = np.sin(2 * np.pi * np.cumsum(centre * 0.5) / SAMPLE_RATE)
    down = (wet + 0.4 * tone) * s.decay(sec, 0.055, attack=0.008)
    up_sec = 0.09
    up_hz = s.glide(240.0 * depth, 760.0 * depth, up_sec)
    up = np.sin(2 * np.pi * np.cumsum(up_hz) / SAMPLE_RATE) * s.decay(up_sec, 0.025, attack=0.006)
    return _dac48(s.drive(boss._norm(s.mix(down, (up, 0.55, 0.16))), 2.4), 11000.0)


def bomb_gulp() -> np.ndarray:
    """A: one big wet swallow, going down and closing with a bubble."""
    return boss.finish(boss.mix_chip(0.34, _gulp(7110, 1.0)), 1.3)


def bomb_voice() -> np.ndarray:
    """B: the swallow with the boss's voice caught in it."""
    script = [Syl("g", "o", "oo", 0.17, (7.0, -5.0))]
    voice = talk.spoken(talk.VOICES["a"], Mood(rough=0.1, open=0.9, drive=2.2), script, seed=7120)
    return boss.finish(boss.mix_chip(0.36, voice, (_gulp(7121, 0.85) * 0.7, 0.05)), 1.4)


def bomb_fuse() -> np.ndarray:
    """C: a shorter swallow, then a fuse spitting until the next one."""
    spit = boss._norm(s.bandpass(s.noise(0.27, 7131), 1800.0, 6000.0)) * laser._ragged(0.27, 0.012, 7132, 0.1, 1.2)
    spit = _fit(spit, _shape(0.27, [(0, 0), (0.03, 1.0), (0.2, 0.8), (0.27, 0)]))
    return boss.finish(boss.mix_chip(0.43, _gulp(7130, 1.1), (_dac48(spit, 16000.0) * 0.5, 0.14)), 1.3)


# =============================================================================
# Warning: ground slam. Low and heavy. Not a rising whoosh (boss_slam_rise
# follows at the boss), not the slam's own hit and shockwave.
# =============================================================================

def slam_crack() -> np.ndarray:
    """A: the floor splits: one deep crack, then stones shaking loose."""
    hit = boss.thud(0.3, 700.0, 0.045, seed=7210, sub_hz=120.0, sub_level=0.12, drive=2.8)
    split = boss.crunch(0.2, 7211, 16) * 0.5
    stones = boss.gravel(0.6, lambda u: 75.0 * (1 - u) + 8.0, 7212, 200.0, 1300.0)
    shake = _dac48(_fit(boss._norm(s.bandpass(s.noise(0.65, 7213), 70.0, 420.0)) * boss.tremor(0.65, 11.0, 0.7, 7214),
                        _shape(0.65, [(0, 0), (0.05, 1.0), (0.4, 0.7), (0.65, 0)])), 7000.0)
    return boss.finish(boss.mix_chip(0.72, hit, split, (stones * 0.6, 0.06), (shake * 0.55, 0.03)), 1.4)


def slam_voice() -> np.ndarray:
    """B: the boss heaves itself up: a strained, rising growl over a rumble."""
    script = [Syl("h", "er", "u", 0.2, (-4.0, 0.0), 0.8), Syl("r", "er", "a", 0.38, (1.0, 7.0))]
    growl = talk.spoken(talk.VOICES["a"], Mood(rough=0.4, growl=0.6, drive=3.2), script, seed=7220)
    low = _dac48(_fit(boss._norm(s.bandpass(s.noise(0.72, 7221), 60.0, 350.0)) * boss.tremor(0.72, 9.0, 0.6, 7222),
                      _shape(0.72, [(0, 0.2), (0.55, 1.0), (0.72, 0)])), 7000.0)
    return boss.finish(boss.mix_chip(0.75, growl, low * 0.6), 1.4)


def slam_pounds() -> np.ndarray:
    """C: two heavy footfalls, the second harder, dust after."""
    one = boss.thud(0.26, 850.0, 0.04, seed=7230, sub_hz=140.0, sub_level=0.15, drive=3.0)
    two = boss.thud(0.32, 950.0, 0.05, seed=7231, sub_hz=150.0, sub_level=0.15, drive=3.0)
    dust = boss.gravel(0.35, lambda u: 50.0 * (1 - u) + 4.0, 7232, 250.0, 1500.0)
    return boss.finish(boss.mix_chip(0.68, one * 0.72, (two, 0.22), (boss.crunch(0.14, 7233, 12) * 0.45, 0.22),
                                     (boss.crunch(0.1, 7234, 8) * 0.3, 0.0), (dust * 0.6, 0.26)), 1.8)


# =============================================================================
# Death 1: the dizzy groan. Sways with the body: back 0.3, forward 0.77,
# back 1.25, forward 1.8, and is still sounding when the strain comes in.
# =============================================================================

def groan_woozy() -> np.ndarray:
    """A: a round 'oo-wah-oo-uhh' that swings up and down, each swing lower."""
    script = [Syl("w", "oo", "a", 0.38, (3.0, 9.0)), Syl("w", "a", "oo", 0.43, (8.0, 0.0), 0.95),
              Syl("w", "oo", "o", 0.42, (0.0, 4.0), 0.85), Syl("", "o", "uh", 0.53, (4.0, -7.0), 0.75)]
    return boss.finish(boss.mix_chip(1.85, talk.spoken(talk.VOICES["b"], Mood(lift=-3.0, shake=0.5, breath=0.05),
                                                      script, seed=7310)), 1.2)


def groan_heavy() -> np.ndarray:
    """B: a deep, hoarse growl sinking, with its breath running out."""
    script = [Syl("g", "u", "o", 0.46, (7.0, 3.0)), Syl("r", "er", "o", 0.41, (2.0, 0.0), 0.85),
              Syl("h", "u", "uh", 0.54, (1.0, -6.0), 0.7)]
    voice = talk.spoken(talk.VOICES["a"], Mood(rough=0.35, breath=0.14, growl=0.35, drive=2.4), script, seed=7320)
    return boss.finish(boss.mix_chip(1.85, voice), 1.3)


def groan_gargle() -> np.ndarray:
    """C: a wet 'blub-blub-uhh', the voice drowning in bubbles."""
    script = [Syl("b", "u", "oo", 0.3, (7.0, 4.0)), Syl("b", "u", "oo", 0.3, (3.0, 1.0), 0.9),
              Syl("b", "o", "oo", 0.33, (1.0, -1.0), 0.85), Syl("b", "uh", "oo", 0.61, (0.0, -7.0), 0.75)]
    voice = talk.spoken(talk.VOICES["c"], Mood(shake=0.8, breath=0.05), script, seed=7330)
    return boss.finish(boss.mix_chip(1.85, voice), 1.2)


# =============================================================================
# Death 2: the strain. Three heaves, each higher and louder, a dip before
# each; then the charge and the squeeze drive it up to its loudest and highest,
# which the burst cuts off. No silence before the burst (coordinator, 2027-01-01).
# =============================================================================

H1, H2, H3 = (at - STRAIN_AT for at in HEAVES_AT)
SQUEEZE = SQUEEZE_AT - STRAIN_AT
STOP = STRAIN_SEC
HEAVE_LEVELS = [(0, 0.28), (H1, 0.25), (H1 + 0.14, 0.45), (H2 - 0.08, 0.28), (H2 + 0.15, 0.66), (H3 - 0.05, 0.42),
                (H3 + 0.18, 0.76), (SQUEEZE, 0.8), (STOP, 1.0)]
# The same steps as a climb, 0 to 1, then a last jump as it is squeezed.
HEAVE_CLIMB = [(0, 0.0), (H1, 0.02), (H1 + 0.14, 0.3), (H2 - 0.06, 0.24), (H2 + 0.14, 0.58), (H3 - 0.05, 0.5),
               (H3 + 0.18, 0.85), (SQUEEZE, 0.92), (STOP, 1.25)]


def _climb(low: float, high: float) -> np.ndarray:
    return low * (high / low) ** _shape(STRAIN_SEC, HEAVE_CLIMB)


def _pressure(seed: int, low: float, high: float, q: float = 1.6) -> np.ndarray:
    x = s.swept_bandpass(s.noise(STRAIN_SEC, seed), _climb(low, high), q=q, blocks=160)
    return _dac48(boss._norm(x) * _shape(STRAIN_SEC, HEAVE_LEVELS))


def _strain_voice(voice, mood: Mood, seed: int, top: float) -> np.ndarray:
    """A clenched voice following the heaves."""
    script = [Syl("m", "uh", "er", H1 + 0.1, (-2.0, 0.0), 0.8), Syl("n", "er", "er", H2 - H1 - 0.1, (top * 0.3, top * 0.35)),
              Syl("n", "er", "e", H3 - H2 - 0.1, (top * 0.6, top * 0.65)),
              Syl("n", "e", "ee", STOP - H3 - 0.02, (top * 0.85, top * 1.2))]
    unpaced = talk.replace(voice, pace=1.0)
    layer = talk.spoken(unpaced, mood, script, seed)
    # Level it first: the throat is much louder where its pitch meets a
    # resonance, which buried the first heave 20 dB under the last.
    loud = np.sqrt(np.convolve(layer ** 2, np.ones(2400) / 2400, "same")) + 0.05
    return boss._norm(_chip_env(layer / loud, HEAVE_LEVELS))


def strain_voice() -> np.ndarray:
    """A: the boss holding it in through its teeth, three pushes up."""
    voice = _strain_voice(talk.VOICES["b"], Mood(lift=-3.0, shake=0.5, growl=0.2, drive=2.4), 7410, 15.0)
    return boss.finish(boss.mix_chip(STRAIN_SEC, voice, _pressure(7411, 300.0, 1700.0) * 0.4), 1.2)


def strain_pressure() -> np.ndarray:
    """B: pressure building in something huge: air and rumble, a growl inside."""
    low = _dac48(boss._norm(s.bandpass(s.noise(STRAIN_SEC, 7422), 60.0, 380.0)) * boss.tremor(STRAIN_SEC, 12.0, 0.6, 7423)
                 * _shape(STRAIN_SEC, HEAVE_LEVELS), 7000.0)
    growl = _strain_voice(talk.VOICES["a"], Mood(rough=0.4, growl=0.6, drive=3.0), 7420, 12.0)
    return boss.finish(boss.mix_chip(STRAIN_SEC, _pressure(7421, 220.0, 2200.0, 1.2) * 0.8, low * 0.7, growl * 0.5), 1.3)


def strain_rubber() -> np.ndarray:
    """C: a balloon stretched too far: rubber squeaking, jelly wobbling."""
    sec = STRAIN_SEC
    jump = 1.0 + 0.10 * (laser._ragged(sec, 0.05, 7431, 0.0, 1.0)[:s.n_samples(sec)] - 0.5)
    pitch = _climb(190.0, 1250.0) * jump
    squeak = s.fm(pitch, 1.0, 2.6) * laser._ragged(sec, 0.018, 7432, 0.15, 0.9)[:s.n_samples(sec)]
    squeak = s.bandpass(squeak * _shape(sec, HEAVE_LEVELS), 250.0, 4500.0)
    wobble = _strain_voice(talk.VOICES["c"], Mood(shake=1.2, drive=1.6), 7430, 12.0)
    return boss.finish(boss.mix_chip(sec, _dac48(squeak, 16000.0) * 0.7, wobble * 0.5, _pressure(7433, 260.0, 1200.0) * 0.3), 1.2)


# =============================================================================
# Death 3: the burst. A hit, wet lumps, letters raining down.
# =============================================================================

BURST_SEC = 1.9


def _splats(seed: int, count: int, until: float, low: float, high: float, length=(0.05, 0.13)) -> np.ndarray:
    """Wet lumps landing: short squelches falling in pitch, thinning out."""
    rng = np.random.default_rng(seed)
    out = np.zeros(s.n_samples(until + 0.2))
    for i in range(count):
        t = 0.03 + (until - 0.03) * (i / count) ** 1.25 + rng.uniform(0.0, 0.03)
        sec = rng.uniform(*length)
        top = rng.uniform(low, high)
        x = s.swept_bandpass(s.noise(sec, int(rng.integers(1 << 30))), s.glide(top, top * 0.3, sec), q=4.0, blocks=14)
        x = boss._norm(x) * s.decay(sec, sec * 0.22, attack=0.005) * (1.0 - 0.75 * i / count) * rng.uniform(0.6, 1.0)
        at = s.n_samples(t)
        out[at:at + len(x)] += x[: len(out) - at]
    return _dac48(out, 12000.0)


def _letter_rain(seed: int, count: int, start: float, until: float, low: float, high: float) -> np.ndarray:
    """Small light blocks tumbling: soft-fronted ticks in clumps, never evenly
    spaced (an even knock reads as hammering)."""
    rng = np.random.default_rng(seed)
    out = np.zeros(s.n_samples(until + 0.1))
    for _ in range(count):
        t = start + (until - start) * rng.beta(1.3, 2.4)
        level = rng.uniform(0.35, 1.0) * (1.0 - 0.6 * (t - start) / (until - start))
        for bounce in range(int(rng.integers(1, 4))):
            sec = rng.uniform(0.012, 0.028)
            f = rng.uniform(low, high)
            x = boss._norm(s.bandpass(s.noise(sec, int(rng.integers(1 << 30))), f * 0.7, f * 1.45))
            x = x * s.decay(sec, sec * 0.22, attack=0.0015) * level * 0.6 ** bounce
            at = s.n_samples(t)
            if at + len(x) < len(out):
                out[at:at + len(x)] += x
            t += rng.uniform(0.05, 0.12) * 0.75 ** bounce
    return _dac48(out, 16000.0)


def burst_splat() -> np.ndarray:
    """A: a fat wet splat, then a shower of letters clattering down."""
    hit = boss.thud(0.4, 900.0, 0.04, seed=7510, sub_hz=130.0, sub_level=0.25, drive=2.8) * 1.5
    squelch = boss.sweep(0.3, 1900.0, 280.0, seed=7511, q=2.2, attack=0.004, half_life=0.05) * 1.0
    return boss.finish(boss.mix_chip(BURST_SEC, hit, squelch, (_splats(7512, 9, 0.7, 700.0, 1500.0) * 0.4, 0.06),
                                     (_letter_rain(7513, 46, 0.14, 1.75, 1100.0, 3200.0) * 0.8, 0.0)), 1.1)


def burst_boom() -> np.ndarray:
    """B: the biggest: a crack, a deep boom rolling on, heavy lumps, few letters."""
    snap = boss.crack(0.03, 1200.0, 6000.0, seed=7520) * 0.8
    hit = boss.slam_impact(7521) * 1.6
    bloom = boss.shock_whump(7522) * 0.7
    return boss.finish(boss.mix_chip(BURST_SEC, snap, (hit, 0.012), (bloom, 0.1), (_splats(7523, 11, 0.9, 420.0, 950.0, (0.09, 0.2)) * 0.5, 0.05),
                                     (_letter_rain(7524, 24, 0.3, 1.75, 800.0, 2200.0) * 0.6, 0.0)), 1.1)


def burst_pop() -> np.ndarray:
    """C: a sharp balloon pop, a spray of jelly, letters pattering everywhere."""
    pop = boss.crack(0.04, 700.0, 6500.0, seed=7530) * 1.3
    hit = boss.thud(0.22, 1500.0, 0.02, seed=7531, sub_hz=170.0, sub_level=0.3, drive=2.6) * 1.3
    spray = boss.shaped_noise(0.5, 700.0, 3500.0, seed=7532, attack=0.02, half_life=0.07) * 0.35
    return boss.finish(boss.mix_chip(BURST_SEC, pop, hit, (spray, 0.03), (_splats(7533, 16, 0.8, 900.0, 2100.0, (0.03, 0.08)) * 0.4, 0.05),
                                     (_letter_rain(7534, 64, 0.1, 1.8, 1500.0, 4200.0) * 0.75, 0.0)), 1.7)


# =============================================================================
# Death 4: the cap comes down.
# =============================================================================

def _felt(seed: int, cut: float, half_life: float) -> np.ndarray:
    sec = 0.25
    x = boss._norm(s.bandpass(s.noise(sec, seed), 120.0, cut)) * s.decay(sec, half_life, attack=0.007)
    return _dac48(x, 9000.0)


def _brush(seed: int, sec: float) -> np.ndarray:
    return boss.shaped_noise(sec, 1200.0, 4200.0, seed, attack=sec * 0.3, half_life=sec * 0.25)


def cap_flop() -> np.ndarray:
    """A: one soft felt flop."""
    return boss.finish(boss.mix_chip(0.3, _felt(7610, 900.0, 0.032)))


def cap_tassel() -> np.ndarray:
    """B: a flatter, firmer pat, and the tassel sliding off after it."""
    return boss.finish(boss.mix_chip(0.5, _felt(7620, 1500.0, 0.024), (_brush(7621, 0.16) * 0.3, 0.15)))


def cap_flutter() -> np.ndarray:
    """C: it flutters down through the air, then pats the floor."""
    sec = FLUTTER_SEC
    flap = boss._norm(s.bandpass(s.noise(sec, 7630), 350.0, 1700.0))
    beats = np.abs(np.sin(np.pi * np.cumsum(s.ramp(9.0, 15.0, sec)) / SAMPLE_RATE)) ** 2
    flap = _fit(flap * beats[:len(flap)], _shape(sec, [(0, 0.15), (sec - 0.05, 0.8), (sec, 0)]))
    return boss.finish(boss.mix_chip(sec + 0.3, _dac48(flap, 11000.0) * 0.4, (_felt(7631, 1000.0, 0.03), sec)))


# =============================================================================
# Death 5: the sting. Progress layer: every note is from kit.scale_hz.
# =============================================================================

STEP = 5   # driver frames per short note


def _notes(patch, rhythm, octave: int, gain_db: float = 0.0, ring: float = 0.15):
    """(start frame, scale step, frames held) -> chip layers."""
    return [(base.note(patch, scale_hz(step, octave), held, ring_sec=ring, gain_db=gain_db), at * base.FRAME)
            for at, step, held in rhythm]


def sting_brass() -> np.ndarray:
    """A: a small brass fanfare: three quick notes and one held, two horns and a bass."""
    lead = [(0, 3, 4), (STEP, 3, 4), (2 * STEP, 4, 4), (3 * STEP, 5, 30)]
    under = [(0, 1, 4), (STEP, 1, 4), (2 * STEP, 2, 4), (3 * STEP, 2, 30)]
    bass = [(0, 0, 12), (3 * STEP, 0, 30)]
    layers = (_notes(base.BRASS, lead, 1, -3.0, 0.25) + _notes(base.BRASS, under, 1, -9.0, 0.25)
              + _notes(base.BRASS, bass, -1, -7.0, 0.25))
    return base.out(base.with_echo(ym.place(ym.chip_samples(1.35), *layers), repeats=1))


def sting_bells() -> np.ndarray:
    """B: bells running up to a ringing chord."""
    run = [(3 * i, step, 3) for i, step in enumerate((0, 2, 3, 5))]
    chord = [(14 + i, step, 20) for i, step in enumerate((5, 7, 8, 10))]
    layers = _notes(base.BELL, run, 1, -3.0, 0.5) + _notes(base.BELL, chord, 1, -4.0, 0.9)
    layers += _notes(base.BRASS, [(14, 0, 26)], 0, -14.0, 0.3)
    return base.out(ym.place(ym.chip_samples(1.5), *layers))


def sting_wood() -> np.ndarray:
    """C: a cheeky wooden 'da-da-dum, dum DUM', ending on the key's note."""
    tune = [(0, 5, 3), (4, 4, 3), (8, 3, 3), (18, 4, 3), (26, 5, 8)]
    layers = _notes(base.BAR, tune, 1, 0.0, 0.35) + _notes(base.BAR, [(a, st - 5, h) for a, st, h in tune], 1, -5.0, 0.35)
    layers += _notes(base.BRASS, [(26, 0, 16), (26, 2, 16), (26, 3, 16)], 0, -12.0, 0.25)
    return base.out(ym.place(ym.chip_samples(0.95), *layers))


# =============================================================================
# Sets and demos
# =============================================================================

WARNINGS = {
    "a": (laser_zip, bomb_gulp, slam_crack),
    "b": (laser_voice, bomb_voice, slam_voice),
    "c": (laser_triple, bomb_fuse, slam_pounds),
}
DEATHS = {
    "a": (groan_woozy, strain_voice, burst_splat, cap_flop, sting_brass),
    "b": (groan_heavy, strain_pressure, burst_boom, cap_tassel, sting_bells),
    "c": (groan_gargle, strain_rubber, burst_pop, cap_flutter, sting_wood),
}
WARNING_IDS = ("boss_warn_laser", "boss_warn_bomb", "boss_warn_slam")
DEATH_IDS = ("boss_death_groan", "boss_death_strain", "boss_death_burst", "boss_death_cap", "boss_death_sting")
# Suggested level of each death sound in the scene, dB (my judgement, unheard).
DEATH_DB = (-9.0, -7.0, 0.0, -7.0, -6.0)


def starts(take: str) -> tuple:
    """When each death sound starts, seconds after the last hit."""
    return (GROAN_AT, STRAIN_AT, BURST_AT, CAP_LANDS_AT - (FLUTTER_SEC if take == "c" else 0.0), CARD_AT)


@lru_cache(maxsize=None)
def mastered(build) -> np.ndarray:
    """A cue as its file will sound."""
    import render

    return render.master(build(), "boss", 0.0)


def death_scene(take: str) -> np.ndarray:
    return s.mix(*[(mastered(build), boss._db(db), at) for build, db, at in zip(DEATHS[take], DEATH_DB, starts(take))])


MUSIC_FILE = "build/sfx/music/boss.wav"
MUSIC_FROM_SEC = 20.0
MUSIC_VOLUME = 0.4            # MusicConstants.TRACK_VOLUME
WARNINGS_AT = (1.2, 3.4, 5.6)
WARNING_DEMO_SEC = 7.4


def music(sec: float, start: float = MUSIC_FROM_SEC) -> np.ndarray:
    from scipy.io import wavfile

    rate, x = wavfile.read(MUSIC_FILE)
    at = int(start * rate)
    return x[at:at + int(sec * rate)].astype(float) / 32768.0 * MUSIC_VOLUME


def warnings_over_music(take: str) -> np.ndarray:
    zap, gulp, slam = (mastered(build) for build in WARNINGS[take])
    at = WARNINGS_AT
    return s.mix((music(WARNING_DEMO_SEC), 1.0, 0.0), (zap, 1.0, at[0]),
                 *[(gulp, 1.0, at[1] + beat) for beat in GULP_BEATS], (slam, 1.0, at[2]))


def _cue(cid: str, label: str, group: str, note: str, **extra) -> dict:
    return {"id": cid, "label": label, "group": group, "band": "boss", "note": note, **extra}


WARN = "Boss attack warnings"
DEATH = "Boss death"
SHEET = [
    _cue("demo_boss_warnings", "ALL THREE WARNINGS over the boss music", WARN,
         "In order: eye laser, word bomb (two gulps), ground slam. Can you tell which is which with your eyes shut? "
         "A: things happening: electric zips, a wet gulp, the floor cracking. "
         "B: the boss's own voice does all three. "
         "C: told apart by rhythm: three quick stabs, a gulp with a fuse, two heavy thumps.", demo=True),
    _cue("boss_warn_laser", "Warning: EYE LASER", WARN,
         "Plays the moment the EYE LASER card appears, 1.5 s before the beam. A: two electric zips going up. "
         "B: the boss hisses a rising 'eee' with sparks in it. C: three quick hard beam stabs."),
    _cue("boss_warn_bomb", "Warning: WORD BOMB (one gulp)", WARN,
         "The game plays this twice, 0.45 s apart, as the WORD BOMB card appears. A: one big wet swallow. "
         "B: the swallow with the boss's voice in it. C: a shorter swallow, then a fuse spitting."),
    _cue("boss_warn_slam", "Warning: GROUND SLAM", WARN,
         "Plays the moment the GROUND SLAM card appears, 1 s before it lands. A: the floor cracks and stones shake "
         "loose. B: the boss heaves itself up with a rising growl. C: two heavy thumps."),
    _cue("demo_boss_death", "THE WHOLE DEATH, timed to the cutscene", DEATH,
         "Dizzy groan, swelling strain, burst at 3.8 s, victory sting at 4.6 s, its cap lands at about 5.6 s. "
         "A: cartoon voice, wet splat, brass. B: heavy and hoarse, big boom, bells. "
         "C: gargling, stretched rubber, a pop, wooden tune.", demo=True),
    _cue("boss_death_groan", "Death 1: dizzy groan", DEATH,
         "As it reels, 0.15 s after the last hit. A: a woozy 'oo-wah-oo-uhh'. B: a deep hoarse growl sinking. "
         "C: wet 'blub-blub-uhh'."),
    _cue("boss_death_strain", "Death 2: strain as it swells", DEATH,
         "From 1.65 s, in three pushes, climbing right into the burst. A: holding it in through its teeth. "
         "B: huge pressure, air and rumble. C: rubber stretched too far."),
    _cue("boss_death_burst", "Death 3: the burst, letters scatter", DEATH,
         "At 3.8 s. A: a fat wet splat, a shower of letters. B: the biggest boom, heavy lumps, fewer letters. "
         "C: a balloon pop, a spray of jelly, the most letters."),
    _cue("boss_death_cap", "Death 4: its cap lands", DEATH,
         "At about 5.6 s. A: one soft flop. B: a firmer pat, then the tassel slides off. "
         "C: flutters down first, then pats."),
    _cue("boss_death_sting", "Death 5: victory sting", DEATH,
         "At 4.6 s, as the victory card appears. A: a small brass fanfare. B: bells running up to a chord. "
         "C: a cheeky wooden tune."),
]

CUES = {
    take: {
        "demo_boss_warnings": lambda take=take: warnings_over_music(take),
        "demo_boss_death": lambda take=take: death_scene(take),
        **dict(zip(WARNING_IDS, WARNINGS[take])),
        **dict(zip(DEATH_IDS, DEATHS[take])),
    }
    for take in ("a", "b", "c")
}

# The user's picks by ear, 2027-01-01. The groan came with the whole death A.
CHOSEN = {
    "boss_warn_laser": "b", "boss_warn_bomb": "b", "boss_warn_slam": "a",
    "boss_death_groan": "a", "boss_death_strain": "a", "boss_death_burst": "a",
    "boss_death_cap": "a", "boss_death_sting": "c",
}

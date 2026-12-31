"""Production lane: the Brain's EyeLaser, a beam from both eyes that chases
its player. It replaces the fireball volley. Rules: wiki/design/AudioDirection.md;
method: docs/agents/audio-sfx.md.

    python tools/sfx/render.py --lane laser
    python tools/sfx/lint.py --dir build/sfx/lanes/laser
    python tools/sfx/audition.py --dir build/sfx/lanes/laser --out build/sfx/lanes/laser/audition.html

All four cues are world layer: noise-led, no melody. The attack comes about
every other ranged turn, so the boss voice stays off the fire, loop and end
(AudioDirection rule 3); only take C's charge carries it, as a tell.

Round 1 (takes a, b, c: fire and air) was heard by the user on 2026-12-31:
"can we try something more electrical or beamy for the SFX?" Round 2 is
takes d, e, f. A beam needs tone, so the world layer's pitch-clarity limit
does not bind them (that request). Tones sit on G#, a tritone off the key.
Take a stays as the comparison; b and c are off the page.

CHOSEN (user, 2026-12-31): take f, "i think the beam+electric combi works".
Its four cues are frozen: F_PARAMS holds their settings and HEARD_SHA256
the samples the user heard; rendering anything else raises. Round 3 adds
boss_laser_burn, the impact point, in takes g, h, i (asked in the same
message). Burn takes have not been heard.
"""

from __future__ import annotations

import hashlib

import numpy as np

import synth as s
import ym
from cues import lane_boss as boss  # read-only: physical primitives, the voice
from cues import pilot_md as base   # read-only: crackles, noise, output stage
from kit import ROOT_HZ, SAMPLE_RATE, TRITONE_SEMITONES, semitones

LANE = {"id": "laser", "label": "The Brain's EyeLaser"}

# The page's columns: the chosen attack alone, then with each burn take.
TAKES = [
    {"id": "f", "label": "F alone (chosen)"},
    {"id": "g", "label": "F + burn G: hot plate"},
    {"id": "h", "label": "F + burn H: cutting torch"},
    {"id": "i", "label": "F + burn I: molten scorch"},
]

# --- Game timings (BossConfig EyeLaser, read 2026-12-31) ---------------------
CHARGE_SEC = 1.2          # attackPrepSec.EyeLaser
LOCK_BEFORE_SEC = 0.35    # deliveryParams.lockSec
LOCK_AT_SEC = CHARGE_SEC - LOCK_BEFORE_SEC
BURN_SEC = 3.0            # deliveryParams.durationSec
DIE_SEC = 0.2             # the beam's own die-out

# --- How the demos join the files (the wiring needs the same) ----------------
LOOP_OUT_SEC = 0.12       # loop fades out as the end cue starts
EARLY_CUT_SEC = 1.0       # demo: a beam cut off this far into the burn

LOOP_SEC = 3.0
SEAM_SEC = 0.4
PREROLL_SEC = 0.1
RAW_SEC = PREROLL_SEC + LOOP_SEC + SEAM_SEC
LOOP_DRIVE = 1.6


def _norm(x: np.ndarray) -> np.ndarray:
    return x / max(1e-9, float(np.max(np.abs(x))))


def _band(sec: float, low: float, high: float, seed: int, order: int = 2) -> np.ndarray:
    return _norm(s.bandpass(s.noise(sec, seed), low, high, order=order))


def _ragged(sec: float, step_sec: float, seed: int, floor: float, power: float) -> np.ndarray:
    """A 48 kHz gain curve that jumps to a new random level every step, steps
    of uneven length: spitting and searing, never a pulse."""
    rng = np.random.default_rng(seed)
    n = s.n_samples(sec)
    out = np.empty(n)
    at = 0
    while at < n:
        length = max(1, int(step_sec * rng.uniform(0.4, 1.8) * SAMPLE_RATE))
        out[at:at + length] = floor + (1.0 - floor) * rng.random() ** power
        at += length
    return s.lowpass(out, 250.0, order=1)


def _curve(sec: float, points) -> np.ndarray:
    """Piecewise-linear level from (time, level) pairs."""
    t = s.times(sec)
    times, levels = zip(*points)
    return np.interp(t, times, levels)


def _fit48(x: np.ndarray, sec: float) -> np.ndarray:
    n = s.n_samples(sec)
    return np.concatenate([x, np.zeros(max(0, n - len(x)))])[:n]


def _sparks(sec: float, start_per_sec: float, end_per_sec: float, seed: int) -> np.ndarray:
    """Electric snaps that come faster and harder toward the end."""
    rng = np.random.default_rng(seed)
    x = np.zeros(s.n_samples(sec))
    t = 0.03
    while t < sec - 0.02:
        k = t / sec
        length = rng.uniform(0.003, 0.009)
        snap = _band(length, 900.0, 6000.0, int(rng.integers(1 << 30))) * s.decay(length, length * 0.25, attack=0.0002)
        at = s.n_samples(t) - 1
        end = min(len(x), at + len(snap))
        x[at:end] += snap[: end - at] * (0.35 + 0.65 * k) * rng.uniform(0.5, 1.0)
        t += rng.exponential(1.0 / (start_per_sec + (end_per_sec - start_per_sec) * k ** 2))
    return ym.dac_sample(_norm(x), SAMPLE_RATE, 14000.0)


def _charge(*layers) -> np.ndarray:
    """Chip layers -> a charge of exactly CHARGE_SEC, so it ends at ignition."""
    x = boss.mix_chip(CHARGE_SEC + 0.05, *layers)
    return _norm(_fit48(x, CHARGE_SEC))


# =============================================================================
# Charge: 0-0.85 s gathers, 0.85 s the aim locks, 1.2 s it fires
# =============================================================================

def charge_jet() -> np.ndarray:
    """A: air drawn in and climbing; at the lock a hard crack, then a loud,
    fluttering hiss that races up to the shot."""
    draw = boss.sweep(LOCK_AT_SEC, 220.0, 1500.0, seed=801, q=1.1, attack=0.02, half_life=30.0)
    draw = draw * np.linspace(0.12, 0.6, len(draw))
    low = boss.rumble(LOCK_AT_SEC, 300.0, 0.6, 20.0, seed=802, wobble=0.3) * 0.3
    snap = boss.crack(0.045, 1200.0, 6500.0, seed=803) * 1.1
    knock = boss.thud(0.1, 900.0, 0.02, seed=804, sub_hz=130.0, sub_level=0.2) * 0.8
    sec = LOCK_BEFORE_SEC
    hiss = _band(sec, 1400.0, 5200.0, 805) * _ragged(sec, 0.022, 806, 0.35, 1.0)
    hiss = ym.dac_sample(_norm(hiss * _curve(sec, [(0, 0.5), (0.27, 1.0), (0.31, 0.95), (sec, 0.25)])),
                         SAMPLE_RATE, 16000.0) * 0.85
    climb = boss.sweep(sec, 900.0, 3800.0, seed=807, q=1.6, attack=0.01, half_life=20.0) * 0.6
    return _charge((draw, 0.0), (low, 0.0), (snap, LOCK_AT_SEC), (knock, LOCK_AT_SEC),
                   (hiss, LOCK_AT_SEC + 0.02), (climb, LOCK_AT_SEC))


def charge_arc() -> np.ndarray:
    """B: electric snaps gathering faster; at the lock two loud clacks, then
    the snaps fuse into a solid sizzle."""
    sparks = _sparks(LOCK_AT_SEC, 8.0, 38.0, seed=811) * 0.55
    ground = boss.rumble(LOCK_AT_SEC, 420.0, 0.75, 20.0, seed=812, wobble=0.4) * 0.3
    clack1 = boss.crack(0.04, 1500.0, 6000.0, seed=813) * 1.15
    clack2 = boss.crack(0.04, 1800.0, 7000.0, seed=814) * 1.15
    sec = LOCK_BEFORE_SEC
    sizzle = _band(sec, 700.0, 4200.0, 815) * _ragged(sec, 0.009, 816, 0.25, 0.8)
    sizzle = ym.dac_sample(_norm(sizzle * _curve(sec, [(0, 0.12), (0.12, 0.45), (0.29, 1.0), (sec, 0.3)])),
                           SAMPLE_RATE, 14000.0) * 0.95
    return _charge((sparks, 0.0), (ground, 0.0), (clack1, LOCK_AT_SEC), (clack2, LOCK_AT_SEC + 0.085),
                   (sizzle, LOCK_AT_SEC + 0.01))


def charge_tell() -> np.ndarray:
    """C: a low in-rush with the boss voice growling up inside it; at the lock
    a heavy thump, everything drops away, then a fast intake into the shot."""
    air = boss.swell_in(LOCK_AT_SEC, 900.0, seed=821, power=1.4) * 0.65
    frames_on = int(LOCK_AT_SEC * ym.FRAME_HZ) - 2
    growl = boss.boss_voice(frames_on, 0.0, 4.0, gain_db=-15.0, open_from=16.0, open_to=2.0,
                            ring_sec=0.04, octave=0)
    growl = growl * np.linspace(0.25, 1.0, len(growl))
    thump = boss.thud(0.14, 700.0, 0.025, seed=822, sub_hz=100.0, sub_level=0.06, drive=2.4) * 1.2
    snap = boss.crack(0.025, 1500.0, 5500.0, seed=823) * 0.8
    sec = LOCK_BEFORE_SEC - 0.1
    suck = _band(sec, 500.0, 3600.0, 824) * s.swell(sec, 2.6)
    suck = suck * _curve(sec, [(0, 1.0), (sec - 0.035, 1.0), (sec, 0.3)])
    suck = ym.dac_sample(_norm(suck), SAMPLE_RATE, 14000.0) * 0.9
    return _charge((air, 0.0), (growl, 0.0), (thump, LOCK_AT_SEC), (snap, LOCK_AT_SEC), (suck, LOCK_AT_SEC + 0.1))


# =============================================================================
# Fire: the ignition
# =============================================================================

def _ignite(*layers) -> np.ndarray:
    return boss.finish(boss.mix_chip(0.55, *layers), 1.05)


def fire_jet() -> np.ndarray:
    """A: a bright crack and a deep hit together, then a short blast of flame."""
    snap = boss.crack(0.03, 900.0, 6000.0, seed=831) * 0.9
    hit = boss.thud(0.35, 700.0, 0.03, seed=832, sub_hz=110.0, sub_level=0.08, drive=2.6) * 1.2
    blast = boss.sweep(0.45, 1800.0, 900.0, seed=833, q=0.9, attack=0.05, half_life=0.1) * 0.3
    return _ignite(snap, hit, (blast, 0.04))


def fire_arc() -> np.ndarray:
    """B: an electric whip-crack: two snaps a few hundredths apart, a tight
    hit, and a spit of sparks."""
    snap = boss.crack(0.02, 2000.0, 7000.0, seed=841)
    snap2 = boss.crack(0.05, 700.0, 4500.0, seed=842) * 1.1
    hit = boss.thud(0.22, 1300.0, 0.022, seed=843, sub_hz=140.0, sub_level=0.25, drive=2.4)
    spit = _sparks(0.3, 60.0, 8.0, seed=844) * 0.22
    return _ignite(snap, (snap2, 0.018), (hit, 0.018), (spit, 0.09))


def fire_cannon() -> np.ndarray:
    """C: a small spark, then a big round boom."""
    spark = boss.crack(0.02, 2200.0, 6500.0, seed=851) * 0.55
    hit = boss.thud(0.4, 600.0, 0.032, seed=852, rate=9000.0, sub_hz=90.0, sub_level=0.05, drive=2.8) * 1.3
    roll = boss.rumble(0.45, 700.0, 0.08, 0.08, seed=853, wobble=0.3) * 0.12
    return _ignite(spark, (hit, 0.035), (roll, 0.07))


# =============================================================================
# Loop: the burn. No tone, no pulse: uneven noise.
# =============================================================================

def _seamless(*layers) -> np.ndarray:
    """Chip-rate layers -> a LOOP_SEC loop, saturated first, then its tail
    cross-faded (equal power) into its head."""
    mix = ym.place(ym.chip_samples(RAW_SEC + 0.05), *layers)
    raw = base.hot(base.out(mix)[s.n_samples(PREROLL_SEC):], LOOP_DRIVE)
    body, seam = s.n_samples(LOOP_SEC), s.n_samples(SEAM_SEC)
    loop = raw[:body].copy()
    fade = np.linspace(0.0, np.pi / 2.0, seam)
    loop[:seam] = raw[:seam] * np.sin(fade) + raw[body:body + seam] * np.cos(fade)
    return loop


def _dac48(x: np.ndarray, rate: float) -> np.ndarray:
    return ym.dac_sample(_norm(x), SAMPLE_RATE, rate)


def loop_jet() -> np.ndarray:
    """A: a roaring jet with a searing hiss riding on it and irregular pops."""
    roar = _band(RAW_SEC, 160.0, 1300.0, 861) * (0.7 + 0.3 * base.breath(RAW_SEC, 3.0, 862))
    sear = _band(RAW_SEC, 1700.0, 4200.0, 863) * _ragged(RAW_SEC, 0.035, 864, 0.3, 1.5)
    pops = base.crackles(RAW_SEC, 16.0, seed=865, big_every=1.1) * 0.45
    ground = base.noise_burst([7] * (int(RAW_SEC * ym.FRAME_HZ) + 1), divider=base.RUMBLE_DIVIDER, seed=866) * 0.22
    return _seamless(_dac48(roar, 11000.0) * 0.75, _dac48(sear, 16000.0) * 0.36, pops, ground)


def loop_arc() -> np.ndarray:
    """B: a spitting, tearing sizzle that jumps about, over a low roar."""
    tear = _band(RAW_SEC, 450.0, 3200.0, 871) * _ragged(RAW_SEC, 0.016, 872, 0.12, 1.8)
    hot_ = _band(RAW_SEC, 2400.0, 5000.0, 873) * _ragged(RAW_SEC, 0.06, 874, 0.0, 3.0)
    low = _band(RAW_SEC, 90.0, 500.0, 875) * (0.7 + 0.3 * base.breath(RAW_SEC, 2.0, 876))
    pops = base.crackles(RAW_SEC, 30.0, seed=877, big_every=0.8) * 0.4
    return _seamless(_dac48(tear, 14000.0) * 0.8, _dac48(hot_, 16000.0) * 0.25, _dac48(low, 8000.0) * 0.5, pops)


def loop_cannon() -> np.ndarray:
    """C: a deep, heavy rush with a slow wandering whoosh, little hiss."""
    deep = _band(RAW_SEC, 90.0, 800.0, 881) * (0.75 + 0.25 * base.breath(RAW_SEC, 4.0, 882))
    centre = 600.0 + 1300.0 * base.breath(RAW_SEC, 2.2, 883)
    wander = _norm(s.swept_bandpass(s.noise(RAW_SEC, 884), centre, q=1.4, blocks=int(RAW_SEC * 60)))
    sear = _band(RAW_SEC, 1500.0, 3200.0, 885) * _ragged(RAW_SEC, 0.028, 886, 0.2, 2.0)
    pops = base.crackles(RAW_SEC, 8.0, seed=887, big_every=1.4) * 0.3
    return _seamless(_dac48(deep, 9000.0) * 0.8, _dac48(wander, 12000.0) * 0.4, _dac48(sear, 14000.0) * 0.18, pops)


# =============================================================================
# End: the power-down. Starts at once, so it also covers an early cut.
# =============================================================================

def _die(*layers) -> np.ndarray:
    return _norm(boss.mix_chip(0.5, *layers))


def end_jet() -> np.ndarray:
    """A: the jet chokes off: a falling rush and the last few crackles."""
    rush = boss.sweep(0.4, 1700.0, 350.0, seed=891, q=1.0, attack=0.004, half_life=0.08)
    pops = base.crackles(0.35, 22.0, seed=892) * 0.3
    return _die(rush, (pops, 0.08))


def end_arc() -> np.ndarray:
    """B: the arc sputters out: a few spits with widening gaps."""
    spits = []
    for i, (t, level) in enumerate(zip((0.0, 0.06, 0.14, 0.26), (1.0, 0.7, 0.45, 0.3))):
        spits.append((boss.crack(0.05, 700.0, 4500.0, seed=901 + i) * level, t))
    tail = boss.sweep(0.25, 1400.0, 600.0, seed=906, q=1.0, attack=0.004, half_life=0.05) * 0.6
    return _die(tail, *spits)


def end_cannon() -> np.ndarray:
    """C: the beam collapses: a soft low whoomp and a snuffed hiss."""
    whoomp = boss.rumble(0.35, 600.0, 0.02, 0.07, seed=911, wobble=0.2) * 0.8
    hiss = base.falling_noise(14, 5000.0, 1500.0, seed=912) * 0.3
    return _die(whoomp, (hiss, 0.02))


# =============================================================================
# Round 2: electric and beam. Tones are FM sines on G#; arcs are random.
# =============================================================================

BUZZ_HZ = ROOT_HZ * semitones(TRITONE_SEMITONES - 24)   # G#2, the mains-like buzz
BEAM_HZ = BUZZ_HZ * 2.0                                 # G#3, the beam
CLASH_HZ = BEAM_HZ * semitones(TRITONE_SEMITONES)       # hostile partner
TONE_PLAY_RATE = 22050.0


# Take f as the user heard it (2026-12-31). Do not edit: a changed render
# raises in _frozen.
F_PARAMS = {
    "charge_seed": 981, "charge_arc_level": 0.6, "charge_whine_level": 0.75,
    "fire_seed": 1011, "fire_arc_level": 0.65, "fire_pew_level": 0.9,
    "loop_seed": 951, "loop_zaps_per_sec": 7.0, "loop_beam_level": 0.7,
    "loop_arc_level": 0.5, "loop_drive": 1.4,
    "end_seed": 1032, "end_arc_level": 0.5, "end_tone_level": 0.85,
}
# sha256 of the int16 samples of the files the user heard.
HEARD_SHA256 = {
    "boss_laser_charge": "045d65a1221e748299655e710f221d6017562795a4216e2df593fa058d2c8d9d",
    "boss_laser_fire": "f6a691555d960ca3e15d58d2f81a1863b8669ca12df562ca92b0c3168e0c2bb4",
    "boss_laser_loop": "1f499e8da14f63fed4d61745f4e22dde796220231fbdb8151fcdee8c91004591",
    "boss_laser_end": "5abdeda1a37ee91dd56fd579495ffb92f1980b4e3140221625d610b088ca8010",
}


def _dac(x: np.ndarray, rate: float = TONE_PLAY_RATE) -> np.ndarray:
    return ym.dac_sample(_norm(x), SAMPLE_RATE, rate)


def _zap(sec: float, start_hz: float, end_hz: float, index: float, seed: int) -> np.ndarray:
    """One arc: a fast falling FM snap with a jagged, torn level."""
    pitch = s.glide(start_hz, end_hz, sec)
    tone = s.fm(pitch, 1.414, index * s.decay(sec, sec * 0.6, attack=0.0002))
    torn = _ragged(sec, 0.003, seed, 0.1, 1.0)
    return tone * torn[:len(tone)] * s.decay(sec, sec * 0.35, attack=0.0004)


def _events(sec: float, per_sec: float, seed: int, make) -> np.ndarray:
    """Events at random moments, wrapping round the end, so a loop built from
    them has no seam."""
    rng = np.random.default_rng(seed)
    n = s.n_samples(sec)
    x = np.zeros(n)
    t = 0.0
    while t < sec:
        e = make(rng)
        x[(int(t * SAMPLE_RATE) + np.arange(len(e))) % n] += e
        t += rng.uniform(0.25, 1.75) / per_sec
    return x


def _zaps(sec: float, per_sec: float, seed: int) -> np.ndarray:
    def make(rng):
        length = rng.uniform(0.015, 0.06)
        return _zap(length, rng.uniform(1200.0, 2800.0), rng.uniform(250.0, 800.0),
                    rng.uniform(3.0, 7.0), int(rng.integers(1 << 30))) * rng.uniform(0.35, 1.0)
    return _events(sec, per_sec, seed, make)


def _ticks(sec: float, per_sec: float, seed: int) -> np.ndarray:
    def make(rng):
        length = rng.uniform(0.0015, 0.004)
        click = _band(length, 1200.0, 5000.0, int(rng.integers(1 << 30)))
        return click * s.decay(length, length * 0.3, attack=0.0001) * rng.lognormal(-1.0, 0.6)
    return _events(sec, per_sec, seed, make)


def _buzz(pitch: np.ndarray, seed: int) -> np.ndarray:
    """A charged, ragged buzz: harmonically rich FM whose pitch jitters and
    whose level jumps about, so it never settles into an engine."""
    sec = len(pitch) / SAMPLE_RATE
    jitter = 1.0 + 0.05 * (_ragged(sec, 0.03, seed, 0.0, 1.0)[:len(pitch)] - 0.5)
    tone = s.fm(pitch * jitter, 1.0, 4.5) + 0.6 * s.fm(pitch * jitter * 2.02, 3.0, 2.5)
    tone = tone * _ragged(sec, 0.025, seed + 1, 0.25, 1.0)[:len(pitch)]
    return s.highpass(tone, 180.0)


def _beam_voice(pitch: np.ndarray, edge: float = 1.0) -> np.ndarray:
    """The focused beam tone for one-shots: two detuned FM voices and the
    tritone partner."""
    return (s.fm(pitch, 1.0, 2.2 * edge) + 0.8 * s.fm(pitch * 1.011, 2.0, 1.4 * edge)
            + 0.25 * s.fm(pitch * semitones(TRITONE_SEMITONES), 1.0, 1.0))


# --- Loops: built circular (whole cycles in LOOP_SEC), so there is no seam ---

def _cycles(hz: float, wander) -> np.ndarray:
    """Phase in cycles: a whole number per loop, plus slow drift given as
    (times per loop, depth in cycles, offset)."""
    u = np.arange(s.n_samples(LOOP_SEC)) / s.n_samples(LOOP_SEC)
    phase = round(hz * LOOP_SEC) * u
    for k, depth, offset in wander:
        phase = phase + depth * np.sin(2 * np.pi * (k * u + offset))
    return phase


def _slow(k1: int, k2: int, offset: float) -> np.ndarray:
    """A 0..1 wander that repeats exactly once per loop."""
    u = np.arange(s.n_samples(LOOP_SEC)) / s.n_samples(LOOP_SEC)
    return 0.5 + 0.3 * np.sin(2 * np.pi * (k1 * u + offset)) + 0.2 * np.sin(2 * np.pi * (k2 * u + 2 * offset))


def _fm_cycles(phase: np.ndarray, ratio: int, index) -> np.ndarray:
    return np.sin(2 * np.pi * phase + index * np.sin(2 * np.pi * phase * ratio))


def _circ_band(x: np.ndarray, low: float, high: float) -> np.ndarray:
    """Band-pass that wraps round the loop."""
    f = np.fft.rfftfreq(len(x), 1.0 / SAMPLE_RATE)
    gain = 1.0 / np.sqrt(1.0 + (low / np.maximum(f, 1.0)) ** 4) / np.sqrt(1.0 + (f / high) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * gain, len(x))


def _circ_out(x: np.ndarray, drive: float) -> np.ndarray:
    """Saturate, play through the DAC and console filter; the second of two
    passes is kept, so the filter is already settled at the wrap."""
    chip = _dac(s.drive(_norm(x), drive))
    y = base.out(np.tile(chip, 2))
    n = s.n_samples(LOOP_SEC)
    return y[len(y) - n:]


def _electric_bed() -> np.ndarray:
    drift = [(2, 0.5, 0.1), (5, 0.2, 0.6), (11, 0.12, 0.3)]
    buzz = (_fm_cycles(_cycles(BUZZ_HZ, drift), 1, 4.5)
            + 0.6 * _fm_cycles(_cycles(BUZZ_HZ * 2.02, drift), 3, 2.5))
    level = _ragged(LOOP_SEC, 0.025, 921, 0.25, 1.0)
    return _norm(_circ_band(buzz * level, 220.0, 3200.0))


def _arcs(zaps_per_sec: float, seed: int) -> np.ndarray:
    return (_norm(_zaps(LOOP_SEC, zaps_per_sec, seed)) + 0.45 * _norm(_ticks(LOOP_SEC, 55.0, seed + 1)))


def _beam_bed() -> np.ndarray:
    """Three voices drifting at different rates, so they beat unevenly, with
    brightness that wanders (the phasing) and a thin bright edge."""
    low = _fm_cycles(_cycles(BEAM_HZ, [(2, 0.22, 0.0), (7, 0.05, 0.4)]), 1, 1.5 + 1.6 * _slow(1, 3, 0.1))
    twin = _fm_cycles(_cycles(BEAM_HZ * 1.009, [(3, 0.3, 0.5), (5, 0.08, 0.2)]), 2, 0.8 + 1.4 * _slow(2, 5, 0.7))
    top = _fm_cycles(_cycles(BEAM_HZ * 4.0, [(3, 0.9, 0.2), (8, 0.3, 0.9)]), 1, 1.0 + 1.0 * _slow(3, 7, 0.4))
    clash = _fm_cycles(_cycles(CLASH_HZ, [(4, 0.3, 0.3)]), 1, 0.9)
    hiss = _norm(_circ_band(s.noise(LOOP_SEC, 931), 1800.0, 3400.0)) * (0.5 + 0.5 * _ragged(LOOP_SEC, 0.04, 932, 0.0, 1.0))
    edge = _circ_band(_fm_cycles(_cycles(BEAM_HZ * 2.0, [(3, 0.4, 0.7), (9, 0.12, 0.1)]), 1, 3.5 + 2.0 * _slow(2, 7, 0.3)),
                      900.0, 3500.0)
    return _norm(low + 0.7 * twin + 0.65 * top * _slow(5, 9, 0.2) + 0.2 * clash + 0.75 * edge + 0.35 * hiss)


def loop_electric() -> np.ndarray:
    return _circ_out(0.4 * _electric_bed() + 0.7 * _arcs(13.0, 941), 1.5)


def loop_beam() -> np.ndarray:
    return _circ_out(_beam_bed(), 1.3)


def loop_both() -> np.ndarray:
    p = F_PARAMS
    return _circ_out(p["loop_beam_level"] * _beam_bed()
                     + p["loop_arc_level"] * _arcs(p["loop_zaps_per_sec"], p["loop_seed"]), p["loop_drive"])


# --- Charge ------------------------------------------------------------------

def _whine() -> np.ndarray:
    """A power-up whine: climbs two octaves, jumps at the lock into a
    brighter, warbling, steeper climb."""
    a, b = LOCK_AT_SEC, LOCK_BEFORE_SEC
    first = _beam_voice(s.glide(BUZZ_HZ, BEAM_HZ * 2.0, a, curve=0.75), edge=0.7) * _curve(a, [(0, 0.08), (a, 0.55)])
    pitch = s.glide(BEAM_HZ * 4.0, BEAM_HZ * 8.0, b, curve=0.8)
    warble = 1.0 + 0.06 * np.sign(np.sin(2 * np.pi * np.cumsum(s.ramp(16.0, 34.0, b)) / SAMPLE_RATE))
    second = _beam_voice(pitch * warble[:len(pitch)], edge=0.6)
    second = second * _curve(b, [(0, 1.0), (b - 0.05, 0.95), (b, 0.25)])[:len(second)]
    return np.concatenate([first, second])


def _arc_charge(seed: int) -> list:
    a, b = LOCK_AT_SEC, LOCK_BEFORE_SEC
    low = _buzz(s.glide(BUZZ_HZ * 0.75, BUZZ_HZ * 1.5, a), seed) * _curve(a, [(0, 0.05), (a, 0.45)])
    high = _buzz(s.glide(BUZZ_HZ * 3.0, BUZZ_HZ * 5.0, b), seed + 2)
    high = high * _curve(b, [(0, 0.6), (b - 0.05, 1.0), (b, 0.3)])[:len(high)]
    clap = _zap(0.07, 3200.0, 300.0, 7.0, seed + 4)
    return [(_dac(low) * 0.6, 0.0), (_sparks(a, 6.0, 40.0, seed=seed + 5) * 0.4, 0.0),
            (_dac(clap) * 0.9, a), (_dac(clap) * 0.8, a + 0.08), (_dac(high) * 1.0, a)]


def charge_electric() -> np.ndarray:
    return _charge(*_arc_charge(961))


def charge_beam() -> np.ndarray:
    click = boss.crack(0.02, 1500.0, 5500.0, seed=971) * 0.6
    return _charge((_dac(_whine()), 0.0), (click, LOCK_AT_SEC))


def charge_both() -> np.ndarray:
    p = F_PARAMS
    arcs = [(x * p["charge_arc_level"], at) for x, at in _arc_charge(p["charge_seed"])]
    return _charge((_dac(_whine()) * p["charge_whine_level"], 0.0), *arcs)


# --- Fire --------------------------------------------------------------------

def _pew() -> np.ndarray:
    """A hard downward zap that lands on the beam's note."""
    sec, fall = 0.42, 0.16
    pitch = np.concatenate([s.glide(BEAM_HZ * 14.0, BEAM_HZ, fall, curve=1.8),
                            np.full(s.n_samples(sec - fall), BEAM_HZ)])
    env = _curve(sec, [(0, 0.0), (0.003, 1.0), (0.05, 0.75), (0.13, 0.2), (sec, 0.0)])
    n = min(len(pitch), len(env))
    return _beam_voice(pitch[:n], edge=1.1) * env[:n]


def _discharge(seed: int) -> list:
    clap = _zap(0.09, 3000.0, 200.0, 7.0, seed)
    burst = _buzz(np.full(s.n_samples(0.35), BUZZ_HZ * 2.0), seed + 1)
    burst = burst * s.decay(0.35, 0.06, attack=0.002)[:len(burst)]
    spit = _zaps(0.3, 28.0, seed + 2) * s.decay(0.3, 0.09, attack=0.001)
    return [(boss.crack(0.025, 800.0, 4000.0, seed=seed + 3), 0.0), (_dac(clap) * 1.2, 0.0),
            (_dac(burst) * 0.6, 0.01), (_dac(spit) * 0.45, 0.07)]


def fire_electric() -> np.ndarray:
    return _ignite(*_discharge(991))


def fire_beam() -> np.ndarray:
    snap = boss.crack(0.02, 1200.0, 5000.0, seed=1001) * 1.2
    hit = boss.thud(0.12, 900.0, 0.018, seed=1002, drive=2.4) * 0.7
    return _ignite(snap, hit, (_dac(_pew()), 0.0))


def fire_both() -> np.ndarray:
    p = F_PARAMS
    arcs = [(x * p["fire_arc_level"], at) for x, at in _discharge(p["fire_seed"])]
    return _ignite(*arcs, (_dac(_pew()) * p["fire_pew_level"], 0.0))


# --- End ---------------------------------------------------------------------

def _power_down() -> np.ndarray:
    sec = 0.36
    tone = _beam_voice(s.glide(BEAM_HZ, BEAM_HZ * 0.3, sec, curve=0.8), edge=0.8)
    return tone * _curve(sec, [(0, 1.0), (0.12, 0.6), (sec, 0.0)])[:len(tone)]


def _sputter(seed: int) -> list:
    out = []
    for i, (at, level) in enumerate(zip((0.0, 0.05, 0.13, 0.26), (1.0, 0.75, 0.5, 0.3))):
        out.append((_dac(_zap(0.045, 2400.0 - 400.0 * i, 300.0, 6.0, seed + i)) * level, at))
    return out


def end_electric() -> np.ndarray:
    hum = _buzz(s.glide(BUZZ_HZ, BUZZ_HZ * 0.6, 0.25), seed=1021) * s.decay(0.25, 0.05, attack=0.002)
    return _die((_dac(hum) * 0.6, 0.0), *_sputter(1022))


def end_beam() -> np.ndarray:
    return _die((_dac(_power_down()), 0.0))


def end_both() -> np.ndarray:
    p = F_PARAMS
    arcs = [(x * p["end_arc_level"], at) for x, at in _sputter(p["end_seed"])]
    return _die((_dac(_power_down()) * p["end_tone_level"], 0.0), *arcs)


# =============================================================================
# Impact burn: where the beam lands. Noise only, mostly above F's tone, no
# zaps (the beam already has them) and no roar (that is a burning character).
# =============================================================================

def _circ_ragged(step_sec: float, seed: int, floor: float, power: float) -> np.ndarray:
    """_ragged that wraps round the loop."""
    rng = np.random.default_rng(seed)
    n = s.n_samples(LOOP_SEC)
    out = np.empty(n)
    at = 0
    while at < n:
        length = max(1, int(step_sec * rng.uniform(0.4, 1.8) * SAMPLE_RATE))
        out[at:at + length] = floor + (1.0 - floor) * rng.random() ** power
        at += length
    f = np.fft.rfftfreq(n, 1.0 / SAMPLE_RATE)
    return np.fft.irfft(np.fft.rfft(out) / np.sqrt(1.0 + (f / 250.0) ** 2), n)


def _bits(per_sec: float, seed: int, short: float, long: float, low: float, high: float) -> np.ndarray:
    """Spitting bits: noise pops of random length, level and moment."""
    def make(rng):
        length = rng.uniform(short, long)
        pop = _band(length, low, high, int(rng.integers(1 << 30)))
        return pop * s.decay(length, length * 0.25, attack=0.0003) * min(2.5, rng.lognormal(-0.7, 0.6))
    return _events(LOOP_SEC, per_sec, seed, make)


def _bed(low: float, high: float, seed: int) -> np.ndarray:
    return _norm(_circ_band(s.noise(LOOP_SEC, seed), low, high))


def burn_plate() -> np.ndarray:
    """G: fat on a hot plate: a fine, dense, restless sizzle with small spits."""
    sizzle = _bed(1400.0, 3600.0, 1101) * _circ_ragged(0.007, 1102, 0.2, 1.5) * (0.6 + 0.4 * _slow(2, 5, 0.3))
    spits = _norm(_bits(18.0, 1103, 0.004, 0.016, 900.0, 3500.0))
    return _circ_out(_norm(sizzle) * 0.75 + spits * 0.6, 1.2)


def burn_torch() -> np.ndarray:
    """H: a cutting torch: a steady gas hiss, and metal spattering in
    irregular bursts."""
    jet = _bed(1100.0, 3200.0, 1111) * (0.75 + 0.25 * _circ_ragged(0.05, 1112, 0.0, 1.0))

    def burst(rng):
        length = rng.uniform(0.06, 0.22)
        out = np.zeros(s.n_samples(length))
        for _ in range(int(length * 260)):
            grain = _band(0.003, 800.0, 3800.0, int(rng.integers(1 << 30))) * s.decay(0.003, 0.0008, attack=0.0001)
            at = int(rng.integers(0, len(out) - len(grain)))
            out[at:at + len(grain)] += grain * rng.lognormal(-1.0, 0.6)
        return out * np.sin(np.linspace(0.0, np.pi, len(out))) ** 0.5

    spatter = _norm(_events(LOOP_SEC, 5.0, 1113, burst))
    return _circ_out(jet * 0.4 + spatter * 0.9, 1.2)


def burn_molten() -> np.ndarray:
    """I: molten scorch: thick bubbles popping over a low gritty sizzle."""
    bubbles = _norm(_bits(16.0, 1121, 0.025, 0.07, 300.0, 1300.0))
    grit = _bed(1100.0, 2800.0, 1122) * _circ_ragged(0.022, 1123, 0.1, 2.0)
    spits = _norm(_bits(7.0, 1124, 0.005, 0.02, 900.0, 3000.0))
    return _circ_out(bubbles * 0.8 + _norm(grit) * 0.5 + spits * 0.35, 1.2)


# =============================================================================
# Demos: the files as the game plays them
# =============================================================================

CHARGE = {"a": charge_jet, "b": charge_arc, "c": charge_tell,
          "d": charge_electric, "e": charge_beam, "f": charge_both}
FIRE = {"a": fire_jet, "b": fire_arc, "c": fire_cannon,
        "d": fire_electric, "e": fire_beam, "f": fire_both}
LOOP = {"a": loop_jet, "b": loop_arc, "c": loop_cannon,
        "d": loop_electric, "e": loop_beam, "f": loop_both}
END = {"a": end_jet, "b": end_arc, "c": end_cannon,
       "d": end_electric, "e": end_beam, "f": end_both}
BURN = {"g": burn_plate, "h": burn_torch, "i": burn_molten}

BANDS = {"boss_laser_charge": "gameplay", "boss_laser_fire": "boss",
         "boss_laser_loop": "loop", "boss_laser_end": "gameplay", "boss_laser_burn": "gameplay"}

LOOP_IN_SEC = 0.3         # F's hum fades in under the ignition
LOOP_GAIN_DB = -3.5       # VfxConfig gainDb for F's hum, as the user heard it
BURN_IN_SEC = 0.15
# gainDb for each burn with the impact right beside the player. It puts the
# burn's average level about 2 dB under F's hum (my judgement, unheard).
BURN_GAIN_DB = {"g": -2.0, "h": -0.5, "i": -1.0}
BURN_MID_DB = -4.0        # demo: impact at a middling distance
BURN_FAR_DB = -18.0       # demo: the sweep starts here, under BURN_GAIN_DB


def _render(build, cue: str) -> np.ndarray:
    import render

    return render.master(build(), BANDS[cue], 0.0, loop=cue in ("boss_laser_loop", "boss_laser_burn"))


def _frozen(cue: str, build):
    """A chosen cue's builder, refusing to render anything the user did not hear."""
    def checked() -> np.ndarray:
        raw = build()
        import render

        samples = render.master(raw, BANDS[cue], 0.0, loop=cue == "boss_laser_loop")
        digest = hashlib.sha256(np.round(samples * render.INT16_MAX).astype(np.int16).tobytes()).hexdigest()
        if digest != HEARD_SHA256[cue]:
            raise ValueError(f"{cue}: the frozen take f render changed")
        return raw
    return checked


FROZEN = {
    "boss_laser_charge": _frozen("boss_laser_charge", charge_both),
    "boss_laser_fire": _frozen("boss_laser_fire", fire_both),
    "boss_laser_loop": _frozen("boss_laser_loop", loop_both),
    "boss_laser_end": _frozen("boss_laser_end", end_both),
}


def _under_beam(loop: np.ndarray, burn_sec: float, fade_in_sec: float) -> np.ndarray:
    """A loop as it sounds for one burn: faded in at ignition, out at the end."""
    x = np.tile(loop, 2)[: s.n_samples(burn_sec + LOOP_OUT_SEC)].copy()
    fade_in, fade_out = s.n_samples(fade_in_sec), s.n_samples(LOOP_OUT_SEC)
    x[:fade_in] *= np.linspace(0.0, 1.0, fade_in)
    x[-fade_out:] *= np.linspace(1.0, 0.0, fade_out)
    return x


def attack(burn: str | None = None, burn_sec: float = BURN_SEC, sweep: bool = False) -> np.ndarray:
    """The whole attack with take f, and optionally a burn take on the impact
    point: at a middling distance, or sweeping closer."""
    p = {cue: _render(FROZEN[cue], cue) for cue in FROZEN}
    hum = _under_beam(p["boss_laser_loop"], burn_sec, LOOP_IN_SEC) * 10.0 ** (LOOP_GAIN_DB / 20.0)
    layers = [(p["boss_laser_charge"], 1.0, 0.0), (p["boss_laser_fire"], 1.0, CHARGE_SEC),
              (hum, 1.0, CHARGE_SEC), (p["boss_laser_end"], 1.0, CHARGE_SEC + burn_sec)]
    if burn:
        x = _under_beam(_render(BURN[burn], "boss_laser_burn"), burn_sec, BURN_IN_SEC)
        level = np.linspace(BURN_FAR_DB, 0.0, len(x)) if sweep else np.full(len(x), BURN_MID_DB)
        layers.append((x * 10.0 ** ((BURN_GAIN_DB[burn] + level) / 20.0), 1.0, CHARGE_SEC))
    return s.mix(*layers)


def seam_demo(loop: np.ndarray) -> np.ndarray:
    tiled = np.tile(loop, 3)
    fade = s.n_samples(0.4)
    tiled[-fade:] *= np.linspace(1.0, 0.0, fade)
    return tiled


def _cue(cid: str, label: str, band: str, note: str, **extra) -> dict:
    return {"id": cid, "label": label, "group": "Brain: EyeLaser", "band": band, "note": note, **extra}


SHEET = [
    _cue("demo_laser_sequence", "Demo: the whole attack", "boss",
         "F alone, then F with each burn at a middling distance.", demo=True),
    _cue("demo_laser_sweep", "Demo: the beam sweeping closer", "boss",
         "The burn rises over the 3 s as the impact point comes toward you.", demo=True),
    _cue("demo_laser_cut", "Demo: the beam cut off early", "boss",
         "The beam and burn stop 1 s into the burn.", demo=True),
    _cue("demo_laser_burn", "Demo: burn alone, three times (seam check)", "loop",
         "Listen for a bump every 3 s, and whether it tires.", demo=True),
    _cue("boss_laser_burn", "Impact burn (loop)", BANDS["boss_laser_burn"],
         "Plays where the beam lands. G: fine sizzle and spits. H: gas hiss and spatter bursts. "
         "I: thick bubbles and grit.", loop=True),
    _cue("demo_laser_loop", "Demo: F's beam loop three times", "loop", "Chosen. Unchanged.", demo=True),
    _cue("boss_laser_charge", "F: charge (aim locks at 0.85 s)", BANDS["boss_laser_charge"], "Chosen. Unchanged."),
    _cue("boss_laser_fire", "F: ignition", BANDS["boss_laser_fire"], "Chosen. Unchanged."),
    _cue("boss_laser_loop", "F: beam loop", BANDS["boss_laser_loop"], "Chosen. Unchanged.", loop=True),
    _cue("boss_laser_end", "F: power-down", BANDS["boss_laser_end"], "Chosen. Unchanged."),
]


def _burn_column(take: str) -> dict:
    return {
        "demo_laser_sequence": lambda: attack(take),
        "demo_laser_sweep": lambda: attack(take, sweep=True),
        "demo_laser_cut": lambda: attack(take, EARLY_CUT_SEC),
        "demo_laser_burn": lambda: seam_demo(_render(BURN[take], "boss_laser_burn")),
        "boss_laser_burn": BURN[take],
    }


CUES: dict[str, dict] = {
    "f": {
        "demo_laser_sequence": attack,
        "demo_laser_cut": lambda: attack(burn_sec=EARLY_CUT_SEC),
        "demo_laser_loop": lambda: seam_demo(_render(FROZEN["boss_laser_loop"], "boss_laser_loop")),
        **FROZEN,
    },
    **{take: _burn_column(take) for take in BURN},
}

"""The music's instruments: FM patches in register terms and DAC/PSG drums.

They are darker than the sound-effect patches on purpose. Green spells live at
600-2400 Hz and blue ones above that, so a music voice keeps its overtones low
(high modulator TL) and its tune around 300-600 Hz. No bells here: bells mean
a green spell or a reward.
"""

import numpy as np

import synth as s
import ym
from kit import SAMPLE_RATE
from ym import Op, Patch

# Round bass. The second pair sounds an octave up so a phone, which can't play
# the root, still carries the line.
BASS = Patch(4, 3, [
    Op(mul=1, tl=27, ar=31, d1r=15, sl=5, d2r=6, rr=12),
    Op(mul=1, tl=0, ar=31, d1r=9, sl=3, d2r=6, rr=11),
    Op(mul=1, tl=32, ar=31, d1r=16, sl=6, d2r=6, rr=12),
    Op(mul=2, tl=12, ar=31, d1r=11, sl=4, d2r=7, rr=11),
])

# Growling bass for the boss: more feedback and a harder front.
BASS_HEAVY = Patch(4, 5, [
    Op(mul=1, tl=22, ar=31, d1r=13, sl=4, d2r=6, rr=12),
    Op(mul=1, tl=0, ar=31, d1r=8, sl=3, d2r=6, rr=11),
    Op(mul=3, tl=32, ar=31, d1r=17, sl=7, d2r=8, rr=12),
    Op(mul=2, tl=10, ar=31, d1r=11, sl=4, d2r=7, rr=11),
])

# Wooden mallet.
MALLET = Patch(4, 2, [
    Op(mul=4, tl=30, ar=31, d1r=22, sl=12, d2r=16, rr=14),
    Op(mul=1, tl=0, ar=31, d1r=14, sl=6, d2r=11, rr=7),
    Op(mul=2, tl=44, ar=31, d1r=24, sl=12, d2r=16, rr=14),
    Op(mul=2, tl=14, ar=31, d1r=16, sl=7, d2r=12, rr=8),
])

# Soft strings: slow attack, two detuned carriers.
PAD = Patch(4, 2, [
    Op(mul=1, tl=37, ar=16, d1r=4, sl=2, d2r=0, rr=6),
    Op(mul=1, dt=2, tl=2, ar=14, d1r=0, sl=0, d2r=0, rr=5),
    Op(mul=1, tl=39, ar=16, d1r=4, sl=2, d2r=0, rr=6),
    Op(mul=1, dt=-2, tl=2, ar=14, d1r=0, sl=0, d2r=0, rr=5),
], lfo_hz=ym.LFO_HZ[0], pms_cents=ym.PMS_CENTS[1])

# Flute-like lead with a gentle vibrato.
LEAD = Patch(4, 3, [
    Op(mul=1, tl=30, ar=24, d1r=10, sl=3, d2r=2, rr=10),
    Op(mul=1, tl=0, ar=22, d1r=7, sl=2, d2r=3, rr=8),
    Op(mul=2, tl=44, ar=26, d1r=12, sl=5, d2r=4, rr=10),
    Op(mul=2, tl=16, ar=23, d1r=9, sl=3, d2r=4, rr=8),
], lfo_hz=ym.LFO_HZ[2], pms_cents=ym.PMS_CENTS[3])

# Low brass: the effects' BRASS with its modulators turned down.
BRASS = Patch(3, 5, [
    Op(mul=1, tl=34, ar=22, d1r=10, sl=4, d2r=4, rr=9),
    Op(mul=1, dt=1, tl=36, ar=24, d1r=8, sl=3, d2r=4, rr=9),
    Op(mul=1, tl=31, ar=22, d1r=9, sl=3, d2r=3, rr=9),
    Op(mul=1, tl=0, ar=24, d1r=6, sl=2, d2r=3, rr=9),
], lfo_hz=ym.LFO_HZ[2], pms_cents=ym.PMS_CENTS[2])

DRUM_RATE_HZ = 11000.0


def kick(low_hz: float = 52.0, seconds: float = 0.2) -> np.ndarray:
    body = s.sine(s.glide(170.0, low_hz, seconds, curve=3.0)) * s.decay(seconds, seconds * 0.28)
    return ym.dac_sample(s.drive(body, 1.8), SAMPLE_RATE, DRUM_RATE_HZ)


def snare(seconds: float = 0.18, seed: int = 21) -> np.ndarray:
    """Band-passed so its hiss stops below the blue spells."""
    rattle = s.bandpass(s.noise(seconds, seed), 350.0, 2200.0) * s.decay(seconds, seconds * 0.2)
    body = s.sine(s.glide(230.0, 165.0, seconds, curve=2.0)) * s.decay(seconds, seconds * 0.14)
    return ym.dac_sample(s.mix((rattle, 1.1), (body, 0.6)) * 0.9, SAMPLE_RATE, DRUM_RATE_HZ)


def tom(start_hz: float = 170.0, seconds: float = 0.26, seed: int = 22) -> np.ndarray:
    body = s.sine(s.glide(start_hz, start_hz * 0.55, seconds, curve=1.8)) * s.decay(seconds, seconds * 0.25)
    skin = s.bandpass(s.noise(seconds, seed), 300.0, 1500.0) * s.decay(seconds, 0.02)
    return ym.dac_sample(s.mix((body, 0.9), (skin, 0.25)) * 0.9, SAMPLE_RATE, DRUM_RATE_HZ)


def rim(seconds: float = 0.06, seed: int = 23) -> np.ndarray:
    """A dry woody tick."""
    knock = s.sine(480.0, seconds) * s.decay(seconds, 0.007)
    edge = s.bandpass(s.noise(seconds, seed), 500.0, 2000.0) * s.decay(seconds, 0.004)
    return ym.dac_sample(s.mix((knock, 0.7), (edge, 0.4)), SAMPLE_RATE, DRUM_RATE_HZ)


def hat(seed: int = 24) -> np.ndarray:
    """Three frames of console noise. Used sparingly and soft."""
    volume = [2, 7, 12, 15]
    return ym.psg_noise(ym.psg_volume(volume), len(volume) / ym.FRAME_HZ, 512, seed=seed) * 0.5

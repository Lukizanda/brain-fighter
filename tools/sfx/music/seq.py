"""A small music sequencer on top of the chip model in ym.py.

Time is counted in 60 Hz driver frames, as on the console: a 16th note is a
whole number of frames, so a bar is a whole number of 48 kHz samples and a
loop can be cut exactly on its bar line.

Notation, one string per bar:
  melodic   "D4:4 -:2 F#4:2> A4:8<"   pitch:length in 16ths; - is a rest;
                                       > accents a note, < softens it
  drums     "X...o...x......."        16 steps; X loud, x normal, o soft

A song renders as a circle. Whatever still rings at the last bar line is
added to the start of the first bar, and filtering and resampling are done on
the circle too, so the wrap is the same sound a second pass would make.
"""

from __future__ import annotations

from dataclasses import dataclass, field

import numpy as np
from scipy import signal

import ym
from kit import ROOT_HZ, SAMPLE_RATE, semitones

STEPS_PER_BAR = 16
STEPS_PER_BEAT = 4
SAMPLES_PER_FRAME = int(SAMPLE_RATE / ym.FRAME_HZ)
SECONDS_PER_MINUTE = 60.0

ACCENT_DB = {">": 2.5, "": 0.0, "<": -5.0}
DRUM_DB = {"X": 2.5, "x": 0.0, "o": -7.0}

# A channel plays one note at a time: a new note cuts the old one's ring.
# This short fade stops the cut from clicking.
CUT_FADE_SEC = 0.004
DC_BLOCK_HZ = 25.0

NOTE_INDEX = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6,
              "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}
D4_NUMBER = 4 * 12 + NOTE_INDEX["D"]
# Every track uses only these notes (D major). The boss voice (G#) and the
# attacks (D#) are left out on purpose, so they stay foreign to the music.
ALLOWED = {"D", "E", "F#", "G", "A", "B", "C#"}


@dataclass
class Track:
    """One FM channel."""
    name: str
    patch: ym.Patch
    bars: list[str]
    level_db: float = 0.0
    gate: float = 0.9        # share of a note's length the key is held
    ring_sec: float = 0.3    # release kept after key-off


@dataclass
class DrumTrack:
    name: str
    hit: np.ndarray          # chip-rate sample
    bars: list[str]
    level_db: float = 0.0


@dataclass
class Song:
    id: str
    title: str
    mode: str
    note: str                # one plain sentence for the listening page
    frames_per_step: int
    bars: int
    tracks: list[Track] = field(default_factory=list)
    drums: list[DrumTrack] = field(default_factory=list)

    @property
    def bpm(self) -> float:
        return SECONDS_PER_MINUTE * ym.FRAME_HZ / (self.frames_per_step * STEPS_PER_BEAT)

    @property
    def step_sec(self) -> float:
        return self.frames_per_step / ym.FRAME_HZ

    @property
    def seconds(self) -> float:
        return self.bars * STEPS_PER_BAR * self.step_sec


def split_pitch(name: str) -> tuple[str, int]:
    return name[:-1], int(name[-1])


def hz(name: str) -> float:
    letter, octave = split_pitch(name)
    return ROOT_HZ * semitones(octave * 12 + NOTE_INDEX[letter] - D4_NUMBER)


def parse_melody(track: Track, bars: int) -> list[tuple[int, int, str, str]]:
    """(start step, length, pitch, accent). Refuses a bar that isn't exactly
    16 steps or a note outside the shared scale."""
    if len(track.bars) != bars:
        raise ValueError(f"{track.name}: {len(track.bars)} bars, song has {bars}")
    notes = []
    for index, text in enumerate(track.bars):
        at = 0
        for token in text.split():
            pitch, _, rest = token.partition(":")
            accent = rest[-1] if rest[-1] in "<>" else ""
            length = int(rest.rstrip("<>"))
            if pitch != "-":
                if split_pitch(pitch)[0] not in ALLOWED:
                    raise ValueError(f"{track.name} bar {index + 1}: {pitch} is outside the key")
                notes.append((index * STEPS_PER_BAR + at, length, pitch, accent))
            at += length
        if at != STEPS_PER_BAR:
            raise ValueError(f"{track.name} bar {index + 1}: {at} steps, expected {STEPS_PER_BAR}")
    return notes


def parse_drums(track: DrumTrack, bars: int) -> list[tuple[int, str]]:
    if len(track.bars) != bars:
        raise ValueError(f"{track.name}: {len(track.bars)} bars, song has {bars}")
    hits = []
    for index, text in enumerate(track.bars):
        if len(text) != STEPS_PER_BAR:
            raise ValueError(f"{track.name} bar {index + 1}: {len(text)} steps")
        hits += [(index * STEPS_PER_BAR + i, c) for i, c in enumerate(text) if c in DRUM_DB]
    return hits


# Rendered notes, kept between renders of the same song (its solo parts and
# its double-length proof reuse them).
_NOTES: dict = {}


def _gain(db: float) -> float:
    return 10.0 ** (db / 20.0)


def _cut(x: np.ndarray, seconds: float) -> np.ndarray:
    n = ym.chip_samples(seconds)
    if len(x) <= n:
        return x
    x = x[:n].copy()
    fade = min(n, ym.chip_samples(CUT_FADE_SEC))
    x[-fade:] *= np.linspace(1.0, 0.0, fade)
    return x


def _add_circular(buffer: np.ndarray, x: np.ndarray, at: int) -> None:
    size = len(buffer)
    at %= size
    while len(x):
        room = size - at
        buffer[at:at + min(room, len(x))] += x[:room]
        x = x[room:]
        at = 0


def _finish(buffer: np.ndarray, frames: int) -> np.ndarray:
    """Output filter, DC block and 48 kHz conversion, all on the circle."""
    sos = signal.butter(ym.OUTPUT_LOWPASS_ORDER, ym.OUTPUT_LOWPASS_HZ, "lowpass",
                        fs=ym.CHIP_RATE, output="sos")
    # Second pass of two, so the filter starts in the state the loop's end left.
    x = signal.sosfilt(sos, np.concatenate([buffer, buffer]))[len(buffer):]
    x = signal.resample(x, frames * SAMPLES_PER_FRAME)   # FFT method: circular
    spectrum = np.fft.rfft(x)
    spectrum[np.fft.rfftfreq(len(x), 1.0 / SAMPLE_RATE) < DC_BLOCK_HZ] = 0.0
    return np.fft.irfft(spectrum, len(x))


def render(song: Song, passes: int = 1) -> np.ndarray:
    """The song as a 48 kHz circle. `passes` lays it end to end that many
    times on a longer circle, which is how the seam is proved."""
    total_steps = song.bars * STEPS_PER_BAR
    frames = total_steps * song.frames_per_step
    # One loop is a whole number of chip samples too, so every pass places its
    # notes on the same samples.
    loop_samples = int(round(frames / ym.FRAME_HZ * ym.CHIP_RATE))
    buffer = np.zeros(passes * loop_samples)
    cache = _NOTES

    def start_sample(step: int) -> int:
        return int(round(step * song.step_sec * ym.CHIP_RATE))

    for track in song.tracks:
        notes = parse_melody(track, song.bars)
        for i, (step, length, pitch, accent) in enumerate(notes):
            following = notes[(i + 1) % len(notes)][0]
            gap = (following - step) % total_steps or total_steps
            key = (song.id, track.name, pitch, length, gap)
            if key not in cache:
                on = length * song.step_sec * track.gate
                x = ym.fm_note(track.patch, hz(pitch), on + track.ring_sec, on)
                cache[key] = _cut(x, gap * song.step_sec)
            x = cache[key] * _gain(track.level_db + ACCENT_DB[accent])
            for p in range(passes):
                _add_circular(buffer, x, start_sample(step) + p * loop_samples)
    for drum in song.drums:
        for step, loudness in parse_drums(drum, song.bars):
            x = drum.hit * _gain(drum.level_db + DRUM_DB[loudness])
            for p in range(passes):
                _add_circular(buffer, x, start_sample(step) + p * loop_samples)
    return _finish(buffer, passes * frames)

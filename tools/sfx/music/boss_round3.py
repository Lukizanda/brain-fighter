"""Round 3 boss sketches (2026-12-29).

The user on round 2's "Blended": "sounds heroic like the protagonist is
travelling in the open world rather than a boss fight". That tune had wide
leaps up, long held notes and mostly major chords. These do the reverse: short
repeating figures, neighbouring notes (above all the half step F#-G), no major
chord to rest on, and an ending that doesn't resolve. Still only D major's
notes, so the word chimes stay in tune.

The user picked "Closing in" for the Brain (2026-12-30; full length in
tracks.py) and keeps the other three in reserve for future bosses.
"""

from music import voices as v
from music.seq import DrumTrack, Song, Track
from music.sketches import NO_HITS, REST, song_boss_looming


def song_relentless() -> Song:
    a = "F#2:2> F#2:1< F#2:1< G2:2 F#2:2 F#2:1< F#2:1< A2:2 G2:2 F#2:2"
    b = "F#2:2> F#2:1< F#2:1< G2:2 F#2:2 F#2:1< F#2:1< C#3:2 B2:2 G2:2"
    up = "B2:2> B2:1< B2:1< C#3:2 B2:2 B2:1< B2:1< D3:2 C#3:2 B2:2"
    down = "E2:2> E2:1< E2:1< F#2:2 E2:2 E2:1< E2:1< G2:2 F#2:2 E2:2"
    hits = "F#2:2> -:2 F#2:2> -:2 G2:2> -:2 G2:2> -:2"
    fill = "........x.x.xxXX"
    return Song(
        "boss_relentless", "Relentless", "boss",
        "A fast, grinding bass riff that never lets up, with short brass stabs. No long tune.",
        frames_per_step=6, bars=16,
        tracks=[
            Track("bass", v.BASS_HEAVY, [a, b, a, b, a, b, a, b, up, up, down, down, a, b, a, hits],
                  level_db=-4.0, gate=0.75),
            Track("brass", v.BRASS, [
                REST, REST, REST, REST,
                "C#4:2> -:2 D4:2> -:2 C#4:2 -:6", "-:8 C#4:2 D4:2 C#4:4>",
                "C#4:2> -:2 D4:2> -:2 C#4:2 -:2 A3:4", "G3:6> -:10",
                REST, REST, REST, REST,
                "F#4:2> -:2 G4:2> -:2 F#4:2 -:6", "-:8 F#4:2 G4:2 F#4:4>",
                "F#4:2> -:2 G4:2> -:2 E4:2 -:2 C#4:4", "C#4:2> -:2 C#4:2> -:2 D4:2> -:2 D4:2> -:2",
            ], level_db=-3.0, gate=0.8, ring_sec=0.12),
            Track("brass low", v.BRASS, [
                REST, REST, REST, REST,
                "F#3:2> -:2 G3:2> -:2 F#3:2 -:6", "-:8 F#3:2 G3:2 F#3:4>",
                "F#3:2> -:2 G3:2> -:2 F#3:2 -:2 D3:4", "D3:6> -:10",
                REST, REST, REST, REST,
                "C#4:2> -:2 D4:2> -:2 C#4:2 -:6", "-:8 C#4:2 D4:2 C#4:4>",
                "C#4:2> -:2 D4:2> -:2 B3:2 -:2 G3:4", "F#3:2> -:2 F#3:2> -:2 G3:2> -:2 G3:2> -:2",
            ], level_db=-6.0, gate=0.8, ring_sec=0.12),
            Track("pad", v.PAD, [REST] * 8 + ["F#3:16", "G3:16", "G3:16", "F#3:8 G3:8"] + [REST] * 4,
                  level_db=-13.0, ring_sec=0.4),
        ],
        drums=[
            DrumTrack("kick", v.kick(50.0), ["X.x...x.X.x...x."] * 15 + ["X...X...X...X..."], -5.0),
            DrumTrack("snare", v.snare(), ["....X.......X..."] * 15 + [NO_HITS], 1.0),
            DrumTrack("tom", v.tom(), [NO_HITS, NO_HITS, NO_HITS, fill] * 4, -4.0),
        ],
    )


def song_stomp() -> Song:
    one = "B1:3> -:1 B1:3> -:1 D2:2 C#2:2 B1:3 -:1"
    two = "B1:3> -:1 B1:3> -:1 G2:2 F#2:2 C#2:3 -:1"
    low = "E2:3> -:1 E2:3> -:1 G2:2 F#2:2 E2:3 -:1"
    dark = "F#2:3> -:1 F#2:3> -:1 G2:2 F#2:2 C#2:3 -:1"
    theme = [
        "B3:2> -:2 D4:2> -:2 C#4:2 D4:2 B3:4", "F#4:6> G4:2 F#4:4 -:4",
        "E4:2> -:2 G4:2> -:2 F#4:2 G4:2 E4:4", "C#4:6> D4:2 C#4:4 -:4",
    ]
    below = [
        "B2:2> -:2 D3:2> -:2 C#3:2 D3:2 B2:4", "F#3:6> G3:2 F#3:4 -:4",
        "E3:2> -:2 G3:2> -:2 F#3:2 G3:2 E3:4", "C#3:6> D3:2 C#3:4 -:4",
    ]
    return Song(
        "boss_stomp", "Stomping giant", "boss",
        "A slow, crushing march with a villain's theme in the low brass. The boss is the star, not you.",
        frames_per_step=8, bars=16,
        tracks=[
            Track("bass", v.BASS_HEAVY, [one, two, one, two, one, two, low, dark,
                                         one, one, low, low, one, two, low, dark], level_db=-2.0),
            Track("brass", v.BRASS, [REST] * 4 + theme + [REST] * 4 + theme, level_db=-4.0, ring_sec=0.2),
            Track("brass low", v.BRASS, [REST] * 12 + below, level_db=-5.0, ring_sec=0.2),
            # A half step apart, so the two rub against each other.
            Track("pad low", v.PAD, [REST] * 8 + ["F#3:16", "F#3:16", "F#3:16", "F#3:16"] + [REST] * 4,
                  level_db=-14.0, ring_sec=0.5),
            Track("pad high", v.PAD, [REST] * 8 + ["-:8 G3:8", "-:8 G3:8", "G3:16", "G3:16"] + [REST] * 4,
                  level_db=-14.0, ring_sec=0.5),
        ],
        drums=[
            DrumTrack("kick", v.kick(46.0, 0.26), ["X...X.......x..."] * 16, -2.0),
            DrumTrack("snare", v.snare(0.24), ["........X......."] * 16, 2.0),
            DrumTrack("tom", v.tom(150.0), ["......o.......xx"] * 7 + ["......x...x.xxXX"]
                      + ["......o.......xx"] * 7 + ["......x...x.xxXX"], -4.0),
        ],
    )


def nag(root: str, a: str, b: str) -> str:
    """The circling figure of "Closing in"."""
    return " ".join([f"{root}:2> {a}:2< {b}:2 {a}:2<"] * 2)


def song_closing_in() -> Song:
    home, evil, high = nag("B2", "F#3", "G3"), nag("C#3", "G3", "A3"), nag("E3", "B3", "C#4")
    return Song(
        "boss_closing_in", "Closing in", "boss",
        "A nagging figure that keeps circling and creeping higher, with sudden dead stops.",
        frames_per_step=7, bars=16,
        tracks=[
            Track("figure", v.BASS, [home, home, home, home, home, home, evil, "C#3:2> -:14",
                                     home, home, evil, evil, high, high, evil, "C#3:2> -:2 C#3:2> -:10"],
                  level_db=-3.0, gate=0.7, ring_sec=0.15),
            Track("deep bass", v.BASS_HEAVY, [
                REST, REST, "B1:4> -:12", "-:12 B1:2 C#2:2",
                "B1:4> -:4 B1:2 -:6", "B1:4> -:4 B1:2 -:2 D2:2 -:2", "C#2:4> -:4 C#2:2 -:6", "-:8 G2:2> -:2 F#2:4>",
                "B1:4> -:2 B1:2 -:8", "B1:4> -:2 B1:2 -:4 D2:2 -:2", "C#2:4> -:2 C#2:2 -:8", "C#2:4> -:2 C#2:2 -:4 D2:2 -:2",
                "E2:4> -:2 E2:2 -:8", "E2:4> -:2 E2:2 -:4 G2:2 -:2", "C#2:4> -:2 C#2:2 -:4 C#2:4", "-:8 G2:2> -:2 F#2:4>",
            ], level_db=-3.0),
            Track("brass", v.BRASS, [
                REST, REST, REST, REST, REST, REST, "-:8 C#4:8<", "D4:2> -:6 G3:2> -:2 F#3:4>",
                REST, "-:8 F#4:2> -:2 G4:4>", REST, "-:8 G4:2> -:2 F#4:4>",
                "-:8 G4:8", "-:8 F#4:2> -:2 G4:4>", "G4:12> -:4", "G4:2> -:2 G4:2> -:2 G3:2> -:2 F#3:4>",
            ], level_db=-4.0, ring_sec=0.15),
        ],
        drums=[
            DrumTrack("kick", v.kick(48.0, 0.24), [NO_HITS] * 4 + ["X.....x.X......."] * 3 + ["X.......x...x..."]
                      + ["X.....x.X.....x."] * 7 + ["X...X...x...x..."], -4.0),
            DrumTrack("snare", v.snare(), [NO_HITS] * 8 + ["....x.......X..."] * 7 + [NO_HITS], 1.0),
            DrumTrack("tom", v.tom(160.0), [NO_HITS] * 7 + ["........x...xxxX"] + [NO_HITS] * 7
                      + ["........x...xxxX"], -4.0),
            DrumTrack("rim", v.rim(), ["x...x...x...x..."] * 7 + [NO_HITS] + ["x...x...x...x..."] * 7 + [NO_HITS], -2.0),
        ],
    )


def song_round1_looming() -> Song:
    song = song_boss_looming()
    song.title = "For comparison: Heavy and looming"
    song.note = "The heavy half of your first “mix of both” pick, unchanged. Is it closer than the new ones?"
    return song


BOSS_ROUND_3 = [song_relentless, song_stomp, song_closing_in, song_round1_looming]

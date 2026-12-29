"""Round 1 music sketches (2026-12-29): two moods per mode, picked by the user.

All original. All use the notes of D major with a different home note per mode:
lobby D, boss B, versus E. The boss and versus tunes come in short phrases with
bass-and-drums bars between them ("short tunes with gaps", the user's choice).
"""

from music import voices as v
from music.seq import DrumTrack, Song, Track

REST = "-:16"
NO_HITS = "." * 16


def song_lobby_warm() -> Song:
    return Song(
        "lobby_warm", "Warm and curious", "lobby",
        "Soft wooden mallets over slow chords. The tune stops for two bars at a time.",
        frames_per_step=10, bars=8,
        tracks=[
            Track("tune", v.MALLET, [
                "F#4:4 A4:4 D5:2 B4:2 A4:4",
                "B4:6 G4:2 D4:4 -:4",
                REST,
                "-:8 E4:2< F#4:2< G4:4",
                "A4:4 D5:4 C#5:2 A4:2 F#4:4",
                "G4:6 B4:2 A4:8",
                REST,
                "-:12 E4:4<",
            ], level_db=-1.0, ring_sec=0.6),
            Track("low mallet", v.MALLET, [
                REST, REST,
                "F#3:2 B3:2 D4:4 -:8",
                "E3:2 A3:2 D4:4 -:8",
                REST, REST,
                "E3:2 G3:2 B3:4 -:8",
                "E3:2 A3:2 C#4:4 -:8",
            ], level_db=-6.0, ring_sec=0.6),
            Track("pad low", v.PAD, [
                "F#3:16", "G3:16", "F#3:16", "G3:16", "F#3:16", "G3:16", "G3:16", "E3:16",
            ], level_db=-17.0, gate=0.95, ring_sec=0.5),
            Track("pad high", v.PAD, [
                "A3:16", "B3:16", "B3:16", "A3:16", "A3:16", "B3:16", "B3:16", "A3:16",
            ], level_db=-17.0, gate=0.95, ring_sec=0.5),
            Track("bass", v.BASS, [
                "D2:6 -:2 A2:4 -:4", "G2:6 -:2 D2:4 -:4", "B2:6 -:2 F#2:4 -:4", "A2:6 -:2 E2:4 -:4",
                "D2:6 -:2 A2:4 -:4", "G2:6 -:2 D2:4 -:4", "E2:6 -:2 B2:4 -:4", "A2:6 -:2 A2:4 C#3:4<",
            ], level_db=-6.0),
        ],
        drums=[
            DrumTrack("kick", v.kick(), ["o.........o....."] * 8, -7.0),
            DrumTrack("rim", v.rim(), [NO_HITS] * 4 + ["........o......."] * 4, 2.0),
        ],
    )


def song_lobby_town() -> Song:
    return Song(
        "lobby_town", "RPG town", "lobby",
        "A flute-like tune over a walking bass, then four bars of the band alone.",
        frames_per_step=9, bars=12,
        tracks=[
            Track("tune", v.LEAD, [
                "D4:4> F#4:2 A4:6 F#4:2 E4:2",
                "C#4:4 E4:4 A4:6 -:2",
                "-:4 D4:2 F#4:2 B4:4 A4:4",
                "F#4:8 -:8",
                "B4:6> A4:2 G4:4 D4:4",
                "A4:6 F#4:2 D4:6 -:2",
                "-:4 E4:2 G4:2 B4:4 D5:4",
                "C#5:6 A4:2 -:8",
                REST, REST, REST,
                "-:12 A4:2< C#4:2<",
            ], level_db=-5.0),
            Track("chop low", v.MALLET, [
                "-:4 F#3:2 -:6 F#3:2 -:2", "-:4 E3:2 -:6 E3:2 -:2", "-:4 F#3:2 -:6 F#3:2 -:2",
                "-:4 A3:2 -:6 A3:2 -:2", "-:4 G3:2 -:6 G3:2 -:2", "-:4 F#3:2 -:6 F#3:2 -:2",
                "-:4 G3:2 -:6 G3:2 -:2", "-:4 E3:2 -:6 E3:2 -:2",
                "D4:2 B3:2 G3:2 B3:2 D4:4 -:4", "C#4:2 A3:2 E3:2 A3:2 C#4:4 -:4",
                "D4:2 B3:2 F#3:2 B3:2 D4:4 -:4", "E4:2 C#4:2 A3:2 C#4:2 E4:4 -:4",
            ], level_db=-6.0),
            Track("chop high", v.MALLET, [
                "-:4 A3:2 -:6 D4:2 -:2", "-:4 A3:2 -:6 C#4:2 -:2", "-:4 B3:2 -:6 D4:2 -:2",
                "-:4 C#4:2 -:6 C#4:2 -:2", "-:4 B3:2 -:6 D4:2 -:2", "-:4 A3:2 -:6 D4:2 -:2",
                "-:4 B3:2 -:6 D4:2 -:2", "-:4 A3:2 -:6 C#4:2 -:2",
                REST, REST, REST, REST,
            ], level_db=-7.0),
            Track("bass", v.BASS, [
                "D2:4 F#2:4 A2:4 F#2:4", "A2:4 C#3:4 E3:4 C#3:4", "B2:4 F#2:4 B2:4 A2:4",
                "F#2:4 A2:4 C#3:4 A2:4", "G2:4 B2:4 D3:4 B2:4", "F#2:4 A2:4 D3:4 A2:4",
                "E2:4 G2:4 B2:4 G2:4", "A2:4 B2:4 C#3:4 A2:4",
                "G2:4 B2:4 D3:4 B2:4", "A2:4 E2:4 A2:4 C#3:4", "B2:4 F#2:4 B2:4 D3:4", "A2:4 G2:4 F#2:4 E2:4",
            ], level_db=-6.0, gate=0.75),
        ],
        drums=[
            DrumTrack("kick", v.kick(), ["x.......x......."] * 12, -8.0),
            DrumTrack("snare", v.snare(), ["....o.......o..."] * 12, 3.0),
        ],
    )


def song_boss_looming() -> Song:
    bm = "B1:3> -:3 B1:2 -:4 D2:2 C#2:2"
    g = "G2:3> -:3 G2:2 -:4 F#2:2 D2:2"
    em = "E2:3> -:3 E2:2 -:4 G2:2 F#2:2"
    fs = "F#2:3> -:3 F#2:2 -:4 E2:2 C#2:2"
    beat = "X.....x........."
    back = "........X......."
    fill = "........x..o.xxX"
    return Song(
        "boss_looming", "Heavy and looming", "boss",
        "A stalking bass and slow, heavy drums. Low brass comes in for four bars at a time.",
        frames_per_step=7, bars=16,
        tracks=[
            Track("bass", v.BASS_HEAVY, [bm, bm, g, em, bm, bm, g, fs] * 2, level_db=-3.0),
            Track("brass", v.BRASS, [
                REST, REST, REST, REST,
                "B3:6> C#4:2 D4:8", "F#4:12> -:4", "E4:6> D4:2 B3:8", "C#4:12 -:4",
                REST, REST, REST, REST,
                "B3:6> C#4:2 D4:8", "F#4:6> G4:2 F#4:8", "E4:4 G4:4 F#4:4 D4:4", "C#4:8 -:8",
            ], level_db=-5.0),
            Track("brass low", v.BRASS, [
                REST, REST, REST, REST,
                "F#3:8 B3:8", "B3:12 -:4", "G3:8 G3:8", "F#3:12 -:4",
                REST, REST, REST, REST,
                "F#3:8 B3:8", "B3:16", "B3:8 B3:8", "F#3:8 -:8",
            ], level_db=-9.0),
            Track("pad low", v.PAD, [
                REST, REST, REST, REST, REST, REST, REST, REST,
                "F#3:16", "F#3:16", "G3:16", "G3:16", REST, REST, REST, REST,
            ], level_db=-15.0, ring_sec=0.5),
            Track("pad high", v.PAD, [
                REST, REST, REST, REST, REST, REST, REST, REST,
                "B3:16", "D4:16", "D4:16", "B3:16", REST, REST, REST, REST,
            ], level_db=-15.0, ring_sec=0.5),
        ],
        drums=[
            DrumTrack("kick", v.kick(46.0, 0.26), [beat] * 16, -3.0),
            DrumTrack("snare", v.snare(0.24), [back, back, back, NO_HITS] * 4, 3.0),
            DrumTrack("tom", v.tom(), [NO_HITS, NO_HITS, NO_HITS, fill] * 4, -4.0),
        ],
    )


def song_boss_heroic() -> Song:
    def drive(low: str, high: str) -> str:
        return f"{low}:2> {low}:2< {high}:2 {low}:2< {low}:2 {low}:2< {high}:2 {low}:2<"

    b, g, d, a = drive("B1", "B2"), drive("G2", "D3"), drive("D2", "D3"), drive("A2", "E3")
    e, fs = drive("E2", "E3"), drive("F#2", "C#3")
    return Song(
        "boss_heroic", "Heroic battle", "boss",
        "A galloping bass and a brave brass tune for eight bars, then a drop and a climb back.",
        frames_per_step=6, bars=16,
        tracks=[
            Track("bass", v.BASS_HEAVY, [b, g, d, a, b, g, e, a, b, b, g, a, g, a, b, fs],
                  level_db=-6.0, gate=0.7),
            Track("brass", v.BRASS, [
                "B3:4> F#4:6> E4:2 D4:4", "B3:4 D4:4 G4:8", "F#4:4> A4:6 G4:2 F#4:4", "E4:12 -:4",
                "-:4 B3:2 D4:2 F#4:8>", "G4:4 F#4:4 D4:8", "E4:4 G4:4 B4:6> A4:2", "A4:10 -:6",
                REST, REST, REST, REST,
                "B3:8 D4:8", "C#4:8 E4:8", "F#4:14> -:2", REST,
            ], level_db=-5.0),
            Track("pad low", v.PAD, [
                "F#3:16", "G3:16", "F#3:16", "E3:16", "F#3:16", "G3:16", "G3:16", "E3:16",
                REST, REST, REST, REST, "G3:16", "A3:16", "B3:16", "A3:16",
            ], level_db=-17.0, ring_sec=0.4),
            Track("pad high", v.PAD, [
                "D4:16", "B3:16", "A3:16", "C#4:16", "D4:16", "B3:16", "B3:16", "C#4:16",
                REST, REST, REST, REST, "B3:16", "C#4:16", "D4:16", "C#4:16",
            ], level_db=-17.0, ring_sec=0.4),
        ],
        drums=[
            DrumTrack("kick", v.kick(50.0), ["X.....x.x......."] * 15 + ["X...x...x......."], -5.0),
            DrumTrack("snare", v.snare(), ["....x.......x..."] * 11 + ["....x.......x.xx"]
                      + ["....x.......x..."] * 3 + ["....x...x.x.xxXX"], 1.0),
            DrumTrack("hat", v.hat(), ["..o...o...o...o."] * 8 + [NO_HITS] * 8, 1.0),
        ],
    )


def song_versus_playful() -> Song:
    em = "E2:2> -:2 E3:1 -:1 D3:2 -:2 B2:2 D3:2 E3:2"
    a = "A2:2> -:2 A3:1 -:1 G3:2 -:2 E3:2 C#3:2 D3:2"
    d = "D2:2> -:2 D3:1 -:1 F#3:2 -:2 A2:2 B2:2 D3:2"
    turn = "B2:2> -:2 B2:2 -:2 D3:2 -:2 D3:2 -:2"
    chop_e = "-:6 {0}:2 -:6 {0}:1 -:1"
    return Song(
        "versus_playful", "Playful rivalry", "versus",
        "The bass line is the hook, bouncy and quick. A cheeky mallet tune answers it.",
        frames_per_step=6, bars=16,
        tracks=[
            Track("bass", v.BASS, [em, a, em, a, em, a, d, turn] * 2, level_db=-3.0, gate=0.7),
            Track("tune", v.MALLET, [
                REST, REST, REST, REST,
                "E4:2> G4:2 B4:4 A4:2 G4:2 -:4", "A4:2> C#5:2 -:4 A4:2 G4:2 E4:4",
                "F#4:2> A4:2 D5:4 A4:2 F#4:2 -:4", "B4:4> -:2 D4:2 F#4:2 -:6",
                REST, REST, REST, REST,
                "E4:2> G4:2 B4:4 A4:2 G4:2 -:4", "A4:2> C#5:2 -:4 A4:2 G4:2 E4:4",
                "F#4:2 A4:2 D5:2 E5:4> D5:2 A4:4", "B4:8 -:8",
            ], level_db=-1.0, ring_sec=0.4),
            Track("chop low", v.BRASS, [chop_e.format(p) for p in ("G3", "G3", "G3", "G3")] + [REST] * 4
                  + [chop_e.format(p) for p in ("G3", "G3", "G3", "G3")] + [REST] * 4,
                  level_db=-10.0, gate=0.6, ring_sec=0.1),
            Track("chop high", v.BRASS, [chop_e.format(p) for p in ("B3", "C#4", "B3", "C#4")] + [REST] * 4
                  + [chop_e.format(p) for p in ("B3", "C#4", "D4", "C#4")] + [REST] * 4,
                  level_db=-10.0, gate=0.6, ring_sec=0.1),
        ],
        drums=[
            DrumTrack("kick", v.kick(56.0), ["x.....x.x......."] * 16, -5.0),
            DrumTrack("snare", v.snare(), ["....x.......x..o"] * 7 + ["....x.......x.xx"]
                      + ["....x.......x..o"] * 7 + ["....x.....x.x.xx"], 2.0),
            DrumTrack("rim", v.rim(), ["..o.......o....."] * 16, 2.0),
        ],
    )


def song_versus_tense() -> Song:
    def beat(root: str) -> str:
        return f"{root}:1> -:1 {root}:1< -:13"

    def beat_walk(root: str, up: str) -> str:
        return f"{root}:1> -:1 {root}:1< -:9 {up}:2< {root}:2<"

    first = [beat("E2"), beat("E2"), beat("E2"), beat_walk("E2", "G2")]
    return Song(
        "versus_tense", "Tense showdown", "versus",
        "A heartbeat, a ticking clock and long silences, with a lonely low tune.",
        frames_per_step=8, bars=16,
        tracks=[
            Track("bass", v.BASS, first + first + [
                beat("E2"), beat("G2"), beat("D2"), beat_walk("B1", "D2"),
                beat("E2"), beat("G2"), beat("D2"), beat_walk("B1", "D2"),
            ], level_db=-1.0, ring_sec=0.2),
            Track("tune", v.LEAD, [
                REST, REST, REST, REST,
                "B3:8 -:8", "-:4 D4:4 E4:8", REST, "F#4:6 E4:2 -:8",
                REST, REST, REST, REST,
                "B3:8 D4:8", "G4:12> -:4", "F#4:4 E4:4 D4:8", "B3:8 -:8",
            ], level_db=-5.0),
            Track("pad low", v.PAD, [REST] * 8 + [
                "E3:16", "G3:16", "F#3:16", "F#3:16", "E3:16", "G3:16", "F#3:16", "F#3:16",
            ], level_db=-15.0, ring_sec=0.5),
            Track("pad high", v.PAD, [REST] * 8 + [
                "B3:16", "B3:16", "A3:16", "B3:16", "B3:16", "D4:16", "A3:16", "B3:16",
            ], level_db=-15.0, ring_sec=0.5),
        ],
        drums=[
            DrumTrack("kick", v.kick(50.0), ["x.o............."] * 16, -5.0),
            DrumTrack("clock", v.rim(), ["x...o...x...o..."] * 16, -1.0),
            DrumTrack("tom", v.tom(150.0), ([NO_HITS] * 7 + ["..........o.o.xx"]) * 2, -5.0),
        ],
    )


SKETCHES = [
    song_lobby_warm, song_lobby_town,
    song_boss_looming, song_boss_heroic,
    song_versus_playful, song_versus_tense,
]

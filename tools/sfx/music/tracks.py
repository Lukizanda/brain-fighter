"""Round 2 (2026-12-29): full-length tracks from the sketches the user picked.

Lobby "Warm and curious" and versus "Playful rivalry" open with the approved
sketch, bar for bar, then go on. The user asked for a "mix of both" boss
sketches; neither take (in turns, blended) was chosen, and both are kept in RESERVE.
The boss track is round 3's "Closing in", extended the same way.
"""

from music import voices as v
from music.seq import DrumTrack, Song, Track
from music.boss_round3 import nag, song_closing_in
from music.boss_round3 import song_relentless as song_boss_relentless, song_stomp as song_boss_stomp
from music.sketches import NO_HITS, REST, song_boss_heroic, song_boss_looming, song_lobby_town, song_lobby_warm, song_versus_playful
from music.sketches import song_versus_tense


def bars_of(song: Song) -> dict[str, list[str]]:
    return {part.name: part.bars for part in song.tracks + song.drums}


def extend(song: Song, extra: dict[str, list[str]]) -> None:
    for part in song.tracks + song.drums:
        part.bars = part.bars + extra[part.name]


def song_lobby() -> Song:
    song = song_lobby_warm()
    first = bars_of(song)
    song.id, song.title, song.bars = "lobby", "Warm and curious, full length", 24
    song.note = "Your sketch, then a new middle part, then the first tune again with a new ending."
    extend(song, {
        "tune": [
            "B4:4 D5:4 B4:2 A4:2 G4:4", "A4:6 C#5:2 E4:4 -:4", REST, "-:8 F#4:2< A4:2< B4:4",
            "D5:6 B4:2 G4:4 B4:4", "A4:4 E4:4 A4:6 -:2", REST, REST,
        ] + first["tune"][:5] + ["B4:6 A4:2 G4:8", "-:4 E4:4< G4:4 B4:4", "A4:8 -:8"],
        "low mallet": [
            REST, REST, "F#3:2 A3:2 C#4:4 -:8", "F#3:2 B3:2 D4:4 -:8",
            REST, REST, "F#3:2 A3:2 D4:4 F#4:4 -:4", "E3:2 A3:2 C#4:4 -:8",
        ] + first["low mallet"][:4] + [REST, REST, REST, "-:8 E3:2 A3:2 C#4:4"],
        "pad low": ["G3:16", "E3:16", "F#3:16", "F#3:16", "G3:16", "E3:16", "F#3:16", "E3:16"] + first["pad low"],
        "pad high": ["B3:16", "A3:16", "A3:16", "B3:16", "B3:16", "A3:16", "A3:16", "A3:16"] + first["pad high"],
        "bass": [
            "G2:6 -:2 D2:4 -:4", "A2:6 -:2 E2:4 -:4", "F#2:6 -:2 C#3:4 -:4", "B2:6 -:2 F#2:4 -:4",
            "G2:6 -:2 D2:4 -:4", "A2:6 -:2 E2:4 -:4", "D2:6 -:2 A2:4 -:4", "A2:6 -:2 E2:4 -:4",
        ] + first["bass"],
        "kick": first["kick"] * 2,
        "rim": [NO_HITS] * 4 + [first["rim"][-1]] * 12,
    })
    return song


def song_versus() -> Song:
    song = song_versus_playful()
    first = bars_of(song)
    song.id, song.title, song.bars = "versus", "Playful rivalry, full length", 40
    song.note = "Your sketch, then a quieter break, a second tune, and the first tune again."
    em, a = first["bass"][:2]
    turn = first["bass"][7]
    g = "G2:2> -:2 G2:1 -:1 D3:2 -:2 B2:2 D3:2 E3:2"
    b = "B2:2> -:2 B2:1 -:1 A2:2 -:2 F#2:2 A2:2 B2:2"
    chop = "-:6 {0}:2 -:6 {0}:1 -:1"
    extend(song, {
        "bass": [
            "B2:2> -:6 B2:2 -:2 D3:2 -:2", "B2:2> -:6 B2:2 -:2 A2:2 -:2",
            "G2:2> -:6 G2:2 -:2 B2:2 -:2", "A2:2> -:6 A2:2 -:2 C#3:2 -:2",
            "B2:2> -:6 B2:2 -:2 D3:2 -:2", "D3:2> -:6 D3:2 -:2 A2:2 -:2",
            "E2:2> -:6 E2:2 -:2 G2:2 -:2", turn,
        ] + [em, a, em, a, g, a, b, turn] + first["bass"][:8],
        "tune": [
            REST, REST, REST, REST,
            "B3:2 D4:2 F#4:4 E4:2 D4:2 -:4", "A3:2 D4:2 F#4:4 -:8", "G3:2 B3:2 E4:4 D4:2 B3:2 -:4", REST,
            "B4:4> G4:2 E4:2 -:4 G4:2 A4:2", "C#5:4> A4:2 E4:2 -:8", "B4:4> G4:2 E4:2 -:4 D4:2 E4:2", REST,
            "D5:4> B4:2 G4:2 -:4 B4:2 D5:2", "E5:4> C#5:2 A4:2 -:8", "D5:2 C#5:2 B4:4 F#4:4 -:4", "B4:4 -:12",
        ] + [REST] * 4 + first["tune"][12:],
        "chop low": [REST] * 11 + [chop.format("G3")] + [REST] * 4 + first["chop low"][:8],
        "chop high": [REST] * 11 + [chop.format("C#4")] + [REST] * 4 + first["chop high"][:8],
        "kick": ["x..............."] * 7 + ["x.....x.x......."] * 17,
        "snare": [NO_HITS] * 7 + ["........o.o.x.xx"] + first["snare"][:8] + first["snare"][8:],
        "rim": ["..o...o...o...o."] * 8 + first["rim"],
    })
    return song


LOOMING_FRAMES = 7     # both boss takes run at the looming sketch's 129 BPM


def boss_song(song_id: str, title: str, note: str, plan: list[dict[str, list[str]]]) -> Song:
    """Lays sections end to end. A section names only the parts that play."""
    lengths = [len(next(iter(section.values()))) for section in plan]

    def line(name: str, empty: str) -> list[str]:
        return [bar for section, n in zip(plan, lengths) for bar in section.get(name, [empty] * n)]

    def melodic(name, patch, level_db, **more):
        return Track(name, patch, line(name, REST), level_db=level_db, **more)

    def drum(name, hit, level_db):
        return DrumTrack(name, hit, line(name, NO_HITS), level_db)

    return Song(
        song_id, title, "boss", note, LOOMING_FRAMES, sum(lengths),
        tracks=[
            melodic("bass", v.BASS_HEAVY, -3.0),
            melodic("gallop", v.BASS_HEAVY, -6.0, gate=0.7),
            melodic("brass", v.BRASS, -5.0),
            melodic("brass low", v.BRASS, -9.0),
            melodic("pad low", v.PAD, -16.0, ring_sec=0.5),
            melodic("pad high", v.PAD, -16.0, ring_sec=0.5),
        ],
        drums=[
            drum("heavy kick", v.kick(46.0, 0.26), -3.0),
            drum("heavy snare", v.snare(0.24), 3.0),
            drum("tom", v.tom(), -4.0),
            drum("kick", v.kick(50.0), -5.0),
            drum("snare", v.snare(), 1.0),
            drum("hat", v.hat(), 1.0),
        ],
    )


HEAVY_NAMES = {"kick": "heavy kick", "snare": "heavy snare"}
GALLOP_NAMES = {"bass": "gallop"}


def section(song: Song, start: int, end: int, rename: dict[str, str]) -> dict[str, list[str]]:
    return {rename.get(name, name): bars[start:end] for name, bars in bars_of(song).items()}


def song_boss_turns() -> Song:
    heavy, brave = song_boss_looming(), song_boss_heroic()
    return boss_song(
        "boss_turns", "Taking turns",
        "The heavy music stalks first, then the heroic tune breaks out, and they trade places.",
        [
            section(heavy, 0, 12, HEAVY_NAMES),
            section(brave, 0, 12, GALLOP_NAMES),
            section(heavy, 12, 16, HEAVY_NAMES),
            section(brave, 12, 16, GALLOP_NAMES),
            section(brave, 0, 8, GALLOP_NAMES),
        ],
    )


def song_boss_blend() -> Song:
    heavy, brave = song_boss_looming(), song_boss_heroic()
    d = "D2:3> -:3 D2:2 -:4 F#2:2 E2:2"
    a = "A2:3> -:3 A2:2 -:4 G2:2 E2:2"
    bm, _, g, em = bars_of(heavy)["bass"][:4]
    slow_drums = {HEAVY_NAMES.get(k, k): bars_of(heavy)[k][:8] for k in ("kick", "snare", "tom")}
    tune = {k: bars_of(brave)[k][:8] for k in ("brass", "pad low", "pad high")}
    drop = section(brave, 8, 12, GALLOP_NAMES)
    for name in ("kick", "snare", "hat"):
        del drop[name]
    drop.update({k: bars[:4] for k, bars in slow_drums.items()})
    return boss_song(
        "boss_blend", "Blended",
        "The heroic tune rides over the heavy, slow drums the whole way. The gallop joins later.",
        [
            section(heavy, 0, 4, HEAVY_NAMES),
            {**slow_drums, **tune, "bass": [bm, g, d, a, bm, g, em, a]},
            section(heavy, 8, 12, HEAVY_NAMES),
            section(heavy, 4, 8, HEAVY_NAMES),
            drop,
            {**slow_drums, **tune, "gallop": bars_of(brave)["bass"][:8]},
            section(brave, 12, 16, GALLOP_NAMES),
            section(heavy, 12, 16, HEAVY_NAMES),
        ],
    )


def song_boss() -> Song:
    song = song_closing_in()
    first = bars_of(song)
    song.id, song.title, song.bars = "boss", "Closing in, full length", 40
    song.note = ("Your sketch, then it goes quiet and stalks, comes back higher, "
                 "and piles up to a dead stop before it starts again.")
    home, evil, high = nag("B2", "F#3", "G3"), nag("C#3", "G3", "A3"), nag("E3", "B3", "C#4")
    top = nag("F#3", "C#4", "D4")
    stop = first["figure"][15]

    def step(root: str) -> str:
        return f"{root}:4> -:2 {root}:2 -:8"

    def walk(root: str, to: str) -> str:
        return f"{root}:4> -:2 {root}:2 -:4 {to}:2 -:2"

    answer = "-:8 G2:2> -:2 F#2:4>"
    stalk, run = "X...............", "X.....x.X.....x."
    kick_stop, fill, tick = first["kick"][15], first["tom"][15], first["rim"][0]
    extend(song, {
        "figure": [
            "B2:2> -:14", REST, "-:8 F#3:2< G3:2< F#3:2< -:2", REST, home, home, evil, "C#3:2> -:14",
            home, home, high, high, top, top, evil, evil,
            home, evil, high, top, top, top, top, stop,
        ],
        "deep bass": [
            "B1:4> -:12", "-:8 D2:2 -:2 C#2:4", "B1:4> -:12", answer,
            step("B1"), walk("B1", "D2"), step("C#2"), answer,
            step("B1"), walk("B1", "D2"), step("E2"), walk("E2", "G2"),
            step("F#2"), walk("F#2", "G2"), step("C#2"), walk("C#2", "D2"),
            step("B1"), step("C#2"), step("E2"), step("F#2"),
            walk("F#2", "G2"), walk("G2", "F#2"), "F#2:4> -:2 F#2:2 -:4 C#2:4", answer,
        ],
        "brass": [
            REST, "-:8 C#4:2< D4:2< C#4:4<", REST, "-:8 D4:2> -:2 C#4:4>",
            REST, "-:8 F#4:2> -:2 G4:4>", "-:8 C#4:8<", "D4:2> -:6 G3:2> -:2 F#3:4>",
            "-:8 F#4:2> -:2 G4:4>", REST, "-:8 G4:2> -:2 F#4:4>", "E4:6 -:10",
            "-:8 G4:2> -:2 A4:4>", REST, "-:8 A4:2> -:2 G4:4>", "G4:12> -:4",
            "F#4:2> -:2 G4:4> -:8", "-:8 G4:2> -:2 F#4:4>", "G4:2> -:2 A4:4> -:8", "-:8 A4:2> -:2 G4:4>",
            "F#4:2> -:2 G4:4> -:2 F#4:2> -:4", "G4:2> -:2 A4:4> -:2 G4:2> -:4", "G4:14> -:2", first["brass"][15],
        ],
        "kick": [stalk] * 4 + ["X.....x.X......."] * 3 + [first["kick"][7]] + [run] * 15 + [kick_stop],
        "snare": [NO_HITS] * 8 + ["....x.......X..."] * 8 + ["....x.......X..x"] * 7 + [NO_HITS],
        "tom": [NO_HITS] * 3 + ["............x.xx"] + [NO_HITS] * 3 + [fill] + [NO_HITS] * 7
               + ["............x.xx"] + [NO_HITS] * 7 + [fill],
        "rim": [tick] * 7 + [NO_HITS] + [tick] * 15 + [NO_HITS],
    })
    return song


TRACKS = [song_lobby, song_boss, song_versus]

# Not chosen, but the user wants to be able to revisit them ("i didnt think
# they were bad", 2026-12-30). Don't delete these or their builders.
RESERVE = [song_lobby_town, song_boss_relentless, song_boss_stomp, song_boss_looming, song_boss_heroic,
           song_boss_turns, song_boss_blend, song_versus_tense]

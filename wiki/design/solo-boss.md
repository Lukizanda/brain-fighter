---
type: design
description: Phase 24 (started 2027-01-02) — a private solo boss fight. The Boss Fight door offers Solo or Team up; Solo gives the player their own copy of the boss island, so nobody can walk in and turn a solo score into a team score. Load test first, then watchers, template, mode and door.
updated: 2027-01-03
---

# Solo boss fight

**Status (2027-01-02): stages 0 to 4 built and played once by the bot, start to finish. Left: two
players, a phone, the user's own playtest.**

> **Changed 2027-01-03:** team fights now run on private copies too, so "the shared arena" below no longer exists, and copies are built over frames instead of in one 57 to 143 ms step ([[design/team-gathering]]).

## Why

The solo ranking counts a win only if the fight had exactly one fighter
([[design/leaderboards]] § What counts). The Boss Fight door leads to one shared arena
that anyone may enter mid-fight, so a stranger who starts fighting turns a solo run into a team run.

## Decisions (user, 2027-01-02)

| Question | Decision |
|---|---|
| How | A private copy of the boss arena per solo player, chosen at the Boss Fight door |
| Server size | 20 players. The live place says 20 (`serverSize`, read 2027-01-02); `Players.MaxPlayers` in the saved place still reads 60 |

**Assumed, to be confirmed by the user:** a solo win in the shared arena still counts;
it is the same fight.

## Rules

- Same boss, island, points, clock and sudden death as the shared fight. A difference would make
  the two kinds of solo score unfair to each other.
- No queue and no wait. At the cap the door says so and still offers the shared fight.

## Facts that shape it

| Fact | Consequence |
|---|---|
| The island is 560 studs wide; `CELL_STRIDE_STUDS` is 500 | Copies would overlap. The boss needs its own, wider grid |
| `StreamingTargetRadius` is 1,024 | Near neighbours would also be sent to each player |
| `IslandReview` holds 658 objects, its art (`Workspace.IslandReviewArt`) 3,393 in a separate folder | A copy is about 4,050 objects, against 479 for the bot duel. Both parts must be copied |
| 8 volumes carry `WordKit`, 20 walls `FossilTable` | `WordKitWatcher` and `FossilWatcher` start only with the server, and templates with either are refused (`UNSUPPORTED_ATTRIBUTES`) |
| `BossService` runs one cycle per arena id | No change expected |
| Arena lighting and music read the mode key | A new mode key must be added to both tables |

## Stages

| # | Stage | Done when |
|---|---|---|
| 0 | Load test: copies of the island with a real boss each, no game code changed | Open time, server frame time, memory and client cost known; a cap chosen |
| 1 | Word kits and fossils work in arenas opened at runtime | Tests: a cloned key gate opens, a cloned wall frees its letter, closing leaves nothing behind |
| 2 | A boss template from the one authored island, and a grid that fits it | A template test passes; neighbours do not stream in |
| 3 | The solo mode: one seat, shared rules with `PvEBoss`, lighting, music, cap | A solo fight played start to finish; the score lands as solo |
| 4 | The door: Solo and Team up, the full message, both languages | Seen on desktop and phone |
| 5 | Two players | One solo and one in the shared arena at once, neither sees or hears the other |

## Stage 0 — load test (2027-01-02)

Play mode on the development PC, one client in the hub. Each copy was the island plus its art, with
the real `BossService` started by firing `RoundStarted`.

| Copies | Bosses alive | Time to open one | Average frame | Longest frame | Instance memory |
|---|---|---|---|---|---|
| 0 | 0 | | 16.7 ms | 37 ms | 126 MB |
| 1 | 1 | 56 ms | 16.7 ms | 19 ms | 127 MB |
| 5 | 5 | 56 ms | 16.7 ms | 19 ms | 128 MB |
| 10 | 10 | 58 ms | 16.7 ms | 22 ms | 130 MB |
| 20 | 20 | 57 ms (worst 61) | 16.7 ms | 23 ms | 135 MB |

- **Verdict:** go. No cap below the server's 20 players is needed on this evidence.
- **Opening one costs about 57 ms in one go** (37 clone and stamp, 2 move, 17 parent): a hitch of three
  to four frames for the whole server. Removing one costs 28 ms. A real opening is
  slower, see § As built.
- **Copies must be `Atomic`.** These were not, and the client in the hub held 296 objects of every far copy.
- **Not measured:** bosses with someone to fight, letters (no pools were opened), a real Roblox
  server, a phone. `Stats.HeartbeatTimeMs` read near zero throughout and is not trusted here.

## As built (2027-01-02)

| Thing | Owner |
|---|---|
| The template, copied from the scene island and its art at boot | `server/Arena/SceneTemplates`, sources in `ArenaInstancerConstants.SCENE_TEMPLATES` |
| A wider grid for it: 1,700 studs apart, so 1,140 from rim to facing rim | `ArenaInstancerConstants.TEMPLATE_GRIDS` |
| The mode: `PvEBoss` with one seat and an arena of its own | `Modes/PvEBossSolo`, named by `PvEBoss`'s `soloMode` |
| Key letters and fossils in arenas opened at runtime | `WordKitWatcher:watchPool`, `FossilWatcher:evaluateArena` |
| The door: `OffersSolo` published on the pad, action `solo` | `LobbyService`, `QueueRules.soloMode`, `PortalGui` |

- **One island to edit.** The template is a copy made when the server starts, so a change to the
  island reaches both fights. Nothing was added to the place file.
- **No cap below the server size.** A failed open shows "Couldn't open an arena. Try again."

**Seen in Studio, one client:** a mouse click on Solo, the intro, lighting and art in the copy, 20 of 20
fossils rolled, a gate opened by its key letters and re-sealed, the boss beaten in 48 s, 3,820 points
saved as a solo best, home again, and no arena, letter, boss or wall left behind.

**Known cost:** a real opening held the server for one frame of 143 ms (Studio, one client; press to
inside 0.17 s), and everyone on the server feels it. It also checks the template and fills the letters,
which the load test left out. Which part costs most was not measured. First things to try: check the
template once instead of at every opening, and build the next copy ahead of time.

**Not verified:** two players at once; a phone; how long the island takes to reach a player on a real
connection (`STREAM_TIMEOUT_SEC` is 3 s); the Spanish labels on screen.

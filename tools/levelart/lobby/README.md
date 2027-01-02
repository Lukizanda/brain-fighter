# Lobby (the hub): layout and art

The hub as a school entrance hall, in the school-gym theme the arenas wear. Read
[`../README.md`](../README.md) (tooling, how to run a file, conventions) and
[`../gym/README.md`](../gym/README.md) (the theme: palette roles, what reads as what)
first. This page adds what is different in the lobby.

## The picture

The hall a pupil walks into before PE. You arrive in the middle of a plank floor and
look straight at three big sets of double doors in the far wall, each with light
leaking round its edges: the ways into the game. Between you and the doors, letters
float over two marked practice courts, and a training dummy stands between each pair
of doors. Behind you is the school's front entrance. Cream walls, teal wainscot,
timber posts and trusses, pendant lamps, open sky through the roof. Tidy, chunky,
slightly oversized. Nothing broken, nothing grey, nothing that looks like a test.

A new player must be able to answer three questions in the first two seconds without
reading anything: where do I go (the doors), which door is which (each door looks
different), what can I do right here (letters overhead, a dummy ahead).

## Layout (`layout.luau`, the lead's file)

`layout.luau` arranges the gameplay parts in `Workspace.Lobby`. It is not art and
only the lead edits it. Floor top is y = 203. X runs west (-) to east (+).

| Thing | Where |
|---|---|
| Hall | 174 x 140. Wall centre lines at x -704 (west) and -530 (east), z -42 (south) and 98 (north); walls are 4 thick and 34 high, so the room inside is x -702..-532, z -40..96 |
| Doors (east wall) | Pads 18 (x) by 22 (z) centred at x -545: **Duel** z -14, **Boss Fight** z 28, **Bot Duel** z 70. Each `Portal_*` model has a `Pad`, two `Pillar`s (4 x 22 x 4, at pad z -9 and +9), a `Lintel` (top at +27) and a `Glow` |
| Spawns | Five pads round (-655, 28), facing east. 110 studs to the middle door |
| Practice bays | Letters float 8 to 24 studs over the floor in x -654..-590, z 44..84 (north) and z -28..12 (south). 12 letters each |
| Dummies | (-575, 4) and (-575, 52), on 12 x 12 plinths, facing west |
| Middle aisle | z 12..44, spawn to the Boss Fight door: nothing stands in it |

The Boss Fight door leads to the gym island (`IslandReview`) since 2026-12-25.

## The passes

Each pass is one file that builds into `Workspace.LobbyArt.<pass>` through
`ART.lobbyPass(pass, fn)`, which empties the folder, runs `fn(folder)` in one undo
waypoint and returns `ART.lobbyAudit(pass)`. **`problems: 0` is the done condition.**
Run order: `layout.luau`, then the passes in the order below.

| File | Pass | Owns |
|---|---|---|
| `shell.luau` | `Lobby_Shell` | Floor boards and painted lines (the centre circle under the spawn too), the north, south and west walls, the four corners, the roof trusses, lamps and their lights |
| `doors.luau` | `Lobby_Doors` | Everything east of x -584: the east wall, the three doors, the dummy stations |
| `dummy.luau` | none | The training dummies' padding; `layout.luau` runs it on both rigs, and the tutorial room clones one |
| `furniture.luau` | `Lobby_Furniture` | Free-standing pieces west of x -584: the front-entrance side, things along the north and south walls |
| `noticeboard.luau` | `Lobby_Noticeboard` | The two class noticeboards, on the north and south walls: frame, felt, three blank papers and pins each, and a collider up to the wall's top |
| `trophy_plates.luau` | `Lobby_TrophyPlates` | The sloped rail along the front of the trophy cabinet, a blank brass-edged card under each large cup, and its collider |

What a pass may do:

- Build art with `ART.prim` (and `ART.wedge`) into its folder. Group each object in a
  Model so the lead can find it.
- Hide a `Workspace.Lobby` part with `ART.lobbyHide(part)`. It keeps colliding.
  A pass never moves, resizes, renames, recolours, retags or deletes a lobby part,
  and never changes an attribute on one.
- Add invisible collision with `ART.lobbyCollide(parent, name, cf, size)` for a
  free-standing object a player would otherwise walk through. Keep them simple boxes.
- Add `PointLight` / `SpotLight` objects with `Shadows = false` (shell pass only).

## The tutorial door (`tutorial_door.luau`, pass `Lobby_Tutorial`)

The fourth door (2027-01-02, [`wiki/design/tutorial.md`](../../../wiki/design/tutorial.md)):
south wall, pad at (-680, -27) facing north, its sign mounted north. The file
makes `Workspace.Lobby.Portal_Tutorial` and dresses it, so it runs on its own;
`layout.luau` runs it at the end. It is told apart by one classroom door with a
round window, a timber surround with a blank chalkboard each side, and a
graduation cap over it. The pad is 49.7 studs from the nearest spawn pad. The room
behind it is [`../tutorial/`](../tutorial/).

## The noticeboards (`noticeboard.luau`, pass `Lobby_Noticeboard`)

The rankings ([`wiki/design/leaderboards.md`](../../../wiki/design/leaderboards.md)):
`Board_Weekly` on the north wall, `Board_AllTime` on the south wall. Each is 56 wide and
22 high, its bottom 3 over the floor, centred on the wall post at x -630. `shell.luau`
leaves out the two windows behind each. The papers are blank art.

**The game draws the text, and finds the boards by name** (`src/client/Leaderboards`):
the two models, and `Felt` and `Paper_1` to `Paper_3` in each. Rename one and its text
disappears. Moving or resizing a board is an edit to this file alone. `Paper_1` is the
reader's left.

## The trophy plates (`trophy_plates.luau`, pass `Lobby_TrophyPlates`)

The cabinet's three large cups each belong to one ranking, and the game writes the
all-time champion on the card below (`src/client/Leaderboards`). It finds `Card_1` to
`Card_3` by name; `Card_1` is the reader's left. The cabinet is `furniture.luau`'s: if it
moves, change `CABINET` in this file too.

## Rules

- **Palette roles only**, primitives or mesh props, deterministic, no tags, no attributes: as
  in `../README.md`. Use the `Gym*` roles plus `GateSeam` and `Crystal` (glass).
  `GymBrick` is for the Boss Fight door's surround only.
- **No readable letters, digits or letter-like marks.** The lobby has real letters
  floating in it. Signs are blank and notices carry grey rules, never letters; the door names are drawn by the game
  as floating signs over each door.
- **Reserved colours stay out:** letter red, green and blue (both palettes),
  wildcard gold, the boss's orange and violet. One exception: training cones are
  `GymCone`, traffic orange (user, 2026-12-29). Since 2026-12-30 the
  arena's cones use it too; both come from `ART.cone` in the prelude. A second:
  the trophy cabinet (user, 2027-01-02: all silver read as unfinished) has gold, silver
  and bronze cups, a brown leather ball and brass knobs. They are dull, small and
  behind glass. The island's trophy case has the same three metals, and the lobby's
  coat pegs the same brass.
- **The spawn is a basketball centre circle**: a thin white ring and halfway line on
  bare boards, with a small navy jump circle. No nested discs filling it and no dots
  round the rim: that version read as a flying saucer (user, 2026-12-29).
- **Glow means "way in".** `GateSeam` neon only on the three doors. `GymLamp` neon
  only on roof lamps at +30 or higher. Nothing else glows.
- **Padding means practice, and it is navy or teal vinyl with white seams.** Crash
  mats and wall pads mark the dummy stations and nothing else. Not the island's pale
  canvas (`GymMat*`): a plain pale slab reads as a grey placeholder box here (user,
  2026-12-25). For the same reason no piece is a single-colour pale or grey box: give
  it a seam, a trim or a frame. The dummies themselves are recoloured by
  `layout.luau` (navy body, pale head) and padded by `dummy.luau` (chest target, belt,
  straps, button eyes); the padding is welded on and never touches the hitbox.
- **Keep the air clear:** nothing between +7 and +26 over the floor inside the two
  practice bays, and nothing at all in the middle aisle. Roof trusses at +34 or
  higher, lamps no lower than +30.
- **Doors read as doors from the spawn, 110 studs away.** Chunky frames, strong
  value contrast with the wall, each door a different silhouette above the lintel.
- **Nothing passes through anything else** unless it is into a wall's blind side or
  the floor (the clipping rule, `../gym/README.md`).
- **Painted lines are flat meshes** (user, 2027-01-02: raised blocks looked like
  plates). `tools/meshart/props/lobby_court.py` owns the layout; to change it, edit
  and upload that. The sheets sit 0.02 over the boards, white and navy at one height,
  so the two never overlap.
- **No flicker:** two faces never share a plane. Separate other layers by 0.05 or more.
- **Budget:** shell 900 parts, doors 500, furniture 500.

## Not built yet

A wall for records and progress (needs saved player data). The tutorial door
took its place on the south wall (below).

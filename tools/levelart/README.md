# Level art kit (boss island)

Builders for the boss island's level art. The art is made of native Roblox
primitives, a few mesh props and built-in materials, and lives in the place file: the kit on a
showcase under `ServerStorage.DevContent.LevelArtShowcase`, and the dressed level under
`Workspace.IslandReviewArt` plus the changes the dress passes make to the greybox
parts of `Workspace.Arena.IslandReview`. These files are the source: re-running a
file rebuilds what it made, so review feedback is a file edit, not hand work in
Studio.

Nothing here is game code and nothing in the game requires it.

**To see the showcase,** drag `LevelArtShowcase` from `ServerStorage.DevContent` into
`Workspace`, and drag it back before you save. In `Workspace` every player downloads it
(moved out 2026-12-31). The builders find it in either place.

**Since 2026-12-24 the island wears the school-gym theme, not the rock one.** Its
rulebook, kits and dress passes are in [`gym/`](gym/README.md). The rock files below
(`kits/`, `dress/`) are **archived**: kept as the reference the gym files were modelled
on, and as the way back. The
tooling, conventions and designer rulings on this page apply to both.

## Files

| File | What it is |
|---|---|
| `run.luau` | The loader: runs one of these files by its path |
| `prelude.luau` | Palette, primitive helper, asset and breakable wrappers, damage / glyph / test-letter helpers, signs |
| `stage.luau` | The showcase floor strips and title boards |
| `kits/rocks.luau` | Cover, cores, spires, gates, cave |
| `kits/terrain.luau` | Floor, ridge, ledges, island underside |
| `kits/setpieces.luau` | Dais, overlook, pads, ready room, dressing |
| `kits/poi_ruins.luau`, `kits/poi_nature.luau`, `kits/poi_monuments.luau` | Points of interest: landmark pieces, all in `Kit_POI` |
| `vignette.luau` | A slice of the island assembled from the kits |
| `dress/rocks.luau`, `dress/terrain.luau`, `dress/setpieces.luau` | The dress passes: each puts one kit on the real island |
| `dress/lead.luau` | The lead's pass: hides the greybox's working volumes. Run it last |
| `dress/poi.luau` | Puts five showcase POIs on and around the island at `ART.POI_SPOTS`. Run after `dress/setpieces.luau` |
| `greybox/hazards.luau` | **Not art: gameplay parts.** The fall pits under the three exits (shelf, kill volume, invisible walls) and the ready room's walls. See § Fall pits |
| `greybox/bounds.luau` | **Gameplay parts.** Invisible walls to +50 over the walls of the two duel arenas, the bot duel template and the lobby, an invisible ceiling on each and on the boss island, and a plug in the rock well behind the cave. Run it after any change to those walls |
| `greybox/gate_ridges.luau` | **Gameplay parts.** The ridge beside the Stones, Spit and Overhang gates, 22 studs high so a sealed gate cannot be skipped; invisible walls over the gates and flush with the wall faces within 50 studs, so nobody can stand on those tops; and the three-step stair outside each (4.8, 10.5, 16.2) that lets a shut-out player back in. Its art is `gym/dress/gate_ridges.luau` |
| `greybox/reach_check.luau` | Read-only check: floods a level from its spawns with a Flame Cloak body (32 studs/s, 12-stud jump, air dash) and lists the falls, the spots with no way back, and how each high part is reached. Options flood one gate finely, or start from outside the gates. Run after any layout change |
| `dress/hazards.luau` | The fall pits' art (`Dress_Hazards`): fangs, jaw rim, underside. Run after `greybox/hazards.luau` |
| `dress/lighting.luau` | Local lights on the island (dais, cave, rim crystals). Run after `dress/setpieces.luau`. The sky, sun and haze are game code, not here: `client/Arena/ArenaLighting` |
| `loose_props.luau` | Makes the cones and dumbbells loose, so they can be kicked and blown about ([LooseProps](../../wiki/systems/LooseProps.md)). **Run it last, after anything that rebuilds `lobby/furniture.luau` or the island's floor scatter**, or those props go back to being fixed |
| `botduel/arena.luau`, `botduel/preview.luau` | The bot duel arena's layout (floor, cover, pads, letter zones, lamps), and a preview copy in the Workspace |
| `duel/dress.luau` | The two 1v1 duel arenas (`Workspace.DuelPads`): court, walls, windows, roof, home ends, exit door. Self-contained, with its own audit and undo (see its header) |

## Running a file

The folder is not in the game's Rojo project, so none of it ships. A second project
file, `levelart.project.json` at the repo root, maps it into Studio:

| Studio | Disk |
|---|---|
| `ServerStorage.LevelArt` | `tools/levelart/` |
| `ServerStorage.LevelArtRun` | `tools/levelart/run.luau` (the loader) |
| `ServerStorage.LevelArtPrelude` | `tools/levelart/prelude.luau` |

**Connect.** The Rojo plugin holds one connection at a time, so the art session takes
the game session's place while you build. Both servers can run together.

1. From the repo root: `rojo serve levelart.project.json --port 34873`.
2. In Studio's Rojo panel, disconnect the game project, set the port to `34873` and
   connect. The panel should list only the three `ServerStorage` items above. The
   project declares nothing else, so Rojo leaves the rest of the place alone.
3. When the art is built, disconnect, set the port back to `34872` and reconnect the
   game project. Game scripts do not sync while the art session is connected.
4. Delete the three `ServerStorage` items before you save the place, so the build
   scripts stay out of the `.rbxl`. Connecting again brings them back.

**Run a file.**

1. Save the file and give Rojo a second or two to sync it.
2. Check Studio is in **Edit** mode (`get_studio_state`). Another session may be
   running a playtest; the Edit datamodel does not exist during Play. Wait and try
   again. Never stop someone else's playtest, and never call `screen_capture` with a
   camera position while Studio is in Play: it moves the playing client's camera.
   Captures and code calls that overlap can leave the editor camera stuck on
   `Scriptable`; the lead resets it when the work is done (see
   `docs/agents/studio-and-playtests.md` § Editor camera).
3. Run a file with one `execute_luau` call on the Edit datamodel:
   `return require(game.ServerStorage.LevelArtRun:Clone())("kits/rocks.luau")`

`LevelArtRun` runs the named file with `loadstring` and returns what the file returns,
or the error with its line number. Rojo writes all three items; never edit them in
Studio. Every file starts with:

```lua
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())
```

The `:Clone()` is required: Edit mode caches `require` results across calls
([studio-mcp](../../wiki/reference/studio-mcp.md)).

## Conventions

- **Palette roles only.** A part's material and colour come from `ART.PAL[role]`.
  `ART.shade(role, delta)` may move a role's brightness by up to 0.06 for variation.
  A kit never writes a `Color3.fromRGB`. A new role is added to the prelude by the
  lead, not in a kit.
- **Primitives, or a mesh prop.** `Block`, `Ball`, `Cylinder`, `Wedge`, `CornerWedge`
  through `ART.prim`. A small prop may be a Blender mesh listed in `ART.MESHES` and
  placed with `ART.meshProp` ([`tools/meshart`](../meshart/README.md)); the training cone
  (`ART.cone`) is one. No unions. A mesh prop may carry an image
  texture (`SurfaceAppearance`) when it looks better and fits.
- **One asset = one Model** made with `ART.asset`, authored in the local space of the
  greybox box it stands for. The origin is the centre of that box's footprint at floor
  level. `GreyboxRef` is an invisible part of the box's exact size and the model's
  `PrimaryPart`, so the swap is `model:PivotTo(greyboxPart.CFrame)`.
- **Exception: a hall with players' cameras against the wall.** The camera stops only at parts that
  collide and are under 0.25 transparent. In `duel/dress.luau` the wall-line art collides for that
  reason; without it the camera sat behind a crest board.
- **Art does not collide.** `ART.prim` makes parts with `CanCollide`, `CanQuery` and
  `CanTouch` off. The greybox box stays the collision and raycast truth. Pass
  `collide = true` only where the rulings below say so.
- **No gameplay tags or attributes.** Art parts carry no CollectionService tag and no
  attribute the game reads (`ArenaId`, `MaxHealth`, `RegenSec`, `GateId`, …). One
  exception: `loose_props.luau` tags the props that can be knocked about.
- **Deterministic.** Use `Random.new(<fixed seed>)`, never `math.random`, so a re-run
  gives the same rock.
- **Stay in your strip.** `ART.ROWS[<row>]` gives each kit its Z line and X range.
- **Leave the rest of the place alone.** No changes to the Lighting service (the arena's look is `ArenaLightingConstants`; local lights go in `dress/lighting.luau`), Terrain,
  `Workspace.Arena`, the lobby or any script.

## Points of interest

A POI is a landmark with no greybox box of its own: an arch, a tower, a fallen head.
It is made with `ART.poi` instead of `ART.asset`, lands in `Kit_POI` on the stage's
POI strip, and differs from a kit asset in three ways.

- **It brings its own collision.** The art still does not collide. Each POI carries 1
  to 8 invisible boxes named `Collide_<n>`, made with `ART.proxy`: the greybox a
  designer would have drawn. They are the only colliding parts in the showcase.
- **`footprint`** is the box the whole piece fits in (its `GreyboxRef`).
- **`placement`** says where it may stand, and is stored on the model as
  `PoiPlacement`: `rim` (on the ridge ring), `outside` (beyond the ring, on its own
  floating islet), `playfield` (inside the ring: nothing above +12, lanes and letter
  bands clear) or `hub` (lobby, ready room, another level: no arena rules).

Designer's rules for POIs (2026-11-19):

- **No tan.** `Letterstone*` means breakable cover. Ruins and monuments are cut
  `GateStone` with `Cliff` / `Bedrock`.
- **No readable letters**, no letter-like runes, no SurfaceGuis. Letters are gameplay.
- **Nothing hovers on the boss island** and no floating piece is cube-like: it would
  read as a letter block or the word ward.
- **No Light objects**, no glowing eyes, glow only as `GateSeam` strips or `Crystal`.
- **Proxies on `rim` and `outside` pieces**: no top a player could step onto from the
  ground (a step is about 7 studs) and no overhang to shelter under, because a perch
  the boss cannot path to is a safe spot. `hub` pieces may be walkable.

**On the island.** `ART.POI_SPOTS` in the prelude holds the designer's measured
placements (pivot = the `GreyboxRef` centre in world space, yaw about +Y), and
`dress/poi.luau` (`Dress_POI`) clones each one there with `ART.placePoi`. Every spot is
on or beyond the ridge ring, out of reach, so the clone's `Collide_` proxies are
dropped and nothing on the island gains collision. A spot with `replaces = "Crystals"`
takes a rim crystal cluster's slot: `dress/setpieces.luau` counts that slot but builds
nothing there, so the other clusters do not move. Order: set pieces, then POIs, then
lighting.

**Seating.** A POI is built on the flat stage; the ridge is not flat. After placing,
`ART.seatPoi` sinks the piece to the median ground height under its base, then fills
what is still open with rock footings: a leaned block plus a wider skirt under each
base part that has ground within 10 studs, and one rock outcrop under the whole piece
(tapering to a point) if any base part is over open air or a deeper drop. The footings
are `Footing_*` parts inside the POI model. A spot's `sink` sinks it further; the geode
uses it to sit half buried. Check a seated piece from outside the ring as well as from
the playfield: the gaps show from outside.

## Dressing the island

The kits make assets on the showcase; the dress passes put them on
`Workspace.Arena.IslandReview` (its ready room was removed 2026-12-30). Run a pass like any other file:
`return require(game.ServerStorage.LevelArtRun:Clone())("dress/rocks.luau")`. It
returns its audit. Run the kit a pass draws from first: a pass clones what is on the
showcase.

A pass never moves, resizes, renames, re-tags or deletes a greybox part. Through the
prelude it may do four things, each recorded on the part so the pass can be undone:

| Helper | What it does |
|---|---|
| `ART.place(pass, kit, asset, part, opts)` | Clones a showcase asset, stretches its `GreyboxRef` to the part's box and lays it over the part. The part is hidden and stays the collision. `opts.turn` (0 / 90 / 180 / 270) faces the asset; `opts.at` / `opts.size` give the box when it is not the part's own (a Cylinder on its side) |
| `ART.adopt(pass, kit, asset, wall, flip)` | For a `BreakableWall`: the greybox part takes the asset Body's material and colour and gets clones of its `Deco_` / `Seam_` children. The game client tints and fades those with the wall |
| `ART.skin(pass, part, role)` | Gives a greybox part a palette role and leaves it visible |
| `ART.hide(pass, part)` | Makes a greybox part invisible; it still collides and answers raycasts |

Bespoke art is built with `ART.prim` into `ART.dressFolder(pass)`, which is
`Workspace.IslandReviewArt.<pass>`: outside `Workspace.Arena`, so no arena scan walks
it.

- **Re-running a pass is safe.** `ART.dress(pass, fn)` undoes the pass first, runs it
  in one undo waypoint and returns `ART.audit(pass)`.
- **`ART.undress(pass)` puts the greybox back**: the pass's folder and the wall
  children it added go, and every part it claimed gets its original colour, material
  and transparency from the `ArtOrig*` attributes. Undress all four passes and the
  island is the greybox again.
- **One owner per part.** A part claimed by one pass (`ArtPass`) cannot be touched by
  another; the helper errors.
- **`problems: 0` in the audit is the done condition.** It checks that art is anchored,
  does not collide, answer queries or touch, carries no tag and no `ArenaId`, that wall
  children are named `Deco_<n>` / `Seam_<n>` and number at most 16, and that no fitted
  clone is stretched outside 0.6 to 1.6 on an axis.
- **`ART.undressed()`** lists the greybox parts that are still visible and unclaimed.
- Greybox names repeat (three `Cover_10`), so a pass works from `ART.greybox(prefix)`
  and part sizes, never from a name.

## Fall pits

`greybox/hazards.luau` is the one file here that makes gameplay parts. It builds, inside
`Workspace.Arena.IslandReview`, a pit under each exit (`EXITS` at the top of the file
holds the three footprints) and, in the ready room, an invisible wall on each rail:

| Part | What it is |
|---|---|
| `Pit_Floor_<Exit>` | The shelf, top at -40. Collides; `dress/hazards.luau` skins it |
| `Pit_Kill_<Exit>` | A clone of the island's `DeathZone`, lying on the shelf, top at -30 |
| `Fall_Collider` | Clones of a `Ridge_Collider`: two side walls and a far wall to +70, joined to the ridge's collider ring, plus low walls under the island |

- Everything it makes carries `GreyboxPass = "Greybox_Hazards"`. A re-run deletes those
  parts and rebuilds them, so a layout change is an edit to `EXITS`.
- A side wall must meet a run of `Ridge_Collider`; the file errors if its line passes
  through a gap in the ring.
- **The walls stop block-tap rays** (a colliding part always answers raycasts, whatever
  `CanQuery` says), which is why they stand 24 studs past the furthest ledge.
- `Dress_Hazards` art: no fang top above -30 (the kill volume's top), nothing above -12.
  `Fang` and `FangDark` are the pits' roles and are used nowhere else.
- After changing the layout, re-run the containment check in
  [boss-arena.md § Fall containment](../../wiki/design/boss-arena.md).

## Designer rulings (digest)

From the senior designer consultation of 2026-11-18. The full record, including which
rulings the user has not yet confirmed, is in
[boss-arena.md § Level art](../../wiki/design/boss-arena.md). Heights are studs above
the floor top.

**Safety.** No CollectionService tags and no `ArenaId` on anything in the showcase: a
part tagged `BreakableWall` without an `ArenaId` joins the shipped arena.

**Collision.** The greybox boxes stay the collision and raycast truth. Art is
anchored, `CanCollide`, `CanQuery` and `CanTouch` off (`ART.prim` does this).
`CanQuery` off matters: block taps raycast without `RespectCanCollide`.

**Envelope.** The visible shape stays within 1 stud of the greybox box on every side
that faces the playfield, and must not leave a collision face uncovered by more than
1 stud. Tops: +0.5 / -1 for low cover and cores; +-2 for tall cover, spires and ridge
masses.

**Breakables** use `ART.breakable`: a visible `Body` at the exact greybox size with up
to 12 direct children named `Deco_<n>` (tinted and faded with the body) or `Seam_<n>`
(glow, faded only). Children reach at most 1 stud outside the box and never cover the
glyph square: centred on the two broad faces, side 0.7 x min(face width, face height).

**Revised after the dressed island (2026-11-18).** Tall cover and spires: the 1-stud
envelope stands up to +12; above +12 decoration may reach 3 studs outside the box and
the top +3. Exit markers: up to +11 over the mass top, no part more than 3 studs in
front of the gate's boss-facing face or inside its central 14 studs. Ridge mass tops:
+-3. The arrival mark carries no neon and no reserved hue. The Grass material renders
mint green beside letter green: the floor is the `Soil` role, and `Turf` is not used on
anything a letter is read against.

**Colour.** Large surfaces S <= 25%, anything in the playfield S <= 35%, floor value
30-45%. Reserved, and absent from the palette: letter red, green, blue and wildcard
gold in both palettes, bomb-burst orange-red, the boss's orange and violet. Plum is the
dais only. Neon only on gate seams and dais runes, as strips at most 0.4 wide.
A player must tell apart at a glance: breakable (warm-grey, light, Sandstone/Rock),
core (cold, dark, Basalt), gate (cut stone, light in the seams), ridge (rough Slate),
floor (flat, dark).

**Silhouettes.**

| Class | Greybox | Keep |
|---|---|---|
| Low cover (breakable) | 10-22 W x 6.5-8 H x 8-11 D, sunk 1 | Top height, flat-ish climbable top, glyph faces |
| Tall cover (breakable) | 12.5 x 17.5 x 10.5, sunk 1 | Not climbable: no step under 7 studs on its sides |
| Spire (breakable) | 13-14 x 36-44 x 9-9.5, sunk 1 | Height +-2, not climbable, a cap of at most 3 |
| Core (permanent) | 14-22 x 6.5-8 x 10-11, sunk 1 | Same height and climbability as low cover |
| Ridge lip | top +3 to +6, 20-70 long, 6-9 thick | Top <= +6: open sky over about 45% of the rim |
| Ridge mass | top +12 to +25, 6-47 long, 6-11 thick | No climbable route over the top |
| Ridge gate (breakable, regenerates) | 4 x 18 x 19.4-21.1 | Flat boss-facing face; central 14 x 14 kept clear for three key letters |
| Cave plug (breakable, regenerates) | 17 x 14 x 3 | Flat face; central 10 x 10 kept clear for four key letters |
| Overhang slab (breakable floor) | 34 x 3 x 30, top -4 | Flat walkable top |
| Cave outcrop | 40 x 36 shell, roof +14 to +18, rocks to +30 | Chamber 32 x 28 x 14 inside, the mouth, the lane to the plug |
| Overlook shelf | 30 x 16 x 22 | No way back up: no step under 7 studs on its faces |
| Stones | cylinders 14 / 11 / 16 across, tops +4 / +1.5 / +3, 7-stud gaps | Gaps and tops within 0.3 |
| Spit | ramp 22 x 24.5, mid 15 x 22, tip 9 x 21; tops -2.5 / -5 / -5 | No railing; narrows to the tip |
| Dais | radius 22, flush | Radius exactly 22 (Ground Slam's reach) |

**Air space.** Nothing, colliding or not, in the letter bands (+18 to +28 over open
ground, +14 to +22 over the centre) or in the lanes from the boss point to each gate
and the cave plug. No trees, banners or crystals inside the ridge ring. Tall dressing
only on the outward faces of ridge masses (at most 3 above the mass top), on the
underside, and as floating rocks outside the ring.

**Floor.** The walkable collision stays flat. Inlays and trim raised at most 0.2;
tufts and pebbles at most 1.5 tall; none within 24 studs of the centre.

**Tells.** Gates and the plug say "sealed, but it opens": cut stone unlike the natural
ridge, light leaking through the seams, a clear carving face. The three exits are
each marked by one silhouette on the ridge mass beside the gate, never in the lane:
Spit a single leaning blade rock, Stones a cairn of three, Overhang a split boulder.
The cave reads from outside as a dark mouth with leaning jambs and a lintel.

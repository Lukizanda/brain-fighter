# School-gym theme (boss island)

The boss island re-themed as a school sports hall, to match the bot duel arena
(`ServerStorage.ArenaTemplates.BotDuel`), which the user picked as the look of the
game on 2026-12-24. This page is the theme's rulebook. The tooling (connecting
`levelart.project.json`, the run command) and the designer's gameplay rulings are in [`../README.md`](../README.md) and all
still apply: read that page first. Where this page and that one disagree about a
*look* (rock, stone, plum), this page wins. Where they disagree about a *rule*
(collision, envelope, air space, reserved colours), that page wins unless a line
below says "changed".

## The picture

A school sports hall with no roof skin, floating in the evening sky. A plank court
with painted lines, cream walls with a teal wainscot and timber trim, bench rows
between the wall bays, open timber trusses with pendant lamps overhead, sky and
sunset through the gaps. Everything is chunky, clean and slightly oversized, as in
the bot duel arena. It is a tidy school hall where a giant Brain has moved in, not a
ruin: nothing is broken, mossy, cracked or weathered unless the game broke it.

The layout does not change. Every greybox part keeps its place, size, tags and
collision. Only what the player sees changes.

## Reference: the bot duel arena, as measured

| Piece | Material, colour | Role here |
|---|---|---|
| Floor | WoodPlanks #b08c66 | `GymFloor` |
| Walls, 16 high | SmoothPlastic #beae92 | `GymWall` |
| Wainscot, floor +1.4 to +6.1, 0.2 proud | SmoothPlastic #6c8e88 | `GymWainscot` |
| Skirting 0.9 high, plinth | Wood #625040 | `GymTimberDark` |
| Rail at +6.9 (0.6 high), wall cap 0.8 high and 0.6 wider than the wall, ribs 1.2 wide every 40 studs, corner posts, trusses 0.8 x 1.2 | Wood #927456 | `GymTimber` |
| Sign boards and the door lintel | SmoothPlastic #2c3a54 in a timber frame | `GymPaint` |
| Cover screens | Fabric #586776 | `GymVinyl` |
| Pendant lamp: cord, shade (cylinder 2.8 across), glow disc | #625040, #7a9a96, Neon #ffe2aa | `GymTimberDark`, `GymLampShade`, `GymLamp` |
| Court lines | white, thin | `GymLine` |

Wall recipe, bottom to top: dark skirting, teal wainscot panel, timber rail, cream
wall, timber cap. A timber rib breaks a long wall every 30 to 40 studs. Use it on
everything that is "a wall".

## What the player must read at a glance

Same five classes as before, new looks. This table is the heart of the theme.

| Class | Look | Roles |
|---|---|---|
| **Breakable** (cover, spires, the Overhang slab) | **Padding.** Pale canvas crash mats and padded columns: the lightest things in the hall. Rule for the player: *if it is padded, it breaks* | `GymMat`, `GymMatLight`, `GymMatDark` |
| **Permanent cover** (cores) | **Slate-blue vinyl on dark steel**: foam plinth blocks, ball cages, a scorer's bench. Dark and cool. Same colour as the bot arena's screens | `GymVinyl`, `GymVinylLight`, `GymSteel`, `GymSteelLight` |
| **Gate** (three ridge gates, the cave plug) | **Shut doors with light round the edges.** Pale double doors in a navy frame; the store's pale roller shutter. Sealed, but it opens | `GateDoor`, `GateShutter`, `GymDoorDark`, `GymPaint`, `GateSeam` |
| **Rim** (ridge lips and masses) | **The hall's walls and benches.** Wall bays in the wall recipe; bench rows where the ridge is low | `GymWall*`, `GymWainscot`, `GymTimber*`, `GymSteel*`, `Crystal` (glass) |
| **Floor** | **The court.** Plank boards with painted lines, a grain-free border outside | `GymFloor*`, `GymRunoff`, `GymLine`, `GymPaint` |

Nothing permanent is pale canvas. Nothing breakable is slate-blue or timber. No
padding on walls.

## Translation table

Sizes and the "keep" column are in `../README.md` § Silhouettes. Asset names are
fixed so the dress passes can find them.

### Kit_GymCover (`gym/kits/cover.luau`, strip `ART.ROWS.GymCover`)

| Asset | Greybox class | What it is |
|---|---|---|
| `Cover_Low_A` … `_F` | Low cover, breakable | Stacks of crash mats, each different: a square stack, a folded concertina mat, two stacks, a landing wedge on a stack, rolled mats, very fat mats. Half-round edges, a dark piping line at each seam. Carry handles on the short ends only, and layers beside the glyph square nearly flush: handles on dark front panels made it look like a desk with drawers. Flat climbable top |
| `Cover_Low_A_Cracked`, `_Critical`, `_Ghost` | Review only | `Cover_Low_A` with `ART.damage` applied and test glyphs, as `kits/rocks.luau` does |
| `Cover_Tall_A`, `_B` | Tall cover, breakable | Padded posts, the same family as the spires. Not climbable |
| `Spire_A`, `_B`, `_C` | Spire, breakable | One continuous padded post, like goalpost padding: a bolster up each corner, school-teal straps (`GymWainscot`) wrapping it, a soft cap. No ledges, and no stacked rolls: those read as marble capitals |
| `Core_A`, `_B`, `_C` | Core, permanent | Slate-blue vinyl foam plinths on a dark steel frame; a steel ball cage with vinyl sides (no balls in reserved colours); a scorer's bench with a vinyl front |
| `Gate_Ridge` | Ridge gate, breakable | Double doors. The Body is the door slab in pale timber (`GateDoor`, 2027-01-02; flat `GymDoor` read as a grey slab). The boss-facing central 14 x 14 is one smooth face for the key letters. A navy frame (`GymPaint`) and a timber lintel as `Deco_`; `Seam_` light (`GateSeam`) leaking along the top and both sides of the door leaves, every strip backed by navy at least 0.3 wider each side. No middle seam (changed 2026-12-24: the short pieces above and below the key square read as stray ticks). No dark joint pieces above or below it either (removed 2027-01-02, same reason). Push bars or kick plates only outside the key square |
| `Gate_CavePlug` | Cave plug, breakable | The store's shutter: one flat face of pale planks (`GateShutter`), a guide channel each side, the same seam rule |

Breakables use `ART.breakable` with `bodyRole = "GymMat"` (gates: `"GateDoor"`, `"GateShutter"`), at
most 16 `Deco_` / `Seam_` children (`ART.MAX_WALL_CHILDREN`; raised from 12), 1 stud outside the box (3 studs above +12 on
tall cover and spires), nothing over the glyph square.

### Kit_GymHall (`gym/kits/hall.luau`, strip `ART.ROWS.GymHall`)

| Asset | Greybox class | What it is |
|---|---|---|
| `Floor_Swatch` | Floor | A 60 x 60 sample: `GymFloor` boards with a few `GymFloorDark` boards, `GymLine` lines, the `GymRunoff` border, and test letters in both palettes at +20 (`ART.letterBlock`) |
| `Ridge_Lip_A`, `_B`, `_C` | Ridge lip (top +3 to +6) | Bench rows: two or three tiers of timber seat planks on dark steel frames, ends closed with a cream panel. One variant is a low wall: wainscot and timber cap only |
| `Ridge_Mass_A`, `_B`, `_C`, `_Small` | Ridge mass (top +12 to +25) | Wall bays in the wall recipe, a rib at each end. Variants: plain; with a row of high windows (`Crystal`) in timber frames; with wall bars (a timber ladder frame flat on the wall); with a backboard and hoop (board `GymLine` with a `GymPaint` square, rim and bracket `GymSteel`, **no orange**). Inside each tall bay a hidden dark core fills the greybox box so nothing is see-through |
| `Ridge_Marker_Spit` | Exit marker | One tall thin thing: a flagpole with a slate pennant (`GymVinyl`) |
| `Ridge_Marker_Stones` | Exit marker | Three big medicine balls in a pyramid (`GymVinyl`, `GymWainscot`, `GymMatDark`) |
| `Ridge_Marker_Overhang` | Exit marker | A folded trampoline stood on edge: two leaning halves, steel frame, dark bed |
| `Ledge_Stones` | The Stones | Three round podium drums: timber sides, a `GymVinyl` pad on top. Diameters, tops and gaps exact |
| `Ledge_Spit_Ramp`, `_Mid`, `_Tip` | The Spit | A springboard run: timber deck boards on a steel frame, narrowing to the tip. No railing |
| `Ledge_Return` | Return blocks | Timber plinth steps |
| `Overhang_Slab` | Overhang slab, breakable floor | One giant landing mat: `ART.breakable`, `GymMat`, strap bands and a darker edge as children. Flat top |
| `Island_Underside` | Underside | The slab the hall stands on: a `GymConcrete` slab, dark steel joists, a few hanging ducts and pipes, tapering toward the middle |
| `Rim_Strip` | Rim strip | The court's edge: a timber kerb over the concrete slab edge |

### Kit_GymSet (`gym/kits/setpieces.luau`, strip `ART.ROWS.GymSet`)

| Asset | Greybox class | What it is |
|---|---|---|
| `Dais_Boss` | Dais, radius 22, flush | The centre circle: a `GymPaint` disc with a `GymLine` ring whose **outer edge is at exactly radius 22** (Ground Slam's reach), a thin ring inside, and a brain emblem on a pale disc with four arcs and two spokes. No letters, no star, no plum, no neon. Raised at most 0.2 |
| `Overlook_Shelf` | Overlook, 30 x 16 x 22 | A spectators' gallery: a wall block in the wall recipe with a timber balustrade on top, and the arrival mark as a pale `GymLine` inlay. No step under 7 studs on its faces |
| `Cave_Outcrop` | Cave, 40 x 36 shell | The equipment store: a built block in the wall recipe with a flat timber-capped roof, a dark doorway (timber jambs, a blank navy lintel board), mats and a vaulting box stacked on the roof up to +30. Chamber 32 x 28 x 14 and the lane to the plug stay clear |
| `Pad_Entry`, `Pad_Return`, `Pad_Spawn` | Pads | Keep each footprint. A steel ring on a navy disc; the glow keeps its `Pad*` role |
| `Dressing_Floor` | Floor scatter | Court-line fragments and marks (inlays up to 0.2), orange training cones (`ART.cone`, `GymCone`) and dumbbells up to 2.5 tall. No loose balls: letter blocks are glass orbs. None within 24 studs of the centre |
| `Roof_Truss` | New: no greybox | One roof bay: a timber truss (bottom chord, top chord, diagonals) spanning 120 studs, a post at each end, four pendant lamps hung from it. Built at **+48 or higher** over the floor; lamps no lower than +40. `shadow = false` on every part. The dress pass tiles it across the hall with posts landing on ridge masses |
| `Floodlight` | Rim crystal slot | A floodlight mast for the rim: a steel pole, a bank of lamp heads (`Crystal` glass, no neon). No Light object: lights are a later pass |
| `PaperPlane_A`, `_B` | Floating rock slot | Giant folded paper planes (`GymMatLight`, wedges) to drift outside the ring. Nothing cube-like |

## Rules changed for this theme

- **Roof (new).** Trusses and lamps may cross the ring, at +48 or higher only (the
  letter bands end at +30). Lamps hang no lower than +40. No part of the roof casts
  a shadow. `GymLamp` is used nowhere else.
- **Wall fittings.** On a ridge mass, a fitting that starts at +12 or higher
  (backboard, hoop, window frame, lamp bracket) may reach 3 studs toward the court.
  Below +12 the 1-stud envelope stands. Wall bars lie flat on the wall, inside 1 stud.
- **Floor.** WoodPlanks grain follows each part's own axes, and the island floor is
  96 wedges turned every way. The court is therefore drawn as non-colliding board
  slabs laid on the floor, top at most 0.2 above it, all with the same axes; the
  wedges under them are skinned `GymRunoff` (SmoothPlastic, no grain) and show as
  the border. The walkable collision stays the wedges.
- **Plum, runes, moss, cracks, rubble: gone.** No rock roles in a gym kit.

## Rules that did not change (the ones a gym tempts you to break)

- **No readable letters, digits or letter-like marks anywhere.** No scoreboard
  digits, no jersey numbers, no text on boards, no X and O on a tactics board, no
  H-shaped goalposts. Letters are gameplay. Boards are blank; a clock face has ticks
  and hands. No SurfaceGuis in a kit.
- **Reserved colours stay out:** letter red, green and blue in both palettes,
  wildcard gold, bomb-burst orange-red, the boss's orange and violet. So: no orange
  basketballs or hoop rims, no brass or gold
  (except the cups in the two trophy cases and the lobby's small fittings), no red fire extinguishers,
  no green exit signs, no yellow tape. Use the palette roles and nothing else.
- **Neon** only as `GateSeam` strips on gates (at most 0.4 wide) and `GymLamp` discs
  at roof height.
- **Air space:** nothing in the letter bands, the boss lanes or the 40 studs in front
  of a gate. No ropes, rings, banners or nets hanging into the court.
- **Art does not collide**, carries no tags and no game attributes, and uses
  `ART.prim` or `ART.meshProp` only. Palette roles only: a kit never writes a
  colour.
- **Deterministic:** `Random.new(<fixed seed>)`.

### Kit_GymPOI (`gym/kits/poi.luau`, strip `ART.ROWS.GymPOI`)

Landmarks, made with `ART.poi` and `kit = "Kit_GymPOI"`. Each has its own concrete
plinth built in, so `ART.seatPoi` (rock footings) is not used.

| Asset | Old spot | What it is |
|---|---|---|
| `POI_ClockTower` | Beacon | A clock tower on its own floating concrete base; dials have ticks and hands, no digits |
| `POI_GoalFrame` | Broken arch | A giant goal with a rib net behind, on the wall by the Stones |
| `POI_Grandstand` | Colonnade | Three bench tiers under a canopy, by the arrival point |
| `POI_TrophyCase` | Geode | A glazed cabinet with a silver, a gold and a bronze cup, on the wall by the Overhang |
| `POI_SchoolBell` | Colossus head | A giant bell on its side in a concrete outcrop, beside the Spit |

## Dress passes (`gym/dress/`)

Run a kit before the pass that draws from it. Order: cover, set pieces, landmarks,
then hall (it trims its walls and benches round the others), then pits and lights
(they read the hall's underside, the roof and the floodlights). After any re-run,
run `gym/clip_check.luau`: solid objects may touch, lean or sit on each other, but
none may pass through another's visible surface, except into concrete or the blind
inside of a wall. `dress/lead.luau` (`Dress_Lead`, hides the working volumes) is shared
with the rock theme and stays on.

| File | Pass | Covers |
|---|---|---|
| `cover.luau` | `Gym_Cover` | 20 breakable covers, 8 cores, three ridge gates, the cave plug |
| `hall.luau` | `Gym_Hall` | Floor wedges (skinned `GymRunoff`) and the court boards and lines, 34 ridge segments, exit markers, drums, springboard, return steps, the Overhang mat, rim kerb, underside |
| `gate_ridges.luau` | `Gym_Hall` | Run after every `hall.luau`: the wall bay and the two upper steps beside the Stones, Spit and Overhang gates (`../greybox/gate_ridges.luau`), and cuts the corner posts back to the ends of that bay |
| `setpieces.luau` | `Gym_SetPieces` | Centre circle, gallery, store and its stacked plinths, ready-room pads, floor scatter, paper planes, floodlights, the roof (six truss lines along world X, 44 apart; a post only on a wall bay, a hanger bracket elsewhere) |
| `poi.luau` | `Gym_POI` | The five landmarks. Its spot table is in the file, not `ART.POI_SPOTS` |
| `hazards.luau` | `Gym_Hazards` | The three pits: sharpened pencils on a dark concrete shelf, the slab's broken edge round them |
| `lighting.luau` | `Gym_Lighting` | Floodlights, the store, the centre circle (white, in place of violet), six pendants. No light near a breakable |

To go back to the rock look: `ART.undress` every `Gym_*` pass, then run the old
`dress/` files in the order `../README.md` gives.

## Sky

The place has one sky, so the hub, the duel pads and the island share it. It lives in
the place file (`Lighting.Sky`), not in a script.

- **Look:** a painted gradient by height only: cream at the horizon, the wainscot's
  grey-green above it, slate blue overhead, slate haze below. No stars.
- **Textures:** painted by [`tools/sky/make_gym_sky.py`](../../sky/make_gym_sky.py)
  (colour stops at the top of the file). Uploaded 2026-12-24: side
  `rbxassetid://114822238745244` (all four side faces), up
  `rbxassetid://124941206443815`, down `rbxassetid://126008630460945`.
- **Clouds:** `Workspace.Terrain.Clouds`, cover 0.5, density 0.2, colour (250, 240, 224).
- **Way back:** the old sky is `ServerStorage.Sky_Default`. Move it into `Lighting`
  in place of `Sky` and delete the `Clouds`.
- The skybox also tints everything it lights, so changing a colour stop changes how
  the mats and walls render.

## Not built yet

A lighting preset of its own: the island still uses `BossDusk`.

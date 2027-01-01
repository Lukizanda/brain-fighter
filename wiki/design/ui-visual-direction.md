---
type: design
description: The UI style guide (decided 2027-01-02: Toy Box with the scoreboard accent) — an audit of today's programmer-art HUD with evidence, what the top Roblox games do, three directions with mockups (Toy Box, Classroom, Arcade Sharp), the recommendation (Toy Box), the foundation every option shares (one HudTheme module replacing ~40 scattered literals), rough stages and the decisions needed.
updated: 2027-01-02
---

# UI visual direction

**Status: decided, built 2027-01-02** (the phase table in [[design/build-plan]] has what is left to see)**.** The user asked (2027-01-02) for the UI, still programmer art,
to be brought up to the standard of the top Roblox games, and for a few style
options to choose from before a full overhaul. From the three below they chose
**A, Toy Box, with the scoreboard accent** (the LED look for the round timer
and the duel score only). Two rules came with the pick: the mockups' overlaps
are to be fixed in the build, and **the screen must not crowd**: the player
has to see and tap the letter blocks, so the centre stays clear and no
element grows its footprint. Fredoka One is a font Roblox ships (the boss
intro already uses it), so nothing needs baking. The overhaul is
[[design/build-plan]] Phase 19; § The foundation and § Rough stages below are
the plan, and this page is the style guide.

Related: [[systems/HUD]] (what exists and how it is built),
[[concepts/BuilderConfigLayout]] (the pattern every element follows),
[[design/ArtDirection]] § UI (one line, "iterating"), [[design/game-page]]
(the thumbnails and icon, which already carry a look), [[design/spell-vfx]]
("chunky toy magic", the VFX direction).

## Where we are

Read from `src/shared/Hud/*Config.luau` and one live capture of the hub
(`nimbalyst-local/mockups/assets/hud-current-2027-01-02.jpg`).

**What is good and stays.** The architecture. Every element is a Builder +
Config + LayoutManager triple, every colour and size is already a named
constant, and the HUD scales from one reference height. That means the
overhaul is a *restyle through the configs*, not a rebuild. The information
design is also sound: the three spell circles with tier rings, the buffer row,
the reserve band on a held charge, the below-T1 grey-out. Keep all of it.

**What reads as programmer art.**

| Finding | Evidence |
|---|---|
| No shared visual language. Each element picked its own dark grey, radius and stroke. | Panel backgrounds: `22,22,26`, `20,20,25`, `20,24,34`, `25,25,30`, `15,15,20`, `22,24,30`, `18,10,16`, `30,30,35`, `40,40,50`, `8,8,14`. Corner radii: 3, 4, 5, 6, 8, 10, 12, 18 px plus 0.25, 0.3 and 0.5 scale. |
| Two type voices that never meet. The HUD is Gotham; the boss intro and speech bubble are Fredoka One on cream. | 38 `GothamBold`/`Gotham`/`GothamMedium`/`GothamBlack` sites, 1 `RobotoMono`, 1 `FredokaOne` (`BossIntroConfig`, reused by `BossDialogueConfig`). |
| Flat translucent fills with no outline, so elements melt into the gym's cream walls and pale floor. | In the capture the three empty spell circles at the right are barely visible against the wall; the empty buffer tiles are grey squares on grey vinyl. |
| No affordance hierarchy. The one button that matters most, ABSORB, is a dim grey pill that looks disabled. LEAVE, the gear and DASH are the same grey. | `MemorizeButtonConfig.DISABLED_COLOR` vs `ACTIVE_COLOR`; capture. |
| Text is small for a phone audience. | Labels at 11–14 px at the 1080 reference; `AttributeBarConfig.TEXT_SIZE = 11`, `GameStateConfig.STATS_TEXT_SIZE = 11`. |
| No iconography anywhere. The only image is an empty `ImageButton`. | `DashButtonBuilder` sets `Image = ""`. Warnings use emoji glyphs. |
| The brand already exists and is not on screen. | The icon, the three thumbnails and the how-to card use one rounded display face, white and gold on navy, a dark outline on every letter. The speech bubble uses the same face on cream. The HUD uses none of it. |

## What the top Roblox games do

Across the current top of the charts (Pet Simulator 99, Adopt Me, Grow a
Garden, Brookhaven, Blox Fruits for the casual end; Rivals, BedWars for the
competitive end) the HUD conventions are consistent and worth copying:

- **One display face**, heavy and rounded, with a dark stroke and a drop or
  bottom shadow on every headline. Body copy in a plain sans.
- **Outlines on everything.** A 2–4 px dark stroke around every panel and
  button is what keeps UI legible over a bright, busy world. Nothing is flat
  translucent grey.
- **Bevelled buttons**: a gradient body, a darker bottom edge 4–8 px tall,
  and a press animation that collapses the edge. Primary = saturated gold or
  green, secondary = grey or the panel colour, destructive = red.
- **Saturated panel colour**, usually navy or deep purple, rarely black.
- **Icons beside labels**, often icons alone on mobile.
- **Motion**: pop-in with overshoot, idle pulse on the thing you should press,
  a shake on refusal. (This project already has most of these tweens.)
- **Big type**: the smallest text on screen is about 16 px at 1080.

## Three directions

Each mockup shows the same composition over today's live capture (boss bar,
timer, leave and settings, buffer row, health, ABSORB, the three spell
circles, DASH, the mind-full line) and, under it, the results card, a boss
warning, the Professor's speech bubble and the kit (type, swatches, button
recipe, tile recipe). The mockups are local files, not in git:
`nimbalyst-local/mockups/ui-style-{a-toy-box,b-classroom,c-arcade}.mockup.html`.

### A. Toy Box (recommended)

Chunky cartoon. Fredoka One with a 4 px ink stroke for every number and
label, navy gradient panels with a 3 px outline and a 6 px bottom edge,
glossy coloured spheres for the spell circles, gold for the one thing to
press, cream cards for results and speech. The buffer tiles copy the letter
block itself: dark face, coloured frame, white letter.

- **For:** it is the brand the thumbnails, the icon and the speech bubble
  already use, so the page and the game finally match. It is the look the
  under-16 audience knows from the games they already play. It builds with
  `UIStroke`, `UIGradient`, `UICorner` and one extra Frame per button for the
  edge; no image assets except icons. Highest contrast on the gym's pale
  walls.
- **Against:** the least distinctive of the three; the game looks like its
  neighbours on the chart. The identity has to come from the Professor, the
  letter blocks and the colour system, which is where it should come from.

### B. Classroom

The UI is made of what is in a school gym. An LED scoreboard for the timer
and the boss's health, ruled paper with tape for cards and toasts, chalk on a
slate board for the Professor, wooden letter tiles with the colour as a felt
underside and a point value in the corner, sticker buttons with a degree of
tilt, a red-pen PASS stamp on the results.

- **For:** no other Roblox game looks like this; it commits fully to the
  gym theme the arenas were rebuilt around and to the Professor. The
  scoreboard is a genuinely better timer and boss bar than a panel.
- **Against:** three type voices (rounded display, LED digits, handwriting)
  is one more than a HUD can carry, and handwriting is the first thing to
  fail on a phone. Needs drawn assets: an LED digit set, a paper texture, a
  tape sprite, a stamp. White paper over cream walls needs heavy outlines to
  separate. Highest cost and highest risk to legibility.

### C. Arcade Sharp

Competitive styling. Gotham Black italic caps (Roblox's Gotham is
Montserrat), charcoal glass slabs skewed ten degrees with one white edge,
neon accents that glow, segmented health, arc gauges for mana.

- **For:** cheapest to build (no images at all, every shape is a Frame);
  flatters the duel mode; reads "esports" to older players.
- **Against:** the worst fit for a cute professor, an under-16 audience and
  the thumbnails already made. Neon on bright gym walls only reads with a dark
  glass backing behind everything, which hides more of the world. The speech
  bubble loses its character to fit.

### Side by side

| | A. Toy Box | B. Classroom | C. Arcade Sharp |
|---|---|---|---|
| Matches the game page and icon | Yes | Partly (the Professor yes, the type no) | No |
| Fits under-16 | Yes | Yes | Less |
| Legible on pale gym walls | Best | Needs heavy outlines | Needs dark backing |
| Distinctive | Low | High | Medium |
| Image assets needed | Icons only | LED digits, paper, tape, stamp, icons | None |
| Build cost (restyle through configs) | Medium | High | Low |
| Risk | Generic | Readability, scope | Tone mismatch |

**Recommendation: A, with B's best idea borrowed.** Take Toy Box as the
system, and use the LED scoreboard from Classroom for exactly two surfaces
that are *about the gym*: the round timer and the duel score. That gives the
HUD one voice with one themed accent, keeps the thumbnails honest, and stays
buildable from primitives.

## The foundation every option shares

Whichever direction wins, the first stage is the same and is worth doing on
its own.

1. **One `HudTheme` module** in `src/shared/Hud/` that owns the palette
   (ink, panel, panel-edge, card, gold, text, muted), the type scale (display,
   label, body, numeral with a minimum of 16 px), the radius scale (three
   values and pill), the stroke scale (three values) and the bevel recipe.
   Every `*Config.luau` reads from it; the ~40 per-file literals go. This is
   also what makes a future theme switch or a high-contrast mode a one-file
   change, the same way `Colors.tint()` already works for the letter palette.
2. **Three shared builders**: `HudPanel` (outline, gradient, edge),
   `HudButton` (primary / secondary / destructive, press animation, disabled
   state, optional icon) and `HudLabel` (display text with the stroke). Today
   each element draws its own.
3. **An icon set** (as built: the door and the gear, drawn from Frames, with no upload; the attack warnings keep their emoji). The plan was a set uploaded once through Open Cloud (gear, door, timer,
   heart, eye, brain, star, lightning, the three spell school marks). Emoji
   glyphs go.
4. **A type floor** of 16 px at the 1080 reference, checked on the phone
   preset in the Device Simulator.

## Surfaces to restyle

From [[systems/HUD]] and `src/client/UI/`, in the order a player meets them:
hub portal signs and confirm panel, settings gear and panel, buffer row,
health bar, ABSORB, spell circles, DASH, mind-full line, round timer, boss
bar, boss warning card and pointer, charge warning, bomb progress, kill feed,
nameplates, damage flash, death screen, results card, scoreboard, bot duel
tip, boss intro bars and captions, speech bubble, cutscene skip, place
prompt, leave button, localized world signs. Twenty-eight. The speech bubble
and intro already match direction A and would be the reference, not the work.

## Rough stages (for the plan, once a direction is picked)

| Stage | What | Size |
|---|---|---|
| 1 | `HudTheme`, the three shared builders, icons uploaded, type floor | 1 day |
| 2 | The fight HUD: buffer, health, ABSORB, spell circles, DASH, mind-full, timer, boss bar, warnings | 1–2 days |
| 3 | Cards and modals: results, death, scoreboard, bot duel tip, settings, portal panel | 1 day |
| 4 | World-anchored: nameplates, portal signs, speech bubble and intro brought onto the theme | 0.5 day |
| 5 | Phone pass in the Device Simulator, a listening-and-looking playtest with the user, the Spanish strings re-checked for width | 0.5 day |

Every stage ends with a capture on the gym wall and on the dark duel floor,
since contrast on both is the test the current UI fails.

## Decisions needed

1. Which direction: A, B, C, or A with the scoreboard accent.
2. Whether the display face is Fredoka One (already in the game) or the user
   wants to see one alternative (Luckiest Guy and Bangers are the other two
   Roblox-bundled faces in this family).
3. Whether icons are worth an upload round now, or the first pass ships
   text-only buttons and icons follow.

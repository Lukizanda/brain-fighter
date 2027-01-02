---
type: design
description: The Roblox game page — name, genre (Puzzle > Word), description, icon, three thumbnails and four badge icons, all in marketing/game-page/ as files to upload by hand. Made 2026-12-26 from Studio captures; nothing uploaded yet. Also the polished Brain model the images show (ported to the boss in the game 2026-12-29), the upload checklist and how to rebuild the images.
updated: 2026-12-29
---

# Game Page — copy, icon, thumbnails, badges

Release-plan item 7 in [[design/build-plan]]. The page's copy and images are
finished and sit in `marketing/game-page/`. **Nothing is uploaded.** The user
uploads by hand, or approves each upload first.

The text to paste is in `marketing/game-page/copy-sheet.md`. This page records
what was decided, why, and how to upload and rebuild.

## What was decided

| Item | Decision |
|---|---|
| Name | **Brain Fighter**, unchanged. The user still has to search Roblox for name clashes; fallback `Brain Fighter: Spelling Battles`. |
| Genre | **Puzzle > Word** (user, 2026-12-26). Education also fits but has no subgenres and children seldom browse it. Changeable once every 30 days. |
| Description | 952 of 1000 characters, `copy/description.txt`. The first line (145 characters) is the search snippet. Says plainly it is an English spelling game; has a line for parents. |
| Icon | The **polished Brain** on gold (user, 2026-12-26): the boss as a professor, with a mortarboard, a silver-white mustache and a dark outline. `icon/icon.png`. Five options without the Brain were made and not picked (`icon/options/`). |
| Thumbnails | Three (user, 2026-12-26): boss fight, duel, how to play. The first two are the home-page pair. The lobby shot was not picked and is kept as `thumbnails/spare-lobby.jpg`. |
| Badges | Brain Beater, Duel Winner, Seven Letters, Team Brainstorm (user approved names and icons, 2026-12-26). The badge code does not exist yet. |
| Video | Not for the first listing. Make one after the Phase 15 effects are seen in a real fight and the sounds are heard. Shot list in the copy sheet. |

The 2026-09-20 drafts are gone. They said "shoot letter blocks" (blocks are
tapped), "first to 3 kills" (one defeat wins, and the page avoids "kills"),
left out the bot duel, and named genres that were wrong.

## Rules the images follow

The audience is under 16 from the start, so the images follow Roblox's
guidelines for icons and thumbnails shown to everyone:

- No avatar attacks another. Casters hold a glowing orb; no spell is in flight
  toward an avatar.
- No weapons. This matters twice over because the boss arena is a school
  sports hall, and the guidelines name weapons in or near schools.
- Captions sit near the top. Roblox draws the player count over the bottom.
- The Brain is the one risk: the guidelines rule out "horrifying characters",
  with exposed organs as an example. It is a cartoon with big eyes and no gore.
  If an image is rejected, change the Brain image first.

## The polished Brain

The user planned to rework the boss, so the icon could not rest on the boss as it
was. They asked for a polished Brain that the boss polish pass can reuse.
`tools/polished_brain.luau` builds it from primitives, on BrainBody's layout
(two lobes, core, cerebellum, stem, two eyes, facing -Z):

- Wrinkles all the way round each lobe, so the halves close into one brain. A
  first version left the inner and lower faces bare and read as hollowed out.
- White eyes with dark pupils and a glint, in place of the yellow neon balls.
- Silver-white brows and a big mustache. A smile was tried and dropped: it did
  not read small, and a curve that dips and comes back up reads as a smile, so
  the mustache sweeps down from the middle. Navy hair was rejected.
- A navy mortarboard with a gold tassel hung from the raised corner, clear of
  the lobes.
- A dark outline round the face features and round the body, from two
  `Highlight`s. The user asked for it because the white had no framing.

**A second opinion, not adopted.** A senior-artist session reviewed the icon
the same day and built an alternative: tube-shaped folds, the cap tipped to
show its top, a groove between two lobes, a two-part mustache, and a heavy
outline cut from a second flat-colour ("matte") capture. The user compared the
three versions and kept the first icon. The alternative is in
`marketing/game-page/review/` (`polished_brain_artist.luau`,
`make_candidate.py`, `compare.png`) for the boss polish pass to draw on. Its
critique of the kept icon still stands as known weaknesses: the folds are
chains of beads, the outline is about 2 px, and the gold tassel sits on gold.

**It is the boss in the game (2026-12-29).** The look was ported to the real
boss ([[systems/Boss]] § The professor look), so the page shows the game as it
is and **no reshoot is required**. Four differences, all small at image size:

- Four glowing neuron balls circle above the cap in the game, tied to the brain
  by thin beams. The images have none.
- The eyes, brows and mustache stand a little further forward, so the eyes
  bulge from the side. From the front the two look nearly the same.
- Since 2027-01-02 the game's folds are Blender meshes ([[systems/Boss]] § The
  professor look); the page's images still show the older ellipsoid folds. The
  "no reshoot" call above was made before that and has not been revisited.
- The outline is drawn by the same two `Highlight`s. An earlier version of this
  page said Roblox skips them at low graphics quality; in Studio they still draw
  at the lowest level. Not checked on a phone.

If the images are ever reshot, capture the real boss instead of
`polished_brain.luau`.

## How the images were made

Every block and room is a Studio capture of the real game: blocks from
`LetterBlocks.spawn`, the lobby, the boss gym and a clone of the bot duel
arena. The Brain is the polished model above. Scenes are posed in Edit mode in a
temporary `workspace.__MarketingTemp` folder, which is removed afterwards. The
place is never saved with it.

| File in `marketing/game-page/tools/` | Does |
|---|---|
| `polished_brain.luau` | Paste into `execute_luau` (Edit) first. Builds `__MarketingTemp.BrainMaster` and returns the icon shot. |
| `studio_scenes.luau` | Paste into `execute_luau` (Edit). Builds the scenes and booths, with a copy of `BrainMaster` wherever the Brain appears, and returns each shot's camera and look-at point. Not synced by Rojo. |
| `stitch.py` | The viewport is 934×631, so a 1920×1080 frame is four narrow tiles from one camera position. `plan` prints the tile look-at points; `build` joins them. |
| `compose.py` | Crops, grades, adds captions, frames and badge rings. Writes `icon/`, `thumbnails/`, `badges/` and the `previews/` sheets, and fails if a thumbnail is not 1920×1080 or is 3 MB or more. |

What a reshoot needs to know:

- **Block faces draw one frame late.** Capture each scene once before the
  capture that counts ([[reference/studio-mcp]]).
- **Never capture while Studio is in Play**, and take the playtest lock.
- **Check for other sessions' preview models.** A `PREVIEW_BotDuel` with
  visible letter zones sat on the template's position during the shoot, so the
  duel scene was moved 3000 studs along Z.
- R15 rigs from `CreateHumanoidModelFromDescriptionAsync` have
  `AnimationConstraint` joints with no writable `C0`. Arms are posed by turning
  the anchored arm parts about the shoulder.
- The images show no HUD and no spell effects. The orbs stand in for the
  charge orb. The "7" on the Seven Letters badge is set by hand; the game has
  no digit blocks.

## Upload checklist

Paths are from the Creator Hub docs as read on 2026-12-26. All of it is in the
Creator Dashboard, under the game.

- [ ] **Search Roblox for the name** and decide whether to keep it as is.
- [ ] **Description**: the game's description field (in Studio, Publish
      Settings → Game Details) → paste `copy/description.txt`.
- [ ] **Icon**: Configure → Places → the start place → Icon → upload the
      512×512 file.
- [ ] **Thumbnails**: Configure → Places → the start place → Thumbnails.
      Upload the three in order on the Experience Detail Page tab, with the alt
      text from the copy sheet. Add 1 and 2 on the Home Page tab.
- [ ] **Genre**: Publish Settings → Game Details → Puzzle > Word.
- [ ] **Audience**: Publish Settings → Manage Audience. Needs a verified
      account with 2-Step Verification, the full content questionnaire, and the
      fee or a qualifying subscription. Answer the questionnaire from the game
      as it is: cartoon magic, no blood.
- [ ] **Badges**, once the badge code exists: the game's ⋯ menu → Create
      Badge, four times, with the names and descriptions from the copy sheet.
      Five a day are free. Put the ids where the badge code reads them.
- [ ] **Devices**: computer, phone and tablet on; console and VR off.

Icon and thumbnails can also be set through Open Cloud
([[reference/open-cloud]]). The rule stands either way: no upload without the
user's approval of that upload.

## Still open

- The description says nothing about blocked rude words, saved progress or
  badges. Add a line for each when it ships.
- "Seven Letters": make the description match the code (exactly 7, or 7 and
  more).
- The video, after the effects and sound passes.

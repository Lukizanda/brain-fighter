---
type: design
description: Review (2027-01-02) of every uploaded mesh the game uses, and whether each would gain from its own image texture. One yes (the crash mat), seven maybe (school bell, three Inferno flames, three padded vinyl props), 23 fine flat. Includes how tinting works on a MeshPart and what a texture costs here. The crash mat, pommel horse, vaulting box and backpack were fixed the same day with built-in materials; the Inferno flames got a colour image; the bell stays flat.
updated: 2027-01-02
---

# Texture review

It covers the 28 level props in
`ART.MESHES` ([`tools/levelart/prelude.luau`](../../tools/levelart/prelude.luau)) and the
three flame meshes. Rule applied: [[design/ArtDirection]] § Level art, "textures where they
earn it". Professor Brain was done by another session and is not assessed.

**Result, of 31 models: one yes, seven maybe (in three groups), 23 no.** Most props already have a texture of sorts: the
built-in Fabric, Wood and Metal materials show knit, grain and sheen up close. What looks
bare is large, smooth and close to the player, and only the crash mat is all three.

## What was done (2027-01-02)

The user picked all five suggestions, then agreed to leave the bell.

| Pick | Result |
|---|---|
| Crash mat | **Done without a texture.** `Leather` gives creases and mottling, so no image is needed |
| Pommel horse, vaulting box top | **Done:** `Leather` in place of Fabric |
| Backpack body | **Done:** `Fabric`, matching its pockets |
| Inferno flames | **Done:** one image on all three shapes, so a flame is one part where it was two or three ([[design/spell-vfx]] § Inferno and Blizzard on modelled shapes) |
| School bell | **Left flat.** The preview looked good upright, but the wear hardly shows from the mouth side, which faces the island |

A piece in `ART.MESHES` can now carry its own `material`. Previews come from
[`tools/meshart/texture_looks.py`](../../tools/meshart/texture_looks.py).

The rest of this page is the review as first written.

## Yes

### 1. Crash mat

| | |
|---|---|
| Where | Under the two lobby target dummies, and under the dummy in the tutorial room (3 copies) |
| How close, how often | 10 to 25 studs. In view from the lobby spawn, and the centre of the tutorial |
| Now | 12 studs of plain navy SmoothPlastic beside a grained floor. The biggest blank surface near the player |
| A texture would add | Soft shading in the two folds and along the piping, sag creases, stitching, pale scuffs where people land |
| Grey and tinted? | Yes. Only the navy body (`GymPaint`) needs it. Piping, corners and handles stay flat |
| Cost | Unwrap one mesh, one 512 grey image, one mesh re-upload |

**Try first, no upload:** set the body to the built-in `Leather` material. It may be enough.
Compare flat, Leather and textured side by side in Studio before uploading anything.

Navy is dark, so a shading-only image can only make it darker. Paint the plain surface mid
grey, leave the scuffs white, and brighten the tint to match.

## Maybe

### 2. School bell
- **Where:** a landmark about 19 studs across beside the boss island, seen in any boss round
  from across the floor (looked at from 45 studs), and a small one over the Boss Fight door.
- **Now:** smooth dark metal with pale bands. Up close on the island it looks glossy and new,
  though it is meant to be a fallen bell.
- **Would add:** tarnish in the grooves, a worn bright rim, a crack, scrapes on the side it
  landed on. No lettering: letters are gameplay.
- **Grey and tinted:** yes for shading and wear. Green tarnish would need real colour; skip it.
- **Cost:** unwrap the body, one 1024 image, one mesh re-upload. The texture replaces the Metal
  material, so the sheen needs metalness and roughness maps too. That makes it the dearest here.
- **Why not yes:** it stands outside the play area and players are watching the boss.

### 3. Inferno flames (lick, fork, blaze)
- **Where:** the red top spell, close and large, but only for a moment per cast.
- **Now:** judged from the render and the code, not seen in play. Each flame is two or three
  flat-coloured copies nested inside each other: red tips, orange, yellow foot.
- **Would add:** one smooth yellow-to-red fade up the flame, and perhaps one part where there are now two or three.
- **Grey and tinted:** no. Yellow to red is a change of hue, so it needs real colour. One
  small 256 image could serve all three meshes.
- **Catch:** `FlameMesh` builds its parts while the game runs, and a game script cannot set a
  `SurfaceAppearance` image. `MeshPart.TextureID` can be set while the game runs, and the
  fade needs no tint, so that is the way in.
- **Why not yes:** the flames are new and still uncommitted in another session. Judge them in
  play first.

### 4. Padded vinyl: pommel horse, vaulting box top, tufted wall pad
- **Where:** lobby walls. One horse, one box, six wall pads in two frames beside the boss door.
- **Now:** the horse and box top are Fabric, which looks like knitted wool on gym vinyl. The
  wall pad is SmoothPlastic, and its modelled dimples already catch the light well.
- **Would add:** seams, button creases, wear on top of the horse.
- **Recommended instead:** try the built-in `Leather` material on the horse and box top. Only
  if that fails, bake a grey image, one 512 shared by both. Leave the wall pad alone.

## No

| Prop | Live copies | Why it is fine |
|---|---|---|
| Hooded coat, varsity jacket | 2 + 2 | Fabric already shows a knit at 8 studs |
| Backpack | 1 | Small. Its body is SmoothPlastic beside Fabric pockets: **switch it to Fabric** |
| Duffel | 2 | Fabric reads well; straps and piping are modelled |
| Sneaker | 2 | Under 2 studs, in a cubby |
| Locker | 6 | Vents, hinges, handle and plate are modelled, and the metal paint catches light |
| Water cooler | 1 | All its detail is modelled |
| Practice ball | 21, plus one large over a door and 3 in the tutorial | The seams are modelled; recoloured per ball |
| Training cone | 41 | Clean toy shape; the stripe is its own mesh |
| Rope coil, rope pile | 2 + 1 | The twist is modelled and the Fabric grain suits it |
| Springboard | 1 | Small; Wood grain already shows |
| School chair | 1 | Wood grain; one copy behind the reception desk |
| Trophy cup | 8 | Behind glass |
| Pennant | 3 | High up; a plain flag reads best from afar |
| Mortarboard | 1 | Roof height over the tutorial door; the shape is the sign |
| Pendant shade | 68 in the place, 12 more in arena templates | Roof height, outshone by its own lamp |
| Floodlight | 3 | Island edge, far off |
| Pencil tip | 113 | At the bottom of the pits, about 40 studs down. Pale and plain on purpose: it means lethal |
| Dummy base | 3 | Small, and the crash mat under it is what looks bare |
| Desk bell, folded towel, sports bottle | 1 each | Tiny |

**Not seen up close in Studio:** the school chair, desk bell, sports bottle and floodlight
(judged from renders, materials and a distant view), the tutorial room's copies, and the
flames in motion.

## Left out
- **Dev only:** the copies in `ServerStorage.DevContent` (`LevelArtShowcase`, `PREVIEW_BotDuel`).
- **Not ours:** the R15 body parts on the target dummies and NPC rigs are Roblox's own meshes.
- **Brain session's work:** `Workspace.TMP_BrainShade`, its temporary comparison.

## How it would be built
Checked against the Roblox docs on 2027-01-02.

- **Use a `SurfaceAppearance` with a grey `ColorMap`, and tint with `SurfaceAppearance.Color`.**
  The docs say the tint multiplies the image, and that near-white greys tint strongest.
  Tinting costs no performance, and one image can serve every colour.
- **Recolouring moves.** The tint does not use `MeshPart.Color`, so `ART.meshProp` would have
  to set `SurfaceAppearance.Color` for a textured piece.
- **`AlphaMode`:** an image with no transparency needs nothing special. `TintMask` tints only
  where the image is opaque, which would let one mesh hold both a tinted and a fixed colour.
- **Not `MeshPart.TextureID`:** its page describes no tint. `VertexColor`, which the Brain
  uses, belongs to `SpecialMesh` and is not on a MeshPart.
- **The image replaces the built-in material's look.** Texturing a Fabric, Wood or Metal piece
  gives up the grain it has now. This is the main reason for so many noes.
- **No prop has a UV layout today.** All exported files hold only positions and normals. So
  every texture also means unwrapping in Blender, a new mesh upload and new ids in
  `ART.MESHES`. Normal maps would need tangents as well.
- **Image size:** the docs suggest 256 for about 5 studs, 512 for 10 and 1024 for 20.

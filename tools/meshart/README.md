# Mesh props

Small props modelled by script in headless Blender, for shapes Roblox primitives
cannot make cleanly (tapers, rolled rims, bevels). Architecture stays primitives
([ArtDirection](../../wiki/design/ArtDirection.md)).

```bash
bash tools/meshart/build.sh training_cone
```

Writes to `build/meshart/` (gitignored, rebuilt from source):

| File | For |
|---|---|
| `<prop>.glb` | The upload |
| `<prop>.json` | Triangles, and each part's size and centre in studs |
| `<prop>.png` | Preview render; its colours are only for the preview |

## Adding a prop
Add `props/<prop>.py` with `MAX_TRIS`, `PREVIEW_RGB` (a colour per role, for the
preview only) and `build()`, which returns `{palette role: object}`. Helpers are in `meshkit.py`:
`lathe`/`spin` for turned shapes, `loft` and `pillow` for soft ones, `block` for bevelled boxes,
`sweep` along `arc`/`curve` for tubes and straps. `solids` and `finish_all` open and close one mesh per role.
The preview looks at the front, which is Roblox -Z.

- Author in studs, +Y up, origin at the middle of the underside.
- One mesh per palette role, coloured from `ART.PAL`. An image texture is allowed when it
  looks better and fits ([ArtDirection](../../wiki/design/ArtDirection.md) § Level art).
  Keep it grey and let Roblox colour it, so one upload serves every colour. The Brain's
  is the example: `python tools/meshart/brain_looks.py` bakes his shading and renders him
  flat, shaded and in other colours.

## Getting it into the game
1. Copy the `.glb` to `build/sfx/upload/`, the folder Studio lets the agent upload
   from. Uploads are permanent, so look at the preview first.
2. Upload it with `open_cloud_invoke` as a `Model`, and insert it into
   `ServerStorage.DevContent` to read each part's `MeshId`. Scale and up axis arrive
   right (1 glTF unit = 1 stud); colour is dropped and yaw is arbitrary, which is fine.
   The importer also turns the mesh data half round, which `build.py` undoes.
3. Rename each mesh: the importer calls every one "mesh", whatever the model is called.
   `PATCH /assets/v1/assets/<mesh id>?updateMask=displayName`, multipart, with the body
   `{"request":{"assetId":"<mesh id>","displayName":"Training Cone - Stripe"}}`. Name it
   `<Prop> - <Part>`, saying what the part is, not its palette role. After a fix makes new
   meshes, name those too and add `(old v1, unused)` to the ones they replace.
4. Add the ids, sizes and centres to `ART.MESHES` in `tools/levelart/prelude.luau`,
   place the prop with `ART.meshProp`, and delete the inserted copy.

Notes:
- Upload each prop once: copies only batch when they share a mesh id.
- To fix a prop, `PATCH` its asset instead of uploading a second one. The insert tool
  then returns the old version from cache: load the new one with
  `InsertService:LoadAssetVersion(InsertService:GetLatestAssetVersionAsync(id))`, and
  put its new mesh ids in `ART.MESHES`.
- Look at every prop in Studio. Blender's preview draws both sides of a face, Roblox one.
- A new mesh takes a moment to appear, so an empty first screenshot is not a failure.

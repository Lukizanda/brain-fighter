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
preview only) and `build()`, which returns `{palette role: object}`. Helpers are in `meshkit.py`.

- Author in studs, +Y up, origin at the middle of the underside.
- One mesh per palette role, no textures. Colour stays in `ART.PAL`.

## Getting it into the game
1. Copy the `.glb` to `build/sfx/upload/`, the folder Studio lets the agent upload
   from. Uploads are permanent and need the user's approval.
2. Upload it with `open_cloud_invoke` as a `Model`, and insert it into
   `ServerStorage.DevContent` to read each part's `MeshId`. Scale and up axis arrive
   right (1 glTF unit = 1 stud); colour is dropped and yaw is arbitrary, which is fine.
   The importer also turns the mesh data half round, which `build.py` undoes.
3. Add the ids, sizes and centres to `ART.MESHES` in `tools/levelart/prelude.luau`,
   place the prop with `ART.meshProp`, and delete the inserted copy.

Notes:
- Upload each prop once: copies only batch when they share a mesh id.
- To fix a prop, `PATCH` its asset instead of uploading a second one. The insert tool
  then returns the old version from cache: load the new one with
  `InsertService:LoadAssetVersion(InsertService:GetLatestAssetVersionAsync(id))`, and
  put its new mesh ids in `ART.MESHES`.
- Look at every prop in Studio. Blender's preview draws both sides of a face, Roblox one.
- A new mesh takes a moment to appear, so an empty first screenshot is not a failure.

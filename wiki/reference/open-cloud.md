---
type: reference
description: Roblox Open Cloud as tested here — API keys stop working without notice (regenerate), uploaded Decals only resolve through rbxthumb:// URLs, and imported meshes must be renamed after upload
updated: 2027-01-02
---

# Roblox Open Cloud

**Verified against:** Open Cloud Assets API v1, 2026-04/05 (weapon-icon pipeline). **Official docs:** https://create.roblox.com/docs/cloud/open-cloud

## "Invalid API Key" with a key that used to work

Symptom: any `apis.roblox.com/...` call via `x-api-key` returns `HTTP 401 {"errors":[{"code":0,"message":"Invalid API Key"}]}`, even though the value in `.env` hasn't changed since the last successful call.

Workaround:
1. Go to https://create.roblox.com/dashboard/credentials → **API Keys**.
2. Click the existing key → **Regenerate** (or create a new one; the required scope is `asset:write`).
3. Paste the new value into `.env` as `ROBLOX_OPEN_CLOUD_API_KEY=<value>`, replacing the old line.
4. Re-run the failing call.

The underlying cause isn't worth chasing at this project's cadence: the value the dashboard hands back seems to have a short lifetime even when the key is set to never expire. Regenerate when it stops working. Never commit the key.

## Naming uploaded assets

Every upload gets a name a person can recognise in the inventory: models, meshes, images and sounds.

- **The file you upload:** set `displayName` in the `POST /assets/v1/assets` request. Use plain words, `Gym Locker`, not the file name.
- **Meshes inside a model:** these can't be named beforehand. The importer makes one Mesh asset per mesh and calls each one "mesh", whatever the model is called (seen 2027-01-02). Rename each straight after the upload, as `<Model name> - <Part>`, saying what the part is: `Gym Locker - Door and Body`.
- **How:** `PATCH /assets/v1/assets/<id>?updateMask=displayName`, multipart, body `{"request":{"assetId":"<id>","displayName":"..."}}`, scopes `asset:read` and `asset:write`. Only the name changes; the id stays the same.
- **Length:** keep names to 50 characters. A 54-character name got `200 OK` but never applied; the error only shows in the operation.
- **Check:** read the names back with `GET /assets/v1/assets/<id>`, or `MarketplaceService:GetProductInfo(id).Name` for many at once.
- **Replaced meshes:** add `(old v1, unused)` to the name.

## Uploaded Decals need `rbxthumb://`

A PNG uploaded with `POST /assets/v1/assets` and `assetType="Decal"` returns an asset id that does **not** resolve as `ImageLabel.Image = "rbxassetid://<id>"`. `IsLoaded` stays false indefinitely, even after `ContentProvider:PreloadAsync` and minutes of waiting. The same id **does** resolve as:

```
rbxthumb://type=Asset&id=<id>&w=420&h=420
```

- `w`/`h` set the thumbnail resolution to fetch. 420 is a safe size for HUD icons.
- Likely cause: Open Cloud creates the Decal record (Approved, Active) almost at once, but the underlying Image asset that `rbxassetid://` needs takes much longer to become reachable, or never does. The thumbnail service reads the Decal directly.
- Images uploaded through Studio's Asset Manager use a different pipeline and work fine as `rbxassetid://`.
- The experience icon and thumbnails are normally uploaded by hand in the Creator Dashboard ([[design/game-page]]). An Open Cloud route exists as well (Creator Hub docs, read 2026-12-26, not tried here): upload the image as an asset, then `PATCH assets/v1/assets/{PlaceId}` with `updateMask=icon` or `updateMask=previews`.

## History

First hit by the weapon-icon pipeline (`tools/weapon_icon.py`, deleted 2026-10-15 with the rest of the weapon-era tooling; it's in git history if needed).

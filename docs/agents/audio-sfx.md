# Making sound effects

Load this when a task creates, changes or reviews a sound effect. Getting a sound to play in the game (server vs client, verifying it on a client) is [vfx-sfx.md](vfx-sfx.md). The plan and each round's history are in [wiki/design/audio-sfx-synthesis.md](../../wiki/design/audio-sfx-synthesis.md). The commands are in [tools/sfx/README.md](../../tools/sfx/README.md).

## Start with the theme
**Read [wiki/design/AudioDirection.md](../../wiki/design/AudioDirection.md) before designing or judging any sound.** It is the user's sound direction: one console palette, a world layer and a progress layer, element by element, and sparse beats clever. This page covers how to work; that page covers what the game sounds like.
- Say which layer a new cue belongs to (world or progress) before you build it, and design within that layer's rules.
- When a cue would break a rule, raise it with the user rather than bending the rule quietly.
- A rule enters the theme only through a user decision, written with the user's own words and the date. Your own ideas go under its Open questions, or are marked as proposals.
- Each time the user chooses a sound, add the decision to the theme's element list. Each time the user's feedback reveals a preference, add it as a rule with the quote.

## How sounds are made here
- Every sound is synthesized offline in Python, numpy and scipy only, and uploaded to Roblox. Nothing comes from a sound library. Roblox has no oscillator or noise generator a published game can use.
- The chosen style is a 16-bit console RPG (the user's references: Phantasy Star IV, Shining Force II). `tools/sfx/ym.py` models that hardware: FM patches in chip register terms, the PSG's squares and noise, 8-bit DAC samples, and a driver that changes pitch and level once per 60 Hz frame. Cues live in `tools/sfx/cues/pilot_md.py`. The other kits (mallet, chip, genesis) are kept only for reference.
- The loop: `render.py` → `lint.py` → `audition.py` → the user listens on `build/sfx/audition.html` → feedback → change → repeat. `screen.py` adds a step that measures many variants and shortlists a few.
- When the user picks a sound, copy its exact settings into a constant in the kit (as with `FIREBALL_EXPLOSION_PARAMS`), so re-running the screen can't change it.
- **Hand-off to upload:**
  - Add the chosen sound to `tools/sfx/chosen.json`, with the game event it plays on and its hook in `VfxConfig`.
  - Run `package.py`. It puts named, linted files in `build/sfx/upload/` with an `UPLOAD.md` checklist.
  - Upload: ask the user first, every time. Either the user bulk-imports in Studio, or (user's choice on 2026-12-17) you upload through the Studio MCP: `open_cloud_invoke` `POST /assets/v1/assets`, body `{"request":{"assetType":"Audio","displayName":...,"creationContext":{"creator":{"userId":...}}}}`, the file as `fileContent`, scopes `asset:read` and `asset:write`. The user must first approve `build/sfx/upload` in Studio under Assistant Settings, MCP Permissions.
  - Read the ids yourself, no pasting needed: `open_cloud_invoke` `GET /cloud/v2/users/<userId>/inventory-items?filter=inventoryItemAssetTypes=AUDIO`, then `MarketplaceService:GetProductInfo(id)` for each name. A name Roblox's text filter rejects comes back as `#####`; match it by file length.
  - Check each loads in Studio with the local file's length, then write each id into `chosen.json` and onto its line in `VfxConfig.SFX`.
  - How sounds are wired (own effect entries, loops, timed sounds, the preloader) is [wiki/systems/AudioSFX.md](../../wiki/systems/AudioSFX.md).
  - File and asset names carry no version (user, 2026-11-28). The game refers to sounds by asset id, and `chosen.json` holds the current one. To ship a re-render, clear its `sha256` and `assetId`: an empty `assetId` means it needs uploading, and the new upload is a new asset.

- **Background music** has its own renderer, checks and listening page (`tools/sfx/music_render.py`): [wiki/design/music.md](../../wiki/design/music.md).

## You cannot hear
- Never say a sound is good, punchy or close. Say what you changed and what you measured. Every summary says no one has listened yet, until the user has.
- Measurements stand in for listening, and only where they agree with the user. Before ranking anything, measure the takes the user already judged and show that the numbers separate them as the user did. `screen.py` prints that table first.
- If a measurement doesn't separate the rated takes, it isn't the right measurement yet. Say so. Don't tune it until it does.
- Every target cites the user's words it stands for. A limit you chose yourself is labelled as your judgement until the user confirms it.

The table that maps the user's past feedback to a metric, the synthesis traps already hit, and the Roblox upload constraints are in [wiki/design/audio-sfx-synthesis.md](../../wiki/design/audio-sfx-synthesis.md) § Working knowledge. Read that section before rendering a new cue; add to it when a new piece of feedback gets a metric.

## Applying the theme in practice
The style rules live in the theme. These are the working habits that serve them:
- **Check the layer by measurement.** World-layer cues should measure at most about 0.45 for pitch clarity. When the user says styles clash, measure each layer of the sound separately; usually one layer is the culprit, not the whole sound (take C's pop and landing measured 0.88 and 0.90, while its whirl measured 0.16).
- **Progress-layer pitches** come from `kit.scale_hz`, the one pentatonic key. Attacks sit off it (`ICE_HZ` is a semitone up), and the boss sits a tritone away (`kit.TRITONE_SEMITONES`).
- **Build frequent sounds for the fast-speller demo first.** Render four in 0.3 s steps beside the single take. Show the demo to the user alongside the single take.
- **Check that it's heard on a phone:** `phone_band` (150 Hz to 2 kHz). Saturating the punch layer alone lets its overtones carry.
- **Keep what the user liked.** When the user calls one part close, freeze it exactly (`BA_PARAMS`) and vary only the rest.
- **Ship the exact sound the user heard.** A chosen sequence is split into the files the game plays, using the same seeds. Show that the split files rebuild the approved sequence sample for sample before packaging. A different seed is a different crack, even from the same recipe.

## Running production lanes
For a batch of cues, split them into lanes by family and give each lane to its own session.
- A lane is one file, `tools/sfx/cues/lane_<name>.py` (`LANE`, `TAKES`, `SHEET`, `CUES[take][cue]`, then `CHOSEN`). `render.py --lane <name>` renders it to `build/sfx/lanes/<name>/`, with its own audition page. Sessions own only their lane file; everything else is read-only to them.
- Write each cue's brief in the lane file's `SHEET` before spawning: what the event is, its layer, how often it repeats.
- The director packages: one `chosen.json` entry per pick with `lane` and the take as `kit`, and who picked it (the user by ear, or a lane or the director unheard).
- **Review the whole set on one scale before upload**: level against the other kits (`gainDb` balances without re-approval), pitch clarity per layer, when each cast or hit reaches its peak, phone band. A lane left to choose alone drifts toward tonal sounds and slow builds.
- Verify a session's claimed edits with `git diff`; its edit list over-reports.

## Showing the user
- Show at most three takes per question, each different from the others, plus the previous liked take as a comparison row.
- Describe each take in plain words first ("soft spark, swelling boom"), then the one or two numbers that matter.
- Name the next settings you would move if it is still wrong, so the user's next note maps straight to a change.


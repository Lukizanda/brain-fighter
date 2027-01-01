---
type: design
description: The tutorial (Phase 21, built 2027-01-02) — a private practice room per player where you spell FIRE, absorb it and hit a dummy; new players start in it, a fourth hub door replays it, and a minimal PlayerData remembers who has done it. Replaces the hub-prompt plan and the old six-step overlay.
updated: 2027-01-02
---

# Tutorial

**Decided by the user, 2027-01-02:** the tutorial is a small private room, one
per player, with a fourth door in the hub to enter it at any time. A new player
is put in it on their first visit. This replaces two earlier plans: prompts at
the hub dummy ([[design/build-plan]] § Release plan, decided
2026-12-25) and the scripted overlay on [[systems/Tutorial]]. It is also built before
the first outside playtest, not after it.

## Why a room

- **The letters are right every time.** Only red spells hurt the dummy. In a
  simulation a random easy word with random colours paid for a red spell about
  40% of the time, and up to 20 players share the hub's 24 letters.
- **Nothing competes for attention**, and first-timers and returning players get
  the same lesson.

## The lesson

The word is **FIRE** (kept by the user, 2027-01-02), all red: 4+1+1+1 = 7 red mana, over the 5 a Firebolt costs.
The target is under a minute.

| Step | The player has | Prompt |
|---|---|---|
| Spell | not spelled the word yet | Tap the glowing letters to spell FIRE! |
| Reorder | the right four letters, wrong order | Drag the letters to spell FIRE! |
| Retry | letters that cannot become FIRE | Oops! Press ABSORB to start over |
| Absorb | a real word in the buffer | Press ABSORB to turn your word into mana! |
| Cast | 5 or more red mana | Hold the red circle, then let go to cast! |
| Done | cast a red spell | Nice hit! Red hurts, green heals, blue protects. / Go through the door! |

The step is **derived from the player's state every time it changes**, never
counted, so doing things out of order cannot strand anyone. A letter that is
popped comes back in its place.

A Skip button is on screen until Done. It sends the existing `LeaveRequest`.

## Contract

| Thing | Value |
|---|---|
| Mode key / module | `Tutorial` / `src/shared/GameMode/Modes/Tutorial.luau`; `runsRounds = false`, one player, so `PlayerState` stays `InLobby` and the arena HUD stays hidden |
| Template | `ServerStorage.ArenaTemplates.Tutorial`, opened by [[systems/ArenaInstancer]] |
| Spawn tag | `TutorialSpawn` (`Arena.SpawnTags.Tutorial`) |
| Constants | `src/shared/Tutorial/TutorialConstants.luau`: word, colour, mode key, template name, the Studio auto-start attribute |
| Letters | one `BlockSpawnVolume` per letter: `LetterTable = "Letter_F"` (and `_I`, `_R`, `_E`), `ColorOnly = "red"`, `BlockQuota = 1`. The single-letter tables are new in `LetterTables` |
| Hub door | `Workspace.Lobby.Portal_Tutorial.Pad`: `ModePortal`, `ArenaId = Lobby`, `TargetMode = Tutorial`, `ModeLabel = door.tutorial`, south wall at x -680 |
| Exit | a `ModePortal` pad in the room with `TargetArenaId = Lobby`; its sign is mounted over the door at half size (`SignScale = 0.5`), because the full one filled the view behind the letters |
| Saved flag | `PlayerData.hasSeenTutorial(player)` / `markTutorialSeen(player)` |

## Ownership

| Thing | Owner |
|---|---|
| Who is sent in on joining, and when the flag is set | `TutorialService` (server) |
| Saved data; the only code that touches DataStores | `PlayerData` (server), on ProfileStore |
| Which prompt is due | `TutorialRules` (shared, pure) |
| Prompts, glowing letters, Skip, the arrow in the hub | `TutorialGui` (client) |
| Turning the camera to the letters on arrival | `StartFacing` (client), from the way the spawn pad faces |
| The room and the door | `tools/levelart/tutorial/`, `tools/levelart/lobby/` |

## Rules

- **Auto-entry** waits for `Player.Presence` to be `Connected`, a living
  character in the hub and loaded data. Data that fails to load means no
  auto-entry: better a missed lesson than one forced on a regular every visit.
- **The flag is set** on the first red cast in the room, or on leaving it by any
  route. Disconnecting halfway does not set it.
- **In Studio auto-entry is off**, so playtests and suites still start in the
  hub. Set `workspace.TutorialAutoStart = true` to try it.
- After the room, an arrow in the hub points to the Boss Fight door until the
  player gets there.

## Stages

1. Mode, service, single-letter tables (orchestrating session).
2. `PlayerData` on ProfileStore (worker).
3. Rules, prompts and hub arrow (worker).
4. The room and the hub door (worker).
5. Integration, playtest, place save, wiki.

All five built 2027-01-02.

## Checked, and not checked

**Seen in play (desktop):** first join into the room, letters popped out of order and
dragged into FIRE, ABSORB, a Firebolt for 7 on the dummy, the exit, the hub arrow on
the Boss Fight door, going back in through the hub door, Skip. The room, card and
rings on an iPhone XR in the Device Simulator; the Spanish lines fit the card there.
Full suite 293/293.

**Not checked:** a real save (Studio uses ProfileStore's mock, so "a returning player
stays in the hub" is proved by unit tests only), a real phone, two new players at
once, a whole lesson in Spanish, a child who has never seen the game.

**Before launch:** add the `User_{UserId}` key template for data deletion requests in
Creator Hub.

## Found in the playtest

- The camera kept the direction it had in the hub, so a new player arrived looking at a
  side wall.
- The gold ring on the next letter did not draw: a `BillboardGui` with `AlwaysOnTop`
  does not draw in this game's client view. It is wider than the orb, so it does not
  need to be on top.

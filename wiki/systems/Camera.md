---
type: system
description: The gameplay camera (2026-12-30) — the stock Roblox camera with its occlusion step replaced. CameraBoom decides the distance (never through a floor, 10 studs at the closest for a wall, cover does not move it); SeeThrough fades the level art in the way; BlockAim lets taps through what is faded. Why the stock occlusion saw none of our walls, tuning, known limits.
updated: 2026-12-30
---

# Camera

The player's camera is Roblox's own (mouse, touch, gamepad, shift lock, zoom input,
the character's fade up close) with **one step replaced**: how far behind the player it may
sit. The user asked for it after a playtest: the camera clipped into walls and went
through the floor.

## Why the stock camera clipped

Its occlusion module (`Poppercam`) stops at parts that are **visible and collide**
(transparency under 0.25, `RespectCanCollide`). Our levels are invisible colliders plus art
with `CanCollide` and `CanQuery` off, so it stopped at neither. Measured 2026-12-30 in the
lobby: 10 studs outside the east wall with no pull-in at all, and 4 studs under the floor.

## The rules

| In the way | What the camera does |
|---|---|
| A floor (surface normal up, Y ≥ 0.5) | Never crosses it. Applied at once, no easing |
| The arena's edge (no ground under the camera, or it would end inside the block) | Pulls in to the wall, but no closer than `COMFORT_DISTANCE` (10). Past that it stays and looks through the wall |
| Cover (the camera is still over ground) | Does not move. The cover goes see-through |
| Characters, bots, unanchored debris | Ignored |

Zoom is capped at 40 studs (`MAX_ZOOM`; the engine default is 128). First person still works.

**Why 10 and not all the way in:** with your back to a wall a full pull-in is a close-up of a
head, with neither letters nor boss in view.

## Pieces (`src/client/Camera/`)

| Module | Owns |
|---|---|
| `CameraController` | Installing into `Poppercam.Update`, `CameraMaxZoomDistance`, calling the other two once per frame. Writes no `Camera.CFrame` |
| `CameraBoom` | The distance: `sweep` (stateless) and `update` (easing). Reports `crossed` colliders and `lookDepth` |
| `SeeThrough` | `LocalTransparencyModifier` of level parts in the way. `isFaded` and `isHidden` answer for [[systems/BlockShoot]] |
| `CameraConstants`, `SeeThroughConstants` | Tuning |

If Roblox moves `Poppercam`, the controller logs a warning and corrects the camera right after
the stock step instead. Walls the stock camera does see would then pull it in further.

## See-through art

Raycasts cannot see the art (`CanQuery` off) and nothing links a collider to its art, so
`SeeThrough` keeps its own grid of the anchored parts under the level roots
(`LEVEL_ROOT_NAMES`). **A new Workspace folder of level art must be added there or it will not
fade.**

- The line to the player is always cleared. When a collider is being looked through,
  everything up to that wall is cleared **across the whole view**; clearing only the line left
  a crest board over the top third of the screen in a duel.
- Floors never fade, nor do wide low slabs.
- It fades only from a modifier of 0 and lets go if other code writes one.

## Taps from behind a wall

A collider used to stop every tap, so a camera outside the arena could pop nothing.
`BlockAim` now goes on through see-through parts nearer than the player, and refuses the
pick if solid-looking art covers the letter: a letter you cannot see is not one you can tap.

## Checked

- Client suite `Camera` (2 tests). Full run 231/231.
- One playtest: 168 angles at each of six spots (lobby corner and wall, duel wall and corner,
  island centre and cover), camera never below the ground, no floor faded. A click popped a
  letter through the lobby's south wall. A sweep took about 0.015 ms on the development PC.
- The whole-view clearing was written after that playtest and seen **in Edit only**, on a duel
  wall and a lobby wall (about 0.04 ms per query, 15 per second).

**Not checked:** a phone, shift lock and gamepad by hand, a real fight or duel, the bot
duel's clone.

## Known limits

- Parts are tested by their box, so a big hollow mesh can fade when only its box is in the way.
- Level parts are taken as static: one that moves while anchored is tested where it was first seen.
- A launched Charging Wall's visible copy ([[systems/VisualEffects]]) does not fade.
- The invisible `Glow` volume in a lobby portal answers raycasts and eats taps on letters
  behind it, with any camera. A level fix (`CanQuery` off), not made.

---
type: concept
description: How anything lobbed, thrown or leaping should move so it feels heavy instead of floaty. Launch fast, hang briefly, drop straight down; the shared SlamPath and how to tune it.
updated: 2027-01-01
---

# Heavy Arcs

> A heavy thing is thrown, hangs for a moment, and slams. It does not float along an arc.

The user called the boss's leap too linear, then his word bomb floaty (both 2027-01-01).
Both now fly the same path, `shared/Core/SlamPath`.

## Why an even arc floats

- **The time is fixed by gameplay, not by gravity.** A 1.5 s warning under Roblox's own
  gravity (196 studs/s²) would need a throw about 55 studs high. At the height a
  camera can show, a parabola stretched over 1.5 s falls like something on the moon.
- **It crosses the ground at one speed**, so nothing looks thrown.
- **It lands at a slant**, so the player cannot read the spot from the object.

## The path

| Part of the flight | What it does |
|---|---|
| Launch | fastest at the first frame, slowing on the way up and across |
| Hang | already over the spot, still: the moment a player reads it |
| Drop | straight down, no sideways movement, fastest at the floor (cubed, steeper than gravity) |

The flight time does not change, so the warning, the server's timing and the simulator
stay as they were. Only where the object is on the way changes.

## Tuning one

- **The fall is the weight.** Aim for 0.15 to 0.3 s whatever the flight lasts.
- **The hang is a beat, about 0.25 to 0.3 s.** It is a share of the flight, so a longer
  flight needs a smaller share, or the hang becomes the float again. Give the rest to the rise.
- **Height is limited by the camera, and the landing decides it.** Something that comes
  down near the player leaves the top of the frame long before it is high: with the default
  camera (13 studs back, 15 degrees down) a bomb landing within 10 studs was in view at 7
  over the landing and gone from about 8 to 10. A first try at 20 to 26 kept the whole hang
  and drop off screen (2027-01-01). Measure it: record the camera through real throws and
  count the frames in view. The boss himself can go higher because he is huge.
- **A low throw gets its weight from a shorter fall**, not from height: fall quicker than
  gravity would from there (7 studs takes 0.27 s; the bomb takes 0.2).
- **If it still floats, shorten the flight before you raise it.** That changes the
  warning a player gets, so it is a balance decision.
- **Always mark the landing on the ground** for the whole flight (`CosmeticRing`). In the
  hang the object can be above the view.

| | Flight | Height over the landing | Rise / hang / fall | Numbers in |
|---|---|---|---|---|
| Boss leap | 0.8 s | 30 | 50 / 30 / 20% (fall 0.16 s) | `BossConstants.LEAP` |
| Word bomb | 1.5 s | 7 | 67 / 20 / 13% (fall 0.2 s) | `CosmeticLob.SHAPE` |

A body that leaps also changes shape on the way: long in the launch, its own shape in the
hang, long again in the drop (`LeapMotion`).

## Where it does not apply

- **Pootunia's bomb** keeps its own curve (`PootuniaBombVfx.pathAt`): out flat, down
  steeply, no hang. It was tuned separately and the user has not called it floaty.
- **The word bomb's fireballs** chase a player; they are not thrown at a spot.

## Related

[[systems/Boss]] · [[systems/VisualEffects]] · [[design/scramble-bomb]] · [[concepts/ClientServerPredictionParity]]

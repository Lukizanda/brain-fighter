---
type: system
description: Training cones and dumbbells that players kick over and spells throw. Each client simulates its own copy; to the server they are still scenery. Built 2027-01-02.
updated: 2027-01-02
---

# LooseProps

The user asked for level objects like the orange cones to be real rigid bodies: not breakable, but kicked over and moved by spells. 43 props: 9 cones in the lobby, 26 on the boss island, 8 dumbbells on the island. The stacked cones in the lobby stay scenery (they share a collision box). The duel arenas have none.

| File | Owns |
|---|---|
| `client/Arena/LooseProps.luau` | the props, their bodies and copies, settling, going home |
| `client/Arena/LoosePropController.client.luau` | what pushes them |
| `client/Arena/LoosePropConstants.luau` | all tuning, and the push of each spell effect |
| `tools/levelart/loose_props.luau` | groups a prop's parts into a Model, tags it `LooseProp`, sets `PropHeft` |

## Each client has its own

To the server a prop is an anchored part nothing collides with, as before. So a cone never stops a shot, the boss, the bot, a plant or a player, costs no network traffic, and moves on the frame it is kicked. The price: two players can see the same cone lie in different places. That is fine for scenery; anything gameplay depends on must not be a loose prop.

On the first push the client hides the original and makes two things: an invisible **frame**, which is simulated, and a **copy**, which is drawn. They are separate because the level's solid floor is an invisible box with boards drawn a little above it (0.15 studs in the lobby, 0.05 on the island); a body drawn where it lies is half buried. The gap is measured under each prop's own place.

Lying still for 0.4 s, the frame is anchored and stops colliding. It goes home after 60 s with the local player over 60 studs from both places, or at once if it falls 30 studs.

## What pushes them

- **Kicks.** Every rig in the player's arena (`Hittables`), when it moves toward the prop at 5 studs/s or more. Scripted rather than left to collisions, because an R15 rig's legs do not collide. A faster body kicks harder, so Flame Cloak and a dash send them further. The local character passes through the body, so it never steps up onto a cone.
- **Blasts.** The controller listens to `WorldVfxEvent`, the message effects are drawn from. A `shockwave` brings its own radius, so Ground Slam, bomb bursts and the duel Shield need no entry. An effect without a radius needs a row in `LoosePropConstants.EFFECTS`.
- **Blizzard** blows them round its middle while it acts; each **Pootunia bomb** pushes when it lands.

Walls do not shelter a prop from a blast.

## Checked

Client test `Vfx/loose_props`. In a playtest on 2027-01-02: walked into lobby and island cones and a dumbbell; a shockwave, an Inferno-size effect and a storm marker sent from the server by hand; lobby cones went home by themselves.

Not seen: a real boss fight (the Brain's own kicks, its slam), a spell cast by a player, a phone, two clients. Props make no sound. Sudden-death meteors do not push them yet.

A client does not simulate its own parts very far away: 1,000 studs is fine, 1,500 hangs in the air.

---
type: system
description: Walls that break: boss attacks in the boss arena and, since 2026-12-25, spell shots on the bot duel's cover (Phase 8 stage 1, 2026-11-13). A BasePart tagged BreakableWall has health; boss fireballs that stop on it and Ground Slams that reach it wear it through intact / cracked / critical / broken. The server owns health and collision and publishes WallHealth / WallState; the client owns the look. RegenSec walls re-seal, the rest stay broken until the arena's next round. Fed by two new SkillDelivery Bindables, WorldImpact and AoeImpact. Suite 7/7; real boss fire against a wall is not yet verified.
updated: 2027-01-01
---

# BreakableWalls

Cover and gates in the boss arena that the boss's own attacks destroy. Built for
[[design/boss-arena]], which holds the layout and the reason: hiding behind cover spends
the cover, and reward areas are opened by baiting the boss into hitting their wall.

The shipped `Default` arena has no wall. The place holds 50, all on the two staged islands (25 each under `ArenaId = IslandStaging` and `IslandReview`, counted 2026-11-17); they reach the shipped arena with the swap in [[design/boss-arena]] § Pick up here.

## Files

| File | Purpose |
|---|---|
| `src/shared/Arena/BreakableWallConstants.luau` | Tag, attribute and state names, damage and regen numbers, the client's greybox look. Shared because the client reads the names |
| `src/server/Arena/BreakableWallService.server.luau` | Health, state, collision, regeneration, round reset. `enable()` / `disable()` / `destroy()` |
| `src/client/Arena/BreakableWallVisuals.client.luau` | Hit flash and shake, damage red, smoke and sparks, failing throb, break burst, regen ghost, re-seal fade |
| `src/shared/Skills/SkillEvents/WorldImpact.model.json`, `AoeImpact.model.json` | The two server-side BindableEvents `SkillDelivery` fires |
| `src/tests/Suites/Arena/wall_*.luau`, `Tests/Helpers/breakableWallFixture.luau` | Suite and fixture |

## Authoring a wall

Tag one anchored `BasePart` with `BreakableWall`. Optional attributes:

| Attribute | Meaning |
|---|---|
| `MaxHealth` | Hit points, in boss fireballs. Absent means `DEFAULT_MAX_HEALTH` (30) |
| `RegenSec` | Seconds after breaking before it re-seals. Absent or 0 means gone for the round |
| `ArenaId` | Absent means `Default`, as everywhere else |
| `SpellDamage` | Direct spell shots from any caster also damage it |
| `RegenClearance` | Studs of free space any character must leave before it re-seals |

The authored attributes are read at use, so a designer can retune a wall during a
playtest. A wall must stay a single part; a boulder made of several parts is several
walls.

## Ownership

| Owner | Writes |
|---|---|
| Server (`BreakableWallService`) | `CanCollide`, `CanQuery`, `CanTouch`, and the published attributes `WallHealth` and `WallState` |
| Client (`BreakableWallVisuals`) | `Color` and `Transparency`, plus every sound and burst |

The server never touches the look and the client never touches collision
([[concepts/SingleOwnership]]). A broken wall stays in the DataModel with all three
collision flags off, so it can re-seal and so taps and fireballs pass through it. A
re-seal restores the flags the part was registered with, not `true`.

## Damage

`SkillDelivery` announces where a delivery landed; the service decides what that means.
Same shape as [[systems/Analytics]]: the domain fires, one listener reacts.

| Event | Fired | Effect |
|---|---|---|
| `WorldImpact(hitInstance, hitPosition, skillName, source)` | Projectile handler, when the swept ray stops on something that is not a rig. Not on expiry or fuze | The hit wall takes `FIREBALL_WALL_DAMAGE` (1) |
| `AoeImpact(center, radius, skillName, source)` | `handlers.aoe`, with the shockwave | Every wall whose nearest point is inside the radius takes `SLAM_WALL_DAMAGE` (10) |

Both fire on the authoritative run only. **Boss sources only** on ordinary walls: anything not carrying
`SkillConstants.BOSS_TAG` is ignored, so a player cannot open a vault with their own
Fireball. Walls with `SpellDamage` also take player and bot shots (§ Spell
damage).

State follows health: at or below two thirds is `cracked`, at or below one third is
`critical`, zero is `broken`.

**Why 30.** Brain's volley is 20 shots. A wall that cannot outlast one volley is no
cover, so the default is a volley and a half: it survives a full volley even if every
shot lands, and the second volley finishes it. `VOLLEY_SHOTS` mirrors
`BossConfig`'s `FireballVolley.count` and the eye laser's 20 hit passes, and the suite asserts they match, so retuning
the volley fails a test instead of quietly thinning every wall.

## Spell damage: destructible cover (2026-12-25)

**Fireball left the game 2027-01-01.** Until Flame Cloak wears cover
([[design/flame-cloak]] stage 2), a cabinet takes four Firebolts, 20 mana. The
Fireball figures below are the original reasoning.

The user asked for the bot duel's cabinets to break and grow back. Three
Fireballs was suggested; the builder's arithmetic made it two, for the user to
judge in play.

| Decision | Value |
|---|---|
| Toughness | `MaxHealth` 4: two Fireballs, 20 mana |
| Damage (`SPELL_WALL_DAMAGE`) | Firebolt 1, Fireball 2, Frost Nip 1 (once it is a shot) |
| What counts | Direct hits from any caster in the same arena, their own cover included. Splash and blocked instants do nothing (a refused cast is free) |
| Regrowth | `RegenSec` 15, ghost for the last 2 s; waits while a character is within `RegenClearance` (3 studs), asking every 0.5 s |
| Partial damage | Stays until the piece breaks or a new round starts |

- At about 39 mana a minute (measured in a boss fight, not a duel), half on red,
  two Fireballs are about 62 s of one player's red income; three would be a
  whole duel, and cost what defeating a player does (30).
- Fireball splash still reaches through cover.
- The service registers only walls inside `workspace`, so the template's boxes
  in `ServerStorage` are ignored and each clone registers when parented
  ([[systems/ArenaInstancer]]).
- The bot needs no code: its live raycasts see and walk through gaps.
- In the template the 18 `Cover` boxes carry the tag and attributes above, and
  their art is now `Deco_<n>` children (`Dressing.CoverArt` is gone;
  `tools/levelart/botduel/cover.luau`).
- Tests (`Suites/Arena/`): `wall_spell_damage_rules`,
  `wall_cover_takes_real_shots`, `wall_regen_keeps_its_clearance`,
  `wall_sight_follows_state`, `wall_cover_per_arena`,
  `bot_duel_cover_is_authored`, `bot_duel_cover_blocks_sight`. A human duel
  template copied from this one needs the last two to check it too.
- Checked live, one client, with hits fired on `WorldImpact`: the three damage
  states, the ghost, regrowth held off by a nearby player, sight following the
  state, about 0.03 s client lag.
- **Unverified:** a player's own cast breaking cover, the bot using a real gap,
  the sounds, two clients, reduced effects, the effect on duel length.
- **For the user to judge:** the cracked tint barely shows on the dark cabinets
  (builder recommends repainting them pale, the "it breaks" colour); two
  Fireballs and 15 s; the break effect reuses the stone wall's dust and sound
  and looks small for a cabinet.

**A duel's Charging Wall** also damages cover it runs into, by a Fireball's worth
(`SPELL_WALL_DAMAGE["Stone Wall"]` 2). It is not a BreakableWall itself:
`Skills/ChargingWall` counts the shots that break it, from the same table
([[systems/SkillPipeline]] § The Charging Wall).

## Key letters: the `OpenGate` event (2026-11-18)

The one way a wall breaks other than boss fire. `Server.Arena.Events.OpenGate`
(a BindableEvent beside the service) takes `(arenaId, gateId)`: every wall of that
arena with that `GateId` that is not already broken loses all its health at once,
through the same path as damage, so it publishes `WallState`, re-seals after `RegenSec`
and is held by a `GateHoldZone` like any broken gate. A wall with another `GateId`, or
the same one in another arena, is untouched; a request for an open gate does nothing.

Who fires it is not the walls' business. Today it is `WordKitWatcher`, when the last
letter of a gate's key kit is popped ([[systems/BlockSpawner]] § Key kits and pop
reach). Baiting the boss into a gate still works. Test: `keygate_opens_and_reseals`;
seen on the review island the same day (three keys popped server-side, `Gate_Stones`
broke, re-sealed 25 s later with fresh keys).

## Regeneration and reset

- `RegenSec > 0`: re-seals that long after breaking, unless a character overlaps the
  part, in which case it asks again every `REGEN_RETRY_SEC` (0.5 s).
- **Gate hold zones (2026-11-14):** it also waits while a living player's root part
  is inside any part tagged `GateHoldZone` whose `GateId` equals the wall's, in the
  same arena. This keeps a gate open while someone is on the ledge beyond it
  ([[design/boss-arena]] § Gate hold zones). Only players count, unlike the in-wall
  check, which counts any character: an NPC or the boss in a zone holds nothing.
  A rotated zone is honoured. Zones are read live at re-seal time. A zone no wall
  pairs with warns once. `GateId` now lives in `BreakableWallConstants.Authored`;
  word kits read the same attribute.
- Otherwise it stays broken.
- Every wall of an arena returns to intact on that arena's `RoundStarted`.

Verified 2026-11-14: seven `gate_*` tests in a 37/37 Arena run, and live on the review
island: with `RegenSec` cut to 3 for the check, the Spit gate stayed broken for 7 s
while the player stood on the ledge beyond it and re-sealed within 2 s of the player
returning. Hits were fired on the `WorldImpact` event with a Boss-tagged stand-in, not
by a real boss.

## Damage feedback (2027-01-01)

User: "i don't even know they were destructible when hiding behind them". The
client only redrew on `WallState`, so the first third of the damage showed
nothing, and duel cover (4 health, 2 per Fireball) went from cracked to gone
without a critical look. It now also reads `WallHealth`:

| When | What the client draws |
|---|---|
| Every hit | The whole piece flashes, slides and rocks on its base (harder the more worn it is); chunks, sparks and a crack sound on the **viewer's** side |
| Any damage | Turns gradually red, by health rather than by stage; smoke from 30% damage |
| Failing: critical, or health at or below `STRONGEST_SPELL_WALL_DAMAGE` on a `SpellDamage` wall | Throbs to full red, full smoke and sparks; shudders every 1.4 s while the viewer is within 12 studs |

- The first version drew crack lines on the faces; the user rejected them the same
  day and asked for effects, shaking and a gradual red.
- **The wall part never moves**, because it collides and would shove whoever is
  sheltering. The art moves, and a wall whose own body shows is drawn by a
  non-colliding copy (`ShakeBody`) for the length of the shake. Meanwhile the real
  part is at 0.98 transparency, not 1, which [[systems/SkillPipeline]]'s sight test
  would read as no cover.
- Reduced effects drops the shake and the throb and thins the smoke.
- The sounds are the existing wall crack at three volumes; nothing was uploaded.
- Undamaged cover looks as it did: the first hit is what teaches it.
- Test: client suite `Vfx`, `cover_shows_its_damage`. Seen live on one client on a duel
  screen and a boss pad, with hits fired on `WorldImpact`; the player was not moved.
- **Unverified:** a real duel or boss fight, how the sounds come across, reduced
  effects, phones.

## Client look (greybox)

The damage look is above. At `broken`, a `wall_break` burst and hide, then a faint pulsing ghost
before the re-seal and a short fade back. Effects are `VfxConfig.EFFECTS` entries
(`wall_crack` and `wall_rise_dust` reused from the Stone Wall, `wall_break` new), so an
art pass is a config change. A wall first seen in a damaged state is drawn silently.
Reduced effects drops the ghost pulse and the fade.

**Art children (2026-11-18).** A wall may carry level art as BaseParts parented
directly under it: `Deco_<n>` takes the damage tint and every fade with the wall,
`Seam_<n>` (a glow strip) fades but keeps its colour. The patterns are
`BreakableWallConstants.Art`. The controller is the only writer of those children's
Color and Transparency as well. A child never shows more solid than it was authored,
and one that streams in after its wall takes the wall's current look at once. Seen in a
playtest on one cover and one gate of the dressed island with `WallState` set from the
server; not yet under real boss fire.

The regen ghost is a client estimate: the server publishes no timestamp, so the client
counts `RegenSec` minus 2 s from when it saw the break. A late joiner sees no ghost,
and a wall held open by an overlapping character keeps its ghost until the server
re-seals.

## Verification (2026-11-13)

`RunTests=all` gave 55/55 with `Arena` 7/7 and `Skills` 5/5; a second bare boot was
clean. A probe wall watched on the client went cracked, critical, broken, ghost and
re-sealed with the expected tint and transparency.

Not verified:

- **Real boss fire against a wall.** The tests fire the Bindables directly. The two
  hook sites in `SkillDelivery` are confirmed by reading and by `Skills` still passing,
  not by a boss shot. First real check is the greybox playtest.
- The break burst, crack sound and dust were never seen or heard, and Reduced effects
  was not exercised.
- Streaming and two clients.

Known side effect: `wall_round_start_resets_arena_walls` fires the real `RoundStarted`
for two made-up arena ids, and `NPCService` keeps an empty NPC set for each until the
server stops.

## See also

- [[design/boss-arena]] — layout, decisions and the contract this implements
- [[systems/SkillPipeline]] — the projectile and aoe handlers that fire the events
- [[systems/Boss]] — the only source that damages a wall
- [[systems/BlockShoot]] — the tap raycast that a standing wall blocks

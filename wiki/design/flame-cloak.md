---
type: design
description: Plan (2027-01-01, decided by the user; stage 1 built) for Flame Cloak, the red tier 2 spell that replaces Fireball. The caster catches fire, runs at double speed, jumps higher and hurts the boss by running through it, or rams a duel rival once. Holds the decisions, starting numbers, owners, stages and risks.
updated: 2027-01-01
---

# Flame Cloak

Replaces Fireball as red's 10-mana spell. Companion to [[design/pvp-spells]] and
[[systems/SpellRegistry]]. **Status: stage 1 is built,
and so is the duel ram from stage 2. Stages 2 to 5 are left.**

## Why

The user: Fireball "feels too similar to the firebolt". Both use the same straight
`projectile` delivery; Fireball is slower, bigger, stronger and splashes. The boss
throws fireballs too. Flame Cloak is the user's own idea.

## Decisions (user, 2027-01-01)

| Question | Decision |
|---|---|
| What it does | Sets the caster on fire, makes them faster, and hurts the boss when they run through it |
| Jump | **It also lets them jump higher** (added later the same day) |
| It ends while they are inside the boss | They are forced out |
| Hits on the boss for each cast | **Up to two passes**, 10% each; they must come fully out before the second counts |
| In a duel | **One ram for 40, which ends the spell** |
| Name | The user offered Fire Shroud, Fireshroud or Flame Cloak; the director picked **Flame Cloak** (easiest to read, least like Firebolt) |

**Not chosen:** Hot Potato, Flame Wave, Flaming Dodgeball, Dragon Breath; damage for
as long as the caster is inside (standing still would be the best play); a fire trail.

## Starting numbers (the director's, untested)

| | Boss fight | Duel |
|---|---|---|
| Cost and hold | 10 mana, 1 s, as Fireball | same |
| Target | None needed, no sight rule | same |
| Speed | 2x, so 16 to 32 studs/s | same |
| Jump height | 12 studs (normally 7.2) | same |
| Lasts | 5 s | 3 s, or until the ram |
| Damage | 10% a pass, 20% at most (Fireball 16%) | 40 (Fireball 40) |

- The boss stops walking 70 studs away: about 2.2 s to reach it, then time to get out.
- Ground Slam is offered within 18 studs, reaches 22 and lands after 0.8 s. At 32
  studs/s a runner who keeps going covers 25 studs in that time.
- **The jump** clears the 8-stud duel cover, which a normal jump does not, so cover no
  longer stops a cloaked rival. At double speed it carries about 22 studs (normally
  about 9), by arithmetic.
- The boss's body ends about 11 studs up, so a well-timed jump can pass clean over it.
  Only touching the body counts as a pass.
- **Forced out** along the way they were running, unhurt, stopping at walls and ledges.
- It keeps Fireball's other jobs: running into `SpellDamage` cover wears it by 2, and
  running through a rival's Pootunia destroys it.
- Letters can still be tapped and spells cast while it burns. As a red spell it melts
  its caster's ice; a slow that lands later halves the boosted speed, a freeze stops it.
- A Shield tap takes 25 of the ram, so 15 gets through, and pushes the runner back.

## Owners

| Thing | Owner |
|---|---|
| Spell data, boss and duel versions | `SpellRegistry`, with `selfTarget` and a `duelSkill` |
| The spell's life: passes, the ram, when it ends | a new `Skills/FlameCloak` behind a new delivery kind, as `Storm` and `Plants` are |
| Walk speed | `SkillEffects.applyWalkSpeed`, already its one writer: the boost becomes part of the `Hold` record beside freeze and chill |
| Jump height | `SkillEffects` too, in the same record; no game code writes a player's jump today |
| Forcing out | the mover behind `Skills/Shove`, which already stops at walls and ledges; its rule of pushing duel opponents only must not apply |
| The flames on the caster | a client controller reading a replicated attribute. **Not `BURNING_ATTRIBUTE`:** that one means "hit by Inferno" |

**The boss's body.** Checked in the place file (2027-01-01): every drawn part is
non-colliding, but its `HumanoidRootPart` (2 x 2 x 1) collides, and the engine may turn
on torso collision at runtime. The runner must not collide with the boss while cloaked
or until they are out. `BossConstants.LEAP.BODY_RADIUS` (5) is the body's half width.

**Hits are swept** along the runner's path on the server. It sees a runner some studs
behind their own screen, more at double speed.

## Stages

| Stage | Work | Test |
|---|---|---|
| 1 (built) | Speed and jump boost and their end, the boss passes, forcing out; Fireball leaves the roster | Two passes hurt, a third does not; staying inside counts once; ending inside puts the caster outside on floor; speed and jump are restored after chill, freeze, melt and death |
| 2 (ram built) | The duel ram, cover and Pootunia | 40 once, then it ends; 15 through one Shield tap; cover loses 2; a plant dies |
| 3 | The bot casts it and answers it; its tips stop naming Fireball | It rams a real player; it shields or moves off when rammed |
| 4 | Look and sound: flames, pass hit, ram hit, charge orb | The user's review; new sounds need the user's yes before upload |
| 5 | Simulator before and after, then a playtest | Win rates close to today's |

Fireball's projectile and impact looks may be shared with the boss's attacks: check
before deleting them.

## As built (stage 1, 2027-01-01)

- `Skills/FlameCloak` owns one cast, behind the `cloak` delivery. Body sizes and
  margins are in `FlameCloakConstants`; damage, speed and times in `SpellRegistry`.
- **Passes** are counted for each body. The path between two server frames is tested
  against an upright drum, so a fast runner cannot skip over it. Coming 1 stud clear
  ends a pass. Casting again while still inside does not buy another hit.
- **Speed and jump** are `SkillEffects.boost` and `endBoost`.
- **Pass-through:** the boss's root and torso do collide at runtime, so
  `NoCollisionConstraint`s join the two rigs while it burns and 1 s after.
- **Forced out** by `Shove.deliver`. The server sees a player slightly behind, so it
  also asks where they will be 0.1 s later. Without that, a live runner who had just
  entered was left in the boss.
- **Ends** with its time, the ram, death, or the round (`SpellTeardown`).
- **Look:** a placeholder. `InfernoVfxController` draws Inferno's flames for the
  `_cloaked` attribute, without the screen punch.
- **The bot never casts it yet**, nor do the scripted players. The bot answers a
  Pootunia with Firebolts, so one shot no longer kills it. Duel tips name Firebolt.
- **Cover is not worn by it yet.** `SPELL_WALL_DAMAGE` still lists Fireball, for the
  wall tests, until stage 2.

| Checked | How |
|---|---|
| Passes, the ram, the push out, speed and jump restored | `Suites/Skills/flame_cloak`; full suite 282/282 |
| Two runs took 150 each from a 1500-health boss; staying inside took 150 once, then pushed the player out; 32 studs/s and 12 studs on, 16 and 7.2 after | One live player, real boss |

**Not checked:** the 0.1 s lead on a live player (test only), a jump over the real
boss, two players, a phone, a Pootunia run through, the simulator's win rates. The
first full run failed three boss and NPC tests that do not touch this code; the
second passed them, and the cause was not looked into.

## Risks

- **Being chased.** The user's first duel complaint was having no way to push back a
  chaser. Shield now does; only a person can say if it is enough. First levers: the
  3 s, then the speed.
- **Red loses its mid-price ranged attack.** Firebolt and Inferno remain.
- **Duels are already too long**, and Fireball landed the last hit in 4 of 5 decided
  scripted duels. If rams miss more often, duels get longer.
- **Co-op:** several players inside the boss at once is unmeasured.
- **Leaving the level.** Arena edges, gates and stranding spots were checked against a
  7.2-stud jump. Stage 1 re-checks them at 12 studs and double speed, with a roll or an
  air dash, in the boss arena, both duel arenas and the lobby. Some breakable walls in
  the boss arena are only 6.5 to 8 studs tall: see whether any is a gate it would skip.
- Roll and air dash (60 studs/s) stack with it.

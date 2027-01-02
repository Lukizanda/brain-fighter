---
type: design
description: Phase 23 (built 2027-01-02) — the boss fight's hard time limit becomes sudden death. When the clock runs out, meteors rain on the players faster and faster, and a player who falls stays out.
updated: 2027-01-02
---

# Sudden death

**Status (2027-01-02): built.** Played in Studio to a win and a loss; waiting for the
user's verdict. Not tried with two real players or on a real phone.

## Decided by the user (2027-01-02)

- The boss fight's time limit goes.
- In its place: meteors fall from the sky on the players' positions, more and more often.

## The rules (ours, to be judged in a playtest)

| Question | Answer | Why |
|---|---|---|
| When it starts | When the clock reaches zero: 5:30, later if late joiners added time | Most fights end before it. The Brain score's speed points run out at 5:30 too |
| Falling | No respawn from then on: the player is out and watches. Anyone already waiting to respawn comes back once | Players otherwise respawn for ever, so the fight would have no way to end |
| How it ends | The Brain dies: an ordinary win with an ordinary score. Everyone is out: the Brain wins, as on time-out today | |
| Joining | Closed once it starts | |
| A meteor | Locks a living player's position, shows the shared warning circle (`CosmeticRing.warning`), lands after 1.5 s and hurts everyone inside | Always avoidable by moving; players near each other share the danger |
| Shelter | None: walls and roofs do not stop it | Otherwise a cave is a safe spot |
| Pace | One per player every 5 s, falling to one a second over about 90 s, then bigger circles | |
| The latest end | About 3 minutes after the start nobody should still be standing | A fight must always end |
| The Brain | Keeps attacking; meteors do not hurt it | |
| On screen | A SUDDEN DEATH announcement, the same words on the timer strip, a line from the professor | |

## As built

| Part | Owner |
|---|---|
| Start at zero, who may still respawn, closed to joiners, how it ends | `RoundManager`, for a mode whose config says `suddenDeath` (only `PvEBoss`) |
| Every respawn | `GameModeService`, which asks `session:allowsRespawn(player)` at the death |
| Who a meteor aims at, when and where, damage | `Boss/SuddenDeathService` and `Boss/Scripts/MeteorShower` |
| Pace | `SuddenDeathRules` (pure), numbers in `SuddenDeathConstants` |
| Rock, circle, burst | client `Vfx/MeteorField`, `MeteorRock`, `MeteorVisuals`, `MeteorConstants` |
| Banner, timer strip, professor's line, "You're out!" card | `SuddenDeathGui`, `RoundTimerGui`, `BossDialogueGui`, `DeathScreenGui` |
| Camera for a player who is out | client `Arena/Spectate`: the nearest living teammate, no button to switch |

- **Numbers:** first meteor at 4 s; one per player every 5 s, falling to every 1 s at 90 s.
  From 90 to 180 s the radius grows from 8 to 50 studs and damage from 34 to 100. At most 10
  are in the air. The radius ends at 50 because Flame Cloak (32 studs/s) could outrun
  anything smaller for ever.
- **How long a player lasts (calculated):** standing still 15 s, walking 128 s, the fastest 181 s.
  A walker in Studio lasted 124.5 s.
- **The same moment:** when nobody is left standing the round waits 0.25 s before it asks for
  the result, so a Brain that falls with the last player counts as a win.
- **Victory card:** the intermission went from 10 to 13 s, and from 3 to 6 s after a skipped
  death scene, which leaves the finished Brain score up for about 4 s.
- **The loss card** says THE BRAIN WINS instead of time's up.
- **To try it without the wait:** in Studio, set the Workspace attribute `BossTimeLimitSec`
  to a number of seconds. Live servers ignore it.

### Checked

- Full suites 311/311. An earlier full run missed one NPC test, which then passed alone;
  the cause was not proven.
- Studio: a loss by walking and by standing still; a win at 150 s, made by setting the
  Brain's health to zero with the player kept healed, so not won by spelling.
- 60 fps on this PC with 10 full-size meteors in the air; 60 in the phone simulator with one
  player's meteors. Announcement, circle, fall, landing and cards seen on desktop and phone,
  the texts also in Spanish.

### Not verified

- Teams, leavers and the shared last moment ran only with stand-in players.
- A real phone, falling off the island during it, skipping the death scene while out, the
  card time after a skip, and how the sounds are (all reused, none new).
- `PlaytestBot` does not dodge meteors and was not run.

### Known gaps

- The kill feed says "Meteor" in English in every language.
- Analytics does not mark a win that came in sudden death.
- Meteors do not push the loose props ([[systems/LooseProps]]).

## Risks

- **Slow spellers** are the ones who reach it, and they stand still to spell. In 100
  simulated Novice fights 37 reached it, 9 of those were won, and it typically lasted 10 s.
  They used to lose at the bell, so it only adds wins, but it may feel harsh. If it does,
  lower `START_DAMAGE` (34) first.
- **A solo player who falls loses at once.**
- **Phones:** a full team's meteors still need a frame-time check on a real one.

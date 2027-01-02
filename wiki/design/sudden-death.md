---
type: design
description: Phase 23 plan (2027-01-02, not built) — the boss fight's hard time limit becomes sudden death. When the clock runs out, meteors rain on the players faster and faster, and a player who falls stays out.
updated: 2027-01-02
---

# Sudden death

**Status (2027-01-02): planned, not built.** Waits for stage 4c of [[design/leaderboards]],
which is changing the same fight and victory-screen code.

## Decided by the user (2027-01-02)

- The boss fight's time limit goes.
- In its place: meteors fall from the sky on the players' positions, more and more often.

## First version (ours, to be judged in a playtest)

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

All numbers are constants in one file.

## What it touches

- `Modes/PvEBoss` and `RoundManager`: the clock's end no longer ends this mode's round.
  Duels keep their limits.
- `GameModeService`, the one respawn owner: a round can stop respawns.
- Boss domain: the meteors. Drawn by clients, like every effect.
- The fight simulator and `PlaytestBot`: both assume the round ends on time.

## Risks

- **Slow spellers** are the ones who reach it, and they stand still to spell. In the fight
  simulator about 84% of Novices win inside 330 s ([[systems/Boss]] § Attack warnings); the
  rest used to lose at the bell, so sudden death can only add wins. Check that it feels
  exciting to them and not like a punishment.
- **A solo player who falls loses at once.**
- **Phones:** many meteors with a full team need a frame-time check.

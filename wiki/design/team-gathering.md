---
type: design
description: Phase 25 (2027-01-03) — how a boss team forms. Ready up at the door, a 10 s countdown once two are ready, then the whole team enters a private copy of the island together and nobody joins later. Replaces the shared boss fight with joining in progress. Arena copies are built and removed over many frames, so no server freeze.
updated: 2027-01-03
---

# Team gathering

**Status (2027-01-03): built and suite-tested (318/318). One client has played Solo and, with the
team size set to 1, the countdown. Two real players have not.**

## Decisions (user, 2027-01-03)

1. **The countdown starts when enough are ready, and a team fight needs at least two.**
2. **Nobody joins a boss fight in progress.** Simpler, with far fewer edge cases. This replaces decision 4 of
   [[design/no-wait]] ("Stays shared, joining in progress") and the join half of [[design/boss-scaling]].
3. **Each team gets its own copy of the island,** as a solo player does ([[design/solo-boss]]).
4. **Opening a copy must not freeze the server:** it is spread over frames.

## Rules

| Ready players | What happens |
|---|---|
| 0 | Nothing. A copy already made is given up |
| 1 | No clock. The door says "1 ready, need 1 more"; the hub sees "Ann wants a team for Boss Fight!". Solo stays on the panel |
| 2 or more | A 10 s countdown. Later arrivals do not restart it |
| Back under 2 | The countdown stops. The next one is a full 10 s |
| At zero | Everybody ready enters one new copy together |

- **Team up is ready;** the button then reads Cancel. Joining any door ends the wait at every other.
- **A ready player may roam the hub.** A strip at the top shows the wait or the countdown, with a
  Cancel that works from anywhere.
- **Somebody who cannot go at zero** (left, or has no living body) stays behind; the rest go. A team that shrinks to
  one on the way in, or mid-fight, plays on.
- **If no copy can be had,** everybody is told "Couldn't open an arena. Try again."
- **Leaving a running team fight frees you** to team up or go solo at once.
- **The boss grows when a player first acts,** not when they arrive ([[design/boss-scaling]]).
- A plain 10 s was kept over a reviewer's idea of cutting it to 3 s once everyone at the door is ready: simpler to read.

`GameModeConstants.PVE_TEAM_MIN_READY` and `PVE_TEAM_COUNTDOWN_SEC`. To try it alone in Studio, set the
Workspace attribute `BossTeamMin` to 1 before pressing Play, and remove it afterwards.

## Who owns what

| Thing | Owner |
|---|---|
| The countdown and the prepared copy | `server/Lobby/TeamGathering`, one per door, everything injected |
| Who is ready; sending the team in; what the door publishes | `LobbyService` ([[systems/Lobby]]) |
| A mode gathers a team | `teamStart` in its config; only `PvEBoss` has it |
| Building, entering and removing a copy | `ArenaInstancer`, `ArenaCopy`, `FramePacer` ([[systems/ArenaInstancer]]) |
| The strip | `TeamStatusGui`, words from `Hud/TeamStatusRules` |

The scene island (`IslandReview`) still has a `PvEBoss` session. The door reads its mode from it and nobody
enters it; it is the source of the copies.

## The freeze

Measured in Studio on the development PC, where server and client share one computer.

| | Before | Now |
|---|---|---|
| Opening a copy (about 4,050 instances, letters included) | one 143 ms frame ([[design/solo-boss]]) | 27 to 29 frames in under 0.5 s; longest piece 3.6 to 4.3 ms |
| Longest server frame while it is built | | 37 to 40 ms, once |
| Longest server frame around the transfer (island sent, boss starting) | not separated | 85 ms, once |
| Solo: from the press to standing in the arena | | 0.67 s |
| Team: from Team up to standing in the arena | | 10.07 s |

The 85 ms frame is **not** the copying, which has finished by then. Its cause was not looked into.

The copy starts when the countdown starts and begins streaming to the ready players 3 s before zero.
A hub client received nothing of it before that.

## Not verified

- **Two real players:** the second one starting the clock, one cancelling, both landing together, the
  hub message seen by somebody else, one leaving mid-fight.
- A real Roblox server and a phone: frame times, and the strip's size under a thumb.
- The playtest bot, which now takes Solo, was adapted but not run.
- Spanish lines are drafts.

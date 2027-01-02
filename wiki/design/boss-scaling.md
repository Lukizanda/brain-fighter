---
type: design
description: Boss scaling, join vote and rewards (2026-12-24) — boss health and time grow as players join, a short vote admits late joiners, larger winning teams earn badges. Damage must first be measured against a fixed base of 1,500, because spells deal a share of max health. The user's six decisions; stages 1 and 2 are built (2026-12-24), no group fight played or simulated. The join vote was cut and four badges chosen on 2026-12-25.
updated: 2027-01-03
---

# Boss Scaling, Join Vote and Rewards

The request (user, 2026-12-24): **"Is there a way we can scale the boss if people
join the fight midway? Can we create a voting system for those already in the
boss fight to let a player in? there should be some reward or achievement for
players defeating bosses that are scaled to higher player counts. When new
players join, boss health and level time left is increased"**

Planned by a read-only session ("Boss fight: scaling, join vote, rewards plan")
from the code at `66ff264`. The rules below **include the user's decisions**
(§ Decisions), which differ from the plan on two points: health never falls, and
a refusal lasts the round. Builds on [[design/no-wait]] (one shared boss arena,
joining in progress).

> **Changed 2026-12-25 (user), noted 2026-12-30:** the join vote (§ Join vote) is cut, so joining stays open with scaling, and four achievement badges replace the five team-size ones in § Rewards. See [[design/build-plan]] § Release plan. The sections below are kept as designed.

> **Changed 2027-01-03 (user):** nobody joins a boss fight in progress, so there is no added time and no joiner. Every player, from the start or not, counts from their own first pop or hit. The health formula stands. See [[design/team-gathering]] and [[systems/Boss]] § Scaling with fighters.

**Status (2026-12-24, end of day):** **stages 1 (damage base) and 2 (growth on
join) are built and suite-tested**; the code is on [[systems/Boss]] § Scaling
with fighters and [[systems/Health]]. No vote, rewards or stage 3. **Every number
is a starting value from arithmetic, not simulation; no group fight has been
played or simulated.**

## Pick up here

The full list is [[design/build-plan]] § Pick up here. For this page:

1. **Two-client check:** two players enter as a team; watch the bar grow and
   "×2" appear when the second one first acts, and the ward.
2. **The four defaults taken, pending the user:** refill, attack rate and ward
   letters follow current fighters; a replacement does not raise the peak; a
   refused player can still enter with a friend; build order is damage base,
   scaling, vote, then the rest.
3. **Create the five badges** (user).
4. **Next:** stage 4 (join vote; takes turns with no-wait stage 3 on
   `LobbyService`), then stages 3, 5 and 6.

## Seen and not seen

One client with a stand-in second fighter: health 750/1500 → 1312/2625, the ward
floor moved, "×2" and "+1125 HP", "+10 s" (capped at 300 then, 330 now), the timer and boss
bar clear of each other, and the bar's fill correct after a fix (0.8 at
2100/2625). **One client could not show:** a real second player popping and
hitting, what each client sees at once, leaving and rejoining, a late joiner's
screen on a real join, or how the scaled fight plays.

## The key finding: health alone scales nothing

Every damaging spell deals a share of the target's **max** health
(`src/shared/Skills/SkillEffects.luau:209-210`): Firebolt 7%, Fireball 16%,
Inferno 32% (`src/shared/SpellRegistry/init.luau:98-115`). Doubling the boss's
health doubles every hit. **Damage to the boss must first be measured against a
fixed base of 1,500**, its solo health (`BossConfig.luau:31`). Inferno then
does 480 at every group size. The same applies to the boss damage dealt by
spore pops and bomb defuses.

## Who counts as a fighter

Constants in `BossScaleConstants`.

| Case | Rule | Constant |
|---|---|---|
| On the roster when the boss appears | Counts at once | — |
| Joins mid-fight | Counts from their **first letter pop or first hit** on the boss | — |
| No pop, word, cast or boss hit for a while | Stops being an active fighter until they act | `FIGHTER_IDLE_SEC = 60` |
| Leaves or disconnects | Stops being active after a grace | `LEAVE_GRACE_SEC = 15` |
| Joins when the boss is nearly dead | Enters, but adds no health or time and earns no win credit | `LATE_JOIN_FRACTION = 0.10` |

Two numbers come out of this: the **active count** now, and the **scale**, which
is the peak active count this fight (decision 1).

**As built (differs from the plan).** There is no `LEAVE_GRACE_SEC`: a leaver
drops out of the active count at once, so a replacement raises the scale only
past the peak. `FIGHTER_IDLE_SEC` keeps an idle fighter out of the count that
can raise the peak. Neither lowers health, and reward credit will not use them.
The plan also tied letter refill, attack cooldown and ward letters to the
fighter count; the default taken is that they follow **current** fighters
(stage 3, not built; unconfirmed).

## Scaling

`n` is the number of fighters: the peak for health, the active count for the
rest.

| Thing | Formula | n = 1 / 2 / 4 / 6 |
|---|---|---|
| Boss max health | `1500 × (1 + 0.75 × (n − 1))` (`HEALTH_PER_EXTRA_FIGHTER`); **never falls** | 1500 / 2625 / 4875 / 7125 |
| Current health on a raise | The same fraction of the new max | The bar does not move |
| Spell damage | Share of the 1,500 base | Inferno 480 at every size |
| Time added per joiner | `max(15, 45 × boss fraction left)` s | +45 s at full, +22 s at half |
| Time limits | Never above 330 s left (300 until the round grew, 2027-01-01), at most +120 s a round, once per player | — |
| Letter refill delay | `max(1, 3 − 0.4 × (n − 1))` s | 3 / 2.6 / 1.8 / 1 |
| Boss attack cooldown | `× max(0.55, 1 − 0.1 × (n − 1))` | 4 / 3.6 / 2.8 / 2.2 s in phase 1 |
| Ward letters | `min(8, 4 + (n − 1))`, read when the ward goes up | 4 / 5 / 7 / 8 |

A fight that **starts** with N players uses the same health formula and the
normal 330 s. There is no cap on the health formula: at the planned 20-seat
server ([[design/no-wait]]) a full arena would be 22,875.

### The plan's worked cases

Arithmetic from older simulated solo times, not a simulation.

| Case | Without the joiner | With the joiner |
|---|---|---|
| Two Novices, joined at half health | 111 s left | 112 s left |
| Two Averages, joined at half health | 72 s left | 78 s left |
| Average host, Novice joiner, at half health | 72 s left | 88 s left |
| Novice host, joiner counted but not acting, at 90% health | 199 s left | 349 s needed, 299 s available |

### What health that never falls means

- **Scale follows the peak number of fighters**, not who is there now.
- **A host can be left with a boss they cannot beat** (the last row above). A
  joiner who never acts never raises the scale, so the "first pop or hit" rule
  carries the whole protection. A joiner who **acts once and then leaves or
  idles does raise it for good.**
- **To watch in the first group playtests:** how often a fight is lost on a
  scale that more than the remaining players earned.

## What does not scale

- **Damage per hit.** Simulated Novices already die about 4 times a fight
  against a target of 1 to 2.5 ([[design/ai-playtest]]).
- **Phase and ward lines:** both at 50%, so they carry over.
- **Hunger heal:** a share of max health, so it stays in proportion.
- **Patrollers**, and the **kill and score rules** (the win is still "boss dead").

## Targeting must change

The boss only attacks the nearest player (`server/AI/Scripts/Perception.luau`),
so in a group one player can hold its attention while the rest spell in peace.
It should keep **walking** toward the nearest player but **aim** each volley at
the in-range player it has attacked least recently.

## Balance targets

- **Carry over:** phase lines, heal share, damage per hit, the per-player bands
  ([[design/ai-playtest]]).
- **New:** group kill time between 0.8 and 1.1 times the solo time.
- **Re-run the solo baseline first.** The simulated numbers assume that defusing
  a bomb hurts the boss, which is switched off now
  (`BossConfig.luau:151`, `bombDefuseDamageEnabled = false`).
- **Needs group testing:** health per player, refill delay, attack rate, ward
  count, and the shared Stasis and exposed-window bonuses. The simulator is solo.

## Join vote

### Options weighed

| | Wait for the joiner | Verdict |
|---|---|---|
| (a) 8 s vote, silence = yes | 0–8 s | Good, but asks when there is nothing to protect |
| (b) Open, with a lock the fighters set | 0 s, or the whole round | One lock closes the server's only boss fight |
| (c) Vote only past a threshold | 0 s early, then as (a) | Good, but needs a rule for the vote |
| **Chosen: (a) + (c) with skips** | 0 s in most cases, 8 s if admitted | A refused player waits for the next round |

### Rules (`JoinVoteConstants`)

| Rule | Value |
|---|---|
| No vote needed | Boss not yet below 90% (`VOTE_BELOW_FRACTION`), nobody fighting, a friend or party member of any fighter, or already admitted this round |
| Length | `VOTE_SEC = 8` |
| Who votes | Active fighters when the vote opens; one vote each |
| To refuse | More than half of them vote no: 1 of 1, 2 of 2, 2 of 3, 3 of 4 |
| Ties, silence, AFK | Admit |
| Early finish | As soon as the result cannot change; a solo fighter's tap decides at once |
| Several asking | They share one vote |
| After a yes | The door stays open for `DOOR_OPEN_SEC = 30` |
| **After a no** | **Locked out until the round ends** (decision 3) |
| Asker withdraws | The vote closes; ask again after `REASK_COOLDOWN_SEC = 20` |

While the vote runs, the joiner stays in the hub with practice letters, and the
server streams the arena to them so some of the wait overlaps loading. The
panel reads "Asking the fighters… 6".

### A refusal

- **Told at once**, and pointed at something to do: a bot duel or hub practice.
  They are never told who voted or how.
- **It can be long.** A round is up to 330 s and time can be added (+120 s a
  round), then the intermission and countdown.
- **This conflicts with [[design/no-wait]].** The user accepted it, including
  the risk of a group that always refuses.
- **Friends and party (not decided):** this page reads the lock as applying to
  asking again, with the friend and party skip still applying. So a refused
  player whose friend later joins the fight, or who joins a fighter's party,
  could enter. **To confirm.**

### The vote card must not

- sit in the centre or over the thumb areas (it goes in the top-right stack);
- take focus, or react to a tap that began as a spell hold;
- use the Y key, which opens the scoreboard (use J to let in, N for not now);
- shrink below a 44-pixel tap target (the HUD scales down to 0.35).

## Rewards

**Team size is the number of players with win credit**, not the peak, which
people who join and leave can inflate. So a fight can be scaled for more than it
rewards. Credit needs all three:

- in the fight when the boss dies;
- became a fighter while the boss had at least 25% health
  (`CREDIT_JOIN_FRACTION`);
- dealt at least 150 damage, or memorized at least 3 valid words, in the round.

| When | What |
|---|---|
| **Now, lasts the session** | Result card ("BOSS DEFEATED · Team of 4", your share, time) and a nameplate title until you leave the server |
| **Badges** | The five below, via `BadgeService:AwardBadgeAsync` |
| **Waits for PlayerData** | Best team size, wins by team size, best solo time, cosmetics ([[design/persistence-progression]]) |

No leaderstats column: the built-in player list is off
(`GameConfig.SHOW_PLAYER_LIST`, `GameConfig.luau:19`), so nobody would see it.

**Badges, to be created by the user in the Creator Dashboard (not created yet).**
A larger team also earns the smaller team badges.

| Badge | Condition |
|---|---|
| Brain Beater | Any credited win |
| Lone Speller | Credited win where nobody else ever counted as a fighter |
| Study Group | Team of 3 or more |
| Brain Trust | Team of 5 or more |
| Full Class | Team of 8 or more |

## What players see

The server sends, clients draw.

| Moment | Fighters | Joiner |
|---|---|---|
| Asks | Small card "Ava wants to join", two buttons, shrinking timer | Countdown on the portal panel |
| Admitted | "Ava is joining" | Moved in; boss bar and clock already correct |
| Refused | The card closes | Told at once, with where to go |
| Starts fighting | Bar pulses gold, "×2" badge, "+1,125 HP" at full health, "+45 s" by the clock, boss swells briefly | The same |
| Leaves or idles | No change to the bar or the scale | — |
| Win | Team size, title, badge | The same if credited, else "Joined too late for credit" |

The bar's fill does not move on a join, so the pulse and numbers carry the
message.

## Build plan

| # | Player sees | Owner and files | Tests | Size |
|---|---|---|---|---|
| 0 | Nothing | Commit the no-wait work; re-run the solo simulator baseline | Existing suites | S |
| 1 | Nothing (enabler) — **starting now** | Health: `DamageBasis`, `applyDamage.rescale`. Skills: `SkillEffects` uses the base. Boss: same for bomb and spore damage | Unchanged at scale 1; same hit at scale 3; rescale keeps the fraction | S |
| 2 | Boss and clock grow with the group — **after the round-flow work is committed** | Boss: `BossScaling`, `BossScaleRules`, `BossFights` (read-only lookup), `BossWard` floor. GameMode: `RoundManager:extendTime`. HUD: boss bar, timer. Economy: clear energy on a mid-round join | Join, leave, idle, rejoin without health falling; ward armed and up; time caps; late join | M |
| 3 | Big fights stay lively | BlockSpawner: refill setter. Boss: cooldown, ward count, target rotation | Refill at n; rotation skips dead and out-of-range players | M |
| 4 | Join vote | Lobby: `JoinVote` (pure rules), `LobbyService`, remote. Mode: `PvEBoss` opts in. HUD: `JoinVoteGui`, `PortalGui` | Majority table, early finish, AFK, batching, lock for the round, skips, bad remote input | M |
| 5 | Team-size card and titles | New Rewards domain: `BossRewards`, `RewardConstants`. HUD: result card, nameplate | Credit rules, idle alts, late joiner, solo | M |
| 6 | Badges | Rewards: `BadgeAwarder` | Fake badge service; a failure does not block the card | S |
| 7 | Better tuning | Two-player simulator, group recorder | — | L |

- **Order:** 0, 1, 2 in sequence (stage 1 runs alongside current work). Then 3,
  4 and 5 can run in parallel, except that stage 4 and no-wait stages 3–5 all
  edit `LobbyService` and take turns.
- **Studio scene work:** none. **User:** create the badges before stage 6; a
  two-client check after stages 2 and 4.

## Analytics

| Event | Value | Fields |
|---|---|---|
| `boss_join_request` | Fighters now | Route (open, vote, friend, party, locked), health band |
| `boss_join_vote` | Seconds waited | Outcome, voters, votes cast |
| `boss_scaled` | Seconds added | New fighter count, reason, health band |
| `boss_fight_end` | Fight length | Outcome, team size, peak fighters |

## Risks and exploits

| Risk | Mitigation or standing |
|---|---|
| A joiner acts once, then leaves or idles, and the boss stays big | **None beyond the act-first rule** (accepted with decision 1). Watch it in group playtests |
| Alts act once to inflate the boss against a host | The same, plus the vote below 90% |
| Join-leave cycling for time | Once per player, +120 s a round, never above 330 s left |
| Friends lend time and leave, for a solo win | Possible, up to +120 s; pays solo credit only, never Lone Speller |
| Alts used to raise team size | Each needs 150 damage or 3 valid words |
| A group refuses everyone | **Accepted** (decision 3) |
| Vote spam | One shared vote, open-door window, re-ask cooldown |
| Forged votes | Server checks the vote id, the sender's eligibility and one vote each. Clients never send scale, counts or rewards |
| Energy banked in the hub and carried in | Cleared only at round start today (`EconomyService.server.luau:161`); clear it on a mid-round join too |
| Ward stops at the wrong health after scaling | Its floor is fixed when the boss spawns (`BossWard.luau:152`); scaling must update it |
| Playtest reports go wrong | `PlaytestRecorder.server.luau:233` stores max health once; make it read live |

## Depends on other work

- A **late-join boss bar sync** was in progress; stage 2 extends it to send the
  scale.
- `BossService`, `RoundManager`, the round timer and the result card were being
  edited when this was planned.
- A **5 s intermission** ([[design/no-wait]] stage 2) shortens a refused
  player's wait.
- **Which arena is live:** `Default` and `IslandReview` both run boss fights.
  State is per arena, so either works, but tune on the one that is published.

## Timer and boss bar (closed)

The plan suspected they drew over each other: both containers were at
`(0.5, 0, 0, 8)` on `HudConstants.LAYERS.Overlay`. Stage 2 moved the boss bar to
y = 64, below the strip, and no overlap was seen on a client.

## Could not be determined

- How any group fight plays; co-op is untested and the simulator models one
  player.
- Current solo kill times: the last simulator runs do not match this build.
- Whether letters run short in a group (the island has 58; demand estimated).
- Arena streaming time on a real connection, so how much of the vote it hides.
- Whether the vote card fits the top-right stack on a phone.
- Which boss arena will be live at publish.

**Spot check (2026-12-24, wiki session, at `66ff264`):** the cited lines in
`SkillEffects`, `SpellRegistry`, `BossConfig`, `BossWard`, `PlaytestRecorder`,
`GameConfig`, `EconomyService`, the two HUD configs and the ai-playtest figures
match. The simulated-Novice death rate reads "about 4" on
[[design/ai-playtest]] (the plan said 4 to 5). `AwardBadgeAsync` and the badge
creation quota were not checked against Roblox's docs.

## Decisions (user, 2026-12-24)

| # | Question | Decision |
|---|---|---|
| 1 | Does boss health fall when someone leaves or idles? | **Never.** The plan recommended that it fall |
| 2 | When is there a vote? | **Only once the boss is below 90% health; friends and party members skip it.** 8 s, silence means yes, only a clear majority of "no" refuses |
| 3 | How strong is a refusal? | **Locked out until the round ends.** The plan recommended a 45 s delay; `REFUSAL_HOLD_SEC` is gone |
| 4 | What sets the reward? | **The number of players who helped win** (the three credit conditions) |
| 5 | Which badges? | **All five.** The user creates them; not created yet |
| 6 | When to build? | **Stage 1 now**, alongside current work; stage 2 once the round-flow work is committed |

Not asked: which stages must be in before the friends playtest (the plan
recommended 0–2 and 4).

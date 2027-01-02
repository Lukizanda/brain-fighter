---
type: design
description: Phase 22 plan (2027-01-02, not built) — saved personal bests, then a Japanese-school-style exam results banner in the lobby with three weekly top-10 rankings (fastest solo Brain defeat, different words spelled, duels won), all-time champions in the trophy cabinet, and a ribbon for players on the board. Counting rules, storage, owners, stages.
updated: 2027-01-02
---

# Leaderboards

The request (user, 2027-01-02): a leaderboard that is a physical object in the lobby,
"much like how student ranking are displayed in some highschools in Japan", with
rankings for various things. It is the first of the player rewards.

**Status (2027-01-02): saved stats and the board service are built; look decided; nothing is drawn yet.** Extends [[design/persistence-progression]]
(mastery-first) and sits on the `PlayerData` module built for [[design/tutorial]].

## Decisions (user, 2027-01-02)

| Question | Decision |
|---|---|
| Which rankings | Fastest Brain defeat (solo), most different words spelled, most duels won |
| How long they last | Both: the banner is weekly, all-time champions stand in the trophy cabinet |
| Reward | Name on the board, and a ribbon by the name in the lobby while on it |
| When | Before the public listing. Personal bests first, the banner on top. Replaces "wait for soft-launch analytics" |

The reward is earned only, never sold, and gives no gameplay advantage ([[design/monetization]]).

## What counts

| Ranking | Counts | Does not count |
|---|---|---|
| **Fastest solo** | Seconds from the boss starting to act to its death, when the fight had exactly one fighter | Any fight where a second player ever became a fighter, late joiners included |
| **Different words** | Each word once per week, and once ever for the all-time count. The word comes from `WordMemorized`, so the server has accepted it. The hub counts too: a repeat adds nothing, so there is nothing to farm | Words the scramble bomb grants (`WordGranted`): the game chose them |
| **Duels won** | A `PvPDuel` win by kill limit, clock or forfeit, at most 3 a day against the same opponent | Bot duels, draws, abandoned rounds |

- **Solo is checked on the fighter list, not the scale.** `BossFights.get(arenaId).fighters`
  stays 1 when a late joiner helps, because late joiners do not raise it. The
  list must have exactly one entry.
- **The duel cap lives in server memory**, so changing servers resets it. Saving it
  would put one player's id inside another's save, where Roblox's automatic erasure
  cannot find it. Accepted.
- **A boss kill** goes to every fighter still in the arena, not to players who only watched.
- **A boss balance change makes old times unfair.** The fastest-solo store carries a
  version in its name; raising it starts a new board.

## What players see

- **The board:** three papers on one noticeboard. Each has a title,
  ten rows (rank, avatar picture, display name, score) and a marked top three.
- **Nobody is shown as last.** Under each section, the viewer's own line: their best
  this week and how far it is from the board.
- **Empty rows invite:** "This spot is open". A new game and every Monday start empty.
- **Reset:** Monday 00:00 UTC. The banner says when.
- **Trophy cabinet:** the three large cups on the lower shelf each belong to one
  ranking, with the all-time champion's name and score.
- **Ribbon:** beside the name of anyone in a weekly top 10, in the lobby only.

### Placement

North wall, to the player's left at spawn. **The wall is not free today:** every 30-stud
section has a window 14 wide, from 12 to 26 studs up, with posts between and low
furniture below (`tools/levelart/lobby/shell.luau`, `furniture.luau`). **Decided
2027-01-02:** a board 56 wide and 22 high, its bottom about 3 studs off the floor,
centred on the post at x -630. The two windows behind it become plain wall, and the
vaulting box, springboard, ball rack, bench and duffel bag move elsewhere in the lobby.

### The look (user's pick, 2027-01-02)

**Class noticeboard:** a timber-framed board of slate-blue felt with three white papers
pinned to it, one per ranking, the title and the reset day on the felt above them.
Chosen over one long taped sheet and a dark lit scoreboard. Ribbons are dull gold,
silver and bronze for the top three, on the board and by names; ranks 4 to 10 wear
navy by their names. Mockup, local and not in git:
`nimbalyst-local/mockups/leaderboard-banner.mockup.html` (option B, ribbon 1).

Two art rules apply ([lobby README](../../tools/levelart/lobby/README.md) § Rules):

- Level art carries no letters, so the sheet is blank art and the game draws the text.
- Red, green, blue and gold are reserved for letters. The user allowed the
  medal colours here (2027-01-02), in the trophy cabinet's dull tones.

## How it is stored

`PlayerData` holds the truth for each player. The boards are a ranked copy of it.

**New `PlayerData` fields:** best solo time, boss kills, best word (word and energy),
duels won, the set of different words, and for the current week its number, best
solo time, set of words and duels won. Best word and boss kills are personal only.

**Six ordered stores:** a weekly and an all-time one for each ranking, key `User_<UserId>`.

- **The week is part of the score:** `week × 10,000,000 + value`. The banner reads only
  this week's range, so last week's rows drop out without deleting anything, and a
  player's next score overwrites their old row. One store per week would instead
  need a new erasure template every week.
- **Times are stored as `10,000,000 − milliseconds`**, so a bigger number is always better.

| Traffic | Plan | Roblox's default limit per server |
|---|---|---|
| Reading boards | All six every 2 minutes: 3 a minute | 5 + 2 per player a minute |
| Writing scores | Changed scores only, every 2 minutes and on leaving: at most about 60 a minute with 20 players | 30 + 5 per player a minute (130 with 20) |

On join, a player's saved scores are written again if the board could have missed them.
In Studio the boards use an in-memory store, as `PlayerData` does. Limits and erasure
rules were read from Roblox's docs on 2027-01-02.

**Roblox's built-in Friends and Global list** can show one of these stores later without
new storage. Not planned: the built-in list is off (`SHOW_PLAYER_LIST`).

## Owners

| Thing | Owner |
|---|---|
| Saved fields and the functions that change them | `src/server/PlayerData` |
| Listening to words, boss kills and duels, and applying § What counts | `src/server/PlayerStats` (new) |
| The week number (`StatsCalendar`) | `src/server/PlayerStats`, read by `Leaderboards` |
| Ordered stores, refresh, names, sending rows to clients | `src/server/Leaderboards` (new) |
| Fight length and the one-fighter check | `BossFights` (new read-only fields) |
| Drawing the banner, the cabinet names and the ribbon | `src/client/Leaderboards` (new) |
| The sheet, frame, wall and furniture | `tools/levelart/lobby` |

Gameplay systems do not learn that stats exist: `PlayerStats` only listens, as
`AnalyticsReporter` does. Every player-facing line is an `L(...)` line ([[design/localization]]).

## Stages

| # | Stage | Done when | Depends on |
|---|---|---|---|
| 1 | ✅ Built 2027-01-02. Saved stats and personal bests: fields, `PlayerStats`, fight length | Tests cover every row of § What counts; a playtest shows each stat move | — |
| 2 | ✅ Look: mockups of the banner and ribbon | Picked 2027-01-02: noticeboard, medal ribbons, 56 by 22 on the north wall | — |
| 3 | ✅ Built 2027-01-02. Board service: stores, week, refresh, own line | Tests cover week change, ordering, ties, failed calls and the write budget | 1 |
| 4 | The banner in the lobby: art and drawing | Seen in play on desktop and the phone simulator: full, part-full and empty | 2, 3 |
| 5 | Ribbon and cabinet champions | Seen in play with stand-in rows | 3, 4 |
| 6 | Live check in a published, unlisted place | Scores survive a rejoin and appear on a second server | 1–5 |

Stages 1 and 2 can run side by side. Personal bests also feed the result card
([[design/build-plan]] § Release plan).

**The user's part:** seven erasure templates in Creator Hub (six
boards and `PlayerData`); stage 6 with a second player.

## Stage 1 as built

`PlayerStats` listens and applies the rules (`StatsRules`); `PlayerData.getStats(player, week)`
returns a copy with counts in place of the word sets; `PlayerStats.Events.StatsChanged`
fires `(player, kind, stats)` after a change. Nothing fires on Monday: an old week reads as
empty and the next weekly stat replaces it.

Seen in play: a bot's solo boss round saved 123.445 s, which matches the log, and its
words counted while the scramble bomb's did not. Duel wins, forfeits, the daily limit
and two-fighter fights have only been tested with stand-in players.

## Stage 3 as built

`src/server/Leaderboards` holds the six boards; `src/shared/Leaderboards` holds the types
(`LeaderboardTypes` is the contract) and three remotes. A client connects to
`BoardsChanged` and `OwnLinesChanged`, then fires `RequestState` once; from then on it
gets every change. The server sends numbers, the client writes the words.

- **Ties share a rank** (1, 2, 2, 4). The lower user id is listed first and keeps the
  last row, so every server shows the same board.
- **Each refresh reads 100 rows for the same one request**, because Roblox does not say
  how it orders equal scores.
- **A local player's new score shows at once**; other servers see it after their next refresh.
- **Writes keep the better score**, so writing twice, late or from two servers is safe.
  A player's scores are all written again when their data loads.
- **The store names are in `LeaderboardStoreConstants`.** The erasure templates must match
  them; a new fastest-solo version needs two new templates.
- **Stand-in rows for looking at the boards**, in a Studio playtest on the server:
  `workspace:SetAttribute("LeaderboardStandIns", 10)`, 0 to 12, `nil` to clear.

Tested against an in-memory store only. Full suites 298/299: the miss was the NPC
combat test listed as intermittent on [[systems/Tests]], 3/3 when run alone. Real
stores, real budgets, shutdown and a second server wait for stage 6. Roblox's docs say
the sorted-read budget always answers 0, Studio answered 130; the code accepts either.

## Risks

- **A helper who lands only the killing blow is not listed as a fighter**, so the other
  player's time still counts as solo. `BossScaling` ignores first actions on a dead
  boss. Rare: popping one letter already makes a helper a fighter.
- **Unproven saves.** `PlayerData` has never saved outside Studio's mock.
- **Empty boards with few players.** The invitation rows help; analytics will show if weekly is too short.
- **Traded duel wins.** The daily limit slows it and does not stop it.
- **Word lists and scripts.** The server checks that letters were popped, so words cannot
  be invented, but a player can copy words from a list.

---
type: design
description: Phase 22 plan (2027-01-02, partly built) — saved personal bests, then two class noticeboards in the lobby, this week's and all-time, with three weekly top-10 rankings (best solo Brain score, best team Brain score, duels won), all-time champions in the trophy cabinet, and a ribbon for players on the board. Counting rules, storage, owners, stages.
updated: 2027-01-03
---

# Leaderboards

The request (user, 2027-01-02): a leaderboard that is a physical object in the lobby,
"much like how student ranking are displayed in some highschools in Japan", with
rankings for various things. It is the first of the player rewards.

**Status (2027-01-02): saved stats, the board service, both noticeboards, the Brain score, the ribbons and the champions' cups are built (stages 1 to 5). Only the live check is left.** Extends [[design/persistence-progression]]
(mastery-first) and sits on the `PlayerData` module built for [[design/tutorial]].

## Decisions (user, 2027-01-02)

| Question | Decision |
|---|---|
| Which rankings | Best Brain score solo, best Brain score in a team, most duels won. *Changed later the same day:* a score replaces the fastest time, and a team ranking replaces different words, which could be padded with easy ones. |
| How long they last | Both: a weekly noticeboard, and an all-time one on the opposite wall. All-time champions are also named on the trophy cabinet's cups (second board added later the same day) |
| Reward | Name on the board, and a ribbon by the name in the lobby while on it |
| When | Before the public listing. Personal bests first, the banner on top. Replaces "wait for soft-launch analytics" |

The reward is earned only, never sold, and gives no gameplay advantage ([[design/monetization]]).

## What counts

| Ranking | Counts | Does not count |
|---|---|---|
| **Best solo score** | The Brain score (below) of a win whose fight had exactly one fighter | Any fight a second player was in, even one who never acted (2027-01-03) |
| **Best team score** | The player's own Brain score in a win with two or more fighters | A player who did not help enough (below) |
| **Duels won** | A `PvPDuel` win by kill limit, clock or forfeit, at most 3 a day against the same opponent | Bot duels, draws, abandoned rounds |

### The Brain score

Worked out on the server at the boss's death. Only a win has a score. Starting values,
to tune after people have played:

| Part | Points |
|---|---|
| Speed | 10 for each second the fight was shorter than 330 s, never below 0 |
| Staying alive | 900, minus 300 for each death, never below 0 |
| Different words | 20 each, at most 25 words (500) |

Example: 2:10, one death, 14 words = 2,000 + 600 + 280 = 2,880.

- **Stalling must never pay.** A word is worth 2 seconds of speed, less than it takes to
  spell one. Keep that true when tuning.
- **Words** are different words memorized in this fight (`WordMemorized`), not the bomb's.
- **Same formula in a team:** the time is shared; deaths and words are the player's own.
  So teammates get different scores, and each row is a player, not a team: a row for a
  team would put several players' ids in one key, which automatic erasure cannot handle.
- **330 s is fixed,** not the round's clock, so scores compare across fights (until 2027-01-03 joiners could add time to the clock).
- **Helping enough** (from [[design/boss-scaling]]): in the arena at the
  end, became a fighter while the boss had at least 25% health, and dealt 150 damage or
  memorized 3 different words. Without it there is no team score, and the card says why.
- **Resetting the character counts as a death.** Otherwise it would be a free heal.
- **On the victory screen** each part counts up, then the total, then "New best!" when it
  beats the player's own. Everyone who scored sees theirs, solo or team.

### Details

- **Solo is checked on the fighter list, not the scale.** `BossFights.get(arenaId).fighters`
  stays 1 when a late joiner helps, because late joiners do not raise it. The
  list must have exactly one entry.
- **The duel cap lives in server memory**, so changing servers resets it. Saving it
  would put one player's id inside another's save, where Roblox's automatic erasure
  cannot find it. Accepted.
- **A boss kill** goes to every fighter still in the arena, not to players who only watched.
- **A change to boss balance or to the score's points makes old scores unfair.** Both score
  stores carry a version in their names; raising it starts a new board.

## What players see

- **The board:** three papers on one noticeboard. Each has a title,
  ten rows (rank, avatar picture, display name, score) and a marked top three.
- **A team row names who helped** (user, 2027-01-03): "with Ben, Cho" in small print under
  the player's name, up to three names, or two and "and 3 more". Rows stay one player each. See § Teammates.
- **Nobody is shown as last.** Under each section, the viewer's own line: their best
  this week and how far it is from the board.
- **Empty rows invite:** "This spot is open". A new game and every Monday start empty.
- **Reset:** Monday 00:00 UTC. The banner says when.
- **All-time board:** the same three rankings and the viewer's own line, top 10 ever, no reset.
- **Trophy cabinet:** the three large cups on the lower shelf each belong to one
  ranking, with the all-time champion's name and score.
- **Ribbon:** beside the name of anyone in a weekly top 10, in the lobby only.

### Placement

North wall, to the player's right at spawn: a board 56 wide and 22 high, its bottom about 3 studs off the floor,
centred on the post at x -630. `shell.luau` leaves out the two windows behind each board,
and the gym equipment that stood in front is elsewhere. The **all-time board** is the same size on
the south wall, at the same x. Only things lower than 3 studs stand under either board;
the ball rack was removed for lack of room.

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

**New `PlayerData` fields:** best solo and team score (with the scoring's version), best solo time, boss kills, best word (word and energy),
duels won, the set of different words, and for the current week its number, best
scores, best solo time, set of words and duels won. Only the scores and duels are ranked.

**Six ordered stores:** a weekly and an all-time one for each ranking, key `User_<UserId>`.

- **The week is part of the score:** `week × 10,000,000 + value`. The banner reads only
  this week's range, so last week's rows drop out without deleting anything, and a
  player's next score overwrites their old row. One store per week would instead
  need a new erasure template every week.

| Traffic | Plan | Roblox's default limit per server |
|---|---|---|
| Reading boards | All six every 2 minutes: 3 a minute | 5 + 2 per player a minute |
| Writing scores | Changed scores only, every 2 minutes and on leaving: at most about 60 a minute with 20 players | 30 + 5 per player a minute (130 with 20) |

On join, a player's saved scores are written again if the board could have missed them.
In Studio the boards use an in-memory store, as `PlayerData` does. Limits and erasure
rules were read from Roblox's docs on 2027-01-02.

### Teammates

- **Their ids are not in any data store.** They are other people's ids under one player's
  key, and Roblox's automatic erasure only finds the id in the key. They are in a memory
  store (`<board store>_Mates`, key `User_<UserId>`), whose entries go by themselves: a weekly
  one after 8 days, an all-time one after 30. No erasure template is needed for it.
- **An all-time entry is renewed** every 7 days while its row is on the board, without the
  accounts that no longer exist. If no server runs for 30 days the names go and the scores stay.
- **Only rows on a board are saved,** so there are at most a few dozen entries: a small game
  gets little memory-store space.
- **An entry carries the score it was made with.** Teammates of another score are not shown.
- **Who is named:** the others who helped enough for a team score in that win and were still
  in the arena at the end. In Studio the store is in this server's memory (`MemoryHashMap`).
- **Flow:** `StatsRules` → `PlayerStats.Events.TeamScored` → `Leaderboards.onTeamScored` →
  `TeamMates`, which saves, reads and renews → `Row.teammates` → `BoardText` and `NoticeboardBuilder`.
- **Left out:** the trophy cups and ribbons name one player.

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
| 4 | ✅ Built 2027-01-02. The banner in the lobby: art and drawing | Seen in play on desktop and the phone simulator: full, part-full and empty | 2, 3 |
| 4b | ✅ Built 2027-01-02. The all-time board: all-time rows and own lines from the service, a second board on the south wall | As stage 4 | 4 |
| 4c | ✅ Built 2027-01-02. The Brain score: points and counting rules, saved bests, two score rankings in place of fastest solo and different words, the breakdown on the victory screen | Tests cover every row of § The Brain score; a solo win seen in play from victory screen to board; the changed papers seen in English and Spanish, desktop and phone | 4b |
| 5 | ✅ Built 2027-01-02. Ribbon and cabinet champions | Seen in play with stand-in rows | 3, 4 |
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
  them; raising the score's version (`BrainScoreConstants.VERSION`) renames four stores and
  needs four new templates.
- **Stand-in rows for looking at the boards**, in a Studio playtest on the server:
  `workspace:SetAttribute("LeaderboardStandIns", 10)`, 0 to 12, `nil` to clear.

Tested against an in-memory store only. Full suites 298/299: the miss was the NPC
combat test listed as intermittent on [[systems/Tests]], 3/3 when run alone. Real
stores, real budgets, shutdown and a second server wait for stage 6. Roblox's docs say
the sorted-read budget always answers 0, Studio answered 130; the code accepts either.

## Stage 4 and 4b as built

Art: `tools/levelart/lobby/noticeboard.luau`. Drawing: `src/client/Leaderboards`.
`LeaderboardFeed` is the only client module that listens to the remotes; stage 5 reads
it (`subscribe`, `get`). `BoardText` decides the words, `NoticeboardBuilder` draws them,
`Noticeboard.client` connects both and stops drawing while the player is in an arena.

- **The service now also sends** `allTime` (ten rows), `isAllTimeLoaded` and
  `allTimeLines`, with no extra store requests.
- **Seen in play** full, part full and empty, from the spawn and from 25 studs, desktop
  and phone simulator, English and Spanish. Full suites 301/301.
- **On a phone at the spawn the rows are too small to read;** at 25 studs they read well.
- **Practice letters float in front of the boards** from some angles.
- **Not verified:** a real phone, two players, live stores, a native reader for the Spanish.

## Stage 4c as built

| Part | Owner |
|---|---|
| Each player's deaths, different words and damage in a fight | `Boss/Scripts/FightTally`, read through `BossFights.get(arenaId).deedsOf` |
| Points and the helping rule | `PlayerStats/BrainScore`, numbers in `BrainScoreConstants` |
| Saved bests | `PlayerData/StatFields` |
| The card | `Shared/Hud/BrainScoreBuilder` in `GameStateBuilder`; the server sends `BrainScored` once, as the boss dies |

- **All six boards are read as soon as a server starts,** one after another; a failed one
  is tried again after 60 s.
- **The finished total stays up about 4 s,** also after a skipped death scene (1.5 s and
  0.9 s until [[design/sudden-death]] lengthened both).
- **Seen in play:** the bot's solo win, 76 s, one death, six words = 3,260, the same on the
  card, in the log and on both boards; a repeat that was no new best; the card after a skip;
  Spanish on the phone simulator. Full suites 303/303.
- **Stand-ins and unit tests only:** team scores, late joiners, leavers.

## Stage 5 as built

- **Ribbon:** `LobbyRibbon` picks a player's best weekly rank, only in the lobby and only
  from boards that have loaded. `NameplateGui` hangs it in the nameplate's new `badge`
  slot, left of the name and taller than it. Players never see their own nameplate, so
  they do not see their own ribbon.
- **Cups:** `tools/levelart/lobby/trophy_plates.luau` is a rail with three cards along the
  cabinet; `TrophyPlates.client` writes solo, team and duels on them from the reader's left.
  Empty: "This cup is waiting for a name". The easel moved to the corner by the lockers,
  because it hid the solo cup.
- **Seen in play** with stand-ins, on copies of one character. Suites 308/310; both misses
  were in [[design/sudden-death]], unfinished then.
- **Not verified:** a ribbon on a real second player, through respawns and late joining;
  `trophy_plates.luau` itself has not been run (the rail was built in place with its values).

## Risks

- **A helper who lands only the killing blow is not listed as a fighter**, so the other
  player's time still counts as solo. `BossScaling` ignores first actions on a dead
  boss. Rare: popping one letter already makes a helper a fighter.
- **A strong team still helps a weak player's speed points.** Deaths and words are their own, and the helping rule keeps out idlers.
- **Unproven saves.** `PlayerData` has never saved outside Studio's mock.
- **Empty boards with few players.** The invitation rows help; analytics will show if weekly is too short.
- **Traded duel wins.** The daily limit slows it and does not stop it.
- **Word lists and scripts.** The server checks that letters were popped, so words cannot
  be invented, but a player can copy words from a list.

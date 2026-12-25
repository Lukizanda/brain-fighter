---
type: design
description: Phase 14 plan (2026-12-25; decided by the user, nothing built or played) — one spell set, with higher damage and a few duel variants in PvP. One defeat wins, target 60–90 s. Inferno is held to 50 so nobody wins by saving for it; Shield gains a shockwave; Stasis is short and cannot chain; Inferno and Stasis warn the player they are aimed at. Holds the rule, the numbers, how a variant is expressed in code, seven stages and what is unverified.
updated: 2026-12-25
---

# Duel Spells

How spells differ when the enemy is a duelist: a player, or the duel bot.
Companion to [[design/gameplay-loop]] § Spell roster, [[design/bot-duel]] and
[[systems/SpellRegistry]].

**Status (2026-12-25): stage 1 built** (§ Stage 1 as built), stages 2 onward
not. Apart from the measured damage, every number is from the code or from
arithmetic. No person has played the new damage.

## Why

The user played the bot duel and asked whether PvP needs different spells. What
felt wrong, in their answers:

- being frozen or unable to act;
- hits that could not be dodged;
- a fight that dragged, then ended too suddenly;
- "there was no way to repulse someone if they kept chasing me".

They played before Frost Nip became a slow, and against a bot that takes 5×
damage. That bot never casts Shield, Stone Wall or Stasis.

Reading the code added four problems:

| Problem | Today |
|---|---|
| Damage is too low for the clock | An average player earned about 39 mana a minute in the boss fight. All of it on red, never missing, is under two defeats in 3 minutes; a human duel needs three |
| Healing beats damage for the same mana | 5 mana heals 15 or deals 7; 20 mana heals up to 100 and shields 40, or deals 32 |
| Shield is far stronger than its 40 | A blocked shot costs the pool a flat 5 (`SHELL_BLOCK_COST`, made for the boss's volleys), so a 10-mana Shield stops eight Fireballs |
| Stasis can chain | The boss has 4 s of refreeze protection; a duelist has none |

## The rule

1. **One spell set.** Same names, colours, costs and hold times everywhere.
2. **A spell gets a duel variant only if, against a player, it** takes away
   their turn, undoes damage faster than an equal spend can deal it, or lands
   with neither warning nor a way to avoid it.
3. **No single spell defeats a full-health duelist**, the bot included.
4. **The boss fight does not change.**

## Decisions (user, 2026-12-25)

| # | Question | Decision |
|---|---|---|
| 1 | One spell set or two | One, with variants where needed |
| 2 | Shape of a duel | **One defeat wins, in about 60–90 s** between average players |
| 3 | Damage | Firebolt 17.5, Fireball 40, **Inferno 50**, Frost Nip 12.5 |
| 4 | Shield | A blocked shot uses up its real damage |
| 5 | Shield, being chased | Casting it knocks opponents back, with a shockwave effect (the user's idea): 40 studs reach, about 20 studs of push. It does **not** cancel a charge, for now |
| 6 | Sanctuary | Heals half, keeps the 40 shield |
| 7 | Stasis | 2.5 s freeze, then 4 s of refreeze protection |
| 8 | Frost Nip | Flies as a shot that can be dodged; still slows for 3 s |
| 9 | Casting while frozen | **Red only**, as built. Mend and Shield stay refused |
| 10 | Telling players | A short list on the portal panel (§ Panel text) |
| 11 | Duel-only spells | Parked until two people have really duelled |
| 12 | Warning the receiving player | **Inferno and Stasis**, with a cue on the receiver's own screen (§ The warning) |

**Why Inferno is 50.** The first proposal was 2.5× damage on everything, which
made Inferno 80. The user objected that nothing could stop it and the first
player to reach it would win. That was right: Fireball gave the same damage for
the mana but can be dodged, so saving for Inferno was always best. At 50 it is
reliable but poor value.

## Every spell in a duel

Against a 100-health duelist.

| Spell | Mana | Boss fight | Duel | Hits to defeat | Mana to defeat |
|---|---|---|---|---|---|
| Firebolt | 5 | 7% | **17.5** | 6 | 30 |
| Fireball | 10 | 16% | **40** | 3 | 30 |
| Inferno | 20 | 32% | **50** | 2 | 40 |
| Frost Nip | 5 | 5%, 3 s freeze, instant | **12.5**, 3 s slow, **a shot** | 8 | 40 |
| Mend | 5 | heals 15% | unchanged | | |
| Stone Wall | 10 | 6 s barrier | unchanged | | |
| Sanctuary | 20 | full heal + 40 shield | **half heal** + 40 shield | | |
| Shield | 10 | absorbs 40; a blocked shot costs 5 | absorbs 40; **a blocked shot costs its damage; shockwave** | | |
| Stasis | 20 | 5 s freeze, 1.5× damage | **2.5 s**, 1.5× damage, **no refreeze for 4 s** | | |

What the numbers are meant to do:

- **Shield answers Inferno**, given the warning below. Shield takes 1 s and half
  the mana, and cuts the hit from 50 to 10.
- **One Shield stops one Fireball**, at the same price.
- **Mend about matches a Firebolt**, so it needs no variant.
- **Stasis cannot set up an Inferno** on the frozen player: the hold (3 s) is
  longer than the freeze. It can set up a Fireball (1 s hold, 60 damage).

**Expected length: 90 s to 2 minutes, above the target.** Half of 39 mana a
minute on red reaches 30–40 mana in about that time, before misses. If the
scripted duels confirm it, raise Firebolt and Fireball before Inferno.

## The warning

The user asked whether Inferno should telegraph to the player it is aimed at.
It has to, because the answer to it (Shield, or cover) needs time.

**Today's sign is not enough.** An orb grows over the caster's head, named after
the tier reached. A watcher's orb changes only at tier crossings, so it reads
"Fireball" from 1 s and "Inferno" at 3 s, when it can already be released. Walls
hide the orb, no charging sound was found in its code, and a player looking at
letters misses it.

**In duels, the receiver gets:**

- a glow at the screen edge on the caster's side, red for Inferno and blue for
  Stasis, with a rising sound;
- from about 1.2 s into the charge, so about 1.8 s before it can land: 1 s to
  raise Shield and 0.8 s to react;
- only when the caster has the 20 mana, so a held Fireball or Shield raises no
  false alarm;
- a fade once the caster has no line of sight, which teaches that hiding works.

A blue charge may still turn into nothing: the caster can stop at Shield. Shield
does not stop a freeze; cover does.

**The server must check the hold.** No check was found that a tier 2 or 3 cast
was held for its time, so a cheating client could skip the warning. The server
already hears a charge start; it should refuse a release that comes too early,
with an allowance for lag.

| Thing | Owner |
|---|---|
| When a warning starts and stops, and who gets it (it knows the caster's mana) | `ChargeStateService`, for players and the bot alike |
| The glow and the sound | a new client controller; it only draws |
| The hold check | `CastPipeline`'s caller for players; the bot already waits its hold |

## How a variant is expressed

**One switch: is the caster's arena a duel?** The caster's arena picks the skill
data once, at the start of a cast.

Target class, which `chill` uses, cannot carry all of this:

- Shield, Sanctuary and Mend land on the caster, who is a player in both modes.
- Frost Nip's delivery decides whether the cast needs line of sight, before a
  target is picked.

`allowsPvP` is not the switch either: it is false in the bot duel.

| Thing | Owner |
|---|---|
| Whether a mode is a duel: new `isDuel` in the mode config, true for `PvPDuel` and `PvPBotDuel` | the mode modules ([[systems/GameMode]]) |
| Each spell's variant: an optional `duelSkill` beside `skill`, pure data | `SpellRegistry` |
| Choosing between them, once per cast, for client, server and bot | one function in `SpellRegistry`; `SpellExecutor`, `CastPipeline`, `SpellCastController` and `DuelBot` call it |
| What a blocked shot costs: a delivery parameter on the duel shots, default the flat 5 | `SkillDelivery` |
| The push: a new `shove` effect | `SkillEffects` |
| Refreeze protection for duelists: the boss's mechanism with its own constant | `SkillEffects` |

`chill` stays as built: it already slows duelists and freezes everything else.

**The push needs care.** A player's own client moves their character, so a
velocity written by the server may not hold. The existing `knockup` writes one
that way, only upwards, and has not been checked on a player here. Expect the
victim's client to apply the push, and the server to apply it to the bot.

### Defaults set by this plan, not asked

- A shot stopped by a Shield is fully stopped, even if the pool had less left
  than its damage. Frost Nip's slow does not land either.
- A second Stasis neither extends a running freeze nor adds its 1.5× damage
  during the protection.
- The shockwave reaches only opponents the caster may target and can see. It
  comes from Shield only, not Sanctuary, and only in duels.
- Shields still stack.
- The hub uses the boss-fight numbers.

## The bot

| Change | Why |
|---|---|
| Handicap 5× → **1.5×** to start | Under 2×, one Inferno (75) cannot defeat it |
| Raises Shield when it sees an Inferno being charged, with its persona's reaction chance and delay (60%, 0.7 s) | Shows players the counter. It must save 10 blue, which its spare Frost Nip spends today |
| Frost Nip gets the aim error other shots have | Follows from it being a shot |
| Loss tips for Inferno and Frost Nip rewritten | Shield, and dodging, are now the answers |

It still never chains Stasis into Inferno, and keeps its Frost Nip gaps.

**The bot gets harder:** its hits do about 2.5× what they did, and it takes less.
A novice already cannot score against it. Win rates must be measured again, with
the bot's search time as the first lever.

## Panel text

Approved by the user, for the Duel and Bot Duel portal panels:

> In duels:
> Spells hit harder.
> Shield pushes rivals back.
> Frost Nip can be dodged.
> Freezes are shorter.
> Sanctuary heals half.

It goes live only when every line is true (stage 6).

## Stages

Each stage is one commit. Stage 0 is the chill-and-melt work (`5d2e43e`), which
this plan builds on and does not change.

| Stage | Work | Test |
|---|---|---|
| 1 | `isDuel`, `duelSkill` and the one chooser; duel damage; human duels end at one defeat (`DUEL_KILL_LIMIT` and the place's `DuelKillLimit` attribute, then save the place); bot handicap 1.5 | Each spell's damage in both duel modes and in a boss arena; no spell takes a full-health duelist or bot to 0; client and server choose the same skill |
| 2 | Shield's block cost, Sanctuary's half heal, Stasis's length and protection | One Fireball empties a Shield; a boss shot still costs 5; a second Stasis neither extends nor amplifies; Sanctuary heals fully in a boss arena |
| 3 | The warning for Inferno and Stasis, and the server's hold check | The receiver is warned about 1.8 s before release; not when the caster lacks 20 mana; not in a boss arena; it fades behind cover; an early release is refused and refunded, a laggy honest one is not |
| 4 | Frost Nip as a shot: ice projectile look, sight rule no longer applied to it in duels | It misses a target that moves, slows one it hits, stops at a wall; still instant in a boss arena |
| 5 | Shield's shockwave: `shove`, the ring, a sound | Pushes an opponent in reach and in sight; never a boss-fight teammate; nobody is pushed out of the arena |
| 6 | Bot raises Shield, new loss tips, panel text | The bot shields a charged Inferno when it has the mana, and not when it lacks it |
| 7 | Tuning, then the two-client duel | § Measuring |

Stages 2, 4 and 5 all edit `SpellRegistry` and the Skills modules, so build them
one at a time. New sounds need the user's yes before any upload.

## Stage 1 as built (2026-12-25)

`isDuel`, `duelSkill` and the one chooser ([[systems/SpellRegistry]] § Duel
versions); `DUEL_KILL_LIMIT` 1 with the place's `DuelKillLimit` set to 1 (set in
Studio 2026-12-25); handicap 1.5. Gate 201/201. `FightSim` unchanged (boss only).

Damage measured through real server casts, on a base of 100 for duelists and
the bot (again ×1.5 under Stasis):

| Spell | Duelist | Bot (1.5× handicap) | Boss arena |
|---|---|---|---|
| Firebolt | 17.5 | 26.25 | 7 |
| Fireball | 40 | 60 | 16 |
| Inferno | 50 | 75 | 32 |
| Frost Nip | 12.5 | 18.75 | 5 |

- A Shield (40) lets 10 of an Inferno through on a duelist, 35 on the bot. A
  blocked shot still costs a flat 5 until stage 2.
- Splash: by the code everyone within 7 studs takes the full 40; not tested
  separately.
- No single spell defeats a full-health duelist or bot. **One pair does: Stasis
  then Inferno on the bot, 112.5.** Known, for the user to judge; stage 2
  shortens Stasis to 2.5 s.
- 14 scripted duels followed the build, but with cover not blocking instant
  spells (`4106c28` made the six cover boxes invisible and the sight rule ignores
  fully transparent parts; being fixed separately), and 88 of 118 recorded hits
  were Frost Nip. **Their win rates and lengths are provisional: do not tune from
  them.** A re-run follows the fix.
- **Cover (2026-12-25):** it blocks sight again and now breaks to spell shots,
  so it only delays an Inferno rather than stopping it for good
  ([[systems/BreakableWalls]] § Spell damage).
- **A double defeat is a draw** in human duels too (2026-12-25): "DUEL OVER /
  Draw", through `PvPDuel.limitReached`, shared with the bot duel.
- **Unverified:** a live human duel, two clients, and anything played by a person
  at the new damage.

## Measuring

| Question | How | Goal |
|---|---|---|
| How long is a duel | Scripted Average player against the bot (`PlaytestArena = "PvPBotDuel"`), at least 10 rounds | Median 60–90 s; few rounds reach the 3-minute timer |
| Is the bot fair | The same rounds, and a Novice run | Average wins about 65%; a Novice can score |
| Is it a race to Inferno | Which spell lands the last hit, and who cast Inferno first | The first Inferno does not decide most rounds |
| Is the boss fight the same | The boss simulator before and after | Same results |
| Does it feel right | The user's own bot duel, then two people | The five complaints in § Why are gone |

The fight simulator models only the boss fight, so it cannot answer the duel
questions.

### Results, 2026-12-25: scripted duels with working, breakable cover

No tuning values changed. A draw means the 3-minute clock ran out. The earlier
run is **invalid** (cover did not block instant spells) and is shown only for
contrast.

| | Average | Average, invalid run | Novice | Novice, invalid run |
|---|---|---|---|---|
| Duels | 10 | 10 | 6 | 4 |
| Won / lost / drawn | **3 / 2 / 5** | 4 / 3 / 3 | **0 / 4 / 2** | 0 / 4 / 0 |
| Median length | **164 s** | 179 s | **157 s** | 122 s |
| Range | 53–191 s | 77–182 s | 136–182 s | 105–157 s |
| Hits on the bot, all duels | 23 | 40 | 11 | 1 |
| Bot's Frost Nip hits, average gap | 41 s | 40 s | 38 s | 25 s |

| Target | Verdict |
|---|---|
| Median 60–90 s | **Missed.** 1 duel of 16 in range; 7 ran out the clock |
| Average wins about 65% | **Missed** at 3 of 10 (3 of the 5 decided, too few to rely on) |
| A Novice can score | **Partly.** Every novice landed a hit; none won |

**Why duels run long** (the builder's reading). Damage a minute in Average
duels: the player takes 39 and the bot 35 (37 and 46 in the invalid run), so 100
health lasts 2.5–3 minutes before any healing.

1. **Too few attacks from the player:** 14 Fireballs launched (11 hit) and 12
   Frost Nips in ten duels; no attack in two of them, and a median first attack
   of about 58 s in the rest. A wait for mana is suggested; mana was not
   recorded.
2. **The bot leans on its weakest spell:** Frost Nip was 34 of its 46 hits on the
   Average player and 47% of its damage.
3. **Healing gives health back:** 3 Sanctuaries and 6 Mends by the bot.
4. **Fireball decides duels:** the last hit in 4 of the 5 decided ones; without
   two Fireball hits on one side, duels mostly ran out the clock.

The sight fix hurt the player more than the bot: the Average player's Frost Nip
hits fell from 28 to 12, while the bot waits for a clear view and all 59 of its
Frost Nips landed.

**Cover and sight**

- **No cover broke in 16 duels.** Neither scripted side shoots at cover (both
  want a clear line first); 1 of 56 launched shots hit a piece. This says nothing
  about whether people will break it or whether 4 health is right.
- **No instant got through full cover.** 6 of 76 instants were allowed with the
  head and torso hidden but the top or a side showing. The rule intends that; **a
  person must judge whether it feels unfair.**
- Nobody cast Inferno or Stasis, so neither is measured.

**Limits:** small samples, scripted players who do not use cover as people do,
raw per-hit data not kept, console not checked for errors.

**Recommended order**

1. Stage 2 (halved Sanctuary, shorter Stasis), before any tuning.
2. Stage 3, the warning.
3. Stage 4 (Frost Nip as a shot, which can also damage cover).
4. Re-measure: at least 10 duels for each player, recording mana earned and when
   each side could first afford a Fireball.
5. If duels are still long, the rate of attacks before damage.
6. If the bot still wins too often, its search time, one change at a time.

Also: a person should play a few bot duels to judge cover.

## What must not change in the boss fight

Damage shares, the flat 5 for a blocked shot, Sanctuary's full heal, Frost Nip's
instant freeze, Stasis's 5 s and the boss's own 4 s protection. No shockwave and
no screen warning.

## Not verified

- Duel length, win rates and the 39 mana a minute, which was measured in one
  boss fight, not a duel.
- That a push works on a player's character, and that 20 studs is safe near
  arena edges.
- That the shockwave helps against the bot: it stays 35–60 studs away, so a
  40-stud ring reaches only the near edge.
- That 1.8 s is enough for a young player to notice, choose and raise Shield.
- Anything between two people. The two-client duel check has never been run.

## Watch while tuning

- **Tapping Firebolt:** six taps win for 30 mana with little warning. They can be
  dodged.
- **Stacked Shields** before a fight. If they stall duels, a recast should refill
  to 40 instead of adding.
- **A wasted Stasis:** the caster pays 20 mana against a protected target and is
  told nothing. It may need an "Immune" cue.
- **Inferno still too strong:** let the shockwave cancel a charge (decision 5).
- **Still feeling chased:** a push on Fireball, which works at range.

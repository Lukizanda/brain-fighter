---
type: design
description: Phase 14 plan (2026-12-25; decided by the user; stages 0, 1, 1b and 1c built, no person has played them; stage 2 on hold since 2026-12-30) — one spell set, with higher damage and a few duel variants in PvP. One defeat wins, target 60–90 s. Inferno is held to 50 so nobody wins by saving for it; Shield gains a shockwave; Stasis is short and cannot chain; Inferno and Stasis warn the player they are aimed at. Holds the rule, the numbers, how a variant is expressed in code, seven stages and what is unverified.
updated: 2027-01-02
---

# Duel Spells

How spells differ when the enemy is a duelist: a player, or the duel bot.
Companion to [[design/gameplay-loop]] § Spell roster, [[design/bot-duel]] and
[[systems/SpellRegistry]].

**Status (2026-12-25): stage 1 built** (§ Stage 1 as built), stages 2 onward
not. **2026-12-30:** stages 0, 1, 1b and 1c are built ([[design/build-plan]]
§ Phase 14); stage 2 is on hold. Apart from the measured damage, every number is from the code or from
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
| Frost Nip | 10 (was 5) | 10%, 3 s freeze, instant | **25** (was 12.5), 3 s slow, **a shot** (stage 4) | 4 | 40 |
| Mend | 5 | heals 15% | unchanged | | |
| Stone Wall | 10 | 6 s barrier | **charges the rival: 25** (2026-12-26, § The Charging Wall) | 4 | 40 |
| Sanctuary (replaced by Pootunia 2026-12-31, § Ideas) | 20 | full heal + 40 shield | **half heal** + 40 shield | | |
| Shield | 5 (was 10) | absorbs 25 for 4 s, taps add up; a blocked shot costs 5 | the same, but **a shot spends its damage, and what is left gets through; shockwave** (stage 5) | | |
| Stasis | 20 | 5 s freeze, 1.5× damage | **2.5 s**, 1.5× damage, **no refreeze for 4 s** | | |

Shield and Frost Nip changed places on 2026-12-26 (§ The blue swap), which replaces
the two Shield points below.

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

- *(Replaced 2026-12-26: the damage a shield cannot hold gets through.)* A shot
  stopped by a Shield is fully stopped, even if the pool had less left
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

## Stages 3, 5 and 6 as built (2027-01-01)

**Stage 4 is cancelled (user, 2027-01-01): Frost Nip stays instant in duels.** Since
the blue swap its orb shows for 1 s, so cover and one Shield tap answer it. This
replaces decision 8 and every line below that calls it a shot.

**The warning** ([[systems/ChargeCast]] § The duel warning)
- A red glow on the receiver's screen edge, on the caster's side. Inferno only.
- It starts **1.7 s** into the hold, not 1.2: the bot holds a Fireball for 1.5 s, which
  would raise a false alarm, and Shield is now a tap, so 1.3 s is enough to notice and
  tap twice (set by the director).
- A player with 20 red who holds a Fireball past 1.7 s still shows it.
- The sound is a placeholder (`bossLaserCharge`).

**The hold check.** In a duel the server refuses a tier 2 or 3 spell that was not
held for its time, with 0.4 s for lag, and refunds it. Inferno must also have been
held with 20 red for 1.6 s. So **mana gained mid-hold no longer jumps to the top
tier**: the charge climbs to it from the tier it had reached, in every mode.

**The shockwave.** Every Shield tap in a duel pushes each rival within 15 studs that
the caster can see about 20 studs away ([[systems/SkillPipeline]] § Shove).

**The bot** ([[systems/BotDuel]] § Shield). Its 1.5x handicap applies before the shield
absorbs, so an Inferno does it 75: two taps let 25 through, one 50.

**Panel text** (approved by the user, 2027-01-01, replacing § Panel text). It lives in
`Lobby.DuelNotes`, on portals whose mode is a duel:

> In duels:
> Spells hit harder.
> Shield pushes rivals back.
> Stone Wall charges at your rival.
> Red glow? Inferno is coming!

**Checked (2027-01-01).** Full run 260 of 261; the one failure was the new hold test asking
for more mana than the 60 cap, and it passed after the fix (Skills 29/29). In a live bot duel
the real player was pushed 19.6 to 20.0 studs, upright, and stopped at the wall; the push was
sent by hand. The door panel was seen on the Bot Duel door. The glow was redrawn as many
faint bands after a look at it, passes its test, and was seen only as a preview.
**Not checked:** a person playing it, two players, a phone, the placeholder sound, the ring's
look, the bot shielding in a live duel (tests only).

## Stages

Each stage is one commit. Stage 0 is the chill-and-melt work (`5d2e43e`), which
this plan builds on and does not change.

| Stage | Work | Test |
|---|---|---|
| 1 | `isDuel`, `duelSkill` and the one chooser; duel damage; human duels end at one defeat (`DUEL_KILL_LIMIT` and the place's `DuelKillLimit` attribute, then save the place); bot handicap 1.5 | Each spell's damage in both duel modes and in a boss arena; no spell takes a full-health duelist or bot to 0; client and server choose the same skill |
| 2 | **Replaced and built 2026-12-31: Blizzard for Stasis, Pootunia for Sanctuary, see § Ideas.** What it was: Sanctuary's half heal, Stasis's length and protection (**Shield's block cost was built with the blue swap, 2026-12-26**) | A Fireball leaves 15 through one Shield tap; a boss shot still costs 5; a second Stasis neither extends nor amplifies; Sanctuary heals fully in a boss arena |
| 3 | The warning for Inferno and Stasis, and the server's hold check | The receiver is warned about 1.8 s before release; not when the caster lacks 20 mana; not in a boss arena; it fades behind cover; an early release is refused and refunded, a laggy honest one is not |
| 4 | Frost Nip as a shot: ice projectile look, sight rule no longer applied to it in duels | It misses a target that moves, slows one it hits, stops at a wall; still instant in a boss arena |
| 5 | Shield's shockwave: `shove`, the ring, a sound | Pushes an opponent in reach and in sight; never a boss-fight teammate; nobody is pushed out of the arena |
| 6 | Bot raises Shield, new loss tips, panel text | The bot shields a charged Inferno when it has the mana, and not when it lacks it |
| 7 | Tuning, then the two-client duel | § Measuring |

The blue swap changes stages 2 to 6: see § The blue swap, *What it changes in the
stages*.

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

## The blue swap (decided by the user, built 2026-12-26)

The user: *"Should shield be swapped for frost nip? It seems shield needs to be a
skill that needs to be more twitch then frost nip."* In play they had felt Shield
too slow to stop a spell they saw coming, and the bot's Frost Nip coming out of
nowhere too often.

**The reason it was right.** A Fireball lands 1.6 to 2.1 s after its orb appears
(1 s hold, then 35 to 60 studs at 55 studs/s). With 0.7 s to react, a Shield held
for 1 s is up at 1.7 s. A tap is up at 0.7 s. A tap always casts tier 1, so an
instant Shield has to be tier 1.

| Question | Decision |
|---|---|
| Where | Duels and the boss fight alike, so one set to learn. Rule 4 (the boss fight does not change) gives way for these two spells |
| Shield | Tier 1, 5 mana, instant. Absorbs **25** for **4 s** |
| Tapping again | **Adds** another 25 (the user's change to a proposed refill), so a big spell can be blocked by someone who sees it coming |
| Feedback | The user asked for it: a stronger shield must look stronger |
| Frost Nip | Tier 2, 10 mana, 1 s hold. Damage doubled: **25** in a duel, **10%** on a boss; the 3 s slow or freeze is unchanged |
| Shockwave (stage 5) | Stays on Shield, but reaches **15 studs**, not 40 |

**Set by the builder, not asked:** each tap has its own 4 s, so a shield cannot
be kept up or stored; damage takes the oldest tap first; there is no cap on taps
(the cost is the cap: 60 mana buys 12). Sanctuary keeps its 40 with no clock.

**What a duel spell costs to block:**

| Spell | Its mana | Damage | Through one tap (5) | Through two taps (10) |
|---|---|---|---|---|
| Firebolt | 5 | 17.5 | 0 | 0 |
| Fireball | 10 | 40 | 15 | 0 |
| Frost Nip | 10 | 25 | 0, no slow (2026-12-29) | 0, no slow |
| Charging Wall | 10 | 25 | 0 | 0 |
| Inferno | 20 | 50 | 25 | 0 |

Red's small spells trade evenly. Inferno, Frost Nip and the wall are blocked for
half their price, if the player times it. **Watch whether that makes duels
longer**; the first lever is the 4 s, then the 25.

**Not chosen:** swapping in duels only (the same tap would do different things,
and the buttons, orb names, prices and ledger would all need the mode, because
`forCaster` swaps a spell's skill, not its tier); a 40-absorb parry of 2 s; a
20-absorb shield with no clock.

**What it changes in the stages**

| Stage | Change |
|---|---|
| 2 | Shield's part is built. Sanctuary and Stasis remain |
| 3 | The warning keeps its 1.8 s, now with about 1 s to spare instead of none. The hold check covers Frost Nip and not Shield. A blue charge past 1 s is no longer a Shield |
| 4 | The look is `projectile_blue_t2`. Frost Nip now shows an orb for 1 s first, so check that a shot is still wanted. **Decided (user, 2026-12-29):** a Frost Nip whose damage a shield fully holds does not slow either. **Built** as `stoppedByShield` for every delivery, so the shot needs nothing more. The bot takes 1.5×, so one tap does not stop its slow |
| 5 | 15 studs, and the `shield_shockwave` look is drawn for 40, so it must shrink. **Decided (user, 2026-12-29): every tap pushes** ("it might be fun hijinks"). Watch for a rival pinned against a wall; the fallback is first tap only |
| 6 | The bot needs 5 blue for a Fireball or Frost Nip and 10 for an Inferno. The Inferno and Frost Nip tips are already rewritten |

**The boss fight** (simulator, 200 fights each, same mode and level state for both):

| Persona | Win, old → new | Time to kill | Deaths |
|---|---|---|---|
| Average | 99% → 99% | 155 → 153 s | 2.1 → 2.0 |
| Turtle | 99% → 99% | 137 → 138 s | 0.7 → 0.8 |
| Strong, Combo | unchanged (they cast neither) | | |
| **Novice, taps only** | **89% → 70%** | 189 → 218 s | 4.3 → 4.6 |
| **Rusher, taps only** | **93% → 73%** | 180 → 224 s | 7.0 → 7.8 |
| Novice, holds for Frost Nip | 86% | 191 s | 4.5 |
| Rusher, holds for Frost Nip | 92% | 185 s | 7.1 |

A player who only taps loses Frost Nip's damage and freeze, and gets Shields at
random moments. Those who learn the 1 s hold lose almost nothing, so the tutorial
prompt for holding matters more than it did. The simulator never times a Shield,
so it cannot show what a well-timed one is worth.

**Duels** (Average script against the bot, 4 full rounds, too few to tune from):
1 won, 3 drawn on the clock, about 176 to 182 s. The bot's first attack came
37 to 69 s in. Neither side taps Shield, so this only shows nothing broke and that
**duels are still too long**.

**Not verified:** any person playing it; whether 4 s and 25 feel right; the
swapped casts by ear (Shield's cast is about 20% quieter as a tier 1 cast, Frost
Nip's louder as a tier 2).

## Ideas: new top spells for green and blue (2026-12-30)

The user wants to rethink Sanctuary and Stasis instead of only weakening them.

| Colour | State |
|---|---|
| Blue | **Built 2026-12-31: Blizzard replaces Stasis** (decided by the user 2026-12-30). Not yet played by a person |
| Green | **Built 2026-12-31: Pootunia, an onion that lobs bombs, replaces Sanctuary** (decided by the user) and slowly heals its caster and teammates nearby. It does not draw the boss: too much on top of already complex fights. Not yet played by a person |

### Blizzard: starting numbers (set by the director, not the user; tune in play)

- 20 mana, 3 s hold, in duels and boss fights alike.
- Lands where the target stands at release. The floor ring shows for 0.6 s
  before anything hurts. The storm stays put for 4 s, radius 10 studs.
- Needs no line of sight and covers both sides of a cabinet: its job is to push
  a hiding player out.
- **Duelist inside:** 8 damage a second, and the slow (half speed) while inside
  and 1 s after. Casting stays open. A shield that holds a tick stops its slow.
- **Boss inside for 1 s:** frozen once per storm for as long as Stasis froze it,
  under its existing refreeze protection, and it takes 1.5x damage while frozen.
  This keeps the big team hit. Duelists never take the 1.5x.
- Red still melts the slow. Teammates are never hurt or slowed.
- The floor ring is the warning, so stage 3 covers Inferno only.
- **As built:** code and rules in [[systems/SkillPipeline]] § Blizzard. Two choices
  made in the build: the boss takes no damage from it, and two storms' damage adds up.
- **Measured** (simulator, 500 fights, one player): win rates within 1 point.
  Strong and Combo, who cast it, take about 4 s longer (3%). The team hit is not
  measured. In a scripted bot duel one cast did 30 to the bot, which walked out.
- **Not verified:** a person, the real boss and uneven ground, two clients, a phone.

### Pootunia, the turret plant: starting numbers (set by the director; tune in play)

The name is the user's (2026-12-31).

- 20 mana, 3 s hold, in duels and boss fights alike.
- Rooted where its caster puts it (below), one per caster, lasts 16 s (10 until the user asked for longer,
  2026-12-31), dies to one Fireball. A big lobbed bomb every 4 s (below).
- The rival destroys it by targeting it (below). It is never the default target,
  so it never soaks up an Inferno by surprise; shots that cross it hit it.
- It works for the caster from behind cover, and Blizzard drives the rival out to it.
- **Heals its caster, and teammates (user, 2026-12-31), 3 a second within 8 studs**,
  so 48 at most each over its life (5 a second while it lived 10 s):
  what the half heal would have given, but earned by holding a spot the rival can
  attack. Sanctuary's 40 shield goes with it.
- **A bomb and its cloud do 4.1% of a boss's health** (blast 2.5%, four beats of 0.4%).
  With one 4% blast: simulator, 500 fights a persona, Sanctuary to
  Pootunia: win rates within 1 point. Weak evidence: the personas plant about once in 3 to 8
  fights, and 3% to 8% a bomb gave nearly the same times. A person has to judge it.
- **Heals do not stack:** near several plants a player is healed by one (set by
  the director), or four players could sit in 20 a second.
- **It blocks boss attacks (user, 2027-01-01);** until then they passed through it. It stops
  what a wall stops: the eye laser, aimed shots and bomb seekers. Slams still reach behind
  it, as they do behind walls. The boss never aims at it. Director's number: each hit it
  stops costs it 1 of its 25 health, so it outlasts one full laser (20 hits) and falls
  during a second. It comes up 40 degrees to one side, so its caster has to step behind it.
  Simulator, 300 fights a persona, with and without: the same win rates. Weak evidence: the
  personas do not hide behind it.
- **Look (user, later on 2026-12-31): the "Stink Onion".** From the user's own
  sketch: a fat, ribbed, pointed bulb on splayed roots, with a small sprout and
  flower at the tip, about 1.5 times a character's height. No face. It swells and
  burps a baby onion out of the top; it loses layers as it is hurt. This replaces the
  tall whoopee flower, which was built and shown but never committed. Turned
  down before it: a potted flower with a face (too close to Plants vs. Zombies).
  Not chosen: a patched rubber bulb, a glowing volcano pod. As built it is 7.5 studs
  tall: magenta with a petunia for your side, dark violet with acid-green spikes for a rival's.
  **Modelled meshes since 2027-01-02** (user), in the same colours and size: one smooth
  ribbed bulb, curled husks, forked roots. The leaves stay behind the flower, because in
  front of it they read as eyebrows over an eye.
- **The shot (user, 2026-12-31):** the bulb swells, squashes to half its height, then
  springs up tall as the bomb leaves, 0.72 s in all. Killed before that, it fires nothing.
- **Shots are lobbed bombs (user, 2026-12-31), not seeds.** Aimed where the target
  stands when fired; a circle on the floor shows where it lands. It flies over
  cabinets and the blast ignores them, so hiding still means moving. Cabinets are not
  damaged.
- **Bigger, rarer bombs that leave a stink cloud (user, 2026-12-31).** Director's
  numbers: one every 4 s (was 2.5), 1.8 s in the air (was 1.2, then 1.6), 7 stud circle (was 5).
  The cloud fills the circle for 4 s and hurts once a second whoever is inside. In a
  duel the blast does 10 and each beat 3, so 22 for standing in it all (was a single
  14) and 88 for standing in all four. The gas is soft smoke, not solid balls. The
  cloud was the point: it takes a spot away for a while instead of only hitting it.
- **A higher arc (user, 2026-12-31).** The bomb tops out about 24 studs over the floor
  (was 20). Lamps in the duel room hung at 21; since the bigger arena they are at
  about 34, clear of it.
- **It finds its own place (user, 2027-01-01).** Choosing the spot was too much to do in a
  fight, so the marker and the tap of 2026-12-31 are gone for this spell (Stone Wall keeps
  them). Letting go casts at once, on a clear spot the client picks. The director's numbers:
  7 studs out, 40 degrees to the right of the camera's heading, so it hides neither the
  caster nor the rival; then the left, wider, farther (10.5 and 14) or closer (4), and
  behind last. **It should look solid (user, 2027-01-01):** it is drawn see-through between
  the camera and its caster or round the caster, so a spot where that would happen within
  1.2 s, if they run on as they are, is taken only when no other is clear. With
  nothing clear it grows where the caster stands. 7 studs is inside the 8 stud heal, so it
  heals its caster from the start; at 16 they had to walk to it.
- **It grows from a thrown seed (user, 2027-01-01).** It used to appear with nothing to say
  who made it. The caster tosses a seed underarm and the plant comes up where it lands,
  about 0.6 s after the cast. Only the picture waits: the heal, the hit box and the bomb
  clock still run from the cast. The bot's seed flies but its arm does not move.
- The whole bulb is the hit box and the tap area.
- **Sounds:** twelve in use for this and Blizzard, uploaded and approved by Roblox
  (2026-12-31). Shot, hurt and destroyed were remade as a toot, an air leak and a
  let-go balloon; `tools/sfx/chosen.json` keeps the ids they replaced. Picked without
  a listening round at the user's request; nobody has heard them.

### Tap to target (decided by the user, 2026-12-30; built with the plant)

Every attack spell aims itself at the nearest enemy, so a player could not choose
to shoot a plant. The user asked for a target mechanic, and turned down popping
the plant with taps: destroying by tapping does not fit this game.

- Tap a plant once to target it; a marker shows where attack spells will go. Tap
  the rival to switch back. The tap chooses, the spell does the damage.
- The rival is the default target. When the plant dies or its time ends, the
  target returns to the rival. Players who never use it see no change.
- One Fireball or two Firebolts kills a plant: 10 mana against its 20.
- Duels only for now: in a boss fight nobody may target a teammate's plant.
- **Not chosen:** the target nearest the screen's middle (it would jump while a
  player looks for letters), and spells going to whatever is closest.
- **Set by the director, not asked:** a letter wins when it overlaps the plant
  under a tap; the plant gets a generous tap area.
- **As built:** a targeted plant out of sight shows "Blocked" and never falls back to the
  rival by itself. The bot spends one Fireball on a plant it notices (its reaction chance).
- **Code:** `Skills/AutoTarget.find` is the one place that picks a target;
  `SpellCastController` calls it on release and for the orb's "Blocked". The
  server must accept a plant as a target through `TargetRules`.

### Next (pick-up list, 2026-12-31)

1. The user plays Blizzard and Pootunia and judges the new sounds, unheard so far. Ask
   whether the bombs can be dodged and are worth 20 mana, whether standing inside the
   bulb is awkward, and whether the bot (slow to plant) should do it more often.
2. The bomb's burst uses the seed-hit sound at 0.6 as a placeholder. A sound of its
   own needs the user's approval to upload.
3. Not checked: a finger on a phone, two real players, a live boss fight.
4. ~~Stage 3 next: the Inferno warning and the server's hold check.~~ Built 2027-01-01 with
   stages 5 and 6; stage 4 is cancelled. Stage 7 (tuning, two clients) is what is left.

## Fireball is replaced (decided by the user, 2027-01-01)

Flame Cloak has its place at 10 mana: [[design/flame-cloak]]. Fireball lines elsewhere
on this page are history. The bot does not cast Flame Cloak yet.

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

## The Charging Wall (decided by the user, 2026-12-26)

The user found Stone Wall lame against a thinking player: nothing exciting
happens, the rival walks around it or waits, it lands in the wrong place, other
spells are better value, and there was never a reason to cast it. The code
agreed: a spell stopped by it is refused for free, so it cost the rival nothing.

**Green's identity in duels: defence that bites back.** This adds a fourth
reason to § The rule: a spell may also get a duel variant when **a thinking
rival can simply ignore it**.

**Decision.** In a duel, Stone Wall rises facing the rival, stands about 2 s as
cover, shakes, then slams straight at them. Same name, colour, 10 mana and 1 s
hold. The boss fight keeps today's wall.

| Question | Decision |
|---|---|
| When it launches | By itself. A second press was offered and not taken |
| Damage | 25 (a Fireball does 40 for the same mana) |
| Breaking it | One Fireball, or two Firebolts |

Not chosen: a wall that reflects shots and a thorns aura (waiting beats both),
and a Letter Garden (letters for a word sprout near you), which is the largest
build and worth its own project. A rooting trap was not offered, because the
user dislikes being unable to act.

**Defaults set by the builder, not asked**

- **Its caster puts it down (user, 2026-12-31)**, 12 studs ahead, by the same marker as
  Pootunia but shaped as the wall. It stands as drawn, then turns to the rival at the lock.
  Its ends may overlap cover; its middle may not. The bot still gets the old placing: between
  the two duelists, nearer than 12 studs when the rival is close.
- Its direction locks when the shake starts (0.6 s) and a lane is drawn on the
  floor. It then travels 40 studs/s for up to 70 studs in a straight line.
- Cover stops it and takes a Fireball's worth of damage. Cover also protects
  anyone behind it. Two charging walls break each other.
- The caster's own shots stop on it but do not damage it.
- It deals damage only; a push can follow once `shove` (stage 5) exists.
- It crumbles if its caster dies.

| Thing | Owner |
|---|---|
| Numbers and the duel version | `SpellRegistry` |
| The wall's life: aim, shake, travel, hits, breaking | `Skills/ChargingWall`, through a `charging_wall` delivery |
| What a client draws | `BarrierCrumbleController`, with `ChargingWallVfx` |
| The bot casting it and stepping out of its way | `DuelBot`, `BotMovement` |

**Built 2026-12-26.** Tests `charging_wall` and `bot_casts_and_dodges_walls`.
The full run gave 209/210; the failure was the new test checking 0.35 s too
early, and it passed in a 17/17 Skills re-run. In a real bot duel, one cast sent
through the player's remote hit the standing bot for 37.5 (25 with its 1.5×
handicap). On that client the lane, the shake and the travel drew as intended,
at most 0.8 studs a frame.

Arithmetic, not play: from the start of the shake a rival 45 studs off has about
1.4 s, and one 20 studs off about 0.8 s. Leaving the lane's middle takes 0.6 s
at walking speed, longer when slowed by Frost Nip. One Shield tap (25) absorbs
the hit exactly.

**Unverified:** anything between two people; the bot raising a wall in a live
duel (its choice and its gap are tested, not seen); how duel length and win rate
move; the sounds, which are the reused stone cues; a wall breaking on the real
cabinets.

**For the user to judge:** whether 0.6 s of shaking is enough warning, whether 2 s
of cover feels too short, whether the orange lane is too loud, and whether the
bot walls too often (at most once in 15 s).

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

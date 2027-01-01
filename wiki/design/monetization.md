---
type: design
description: How the game may earn money — never sell power, randomness or pressure; launch with nothing for sale and rely on Creator Rewards; one optional supporter pass may follow after launch; mastery cosmetics stay earned-only. Includes the ruled-out list, payout facts and a test for new ideas.
updated: 2027-01-02
---

# Monetization

Decided by the user 2027-01-02. The goal is a quality game that is fun and does
not milk kids for money. Income to fund future projects is a bonus.

**The rule:** never sell power, randomness or pressure. Mastery cosmetics stay
earned-only. One optional supporter pass may come after launch.

This relaxes the blanket "No Robux" line of 2026-07-27 in
[[design/persistence-progression]]. Nothing here is built, and nothing here
gates the launch.

## The plan, in order

1. **Launch with nothing for sale.** Creator Rewards pay for playtime
   automatically, at no extra cost to players.
2. **After launch, once players like the game: one supporter pass.** A one-time
   purchase, around 200 Robux, for a cosmetic such as a name tag, letter-orb skin
   or spell trail. It gives no gameplay advantage. Contents and price are not final.
3. **Only if players ask: a few direct-purchase cosmetics.** Fixed prices, and the
   buyer sees exactly what they get.
4. **Private servers are free at launch.** Friends playing together is worth more
   than the fee.

Bought and earned cosmetics stay separate: a mastery cosmetic is never for sale,
so wearing one always means the player did it.

## Ruled out

- Loot boxes or any paid randomness
- Paid power, energy, revives or word hints
- Countdown offers, streak pressure, pop-ups after a loss
- In-between currencies that hide the real price
- Ads (the audience includes under-16s)
- Prompting players to subscribe to Roblox Plus

## Test for a new idea

All three answers must be yes.

- Would we be comfortable explaining this purchase to the kid's parent?
- Is the game just as fun and fair for someone who never pays?
- Would the player still be glad they bought it a week later?

## Payout facts

Read from the Roblox docs on 2027-01-02. Check them again before building.

| Fact | Value |
|---|---|
| Creator Rewards | 5 Robux per Active Spender per day who plays 10+ minutes, if the game is among the first three they launch that day; held for 60 days |
| Active Spender | Spent at least $9.99 on Roblox in the past 60 days, and not new or reactivated in that time |
| Creator share of in-game sales | 70% |
| Cash-out (DevEx) | From 30,000 earned Robux, at $0.0038 each: about $114. Age 13+ |

Worked examples: 100 qualifying players every day earn about 15,000 Robux, or $57,
a month. One 200-Robux sale earns 140 Robux, about $0.53.

Two things to know when building a pass:

- Read its price from `MarketplaceService`, never hard-code it: Roblox Plus
  subscribers see a discount.
- If free trials are enabled, `UserOwnsGamePassAsync` is also true during a trial.
  Apply benefits from a live check and never save them.

Sources: [Creator Rewards](https://create.roblox.com/docs/creator-rewards),
[earning](https://create.roblox.com/docs/monetize),
[DevEx](https://create.roblox.com/docs/production/monetization/developer-exchange),
[passes](https://create.roblox.com/docs/production/monetization/passes),
[Roblox Plus](https://create.roblox.com/docs/production/monetization/roblox-plus).

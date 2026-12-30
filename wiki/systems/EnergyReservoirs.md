---
type: system
description: Pure-Luau state container for the three per-color energy bars (red/green/blue). Caps at 60 per color, emits a `changed(color)` signal on every value change.
updated: 2026-12-30
---

# EnergyReservoirs

Per-color persistent energy state. Memorizing a valid word deposits value-weighted energy into red/green/blue buckets; casting a spell drains the bucket of the spell's color by the tier cost. This module owns the numbers and nothing else — it doesn't know about tiers, spells, words, or HUD.

Phase 1 foundation module (see [[design/build-plan]]). Tracker [NIM-5](tracker://NIM-5).

## Files

- `src/shared/EnergyReservoirs/init.luau` — the module.
- `src/shared/EnergyReservoirs/__tests.luau` — self-contained smoke tests (see [Verification](#verification)).

## API

```luau
EnergyReservoirs.new() -> instance
:get(color) -> number
:add(color, amount: number)         -- caps at 60; non-positive is no-op
:set(color, amount: number)         -- exactly this, floored and clamped to 0..60; for taking the server's balance
:canAfford(color, n: number) -> boolean
:drain(color, n: number) -> boolean -- false if can't afford; value unchanged on failure
:snapshot() -> { red, green, blue } -- defensive copy
:reset()                            -- zero every color; fires changed once per color that moved
:destroy()
.changed: RBXScriptSignal           -- fires :Fire(color) on every value change
EnergyReservoirs.CAP_PER_COLOR = 60
EnergyReservoirs.COLORS = { "red", "green", "blue" }  -- is Colors.SPELL_COLORS
```

`color` is the string literal `"red" | "green" | "blue"`. Passing any other value raises `EnergyReservoirs: unknown color "..." (expected one of: red, green, blue)`.

## Cap rationale

`CAP_PER_COLOR = 60` = **3× the T3 cost (20)**. This holds enough headroom to bank a few big casts while still

- *blocking* indefinite stockpiling — anyone who keeps Memorizing same-color words past 60 starts dropping energy on the floor, the design's deliberate brake on "hoard letters then nuke," and
- *keeping casts frequent* — with the rebalanced tier costs (5/10/20/40; `CAP_PER_COLOR` is `60` in `EnergyReservoirs/init.luau`), a full bar was one T4 (40) plus change, so players cast often rather than saving up. **Weakened since T4 was parked (2026-09-23):** the top live cast is T3 at 20, so a full bar is three of them and the top 40 mana no longer buys anything a player could not already afford. Whether the cap follows the ladder down is open — see [[design/gameplay-loop]] § "Spell economy".

Pinned in `wiki/design/gameplay-loop.md` "Spell economy". The number is a tuning lever, not a load-bearing invariant — if playtest shows the cap is too tight or too loose, bump or pin it in code, then update both this page and the design doc.

## Signal semantics

`.changed` is implemented as a `BindableEvent.Event`. **Roblox runs BindableEvent connections in Deferred mode by default**, so a handler fires on the next resumption cycle, not synchronously inside `:add` / `:drain`. Practical consequences:

- HUD bars connected to `.changed` will visibly lag the underlying state by ≤ 1 frame. For an energy bar that's fine — and consistent with every other Roblox state-bar pattern.
- Tests that fire `.changed` and then assert on the side effects must `task.wait()` between the operation and the assertion. The smoke tests in `__tests.luau` are written this way.
- Handlers should re-read state via `:get(color)` rather than assume what value triggered the fire — by the time the handler runs, several more `:add`/`:drain` calls may have happened.

The signal fires **on net change only**:

- `:add` with `amount <= 0` does not fire.
- `:add` that hits the cap (`current = 60`, `:add("red", 50)`) does not fire — `nextValue` equals `current`.
- `:drain` that can't afford the cost (returns `false`) does not fire — the value is unchanged.

`:set` follows the same rule: it fires only when the value moves.

This means a `.changed` fire reliably indicates an *actual* numerical change, so listeners don't need a `previousValue == newValue` guard.

## Color is a string, not an enum

`"red" | "green" | "blue"` literal-typed strings. Luau's type system enforces this at the consumer site without needing an Enum module, and string comparison is what the rest of the project's color-tagged data (LetterBlock attributes, spell config keys) already uses. If a fourth color ever earns its place, expand `COLORS` and the `Color` type union in one place; the rest of the module derives from it.

## Dependencies

- `Logger` (`src/shared/Core/Logger.luau`) — diagnostic warn before erroring on unknown-color.

No Roblox-instance dependencies beyond the internal `BindableEvent`. No knowledge of tiers, spells, words, or HUD — those live in [[systems/SpellRegistry]], [[systems/MemorizeAction]], and the HUD SpellMenu mana fill.

## Consumers

- **MemorizeAction** — deposits via `:add` on every valid word.
- **CastAction** — drains via `:drain` on every spell cast; precomputes affordable tiers via `:canAfford`. It re-`:add`s on the executor backstop and on most server refusals, and calls `:set` when an unaffordable refusal carries the ledger's balance ([[systems/CastAction]] § Settling a server refusal).
- **HUD: SpellMenu** — the per-color mana fill subscribes to `.changed` and repaints the affected color. (The standalone `ReservoirBarsBuilder` was deleted in Phase 4.8 R-2 — the SpellMenu panels own the fill; see [[systems/HUD]].)
- **client/EnergyGrantReceiver** — `:add`s the server-computed scramble-bomb defuse grant (`WordGranted` remote, [[design/scramble-bomb]]).
- **client/EnergyRoundReset** — calls `:reset()` when the local player's round goes Active, so round 2 does not inherit round 1's mana (the server ledger clears its matching ceiling on `RoundStarted`; see [[systems/SpellCastService]]).
- **client/DevDebug** — the 1–4 dev keys `:add` / `:drain` directly to fill or set a bar (Studio cheat; the server half is `DevGrantEnergy`).
- **SpellRegistry** — does not consume; owns the tier-threshold numbers (5 / 10 / 20 / 40) that callers compare against `:get(color)` and `:canAfford(color, threshold)`.

## Verification

Smoke test lives at `src/shared/EnergyReservoirs/__tests.luau`. Each scenario covers one invariant (initial-state, add/cap/no-op, canAfford boundary, drain success/failure, snapshot is defensive, unknown-color rejects).

```luau
-- From MCP execute_luau or the Studio command bar, during a playtest:
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local tests = require(ReplicatedStorage.Shared.EnergyReservoirs.__tests)
tests.run()
```

**Run inside a playtest** (or after a Studio restart) so ModuleScript cache is fresh — edit-mode `require` will return the first-loaded `__tests` body and silently ignore source updates from Rojo. This caught me once during build; the smoke tests inline the operations themselves so re-loading `EnergyReservoirs` (the module under test) does pick up Rojo changes, but the `__tests` *runner* file may not.

A failed scenario raises `error([EnergyReservoirs.__tests] <scenario> — <message>)` with a stack pointing at the failed line.

## Cross-references

- [[design/gameplay-loop]] — Spell economy: per-color persistence, cap rationale, value-weighted color split.
- [[design/build-plan]] — Phase 1 foundation modules.
- [[systems/SpellRegistry]] — sibling foundation; owns the tier thresholds (5 / 10 / 20 / 40) callers compare against.
- [[concepts/SingleOwnership]] — in production only `MemorizeAction` writes via `:add` (plus `CastAction`'s refunds and `EnergyGrantReceiver`'s bomb-word grant), `CastAction` alone resyncs via `:set`, only `CastAction` writes via `:drain`, and `EnergyRoundReset` calls `:reset()`; HUD listens but never writes. The `DevDebug` hotkeys are the one dev-only exception.

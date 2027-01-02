---
type: system
description: Code-driven HUD — Builder + Config + LayoutManager pattern. Attribute bars, the Phase 4 gameplay widgets (BufferDisplay, SpellMenu as circular hold-to-charge panels with concentric tier rings, MemorizeButton, MindFullIndicator), the mobile DashButton, and the seven ported-in-chunk-12 elements (six own-ScreenGui: DeathScreen, DamageFeedback, GameState, Scoreboard, BossHud, RoundTimer — the last ported 2026-09-19 — plus KillFeed, which registers into TopRight), the lobby-only SettingsGui (2026-09-20). Round-over copy comes from the payload's outcome id via RoundOutcomeCopy. (WeaponRolodex + LoadoutDropClient removed 2026-06-22, commit 6610291. SettingsMenu cut 2026-09-15, refactor chunk 12.)
updated: 2027-01-02
---

# HUD System

Every HUD element follows the [[concepts/BuilderConfigLayout]] pattern — a Builder constructs the GUI tree, a Config exposes tunable knobs, and `HudLayoutManager` places the result on screen. No `.rbxmx` GUI templates are checked into the repo.

## System diagram

The three layers: pure-module **Builders** in `src/shared/Hud/`, client-side **Coordinator LocalScripts** in `src/client/UI/` that build and register, and **game-state sources** (`PlayerSession`, `Humanoid`, server `RemoteEvent`s). `HudLayoutManager` owns the single `HudGui` ScreenGui and 6 named regions.

```mermaid
flowchart LR
  classDef coord fill:#1e3a5f,stroke:#5a9fd4,color:#fff
  classDef builder fill:#3a2f1e,stroke:#d4a05a,color:#fff
  classDef state fill:#1e3a1e,stroke:#5fd45a,color:#fff
  classDef region fill:#2a2a2a,stroke:#888,color:#fff
  classDef modal fill:#3a1e3a,stroke:#d45ad4,color:#fff

  subgraph SRC["Game state (src/shared/, src/client/PlayerSession.luau)"]
    PS["PlayerSession.get()<br/>wordBuffer · energyReservoirs · mindFullManager"]:::state
    HUM["Character.Humanoid<br/>HealthChanged"]:::state
    REM["Server RemoteEvents<br/>KillFeed · ScoreUpdate"]:::state
    RND["Round payload<br/>timeLimit"]:::state
  end

  subgraph LM["HudLayoutManager (singleton, src/shared/Hud/HudLayoutManager.luau)"]
    HM["HudGui ScreenGui<br/>UIScale = viewportY / 1080"]:::region
    BC["BottomCenter<br/>(stackVertical)"]:::region
    BR["BottomRight<br/>(stackVertical)"]:::region
    BL["BottomLeft"]:::region
    TC["TopCenter"]:::region
    TR["TopRight"]:::region
    CN["Center"]:::region
    HM --> BC & BR & BL & TC & TR & CN
  end

  subgraph COORD["Coordinator LocalScripts (src/client/UI/, src/client/)"]
    GHUD["GameplayHudGui<br/>sole BottomCenter coordinator<br/>LAYOUT { TILES, ACTION }"]:::coord
    SMG["SpellMenuGui"]:::coord
    DBG["DashButtonGui<br/>(touch-only, BottomRight)"]:::coord
    MFI["MindFullIndicatorGui"]:::coord
    KFG["KillFeedGui"]:::coord
    RTG["RoundTimerGui<br/>(own ScreenGui; shown when<br/>the payload has timeLimit)"]:::coord
    BDT["BotDuelTipGui<br/>(own ScreenGui)"]:::modal
    BHG["BossHudGui<br/>(own ScreenGui)"]:::modal
    SBG["ScoreboardGui<br/>(Tab modal)"]:::modal
    GSG["GameStateGui<br/>(end-of-round modal)"]:::modal
    DSG["DeathScreenGui"]:::modal
    DFG["DamageFeedbackGui<br/>(damage flash)"]:::modal
  end

  subgraph BLD["Builders (src/shared/Hud/, pure modules)"]
    ABB["HealthHeartBuilder"]:::builder
    BDB["BufferDisplayBuilder"]:::builder
    MBB["MemorizeButtonBuilder"]:::builder
    SMB["SpellMenuBuilder"]:::builder
    MFB["MindFullIndicatorBuilder"]:::builder
    DBB["DashButtonBuilder"]:::builder
    DSB["DeathScreenBuilder"]:::builder
    DAFB["DamageFeedbackBuilder"]:::builder
    GSB["GameStateBuilder"]:::builder
    SCB["ScoreboardBuilder"]:::builder
    BHB["BossHudBuilder"]:::builder
    KFB["KillFeedBuilder"]:::builder
    RTB["RoundTimerBuilder"]:::builder
    BDTB["BotDuelTipBuilder"]:::builder
  end

  %% --- coordinator → builder ---
  GHUD --> BDB & MBB & ABB
  SMG --> SMB
  DBG --> DBB
  MFI --> MFB
  DSG --> DSB
  DFG --> DAFB
  GSG --> GSB
  SBG --> SCB
  BHG --> BHB
  KFG --> KFB
  RTG --> RTB
  BDT --> BDTB

  %% --- coordinator → HudLayoutManager region ---
  GHUD -- "register(BottomCenter, ×2)" --> BC
  SMG -- "register(BottomRight)" --> BR
  MFI -- "register(TopCenter)" --> TC
  KFG -- "register(TopRight)" --> TR
  DBG -- "register(BottomRight, touch)" --> BR

  %% --- modal / own-ScreenGui (bypass HudLayoutManager) ---
  BHG -.->|own ScreenGui| HM
  SBG -.->|own ScreenGui| HM
  GSG -.->|own ScreenGui| HM
  DSG -.->|own ScreenGui| HM
  DFG -.->|own ScreenGui| HM
  RTG -.->|own ScreenGui| HM
  BDT -.->|own ScreenGui| HM

  %% --- state → coordinator (signals) ---
  PS -- "wordBuffer.changed" --> GHUD
  PS -- "energyReservoirs.changed" --> SMG
  PS -- "mindFull / mindFreed" --> MFI
  HUM -- "HealthChanged" --> GHUD
  REM -- "OnClientEvent" --> KFG
  RND -. "timeLimit present" .-> RTG
```

Legend: blue = Coordinator LocalScript, orange = pure-module Builder, green = game-state source, purple = modal/own-ScreenGui (bypasses HudLayoutManager), gray = layout region. Solid arrows = mount/register. Dashed arrows = own ScreenGui parented directly to `PlayerGui`.

## The look: `HudTheme` and `HudKit` (2027-01-02, Phase 19)

`HudTheme` owns the faces, type sizes, colours, radii, strokes and bevels. `HudKit`
builds the shared pieces from them: `label`, `panel`, `button`, `slot`, `scoreboard`,
`dimmer`, `popIn`. A `*Config.luau` reads the theme and does not declare its own font or
grey; `Unit/hud_kit_tests` refuses a font outside the theme. What the look is and why:
[[design/ui-visual-direction]].

- A ScreenGui that holds kit pieces needs `ZIndexBehavior.Sibling`; `Instance.new` gives `Global`.
- Text that must shrink to its box uses `HudKit.fitText`, never a bare
  `UITextSizeConstraint`, which ignores `UIScale` ([[reference/roblox-engine]]).
- Icons (the Leave door, the settings gear) are drawn from Frames with `HudKit.iconPiece`. Nothing is uploaded.
- Bottom middle: letters, then ABSORB with the health heart on its left (arenas). ABSORB is lowest at the user's
  request (2027-01-02): a finger on it used to cover the letters.
- With touch input the spell column stands at the right edge. The `TopRight` stack moves left of
  it (`touchPosition`) and its icons grow (`growOnTouch`). A unit check holds the column to the
  height of a 390 px phone.
- The word bomb's letter strip (`BombVisuals`) takes the attack card's place under the boss bar,
  and the card goes below it.

## World-space builders (not HUD)

Two builders in `src/shared/Hud/` do not produce HUD at all — they build
`BillboardGui`s that live in the scene:

| Builder | Draws | Carries a HudGate policy? |
|---|---|---|
| `PortalPanelBuilder.buildSign` | The floating sign over a portal pad | No |
| `NameplateBuilder` | The name, health bar and damage numbers over a combatant — another player, or a `TrainingDummy` rig | No |

They sit here because they are the same Builder + Config split as everything
else in the folder, but they skip `HudLayoutManager` and `HudGate` entirely:
world-space GUI is culled by `MaxDistance` like any other part of the scene,
and there is no screen region to place it in or zone policy to gate it by.
`NameplateBuilder` is deliberately **not** under `Vfx/` — it is a readout, so
it must survive the reduced-effects setting, and the numbers on it are the
whole point. Neither builder tracks the camera, but they size differently on purpose:
the portal sign is `Offset` (fixed pixels — it is a landmark you read from
across the hub), the nameplate is `Scale` (studs — it belongs to a rig and
must shrink with it). See [[systems/Health]] § Nameplates.

## Single-ownership invariants (Phase 4.8 audit)

- `GameplayHudGui` is the **sole BottomCenter coordinator**. (The former `LoadoutDropClient` toast stack that shared BottomCenter was removed with the Loadout system in commit `6610291`.)
- Every Builder in `src/shared/Hud/` exposes `:destroy()`. Health adapter connections are tracked inline in `GameplayHudGui` (`healthConnections` table, cleared on respawn).
- All Builders are pure modules — no client globals, no self-parenting. (`SettingsMenuBuilder` was the one exception; cut in refactor chunk 12 along with the rest of the settings menu.)
- Detailed findings: [[design/ui-architecture-review]].
- **A gated element never writes its own gated property** — see
  [[concepts/HudGate]] § Owners never write the gated property. Added as
  refactor chunk 3 after F4; the gate warns when it catches a violation.

## The dash bridge — `client/DashApi` (2026-09-08, refactor chunk 3)

`DashManager` owns a `DashController` that is destroyed and rebuilt on every
respawn; `DashButtonGui` needs to trigger a dash without holding a reference to
whichever controller is current. That indirection used to be a `_G` slot
(`_G.BrainFighter.requestDash`), which nothing typed and nothing could find.

It is now `src/client/DashApi.luau`, a ModuleScript under
`StarterPlayerScripts.Client` that both LocalScripts require:

```
DashManager.client.luau  → DashApi.setProvider(fn)   -- closes over activeController
DashButtonGui.client.luau → DashApi.requestDash()    -- returns false if unregistered
```

Registration order does not matter: the provider is resolved at request time,
not at require time, so a UI script that loads first still works on the first
tap. `requestDash` returning `false` is what lets `DashButtonGui` log a real
warning instead of failing silently the way the `_G` lookup did.

The other five `_G.PlayerHud.*` writes (`BuffTray`, `DashButton`,
`BufferDisplay`, `MemorizeButton`, `AttributeStack`, `MindFullIndicator`,
`SpellMenu`) were **deleted rather than ported** — a grep of `src/` found no
readers for any of them. A future BuffAdapter should get a named seam like
`DashApi`, not a global. (The buff tray itself was removed 2026-12-30, § TopRight stacks.)

## TopRight stacks (2026-09-08, refactor chunk 3)

> **Buff tray removed 2026-12-30.** `BuffTrayGui`, `BuffTrayBuilder` and
> `BuffIconConfig` were deleted as an empty scaffold that nothing fed. The `TopRight`
> region and its stack stay: it now holds the kill feed (`LayoutOrder` 0) and, above it
> (`LayoutOrder` −1), the settings gear in the hub or the Leave button in an arena.
> The two paragraphs below are history.

`TopRight` had two occupants — `KillFeedGui`'s container and `BuffTrayGui`'s
tray — and no layout, so both sat at the region's top-right corner and drew
over each other. The region now carries `stackVertical = true` with
`stackPadding = 8` in `HudConstants`.

Order is by `LayoutOrder`: `KillFeedGui` leaves it at the default `0` so the
feed keeps exactly the position it always had, and the tray declares
`BuffIconConfig.LAYOUT_ORDER = 1` to sit underneath it. The tray's container
was also switched to `AutomaticSize.XY` with a zero authored size —
`AutomaticSize` treats the authored `Size` as a *minimum*, so the old
`ICON_SIZE`-tall frame would have reserved a row in the new stack and pushed
the kill feed down even with no buffs active. An empty tray now measures
0 × 0 and the feed does not move.

## Own-ScreenGui elements ported to Builder+Config (2026-09-15, refactor chunk 12)

`DeathScreenGui`, `DamageFeedbackGui`, `GameStateGui`, `ScoreboardGui`, `BossHudGui` and `KillFeedGui` used to build their DOM by hand inline in the coordinator LocalScript (F24). Each now has a `<Name>Builder.luau` / `<Name>Config.luau` pair in `src/shared/Hud/`, same split as every other HUD element: the Builder returns a handle of setter methods (`show`/`hide`/`setScores`/`addEntry`/…), the coordinator owns remote wiring and calls the handle, the Config holds every color/size/font literal that used to be inline.

Two things changed that are specific to this batch, because five of the six (all but `KillFeedGui`) parent their own `ScreenGui` instead of registering into a `HudLayoutManager` region:

- **`DisplayOrder` literals → `HudConstants.LAYERS`.** The five per-file numbers (15/20/25/30, with two files sharing 15 and two sharing 30) are now named tiers — `Overlay` (`BossHudGui`), `Feedback` (`DamageFeedbackGui`), `Scoreboard` (`ScoreboardGui`), `Modal` (`GameStateGui`, `DeathScreenGui`) — alongside the shared `HudGui`'s own `Hud` tier. `RoundTimerGui` (not ported this chunk, still hand-built) also switched its literal to `LAYERS.Overlay` since it shared the same visual tier and the chunk's done-condition was "no literal `DisplayOrder` left in `src/client/UI`".
- **No `UIScale` → `HudLayoutManager:attachScale(screenGui)`.** These five ScreenGuis never scaled with `HudConstants.REFERENCE_HEIGHT` the way region-registered elements do (`HudLayoutManager` only ever built one `UIScale`, on its own `HudGui`). `attachScale` creates a second `UIScale` on the caller's `ScreenGui` and keeps it driven by the same `viewportY / REFERENCE_HEIGHT` formula — one formula, two `UIScale` instances, still one owner (`HudLayoutManager`).

`KillFeedGui` was ported for the same reason (F24 named all six) but was never own-ScreenGui — it registers a `Frame` into `HudLayoutManager`'s `TopRight` region and already inherited the shared `HudGui`'s `UIScale`. Its port is a straight Builder+Config extraction with no `DisplayOrder` or scale changes.

**`RoundTimerGui` followed on 2026-09-19 (Phase 6 stage 6)** — `RoundTimerBuilder` / `RoundTimerConfig`, a handle of `setVisible` / `showWaiting` / `showCountdown` / `showActive` / `showPostRound`, and `attachScale` like its siblings. Nothing in `src/client/UI` builds its DOM by hand any more.

**Round-over copy is keyed by outcome, not by winner presence.** The PostRound payload carries `outcome` (a `GameModeConstants.RoundOutcome` id — see [[systems/GameMode]]). `Hud/RoundOutcomeCopy` is the one table that turns it into words: title (`BOSS DEFEATED`, `RIVAL LEFT`, `DUEL OVER`, `TIME'S UP`) and the no-winner line (`You out-spelled the professor!`, `He's still hungry. Try again!`, `It's a tie!`). `GameStateBuilder.setOutcome(outcome, winnerName)` replaced `setWinner`, and `RoundTimerBuilder.showPostRound` reads the same module, so the card and the strip cannot disagree. Before this a boss kill read "No winner".

The gate-owner rule is unaffected: `DeathScreenGui`'s `DeathScreenBuilder` still drives `overlay.Visible` from `show`/`hide`, never the `ScreenGui.Enabled` that `HudGate.bindScreenGui` owns (see [[concepts/HudGate]] § Owners never write the gated property) — that split just moved from the old inline script into the Builder's closure.

## TopCenter sits below the boss bar (2026-12-30)

`HudConstants.REGIONS.TopCenter` takes its Y from `BossHudConfig`: the boss bar's
bottom edge plus 8 (it was y = 8, on top of the bar). Its only registrant is the
Mind Full banner. `RoundTimerGui` does not register there; it has its own
ScreenGui.

## Strict typing (2026-12-30)

Every module in `src/shared/Hud/` is `--!strict`, as is all production code
under `src/server`, `src/shared` and `src/client`. `bash tools/typecheck.sh
src/shared/Hud` runs the checker; strict mode is on, but the tree still has type
errors awaiting burn-down. Two changes came with it: `HudLayoutManager` waits for
`player:WaitForChild("PlayerGui")`, and `KillFeedConfig.WEAPON_FONT` is
`Enum.Font.GothamMedium` (was the deprecated `GothamSemibold`, which renders the
same).

## Settings — REBUILT (2026-09-20, BRA.21)

A new surface, not the old one restored: `SettingsGui` (gear button in the `TopRight` stack + a panel at `LAYERS.Modal`, both **`LobbyOnly`** — the first users of that policy), `SettingsBuilder` + `SettingsConfig`, three settings that each have a reader (SFX volume via a `SoundGroup`, Reduced effects read by `spawnEffect`/`ScreenImpact`, letter palette through `Colors.tint`). Own page: [[systems/Settings]]. The cut below is the history.

## Settings menu — CUT (2026-09-15, refactor chunk 12, F25/Q5(a))

`SettingsMenuGui.client.luau`, `SettingsMenuBuilder.luau` and `SettingsMenuConfig.luau` are deleted, along with the `P` keybind. The menu wrote `Settings_*` player attributes (sensitivity, FOV, crosshair color, aim assist) that nothing ever read — the intended crosshair consumer, `ReticleBuilder`, has zero requirers and was already dead code (see § Reticle / TouchControl below). Tracker BRA.21 (local key) tracks building a real settings surface when one is needed.

## Team-score gate — REMOVED (2026-09-08, refactor chunk 0)

`src/client/UI/TeamScoreGui.client.luau` used to be a top-of-script bail when `GameConfig.TEAMS_ENABLED` is false — the LocalScript still auto-ran on join but exited before building the container or hooking remotes. Deleted as dead code: `TEAMS_ENABLED` has read `false` since the Archon team/PvP template was cut in `6610291`, and `GameConfig`'s comment now says flipping it no longer restores anything (the mode files are gone). `KillFeedGui` still displays NPC kills unaffected; its team-tinted name colours fall back to `NEUTRAL_NAME_COLOR` since every player is team-less.

## Files

```
src/shared/Hud/
  HudLayoutManager.luau           — places elements at named regions (BottomLeft, BottomRight, TopRight, etc.)
  HudConstants.luau               — shared sizes / colors / margins
  HudGate.luau                    — per-element policy (Always / ArenaOnly / LobbyOnly); see [[concepts/HudGate]]
  PortalPanelBuilder/Config.luau, NameplateBuilder/Config.luau — world-space BillboardGuis (see § World-space builders)
  HealthHeartBuilder.luau         — the health heart (+ HealthHeartConfig)
  LowHealth.luau                  — when health counts as low
  LowHealthEdgeBuilder.luau       — the red screen edges (+ LowHealthEdgeConfig)
  SettingsBuilder.luau            — settings panel + gear button (2026-09-20, LobbyOnly)
  SettingsConfig.luau
  -- Own-ScreenGui elements (refactor chunk 12):
  DeathScreenBuilder.luau         — death overlay + respawn countdown
  DeathScreenConfig.luau
  DamageFeedbackBuilder.luau      — full-screen damage flash
  DamageFeedbackConfig.luau
  GameStateBuilder.luau           — end-of-round results overlay (outcome title + winner line + top players)
  GameStateConfig.luau
  BrainScoreBuilder.luau        — score breakdown counting up on the card after a beaten boss ([[design/leaderboards]])
  BrainScoreConfig.luau
  RoundTimerBuilder.luau          — top-centre round state / timer strip (stage 6 port)
  RoundTimerConfig.luau
  BotDuelTipBuilder.luau          — tip panel under the round-over card of a lost bot duel (2026-12-30)
  BotDuelTipConfig.luau
  RoundOutcomeCopy.luau           — RoundOutcome id → card title / no-winner line; shared by GameState + RoundTimer builders
  ScoreboardBuilder.luau          — Tab-to-open scoreboard
  ScoreboardConfig.luau
  BossHudBuilder.luau             — boss health bar + phase label
  BossHudConfig.luau
  KillFeedBuilder.luau            — top-right kill feed strip (registers into TopRight, not own ScreenGui)
  KillFeedConfig.luau
  -- Phase 4 gameplay widgets:
  BufferDisplayBuilder.luau       — letter-tile row from WordBuffer.tiles()
  BufferDisplayConfig.luau
  BufferDragRules.luau           — which pointer's events belong to a held tile; other fingers ignored, a cancelled drag puts it back (2026-12-30)
  MemorizeButtonBuilder.luau      — Memorize action button (calls MemorizeAction.tryMemorize)
  MemorizeButtonConfig.luau
  SpellMenuBuilder.luau           — 3-color circular spell panels; mana fills outward from the centre,
                                    tier thresholds are concentric rings, numeral in the middle;
                                    a rim halo breathes and motes orbit while the panel can cast;
                                    press-hold-release charges a tier (see [[systems/ChargeCast]])
  SpellMenuConfig.luau
  MindFullIndicatorBuilder.luau   — warning banner when WordBuffer is full
  MindFullIndicatorConfig.luau
  DashButtonBuilder.luau          — mobile dash button (BottomRight vertical column)
  DashButtonConfig.luau

src/client/UI/
  GameplayHudGui.client.luau      — BottomCenter coordinator: single LAYOUT table owns tile/ABSORB
                                    stacking order; also owns CharacterAdded → adapter wiring
  DamageFeedbackGui.client.luau   — full-screen damage flash; own ScreenGui at HudConstants.LAYERS.Feedback
  DeathScreenGui.client.luau      — death overlay; own ScreenGui at HudConstants.LAYERS.Modal; in sudden death a "You're out!" card instead, naming who is being watched (`Arena/Spectate`)
  SpellMenuGui.client.luau        — BottomRight; consumes the builder's charge signals, drives the local
                                    charge orb + the ChargeState relay, forwards castRequested to
                                    client/SpellCastController (RequestCast BindableFunction) and plays
                                    the fired flash / fizzle from its result; fill via
                                    energyReservoirs.changed. Target resolution + castSpecific + the
                                    SpellCastServer relay left the HUD in refactor chunk 7 (audit F21)
  DashButtonGui.client.luau       — BottomRight vertical column (touch-only); tap → DashApi.requestDash()
  MindFullIndicatorGui.client.luau — TopCenter; shows/hides on mindFull/mindFreed
  BossHudGui.client.luau          — own ScreenGui (IgnoreGuiInset=true, LAYERS.Overlay); boss health bar + phase label; hidden until a boss spawns
  RoundTimerGui.client.luau       — coordinator for RoundTimerBuilder; own ScreenGui at HudConstants.LAYERS.Overlay; strip visible only while the payload carries timeLimit; says SUDDEN DEATH, and how many of a team still stand, once `suddenDeathAt` is set
  SuddenDeathGui.client.luau      — the SUDDEN DEATH banner, once, as the boss fight's clock runs out ([[design/sudden-death]])
  GameStateGui.client.luau        — own ScreenGui at HudConstants.LAYERS.Modal; end-of-round results overlay
  ScoreboardGui.client.luau       — own ScreenGui at HudConstants.LAYERS.Scoreboard; Y toggles the Tab-style panel
  KillFeedGui.client.luau         — TopRight coordinator; forwards KillFeed remote entries to KillFeedBuilder
  BotDuelTipGui.client.luau       — coordinator for BotDuelTipBuilder; own ScreenGui at HudConstants.LAYERS.Modal, ArenaOnly (see [[systems/BotDuel]])
  SettingsGui.client.luau         — gear in TopRight + panel at LAYERS.Modal, both LobbyOnly (see [[systems/Settings]])
  PortalGui.client.luau           — Center region; the portal confirm panel
  LeaveGui.client.luau            — TopRight button (ArenaOnly) + confirm panel in Center (see [[systems/Lobby]])
  NameplateGui.client.luau        — drives NameplateBuilder over players and TrainingDummy rigs
```

## Phase 4 gameplay widgets

The first four read state through `PlayerSession.get()` and subscribe to signals from the session objects. DashButton is a mobile-only input control (no session signal).

| Widget | Region | Signal source | Action |
|---|---|---|---|
| BufferDisplay | BottomCenter | `wordBuffer.changed` | display tiles |
| MemorizeButton | BottomCenter | `wordBuffer.changed` | `MemorizeAction.tryMemorize` |
| SpellMenu | BottomRight | `energyReservoirs.changed` | circular panels — centre-out fill + concentric tier rings + centred numeral + a ready halo and orbiting motes while castable; press-hold-release → `CastAction.castSpecific` at the charged tier ([[systems/ChargeCast]]) |
| MindFullIndicator | TopCenter | `mindFull` / `mindFreed` | show/hide warning |
| DashButton | BottomRight | `InputCategorizer` (touch toggle) | tap → `DashApi.requestDash()` (mobile-only, hidden on KBM) |

## The health heart (2027-01-02)

Health is a heart left of ABSORB, the user's pick from four shapes: it empties from the top,
holds the number, and has a blue rim while a shield holds. The number is health plus shield, and
the shield fills the empty part above the red in blue; at full health there is no room, so only the
number and the rim show it. `HealthHeartBuilder` draws it from Frames; `GameplayHudGui` pushes the values and
re-subscribes on each `CharacterAdded`. It hangs off `ActionRow`, which is as big as ABSORB alone,
so ABSORB stays centred. It replaced `AttributeBarBuilder`, which had no other user and is deleted.

When health plus shield is at or under `LowHealth.FRACTION` (0.35) of full health, it beats over a red glow, and `LowHealthGui` pulses red at the
screen's edges. Those edges are on the lowest layer, so they never tint a mana colour. Reduced
effects holds both still.

## WeaponRolodex — REMOVED (2026-06-22, commit `6610291`)

The weapon-cycling card widget (Builder + Config + `WeaponRolodexGui` coordinator) was removed with the TPS weapon stack. Brain Fighter then equipped a single Tool (the [[systems/LetterBlaster]] Spelling Staff), and since Phase 5.7 equips nothing at all — blocks are tapped directly — so there has never been anything to cycle. The former `SHOW_WEAPON_ROLODEX` gate and the `_ammo` / `WeaponIcon` / `_cooldownEnd` Tool-attribute reads no longer apply.

## Reticle / TouchControl — REMOVED (2026-09-08, refactor chunk 0)

`ReticleBuilder`/`ReticleConfig` (white `+` crosshair, red `X` hitmarker) and `TouchControlBuilder`/`TouchControlConfig` (mobile touch overlay) were dead code — grep found zero requires of any of the four modules anywhere in `src/`, and no coordinator LocalScript ever built or registered them. Deleted rather than kept as unused scaffolding. Aiming feedback is currently `DamageFeedbackGui`'s damage flash only; there is no crosshair or mobile touch overlay in the HUD today.

## Round flow and boss scale (2026-12-24)

`RoundOutcomeCopy.countdownLineFor` words the intermission line for both the
card and the timer strip ("Back to the lobby in…" / "Next round in…").
`RoundTimerBuilder:showTimeAdded` shows "+N s" beside the strip for 3 s.
`BossHudBuilder` gained `setFighters` and `pulseGrowth`, and the boss bar moved
from y = 8 to y = 64, below the strip ([[systems/Boss]] § Client HUD).

## Localization (2027-01-01)

Every player-facing string in a `*Config` is a `Locale.Line` made with
`L("area.key", "English")`; the Builder shows it through `Locale.text(line)` or
`Locale.format(line, args)` for lines with a number or name. Labels that show letters,
digits or player names set `AutoLocalize = false`, which is also the mark the client test
`Hud/localization_coverage` honours: any other visible text must be a value in
`Strings.csv` for the current locale. Labels are created with `Text = ""`, never Roblox's
default "Label". Details, the guards and how to add a line: [[design/localization]].

## Cross-references

- Pattern → [[concepts/BuilderConfigLayout]]

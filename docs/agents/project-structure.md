# Project structure

The spelling-combat chain:

LetterBlock → BlockShoot → WordBuffer → Dictionary / EnergyEconomy → EnergyReservoirs → MemorizeAction → SpellRegistry → CastAction → SpellExecutor → Skills → Vfx

It sits alongside the surviving template systems: Health, NPC, GameMode, Boss and Dash. The TPS weapon/loadout/locomotion stack, the LetterBlaster Tool and BossAdapter have all been deleted. Their wiki pages are historical records only.

This tree is representative, not complete. `src/` is the authority.

Outside `src/`: the level-art build scripts live in `tools/levelart/` (moved 2026-12-30
from `src/server/Dev/LevelArt/`). They are not in the shipped place and have their own
Rojo project, `levelart.project.json`; see
[tools/levelart/README.md](../../tools/levelart/README.md). Wally was removed entirely
on 2026-12-30: there is no `wally.toml`, lock file or package folder.

```
src/
  client/          → StarterPlayerScripts.Client. LocalScripts: BlockTapController, DashManager, DevDebug, SettingsController,
                   SpellCastController/, PlayerSession and TapInput (modules)
    Arena/         arena lighting, entrance countdown, breakable wall visuals
    Playtest/      PlaytestBot, DuelSteering
    Tests/         TestClientRunner (Studio only): runs the client suites, reports to the server
    UI/            one coordinator LocalScript per HUD element
    Vfx/           VfxController (caster prediction), WorldVfxController (the one broadcast lane),
                   status controllers (Shield/Freeze/Inferno/ChargeOrb/BarrierCrumble)
      BossPoses/   boss poses (telegraph, exposed, ceremony)
  server/          Health, GameMode (GameModeService/RoundManager/SessionRegistry/CharacterPlacement), Boss, NPC + AI,
                   BlockShoot, BlockSpawner, SpellCast (CastRequest, +Service), Economy (EnergyLedger), Lobby,
                   Analytics, Arena, BotDuel, Playtest (recorder), Utility (RateLimiter,
                   TypeValidation), Dev, Tests (TestAutoRunner)
  shared/
    Core/          Logger, Colors, InputCategorizer, GameConfig
    Character/     DashController
    Health/        damage types, constants, modifiers, getHitZone, Remotes/
    Hud/           Builder + Config pair per element, HudConstants, HudLayoutManager, HudGate
    GameMode/      Modes/ (PvEBoss, PvPDuel, PvPBotDuel, Lobby, NoOp), Arena, Remotes/
    NPC/ Boss/ Lobby/ Settings/ Economy/ SpellCast/
    Arena/ BotDuel/ Playtest/ (personas, bot vocabulary, metrics, contract) LocomotionAnimations/
    Dictionary/ WordBuffer/ EnergyEconomy/ EnergyReservoirs/ Wildcard/
    SpellRegistry/ SpellExecutor/ CastAction/ MemorizeAction/ MindFullManager/
    Skills/        SkillTypes/Effects/Delivery/Interrupt/Visuals/Buffs, TargetRules
    Vfx/           VfxConfig, spawnEffect, VfxBroadcast, CosmeticProjectile, makeInert, StatusVisuals/
    BlockShoot/ (incl. TapRules) BlockSpawner/ LetterBlocks/
    Weapon/        no code; ignoreUnknownInstances shell for Studio-side Objects (LaserBeam)
  StarterCharacterScripts/   Health.client.luau
  utility/         lerp
  testharness/     TestRunner, SuiteLoader, TestConstants, ClientReport, Remotes/ (ClientTestResults)
                   → ReplicatedStorage.TestHarness
  tests_client/    Suites/<Suite>/ client suites → ReplicatedStorage.ClientTests
  tests/           Helpers/ + Suites/ + ClientSuites (collects client results)
                   → ServerStorage.Tests (never replicates)
  playtest/Sim/    FightSim, SimRunner, SimLevel → ServerStorage.Playtest (never replicates)
```

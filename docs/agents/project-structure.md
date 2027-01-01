# Project structure

The spelling-combat chain, each link a pure-Luau module under `src/shared/` with a Unit suite:

LetterBlock → BlockShoot → WordBuffer → Dictionary / EnergyEconomy → EnergyReservoirs → MemorizeAction → SpellRegistry → CastAction → SpellExecutor → Skills → Vfx

Around it sit Health, GameMode, Boss, BotDuel, Lobby, NPC (dark) and Dash. Which systems exist, what each owns and what has shipped is the job of [wiki/index.md](../../wiki/index.md) and the `wiki/systems/` pages; this page only says which folder lands where. `src/` is the authority; do not list its files here.

## Where each folder lands

| Disk | Studio | Replicates to clients? |
|---|---|---|
| `src/client/` | `StarterPlayerScripts.Client` (`UI/` one LocalScript per HUD element, `Vfx/` the drawing controllers, `Camera/`, `Arena/`, `Playtest/`, `Tests/`) | yes |
| `src/StarterCharacterScripts/` | `StarterCharacterScripts` | yes |
| `src/shared/` | `ReplicatedStorage.Shared` (contracts, constants, remotes, pure modules, HUD builders, `Vfx/`) | **yes, every file** |
| `src/utility/` | `ReplicatedStorage.Utility` | yes |
| `src/testharness/` | `ReplicatedStorage.TestHarness` (runner, loader, client report remote) | yes, Studio-only behaviour |
| `src/tests_client/` | `ReplicatedStorage.ClientTests` (client suites) | yes, Studio-only behaviour |
| `src/server/` | `ServerScriptService.Server` (one folder per system; older systems keep a `Scripts/` subfolder) | no |
| `src/tests/` | `ServerStorage.Tests` (`Helpers/`, `Suites/<Suite>/`, `ClientSuites`) | no |
| `src/playtest/Sim/` | `ServerStorage.Playtest` (FightSim, SimRunner, SimLevel) | no |
| `tools/levelart/` | `ServerStorage.LevelArt` through its own project, `levelart.project.json` (port 34873); never in the shipped place | no |

Dev content that is not code (showcases, previews, dummies, greyboxes) lives in `ServerStorage.DevContent` in the place file, never in `Workspace`.

## Layout of a system
Server: `src/server/<System>/<System>Service.server.luau` plus `<System>Constants.luau`, `<System>Validation.luau` and `Events/` (one `.model.json` each). Shared: `src/shared/<System>/` with `init.meta.json`, constants, `<Domain>Types.luau` and `Remotes/`. Client: thin LocalScripts that delegate to shared modules. The full checklist is the `game-system-design` skill.

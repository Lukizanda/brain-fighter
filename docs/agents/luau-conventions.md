# Luau conventions

## Types
- Annotate every function signature (parameters and return type). Use `export type` for types shared across modules.
- Never use `--!nocheck`. Fix the type error instead.
- selene runs on staged files at commit (and on save in VS Code). `-- selene: allow(<rule>)` is the escape hatch; use it sparingly.
- Type-check with `bash tools/typecheck.sh [paths]` (luau-lsp from rokit, Roblox definitions, Rojo sourcemap; the same checker as Studio's Script Analysis). Run it on every file you make strict or edit heavily and leave your files at zero errors. The tree carries a baseline of pre-existing errors, counted in [wiki/design/tech-debt-ledger.md](../../wiki/design/tech-debt-ledger.md); the hook does not block on them yet.

## Constants
- A tunable read by more than one module lives in the owning `*Constants.luau`. One read by a single module may be a named `UPPER_CASE` local at the top of that module (user decision 2027-01-01). Either way it has a name; a bare number in an expression is a defect.
- Player-facing text is a line, declared where its English lives: `FOO = L("area.key", "The English")` (`local L = Locale.line`, from `Shared.Localization.Locale`), shown with `Locale.text(Config.FOO)` or `Locale.format(Config.FOO, { n })`. Numbers and names are `{1:int}` / `{1}` placeholders, never `%d`; all parameters of one line are all numbers or all strings. Letters, player names, digits and symbols are never translated: set `AutoLocalize = false` on their labels, and end an intentional raw literal with `-- loc: exempt`. After adding a line run `python packages/localization/tools/extract.py --config localization.json`; the hook's `--check` and the client suite `Hud/localization_coverage` fail otherwise. Details: [wiki/design/localization.md](../../wiki/design/localization.md).

## Lifecycle
- Every controller or system that allocates resources has both `:disable()` and `:destroy()`.
  - `:disable()` is reversible (a pause).
  - `:destroy()` calls `:disable()` and then clears all state (permanent teardown).

## Ownership
- Before adding code, name the system that owns the behavior and put the code there, not in whichever file is closest.
- Each Motor6D, `Humanoid.AutoRotate` or similar property has one writer. If two scripts write the same one, merge them into one controller.
- Find Motor6Ds by name across `character:GetDescendants()`. Don't hardcode their parent paths.

## Naming
- Classes, controllers and systems use PascalCase (`HealthService.luau`). Utilities and effects use camelCase (`lerp.luau`).
- Top-level distribution folders are lowercase (`client/`, `server/`, `shared/`). Domain folders are PascalCase (`Health/`, `Skills/`).
- Pure-Luau gameplay modules are `<Name>/init.luau`. Their unit tests go in `src/tests/Suites/Unit/<name>_tests.luau` (`ServerStorage.Tests`), never beside the module: everything under `src/shared` replicates to every client. (User decision 2027-01-01; the 13 legacy `<Name>/__tests.luau` files are a ledger row until they move.)
- Use `init.meta.json` for folder container properties, and `<Name>.meta.json` next to scripts that need child instances.

## Cross-VM timing
- `os.clock()` is per-VM. Any timestamp that crosses the wire uses `workspace:GetServerTimeNow()`.

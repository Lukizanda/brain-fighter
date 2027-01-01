# Localization package

Drop-in localization for a Roblox game built with Rojo: declare lines in code, keep one CSV in the
repo, read translations by key with fallback to the source text. The framework itself, engine by
engine, is in [FRAMEWORK.md](FRAMEWORK.md).

```
roblox/init.luau   the reader (ModuleScript). No game dependencies.
tools/extract.py   collects L("key", "text") calls into the CSV; --check for the commit hook
```

## Install in a Roblox game

1. Copy this folder into the repo (or add it as a git subtree) and point Rojo at the reader:
   ```json
   "ReplicatedStorage": {
     "Packages": { "Localization": { "$path": "packages/localization/roblox" } }
   }
   ```
2. Make a folder for the game's table and adapter, for example `src/shared/Localization/`:
   - `Strings.csv` with the header `Key,Source,Context,Example` (Rojo syncs it as a
     `LocalizationTable`). Add one column per locale id (`es-es`, `pt-br`…) when you have one.
   - `Locale.luau`, the adapter, about 40 lines:
     ```lua
     local Localization = require(ReplicatedStorage.Packages.Localization)
     export type Line = Localization.Line
     local isClient = RunService:IsClient()
     return Localization.new({
         table = if isClient then script.Parent:WaitForChild("Strings") else nil,
         localeId = if isClient then LocalizationService.RobloxLocaleId else nil,
         log = function(message) print(message) end,   -- or your logger
     })
     ```
3. Write `localization.json` at the repo root:
   ```json
   { "src": ["src"], "csv": "src/shared/Localization/Strings.csv", "extensions": [".luau"], "skipDirs": ["tests"] }
   ```
4. Declare and read lines:
   ```lua
   local L = Locale.line
   local Config = { WAITING = L("round.waiting", "Waiting for players..."),
                    WARD = L("boss.ward_letters", "SHIELDED! Pop the {1:int} letters") }
   label.Text = Locale.text(Config.WAITING)
   label.Text = Locale.format(Config.WARD, { lettersLeft })
   ```
5. `python packages/localization/tools/extract.py --config localization.json` after adding lines;
   the same command with `--check` in the pre-commit hook.
6. Set `AutoLocalize = false` on every label that must never be translated (letters, names,
   digits), and write a coverage test that walks your UI (see FRAMEWORK.md § Guards).

## Testing a language in Studio

Set the Player Emulator's Locale (Test tab), or have the adapter read a Studio-only override
attribute before the playtest, as Brain Fighter's does (`workspace:SetAttribute("LocaleOverride",
"es-es")`).

## Behaviour

- `text` / `format` return the translation when the table has a non-blank cell for the key and
  locale; otherwise the source text, with `{1}`, `{1:int}`, `{name}` placeholders filled in.
- On the source locale, or with no table, nothing is looked up.
- A blank cell is how you say "show the source text for this language".
- Language changes mid-session are not followed; Roblox players rejoin to change language.

## Reference

Roblox: `LocalizationTable:GetTranslator`, `Translator:FormatByKey`, placeholder formats
`{1:int}`, `{1:fixed}`, `{1:num}`, `{x:translate}` (create.roblox.com/docs/production/localization).

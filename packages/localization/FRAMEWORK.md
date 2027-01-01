# Line-in-code localization: the framework

Engine-neutral. The Roblox module in `roblox/` and the extractor in `tools/` are one
implementation; the rules below are what transfers to Unity, Godot, Unreal or a web game.

## The idea in one paragraph

Every player-facing line is declared **once, in code, where its source text already lives**, as a
key plus the approved source text. A tool extracts those declarations into **one table** (a CSV
with a key column, a source column and one column per language). The game reads lines **by key**
through one small reader that falls back to the source text whenever a translation is missing.
Two guards keep it honest: a **static check** that fails a commit when code and table disagree or
when a raw string reaches a label, and a **runtime coverage test** that fails when anything on
screen is neither translated nor marked never-translate.

## Rules

1. **Key + source at the point of use.** `L("round.waiting", "Waiting for players...")`. The key is
   the identity; the source text can be reworded without touching translations of other keys.
   Writers and reviewers read the source text in the file that owns the feature, not in a
   spreadsheet.
2. **Keys are `area.name`** in lower snake case: `boss.ward_letters`, `door.boss`,
   `dialogue.waking.1`. Lists of alternatives are numbered.
3. **Parameters are named or numbered braces, never printf.** `"{1:int} playing"`,
   `"{name} wins!"`. The engine adapter maps braces to its own formatter (Roblox `FormatByKey`,
   Unity Smart Strings, Godot `String.format`, Unreal `FText::Format`). Player names and words
   the player typed are passed as parameters, never translated. All parameters of one line are
   either all numbers or all strings.
4. **Rich text stays in code.** Tags wrap the translated text after translation; they are never
   inside the source text.
5. **One reader.** Only the adapter touches the engine's localization API. It is built with the
   table, the locale and a logger, and exposes `text(line)`, `format(line, args)`, `localeId()`.
6. **Fallback is the source text**, formatted with the same placeholders, for: no table, the source
   locale, a missing key, a blank cell, an engine error. A player never sees a key or an empty
   label.
7. **The server (or any non-presenting process) returns the source text.** Text is translated on
   the machine that draws it, so two players in one match each read their own language.
8. **Never-translate is a mark on the object**, not an omission: letters, words the player
   spells, names, digits, symbols. On Roblox that is `AutoLocalize = false`; elsewhere, an
   equivalent flag or tag. The coverage test treats the mark as the exemption.
9. **Lists of character lines are written by a person per language.** Jokes, taunts and idioms are
   character, not information. A blank cell falls back to the source; it is not machine-filled.
10. **Budgets are tested, not eyeballed.** Each tight label has a pixel or character budget, and a
    test measures every language's text against it. Character-limited lines (a speech bubble with
    a typewriter effect) keep the limit per language.
11. **The table lives in the repository** and is reviewed in diffs. A cloud or vendor table is an
    export of it, never the source of truth.

## Guards

- **Static (`extract.py --check`)**: fails when a declared key is missing from the table, when the
  table's source text differs from the code, or (with a lint rule) when a label is assigned a
  string literal with letters that is not a declared line and not marked exempt.
- **Runtime coverage test**: with the reader forced to a test language, walk every text object
  after each screen has been shown; each text with letters must be either marked never-translate
  or a value from the test language's column (placeholders matched loosely). Run once more in the
  source locale to prove nothing changed for source-language players.
- **Fit test**: measure each language's translation of the budgeted labels. A pseudo-locale
  column (source text stretched by 30–40 %) catches overflow before a real translation exists.

## Table shape

```
Key,Source,Context,Example,es-es,pt-br
round.waiting,Waiting for players...,,,Esperando jugadores...,Aguardando jogadores...
```

`Key` unique. `Source` the approved text. `Context` and `Example` free notes for translators.
One column per locale id. This is the Roblox import/export shape; Godot reads the same CSV with
the locale columns as translations; Unity's CSV extension and any spreadsheet round-trip it.

## Engine mapping

| Concern | Roblox | Godot 4 | Unity (Localization package) | Unreal |
|---|---|---|---|---|
| Table | `LocalizationTable` from the CSV (Rojo syncs it) | CSV → `Translation` resources | String Table Collection (CSV import) | PO / String Table |
| Read by key with args | `Translator:FormatByKey(key, args)` | `tr(key).format(args)` | `LocalizedString` / Smart Strings | `FText::Format(LOCTEXT)` |
| Locale | `LocalizationService.RobloxLocaleId` | `TranslationServer.get_locale()` | `LocalizationSettings.SelectedLocale` | `FInternationalization` |
| Never-translate mark | `AutoLocalize = false` | `auto_translate_mode` off | no `LocalizeStringEvent` | `FText::AsCultureInvariant` |
| Test another language | Player Emulator Locale, or an override attribute | `TranslationServer.set_locale` | Locale dropdown in Play | `-culture=` |

## Adopting it in a new game

1. Copy `roblox/` (or port the 100-line reader) and `tools/extract.py`.
2. Write the adapter: table, locale, logger. Expose `L`, `text`, `format`.
3. Write a `localization.json` with the source trees and the CSV path.
4. Declare lines as you write features. Run the extractor; add a locale column when you have one.
5. Wire `--check` into the pre-commit hook; write the coverage test against your UI root.

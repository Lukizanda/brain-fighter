---
type: design
description: Phase 18 plan (2027-01-01, awaiting the user's four decisions): make every player-facing line translatable and prove it with one test language. Inventory of every line and how it is built, the Roblox facts we checked, the Locale module and repo CSV design, what must stay English, the coverage test, stages, owners, risks, and how to add a line or a language.
updated: 2027-01-02
---

# Localization

A player whose Roblox language is not English reads menus, warnings, tips, results and
Professor Brain's lines in their language. The spelling game stays English. English players
see no change. **Status: built 2027-01-01. Every player-facing line in code is an `L(...)` line (162 keys,
every one with a Spanish draft); the guards are in the hook and the client suite; Spanish seen in
the lobby, the settings panel and the coverage test, English unchanged (284/284). Seen in Spanish
on 2027-01-02: the boss intro, the fight HUD, a speech bubble, the warning advice and the result card,
on desktop and on an iPhone XR in the Device Simulator; every label fit. Still owed: a practice duel
in Spanish, and the Spanish column read by a native speaker. The 38 jokes had a second pass the same evening, written as Spanish school humour (recreo, bocadillo, sobresaliente, "me lo meriendo") rather than translated, all under 50 characters.**

Companion pages: [[systems/HUD]] (Builder + Config), [[systems/Boss]] § Dialogue,
[[systems/Lobby]], [[design/bot-duel]]. The line-by-line copy review that preceded this plan
lives in `nimbalyst-local/game-lines-review.md` (session-local; its row numbers are used below).

## What Roblox gives us (checked 2027-01-01 against the Creator docs)

| Fact | Source | What it means for us |
|---|---|---|
| Automatic Text Capture reads only text objects with `AutoLocalize` on, adds them to the **cloud** table, and automatic translation fills blank cells only. Manual translations always win; manually added strings are locked by default. | localization, automatic-translations | We cannot rely on capture for text code sets at runtime, and we do not want the cloud table to be the source of truth. |
| Parameters: `{1:int}`, `{Name}`, `{n:fixed}`, `{n:num}`, `{x:translate}`. All parameters of one entry are all numbers or all strings. `Translator:FormatByKey(key, args)` formats; `Translator:Translate(context, text)` takes no arguments. | translating-dynamic-content, localizing-with-scripting | Every line with a number or a name needs a **key**, not a source-text lookup. So everything is keyed. |
| Rich text tags are removed when a string is localized. | rich-text | Our three rich-text lines (`<s>` in the bomb strip, the scoreboard colours) keep their tags in code, outside the translated text. |
| A `LocalizationTable` can live in the place; `table:GetTranslator(localeId)` gives a translator for that table alone. `SetEntries` replaces the deprecated `Contents`. | LocalizationTable reference | The table can ship with the place and needs no cloud round-trip. |
| Rojo turns a `.csv` in the Roblox export format (`Key,Source,Context,Example,<locale>…`) into a `LocalizationTable`. | rojo.space sync-details | The CSV lives in the repo and syncs like any script. **Disk stays the source of truth.** |
| Studio's Player Emulator (Test tab) has a **Locale** setting plus Pseudolocalize and Elongate toggles. | studio/testing-modes | This is how we playtest a language and a stretched-text pass without changing our own language. |
| Supported automatic languages: 18, including Spanish, Portuguese, German, French, Japanese, Korean, Chinese. Locale ids: `es-es`, `pt-br`, `de-de`… | automatic-translations, language-codes | Any of these can be a column later. |
| CSV limits: 10,000 entries, 2 MB, 1,000 changed entries per upload. Entries are case-sensitive; keys unique. | add-translations, manual-translations | We have about 190 entries. Not a concern. |

**Not in the docs. Checked in Studio 2027-01-01 (Edit data model, the CSV synced by Rojo):**

| Question | Result |
|---|---|
| Rojo turns `Strings.csv` into a `LocalizationTable` | Yes: `ReplicatedStorage.Shared.Localization.Strings`, 41 entries, `SourceLocaleId` en-us, UTF-8 accents and `{1:int}` intact, column `es-es` read as locale `es-es`. |
| `table:GetTranslator("es-es")` on a table in the place, no cloud table | Works. `FormatByKey("boss.ward_letters", { 5 })` gives "¡ESCUDO! Revienta las 5 letras". |
| A blank cell or a missing key | `FormatByKey` throws ("Key … not found for locale es-es"); `Locale` catches it and shows the English. |
| An invented locale id (`xx-xx`) | `GetTranslator` accepts it, so a pseudo-long column for the fit test is possible. |
| `RobloxLocaleId` follows the Player Emulator's Locale | **Still to check in a playtest.** `Locale` also reads a Studio-only `LocaleOverride` attribute on `workspace`, so tests and sessions do not depend on the emulator. |
| Fonts for non-Latin scripts | Not checked; not needed for Spanish. A gate before any CJK, Cyrillic or Arabic column. |

## Decisions (taken 2027-01-01)

1. **Test language: Spanish (`es-es`).**
2. **Professor Brain's jokes are written by a person per language.** The session's Spanish pass is a draft for a native reader. A blank cell shows the English.
3. **Spell names and PROFESSOR BRAIN are translated for display.** Registry `name` stays the English key. Pootunia and Scribble [BOT] stay as they are.
4. **Translations live in the repo** (`Strings.csv`, synced by Rojo, read through `GetTranslator`). No cloud table in this phase.

## Inventory

Every player-facing line, how it is built and what it needs. **Build** is `plain` (a constant),
`format` (`string.format` with `%d`/`%s`, needs Roblox placeholders), `concat` (`..`, needs a
placeholder), `list` (one of several lines), `place` (authored in the Studio place, not on disk),
`server` (the server writes the text). **Room** marks labels that are tight on width today.

### Code, shared HUD configs (`src/shared/Hud/`)

| File | Lines (review #) | Build | Notes |
|---|---|---|---|
| `BossDialogueConfig` | 38 speech-bubble lines (#1–38), 11 triggers | list | 50-grapheme limit (`MAX_LINE_CHARS`) tested per line in `Unit/boss_dialogue_rules`; the typing time and hold scale with `utf8.len`, so they follow the translation. Bubble wraps at 340 px (`TEXT_MAX_WIDTH`). |
| `BossIntroConfig` | 3 intro lines, NAME, TITLE, TIP (#39–44) | plain | `NAME` also feeds the cutscene name card. Decision 3. |
| `BossDeathConfig` | NAME "VICTORY!", TITLE (#45–46) | plain | |
| `BossWarningConfig` | 5 attacks × title + advice, one `adviceNotTarget`, the default card (#47–54) | plain | Copy landed 2027-01-02 (both slams say "Watch out!"). Still English only: free to convert. |
| `BossHudConfig` | `PHASE_LABELS` I–V, "Phase I", `×%d`, `+%d HP`, ward lines (#55–60) | format, concat (`"Phase " .. label`) | **Room:** the boss bar name reads `BossConstants.LABEL_TEXT`. Roman numerals stay. |
| `RoundOutcomeCopy` | 7 titles, 5 sub-lines, `%s wins!`, `Next round in %d...`, `Back to the lobby in %d...` (#72–83) | plain, format | `%s` is a player name: pass it as a string parameter, never translate it. |
| `RoundTimerConfig` | Waiting, `Starting in %d...`, Get ready!, `+%d s` (#66–68) | plain, format | `formatClock` (`%d:%02d`) is digits only; stays as is. |
| `DeathScreenConfig` | Eliminated, `Back in %d...`, Here you go! (#69–71) | plain, format | |
| `ScoreboardConfig` | 5 headers, SCOREBOARD (#85) | plain | **Room:** five columns in one row. |
| `GameStateBuilder` | `"%d K / %d D / %d A"`, `"#" .. rank` (#86) | format, concat | The stats format is a literal in the Builder; it moves to a Config key. "#" + digits stays. |
| `KillFeedBuilder` / `KillFeedConfig` | `[Oops!]`, `[%s]` cause, "Environment", "Unknown" (#84) | format, server | The cause arrives from `ScoreTracker` as the spell's registry name; the client maps it to the spell's display key. |
| `LeaveButtonConfig` | Leave, Leave the fight?, You will go back…, Keep fighting (#113–114) | plain | |
| `SettingsConfig` | Settings, 4 row labels, On/Off, Default, High contrast, Done (#115) | plain | ⚙ and `%d` stay. |
| `MindFullIndicatorConfig`, `MemorizeButtonConfig`, `DashButtonConfig` | MIND FULL! Press ABSORB, ABSORB, DASH (#87–89) | plain | **Room:** ABSORB and DASH are buttons of fixed width. "ABSORB" inside the Mind Full line must match the button's translation: one key referenced by the other with `{1:translate}`. |
| `PlacePromptConfig` | Tap to place, No room here (#92–93) | plain | X stays. |
| `SpellMenuConfig` | LET GO\nTO CANCEL (#91) | plain | `%d/%d` numerals stay. |
| `AttributeBarConfig` | `SHIELD %d` (#94) | format | HEALTH is drawn as a bar title; same key family. |
| `PortalPanelConfig` | Enter, Not now (#104) | plain | |
| `BotDuelTipConfig` | TIP | plain | |
| `NameplateConfig` | `-%d`, `+%d` | format | Digits and a sign; **stays English** (no letters). |
| `CutsceneSkipConfig` | Skip, Waiting, `%s [%s]`, `%s (%d/%d)` | format | **Untracked, another session's work.** Listed so it is not forgotten; assigned only after it is committed. |

### Code, outside `Hud/`

| File | Lines (review #) | Build | Notes |
|---|---|---|---|
| `shared/Lobby/init` | 3 refusal messages, 5 duel-panel notes (#105–112) | plain | Refusals travel as an enum; the client looks up the key. |
| `client/UI/PortalGui` | `%d/%d playing`, `%d playing`, `%s - %d waiting`, Preparing..., Start, Join queue, Leave queue, Back to Lobby, Enter (#102–105) | format, plain | **Room:** the door panel status line. Literals sit in the client script; they move to `PortalPanelConfig`. |
| `shared/BotDuel/BotDuelTips` | 6 tips + default (#117–124) | list, keyed by spell name | The table key stays the registry name; only the value is translated. |
| `shared/Boss/BossConstants.LABEL_TEXT` | PROFESSOR BRAIN (#55–56) | server | `BossSpawner` (server) writes the BillboardGui over the boss. **Boundary change:** the server leaves it empty and `BossPuppet` (client) writes it, so each client reads its own language. One writer, now the client. **Room.** Decision 3. |
| `client/Vfx/BombClientConstants` | POP, Get closer!, Pop them or hide!, `-%.1fs`, `<s>%s</s>` (#61–64) | plain, format | `-%.1fs` becomes `{1:fixed}` with a unit, or stays digits. The `<s>` wrapper stays in code around the letters, which are never translated. |
| `shared/Vfx/StatusVisuals/ChargeShroudVfx` | Can't see them!, Let go to cancel (#90–91) | plain | Two locals at the top of a shared VFX module; they move to a Config. |
| `shared/SpellRegistry` | 9 spell display names (#95–98) | plain, also keys | `name` is a lookup key in `BotDuelTips`, `ScoreTracker` causes and tests. Add `displayKey`; never touch `name`. Decision 3. |
| `BossPoses/CeremonyConstants.SNORE_TEXT` | Z (#65) | plain | Stays; a sound, not a word. Marked exempt. |

### The Studio place (not on disk)

| Where | Lines (review #) | Notes |
|---|---|---|
| `Workspace.Lobby.Portal_*.Pad` attribute `ModeLabel` | Boss Fight, Duel, Practice Duel (#99–101) | Read by `PortalGui`. Plan: the attribute becomes a **key** (`door.boss`, `door.duel`, `door.practice`, `door.back`) and the client translates it through `WorldText`. `LobbyService` logs it, which is fine. `tools/levelart/duel/dress.luau` writes the attribute and now writes the key (`lobby/layout.luau` never did; the lobby pads were set by hand in the place). |
| `Workspace.DuelPads.*.LobbyReturnPad`, `ServerStorage.ArenaTemplates.BotDuel.Pads.LobbyReturnPad`, `DevContent.DefaultArena` | Back to Lobby (#103) | Same treatment. |
| `ServerStorage.ArenaTemplates.BotDuel.Dressing.Signs.*` (4 boards, 9 labels) and `Doorway.Lintel` | PRACTICE ROOM ×2, Mistakes are free in here! ×2, TIP ×2, two tips, BACK TO THE LOBBY (#125–129) | `SurfaceGui` text in a server-cloned template: whatever the server clones, every client sees. Plan: a `LocalizeSign` tag on the label plus a `LocKey` attribute; a small client controller sets `Text` from the key for tagged labels (`CollectionService`). The English stays in the place as the fallback. No disk script writes these labels (`tools/levelart/botduel/arena.luau` does not); the tag `LocalizedText` and `LocKey` were set by hand in the place, saved as version 933. `LocalizedSigns.client` translates them through `Shared/Localization/WorldText`. |

Also in `ServerStorage` but never seen by players: `DevContent.LevelArtShowcase` signs (about 130 labels), `PREVIEW_BotDuel`, `BotDuel_Backup_*`, `AIWorldData` markers, `Spawner.Templates` "Blaster". Left alone.

### Never translated

Letters on blocks (`LetterBlocks`, `OrbBody`, `BreakableWallVisuals`, `DeathBurst`), the word bar
(`BufferDisplayBuilder`), bomb puzzle letters and their order badges (`BombVisuals`), word kits,
★, player names (kill feed, scoreboard, nameplates, `%s wins!`), the bot's name "Scribble [BOT]",
Roman numerals, digits, `%d:%02d`, ⚙, X, Z, arrows. Every such label gets `AutoLocalize = false`
in its Builder. That is both the belt (if a cloud table ever exists, Roblox will not touch them)
and the mark the coverage test reads (§ Stage 3).

### Counts

| | Entries |
|---|---|
| Plain lines | about 95 |
| Lines with a number or name | 17 |
| Speech bubbles | 38 |
| Spell display names | 9 |
| Place-authored (door labels and signs) | 12 |
| **Total keys** | **about 170 planned; 162 in `Strings.csv`** |

## Design

A new small system, **Localization**, owns the table, the translator and the key format.
Nothing else reads `LocalizationService`. Since 2027-01-01 (the user's ask) it is split into a
**game-agnostic package** and a **thin adapter**, so the same code drops into the next Roblox game
and the idea carries to another engine. The rules, engine by engine, are in
`packages/localization/FRAMEWORK.md`; the install steps in `packages/localization/README.md`.

```
packages/localization/                 the package: no Brain Fighter dependency
  roblox/init.luau                     Localization.new({ table, localeId, log }) → { line, text, format, localeId }
  tools/extract.py                     reads every L("key", "English") under the trees in a JSON config,
                                       rewrites Key+Source in the CSV, keeps every locale column; --check for the hook
  FRAMEWORK.md, README.md              the rules that transfer, and how to install in a game
localization.json                      this game's extractor config (trees, CSV, skipped test folders)
src/shared/Localization/               this game's adapter and table
  Locale.luau                          Localization.new with our table, Logger, the Studio LocaleOverride, English on the server
  Strings.csv                          Key,Source,Context,Example,es-es → ReplicatedStorage.Shared.Localization.Strings
```

Rojo maps the package to `ReplicatedStorage.Packages.Localization`. Game code never requires the
package directly; it requires `Shared.Localization.Locale` and uses `L`, `Locale.text`,
`Locale.format`.

- **English stays where it is.** A config line becomes
  `WAITING_TEXT = L("round.waiting", "Waiting for players...")`. The English in code is the
  source; `extract.py` (run as `python packages/localization/tools/extract.py --config localization.json`) copies it into the CSV. The user's approved wording does not move and does
  not change. Roblox placeholders replace `%d`/`%s`: `L("boss.ward", "SHIELDED! Pop the {1:int} letters")`,
  used as `Locale.format(BossHudConfig.WARD, { lettersLeft })`.
- **`Locale` (client).** The adapter waits for the table, reads `LocalizationService.RobloxLocaleId`
  (or the Studio-only `LocaleOverride` attribute), and the package holds `table:GetTranslator(locale)`. `L(key, english)` returns a `Line` record
  `{ key, source }`; `Locale.text(line)` and `Locale.format(line, args)` call `FormatByKey` in a
  `pcall` and fall back to the English. On the **server** both return the English: the server
  writes no player-visible text after this phase except logs. Language changes mid-session are not
  handled; Roblox players rejoin to change language (documented, not built).
- **Keys** are `area.name` in lower snake: `dialogue.waking_1`, `boss.warning.laser.title`,
  `door.boss`, `spell.flame_cloak`. The key is the identity; the English can be reworded later
  without touching translations' keys.
- **Lists** (`BossDialogueConfig.TRIGGERS[x].lines`, `Lobby.DUEL_NOTES`) hold `Line` records and
  the builders call `Locale.text` at display time. The dialogue's 50-grapheme test runs over every
  locale column, not just English.
- **Rich text** stays in code: `string.format("<s>%s</s>", letters)` wraps letters that are never
  translated; the scoreboard's colour tags wrap translated words after translation.
- **Cloud table:** not used in this phase. Decision 4 says whether the same CSV is later uploaded so
  Roblox can machine-translate other columns. If it is, manual rows are locked by default and
  `AutoLocalize = false` protects the letters either way.

### Room

Labels tight on width, and the fix each gets if the test language does not fit:

| Label | Budget today | Fix |
|---|---|---|
| Boss bar name (`BossHudBuilder`) | one line beside `×N +HP` | `TextScaled` inside a max size, name on its own row on phones |
| Label over the boss (`BossPuppet`) | `BillboardGui` fixed size | widen the billboard, `TextScaled` |
| Door panel status (`PortalPanelBuilder`) | `STATUS_HEIGHT` 40 px, 26 px font | `TextScaled`, two lines allowed |
| ABSORB / DASH buttons | fixed-size pills | `TextScaled` with a minimum; the word must stay one word in translation, or the translation picks a shorter one |
| Speech bubble | 50 graphemes, 340 px wrap | translation obeys 50; lines that cannot are listed for the user |
| Scoreboard headers | 5 columns | abbreviations allowed in translation ("K/D" style) |
| Boss warning title | one bold line | `TextScaled` |

### The coverage test

Two guards, so a new player-facing line that cannot be translated fails before it ships:

1. **On disk, in the pre-commit hook:** `packages/localization/tools/extract.py --config localization.json --check` on staged
   files under `src/`. It fails when (a) a `.Text =` assignment in a Builder or client UI file is
   given a string literal with two or more letters that is not a `Line`, digits, or a marked
   exempt (`-- loc: exempt`), (b) an `L(...)` key is missing from the CSV or its Source differs,
   (c) the test-language column is empty for a key. Python, like `validate_rojo_json.py`.
2. **In Studio, client suite `Hud/localization_coverage`:** with the translator forced to the test
   language, it walks every `TextLabel`/`TextButton` under `PlayerGui` and every `SurfaceGui`/
   `BillboardGui` in the arena after a lobby, a boss round, a practice duel and a result card have
   been shown. Each text with two or more letters must be either `AutoLocalize == false` (the
   never-translate mark) or a value from the test-language column (placeholders matched as `.-`).
   Anything else is named in the failure. A second pass in English confirms nothing changed for
   English players (every text equals its Source).

Plus the unit tests that already exist: `boss_dialogue_rules` extends its 50-grapheme check to
every column; a new `Unit/localization_fits` measures each translation of the Room labels with
`TextService:GetTextSize` against its budget.

## The recommendations, as put to the user

1. **Test language.** Recommend **Spanish (`es-es`)**: the largest non-English Roblox audience
   after Portuguese, 15–30 % longer than English so it stresses width, Latin script so the fonts
   are not the question, and the user can sanity-read it. Portuguese (`pt-br`) is the equal
   alternative. German would stress width hardest but has fewer Roblox players; Japanese would
   test fonts and graphemes but nobody here can review it.
2. **Professor Brain's jokes.** Recommend **written by a person per language**: the lines are
   character, not information, and machine translation flattens them (and cannot hold the
   50-grapheme limit). For the test language the session writes a first Spanish pass and marks the
   column "draft, needs a native reader". English-only bubbles are the fallback for any language
   without a writer (blank cell → English).
3. **Spell names and PROFESSOR BRAIN.** Recommend **translate both for display**. The names carry
   meaning a young player needs ("Shield", "Frost Nip", "Stone Wall"), and the boss *is* a brain, so
   "Professor Brain" is a joke that only works translated. Registry `name` stays the English key
   everywhere in code. "Pootunia" and "Scribble [BOT]" stay as they are in every language.
4. **Where translations live.** Recommend **the repo**: `Strings.csv` synced by Rojo into the
   place, read through `GetTranslator`. No cloud step, no upload, works offline, reviewable in a
   diff. The cloud table is an optional later export of the same file if the user wants Roblox to
   machine-translate more columns; nothing in this phase depends on it.

## Stages

| Stage | Work | Owner | Done when |
|---|---|---|---|
| 0 | This plan; decisions 1–4 | parent session | approved |
| 1 | **Slice:** `Localization` folder, `Locale`, `Strings.csv` with three rows (Waiting for players..., the ward line with `{1:int}`, one waking bubble), `extract.py` without `--check`; `RoundTimerBuilder`, `BossHudBuilder` and `BossDialogueBuilder` read through `Locale`; proves the four unknowns; one playtest with the Player Emulator on the test language, screenshots of all three | parent session | the user sees the three lines in the test language and in English |
| 2 | **Convert,** in parallel, no two workers on one file. A: `Hud/Boss*` configs and builders (after the other session's `BossWarningConfig` lands). B: round flow (`RoundOutcomeCopy`, `RoundTimer*`, `DeathScreen*`, `GameState*`, `Scoreboard*`, `KillFeed*`). C: lobby and menus (`PortalGui` literals into `PortalPanelConfig`, `Lobby/init`, `LeaveButton*`, `Settings*`, door `ModeLabel` keys, the level-art writers). D: casting and practice (`MindFull*`, `Memorize*`, `Dash*`, `PlacePrompt*`, `SpellMenu*`, `AttributeBar*`, `ChargeOrbVfx` locals, `BombClientConstants`, `BotDuelTips`, `SpellRegistry.displayKey`, sign tag controller). E: the test-language column, written by the parent from the extracted CSV, dialogue lines by hand. `AutoLocalize = false` on every never-translate label goes with whichever worker owns the Builder | four sonnet subagents + parent | `extract.py --check` clean, suites green. **Done 2027-01-01.** Notes: `BossWarningConfig` stays English-only until the other session's copy lands; only the Brain boss carries a translated label (the Wizard type is unused); `PanelText` in `PortalPanelConfig` takes a string or a Line; `AttributeBarConfig.TITLES` maps attribute to Line; `BombClientConstants.PENALTY_SECONDS_FORMAT` formats the number before the `bomb.penalty` line |
| 3 | **Guards:** `--check` in the hook, `Hud/localization_coverage`, `Unit/localization_fits`, dialogue test over every column | one subagent | a deliberately added raw literal fails the hook and the suite. **Done 2027-01-01:** the hook runs `--check` (raw-text lint over the HUD, client, lobby and bot-duel trees plus CSV staleness) when Luau or the CSV is staged; `Hud/localization_coverage` fails on any visible text that is neither `AutoLocalize = false` nor a table value for the current locale; `Unit/boss_dialogue_rules` checks every locale column's length. `localization_fits` was folded into the coverage test |
| 4 | **Playtest:** lobby, boss fight, practice duel, result card in English and the test language; Player Emulator phone size; the Room table checked; list of lines that did not fit or could not be translated well | parent session, playtest lock | report to the user. **Partly done 2027-01-01:** English 284/284, Spanish Hud suite 3/3 with the coverage test, lobby and settings seen in Spanish. **2027-01-02:** a full boss round in Spanish on desktop and on an iPhone XR (landscape, `StudioDeviceSimulatorService` from the MCP): intro caption and Skip, PROFESOR CEREBRO on the bar and over the boss, two bubbles, the bomb warning, the result card "SE ACABÓ EL TIEMPO" with its stats row and "Vuelta al vestíbulo en 4...". Every label reported `TextFits`; the only flags were the boss bar's four 9 px scaled labels, which are that small in English too (a Phase 19 item). Not seen: a practice duel in Spanish. No line over 50 chars; none untranslatable |
| 5 | **Wiki and hand-off:** this page's § How to add, [[systems/HUD]], [[systems/Boss]], [[systems/Lobby]], `docs/agents/luau-conventions.md` one rule ("player-facing text is an `L(...)` line"), build-plan, log | parent session | committed. **Done 2027-01-01** |

About four sessions of work. Stage 1 is a half day; stage 2 is the bulk.

## Risks

- **Other sessions' uncommitted edits** in `BossWarningConfig` (landed 2027-01-02), `HudConstants`, `BossDialogueGui`,
  `CutsceneSkip*`. Stage 2 worker A waits for them; `git status` before every assignment.
- **`RobloxLocaleId` in the Player Emulator.** If it does not change, the slice falls back to a
  dev attribute (`workspace:SetAttribute("LocaleOverride", "es-es")`, Studio only) read by `Locale`.
- **Server-written text.** Only the boss overhead label today. If more turns up during stage 2,
  the worker stops and reports (each property has one writer; the fix is always "client writes it").
- **The speech bubble.** Translations that cannot keep to 50 graphemes are listed for the user,
  not squeezed. Typing speed is per grapheme, so a longer line takes longer; acceptable.
- **Font fallback** is unverified. Irrelevant for a Latin test language; a gate before any CJK
  column.
- **`Translate` vs `FormatByKey`.** Everything is keyed, so source-text lookups and the Context
  column are never used. The Context column stays empty.

## How to add a line (after the phase lands)

1. In the owning Config, write `FOO = L("area.foo", "The English line")`. Numbers and names are
   `{1:int}` / `{1}` placeholders, never `%d`.
2. In the Builder, `label.Text = Locale.text(Config.FOO)` or `Locale.format(Config.FOO, { n })`.
3. Run `python packages/localization/tools/extract.py --config localization.json` to add the row to `Strings.csv`, then fill the
   translation columns (or leave a cell blank: that player sees English).
4. If the text must stay English (letters, names, digits), set `label.AutoLocalize = false` and, if
   it is a literal, end the line with `-- loc: exempt`.
5. The hook and `Hud/localization_coverage` fail until 1–4 are consistent.

## How to add a language

1. Add a column to `Strings.csv` headed with the Roblox locale id (`pt-br`, `de-de`…).
2. Fill it. Professor Brain's 38 lines are written by a person (decision 2); keep each under 50
   graphemes, or list the ones that cannot.
3. Run `Unit/localization_fits` and `boss_dialogue_rules`; fix what does not fit with the Room
   table above.
4. Playtest with the Player Emulator Locale set to it. For a non-Latin script, check the fonts first.
5. Nothing is uploaded; Rojo syncs the CSV.

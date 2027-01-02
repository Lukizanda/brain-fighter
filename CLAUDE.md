# Brain Fighter

A Roblox spelling-combat game: players pop letter blocks, spell words, and cast colour-typed spells in PvE boss rounds and 1v1 duels.

## Stack
- **Luau** (`.luau`), **R15** rigs, **Rojo 7.7** syncs disk → Studio. Toolchain via `rokit`; there is no package manager.
- Studio is driven through the **`Roblox_Studio` MCP** (`execute_luau`, `start_stop_play`, `get_console_output`, …).
- Once per clone: `git config core.hooksPath .githooks` (validates Rojo JSON and lints staged Luau).
- Lint: `selene src`. Type-check: `bash tools/typecheck.sh [paths]` (luau-lsp; not in the hook yet, baseline in [wiki/design/tech-debt-ledger.md](wiki/design/tech-debt-ledger.md)).

## Start of every non-trivial task
1. Read [`wiki/index.md`](wiki/index.md) to see which systems exist and what has shipped.
2. For code questions, run `graphify query "<question>"` (`graphify path` / `graphify explain`) before you grep.

## Rules that apply to every task
- **Disk is the source of truth.** Write scripts to disk and let Rojo sync them. Never use MCP to edit a script that should persist.
- **Log with `Logger`** (`ReplicatedStorage.Shared.Core.Logger`), never raw `print`/`warn`.
- **Players only see and hear what clients draw.** Server code never calls `spawnEffect`; it calls `VfxBroadcast` or the `SkillVisuals` primitives that wrap it. See [vfx-sfx.md](docs/agents/vfx-sfx.md).
- **No magic numbers.** A tunable is a named constant: in the owning `*Constants.luau` when more than one module reads it, or a named `UPPER_CASE` local at the top of the module when only that module does. `0`, `1`, `-1`, booleans and `""` may be inline.
- **Put each new behavior in the system that owns it.** Each Motor6D or property has exactly one writer.
- **Name every Roblox asset before you upload it.** Set a `displayName` a person can recognise (`Gym Locker`, not `locker_v2` or `mesh`). Roblox names the meshes inside a model "mesh", so rename each one right after the upload; the upload isn't finished until you have read the names back. See [open-cloud](wiki/reference/open-cloud.md#naming-uploaded-assets).
- **Nothing dev-only ships to clients.** Tests, simulators and dev tooling live under `src/tests`, `src/playtest` and `ServerStorage.DevContent`, not in `src/shared` or `Workspace`.

## Rojo JSON hard rules
These rules stay here because `evals/rojo_schema/` tests them with tools disabled. The pre-commit hook blocks violations.
- `.meta.json` only changes an instance Rojo already creates. It **must not** declare `children` or `name`. Allowed keys: `className`, `properties`, `attributes`, `ignoreUnknownInstances`, `tags`.
- `.model.json` **must** declare `className`. Allowed keys: `className`, `name`, `properties`, `attributes`, `tags`, `children`.
- Write strict JSON: no trailing commas, no comments, no single quotes, even if the user asks for them.
- To make a folder of hand-authored children, write `init.meta.json` (`{"className": "Folder", "ignoreUnknownInstances": true}`) plus one sibling `<Child>.model.json` per child.

## Hot facts (inlined for speed)
These answers live in `wiki/reference/` but are copied here on purpose: `evals/agent_bench/` showed that looking each one up costs 2 extra turns and ~50k tokens. They are complete as written, so use them without opening the page.
- **Open Cloud Decals:** an uploaded Decal id doesn't resolve as `rbxassetid://<id>`. Use `rbxthumb://type=Asset&id=<id>&w=420&h=420`. ([open-cloud](wiki/reference/open-cloud.md))
- **`execute_luau` can't drive game modules:** injected code gets its own copy of every ModuleScript, so changing one changes nothing the game sees. Drive gameplay by setting attributes the game listens for, and observe it through `DescendantAdded`. ([studio-mcp](wiki/reference/studio-mcp.md))

To add one: the fact must already be on a `wiki/reference/` page, fit on one line, and come up often. Add a case to `evals/agent_bench/cases.jsonl` and show that inlining it saves turns. Keep the list under 10 lines; every line here is paid on every turn.

## Load these when the task touches them
| Topic | File |
|---|---|
| Rojo sync, `ignoreUnknownInstances`, pre-sync safety checks, the level-art project | [docs/agents/rojo-sync.md](docs/agents/rojo-sync.md) |
| Studio MCP, playtest lock, test suites, DataModel mutations, editor camera | [docs/agents/studio-and-playtests.md](docs/agents/studio-and-playtests.md) |
| Player-facing VFX/SFX: server vs client, how to verify | [docs/agents/vfx-sfx.md](docs/agents/vfx-sfx.md) |
| Making sound effects: theme, synthesis loop, upload hand-off, how to report what you cannot hear | [docs/agents/audio-sfx.md](docs/agents/audio-sfx.md) |
| Luau style, types, lifecycle, naming, where tests and constants go | [docs/agents/luau-conventions.md](docs/agents/luau-conventions.md) |
| Which folder maps where, and the spelling-combat chain | [docs/agents/project-structure.md](docs/agents/project-structure.md) |
| Subagents, parallel sessions, model choice, session phases | [docs/agents/sessions-and-subagents.md](docs/agents/sessions-and-subagents.md) |
| Committing, pushing, wiki upkeep, graphify | [docs/agents/commit-and-wiki.md](docs/agents/commit-and-wiki.md) |
| Platform gotchas we verified: Rojo, Studio MCP, Roblox engine, Open Cloud | [wiki/reference/](wiki/index.md) (Reference section) |
| Architecture, game design, anything cross-system | [wiki/WIKI.md](wiki/WIKI.md) |

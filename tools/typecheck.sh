#!/usr/bin/env bash
# Type-check Luau with luau-lsp (installed by rokit; see rokit.toml).
#
#   tools/typecheck.sh                 # whole of src/
#   tools/typecheck.sh src/shared/Hud  # one folder or file, several allowed
#
# The Roblox type definitions and a Rojo sourcemap live in
# nimbalyst-local/luau-lsp/ (ignored by git). The first run downloads the
# definitions; every run regenerates the sourcemap so `require(game....)`
# paths resolve to the files on disk.
#
# Flags: `--no-flags-enabled` keeps the shipped Luau behaviour (the same
# checker Studio's Script Analysis runs) instead of every experimental flag.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cache="$root/nimbalyst-local/luau-lsp"
defs="$cache/globalTypes.d.luau"
sourcemap="$cache/sourcemap.json"

mkdir -p "$cache"
if [ ! -s "$defs" ]; then
	echo "fetching Roblox type definitions..." >&2
	curl -sSL -o "$defs" \
		https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.PluginSecurity.d.luau
fi

rojo sourcemap "$root/default.project.json" --include-non-scripts -o "$sourcemap" >/dev/null

if [ "$#" -eq 0 ]; then
	set -- "$root/src"
fi

luau-lsp analyze --no-flags-enabled --platform=roblox \
	--definitions=@roblox="$defs" \
	--sourcemap="$sourcemap" \
	"$@"

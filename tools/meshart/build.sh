#!/usr/bin/env bash
# build.sh <prop>: build tools/meshart/props/<prop>.py into build/meshart/.
set -euo pipefail
BLENDER="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.1/blender.exe}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -W)"
[[ $# -eq 1 ]] || { echo "usage: $0 <prop>" >&2; exit 1; }
"$BLENDER" --background --factory-startup --python-exit-code 1 \
    --python "$ROOT/tools/meshart/build.py" -- "$1" "$ROOT/build/meshart"

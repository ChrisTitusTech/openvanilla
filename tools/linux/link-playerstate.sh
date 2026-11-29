#!/usr/bin/env bash
# Expose the tracked player-state addon without replacing user installations.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source_dir="$repo/extras/playerstate"
lua_dir="${1:-$repo/build/linux-x64/bin/release/lua}"
[[ -f "$source_dir/init.lua" ]] || { printf 'Missing playerstate source: %s\n' "$source_dir" >&2; exit 1; }
mkdir -p -- "$lua_dir"
destination="$lua_dir/playerstate"
if [[ -L "$destination" && "$destination" -ef "$source_dir" ]]; then
    exit 0
fi
if [[ -e "$destination" || -L "$destination" ]]; then
    printf 'Cannot link playerstate: %s already exists and is not the tracked source.\n' "$destination" >&2
    exit 1
fi
ln -s -- "$(realpath --relative-to="$lua_dir" -- "$source_dir")" "$destination"

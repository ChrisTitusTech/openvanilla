#!/usr/bin/env bash
# Link the tracked Live-compatible LootNScoot addon without replacing user files.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source_dir="$repo/extras/lootnscoot"
lua_dir="${1:-$repo/build/linux-x64/bin/release/lua}"

for name in init.lua lib/live_loot.lua lib/Logger.lua modules/db.lua modules/ui.lua; do
    [[ -f "$source_dir/$name" ]] || { printf 'LootNScoot source missing: %s\n' "$source_dir/$name" >&2; exit 1; }
done
mkdir -p -- "$lua_dir"
live_path="$lua_dir/lootnscoot"
if [[ -L "$live_path" && "$live_path" -ef "$source_dir" ]]; then
    exit 0
fi
if [[ -e "$live_path" || -L "$live_path" ]]; then
    printf 'Cannot link LootNScoot: %s already exists. Move or reconcile the old installation first.\n' "$live_path" >&2
    exit 1
fi
ln -s -- "$(realpath --relative-to="$lua_dir" -- "$source_dir")" "$live_path"

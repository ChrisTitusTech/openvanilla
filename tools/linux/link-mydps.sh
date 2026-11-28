#!/usr/bin/env bash
# Install pinned MyDPS and the bundled MQ Lua helpers without source copies.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source_dir="$repo/extras/mydps"
helper_dir="$repo/src/plugins/lua/lua/mq"
lua_dir="${1:-$repo/build/linux-x64/bin/release/lua}"

for name in init.lua lib/common.lua lib/colors.lua lib/theme_loader.lua defaults/themes.lua; do
    if [[ ! -f "$source_dir/$name" ]]; then
        printf 'MyDPS source missing: %s. Run git submodule update --init -- extras/mydps\n' "$source_dir/$name" >&2
        exit 1
    fi
done
[[ -f "$helper_dir/Utils.lua" ]] || {
    printf 'Bundled MQ Lua utilities missing: %s\n' "$helper_dir" >&2
    exit 1
}

mkdir -p -- "$lua_dir"
names=(mydps mq)
sources=("$source_dir" "$helper_dir")
# Check both destinations before linking anything. Preserve user installations.
for i in "${!names[@]}"; do
    live_path="$lua_dir/${names[i]}"
    if [[ -L "$live_path" && "$live_path" -ef "${sources[i]}" ]]; then
        continue
    fi
    if [[ -e "$live_path" || -L "$live_path" ]]; then
        printf 'Cannot link MyDPS dependency: %s already exists and is not the tracked source. Move or reconcile the old installation first.\n' "$live_path" >&2
        exit 1
    fi
done
for i in "${!names[@]}"; do
    live_path="$lua_dir/${names[i]}"
    if [[ -L "$live_path" && "$live_path" -ef "${sources[i]}" ]]; then
        continue
    fi
    ln -s -- "$(realpath --relative-to="$lua_dir" -- "${sources[i]}")" "$live_path"
done

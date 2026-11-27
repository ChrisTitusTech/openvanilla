#!/usr/bin/env bash
# Expose the tracked AutoLua sources to a Linux MacroQuest build without copies.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source_dir="$repo/extras/automacros-gui"
lua_dir="${1:-$repo/build/linux-x64/bin/release/lua}"

mkdir -p -- "$lua_dir"
for name in automacros autolua_spell_audit.lua; do
    source_path="$source_dir/$name"
    live_path="$lua_dir/$name"
    if [[ ! -e "$source_path" ]]; then
        printf 'AutoLua source missing: %s\n' "$source_path" >&2
        exit 1
    fi
    if [[ -L "$live_path" && "$live_path" -ef "$source_path" ]]; then
        continue
    fi
    if [[ -e "$live_path" || -L "$live_path" ]]; then
        printf 'Cannot link AutoLua: %s already exists and is not the tracked source. Move or reconcile the old installation first.\n' "$live_path" >&2
        exit 1
    fi
done

# Check both destinations before creating either link. Relative targets also
# work when a checkout and its build directory are moved together.
for name in automacros autolua_spell_audit.lua; do
    source_path="$source_dir/$name"
    live_path="$lua_dir/$name"
    if [[ -L "$live_path" && "$live_path" -ef "$source_path" ]]; then
        continue
    fi
    ln -s -- "$(realpath --relative-to="$lua_dir" -- "$source_path")" "$live_path"
done

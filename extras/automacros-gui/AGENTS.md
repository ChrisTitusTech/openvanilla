# AutoLua development

- `automacros/` is the complete, tracked AutoLua runtime and test suite. The
  live Linux build's `lua/automacros` is a symlink to this directory, not a
  second source tree. Edit these files (or their live symlink paths) directly.
- `autolua_spell_audit.lua` is also linked into the live Lua directory.
- Do not copy or replay historical overlay patches into the live package.
  Use Git history for prior versions; check live and tracked paths resolve to
  the same files. `tools/linux/link-autolua.sh` recreates the links if needed.
- Run `luajit automacros/tests/test.lua` from this directory before committing
  Lua changes. Treat AutoLua change requests as live updates: existing
  running instances load changes only after a graceful reload. Reload the
  affected scripts when safely idle; do not interrupt an active encounter.

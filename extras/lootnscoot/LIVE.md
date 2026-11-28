# LootNScoot for EverQuest Live on Linux

Adapted from [aquietone/lootnscoot](https://github.com/aquietone/lootnscoot)
commit [`04526dd45008b85ae3fb16a10547cdfc3889b270`](https://github.com/aquietone/lootnscoot/commit/04526dd45008b85ae3fb16a10547cdfc3889b270).
The original [MIT license](LICENSE) and [upstream documentation](README.md)
are retained. The upstream item database download is for emulators, not Live.
OpenVanilla keeps this source in Git so the adaptations survive rebuilding.

## Install and run

From the OpenVanilla checkout, run `./tools/linux/build.sh` (or
`TARGETS=MQ2Lua ./tools/linux/build.sh` for an existing, up-to-date build).
The installer links the addon into `build/linux-x64/bin/release/lua/lootnscoot`.
Restart your clients and MacroQuest to load the new MQ2Lua binary; no LuaRocks
step is needed. The default launcher also repairs missing source links.

In game:

1. Load MQ2Lua and MQ2Nav, with the appropriate mesh for the current zone.
2. Disable **Use Advanced Looting** in the EverQuest settings and ensure the
   group is using traditional corpse looting. LootNScoot does not change the
   preference itself. If the preference is enabled or the Advanced Loot window
   is open, corpse looting is skipped and the script prints an explanation.
3. Start on the character intended to loot: `/lua run lootnscoot standalone`.
   The addon is opt-in; it is not automatically started on all characters.
4. Open the rules and settings window with `/lns show`. Test a single ordinary
   corpse first; review the new item rules before enabling no-drop or destroy
   options. Those options remain disabled by default.
5. Use `/lns exit` to stop the script or `/lua run lootnscoot once` for one pass.

The addon uses the character's available inventory and bank slots, including
Live merchant-perk bag slots. Loot rules remain keyed by item ID; no emulator
item IDs or item data are seeded. Use `/lns importinv` to populate the database
from the current character's inventory and bank, and `/lns report` for the
loot report. Group reports and rules still use MacroQuest Actors; the default
chat report is local (`echo`). Optional DanNet group commands require MQ2DanNet.

Settings and database paths (under the release directory):

- `config/LootNScoot/<server>/<character>.lua`
- `resources/LootNScoot/<server>/Items.db`
- `resources/LootNScoot/<server>/AdvLootRules.db`
- `resources/LootNScoot/<server>/LootHistory.db`

`AdvLootRules.db` is the upstream filename for the rules database; it does not
mean the addon drives EverQuest's native Advanced Loot interface. Back up the
config and resources directories when migrating builds.

## Validation and limitations

The Linux x64 build includes a native SQLite binding registered with the same
LuaJIT instance as MQ2Lua; this avoids the separate Lua DLL dependency of the
upstream LuaRocks installation. The Linux test suite exercises the link,
LuaJIT parsing, the Live-mode guard, and a real SQLite schema/rule/history
round trip using mocked game APIs (host LuaJIT and SQLite development packages
are needed for the native database test).

Actual corpse looting, merchant transactions, UI rendering and group behavior
still require an in-game Live test. The native Advanced Loot UI, including its
personal and shared loot lists, is not supported by this adaptation.

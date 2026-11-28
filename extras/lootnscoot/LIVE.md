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

1. Load MQ2Lua. For traditional corpse looting, also load MQ2Nav with a
   mesh for the current zone. MQ2ItemDisplay can supplement Advanced Loot
   with full details from an item you inspect, but is not required.
2. Leave **Use Advanced Looting** enabled to use the native loot window, or
   disable it to use traditional corpse looting. LootNScoot detects the mode
   automatically and never changes the game's preference.
3. Start on the character intended to loot or roll:
   `/lua run lootnscoot standalone`. The addon is opt-in; it is not
   automatically started on all characters.
4. Open the rules and settings window with `/lns show`, and use `/lns shownew`
   for new items. Review the rules with a single drop first. No-drop and
   destroy options remain disabled by default.
5. Use `/lns exit` to stop the script or `/lua run lootnscoot once` for one pass.

## Advanced Loot behavior

- Personal loot: Keep, Bank, Sell, and enabled Quest/Tribute rules loot the
  item; Ignore and Destroy leave it on the corpse. Ask does nothing. Saved
  Need/Greed flags do not block collection of an already awarded personal row.
- Shared loot: Keep and Quest vote Need; Bank, Sell and enabled Tribute vote
  Greed; Ignore and Destroy vote No. The addon respects existing selections
  and persistent EQ loot filters. It does not assign loot to other players,
  start or change automatic rolls, or change saved need/greed filters.
  The native master looter must make loot available for rolling.
- Personal and global ID-based rules (personal first) and wildcard rules are
  supported. New items with no full item metadata are shown as Ask in the
  new-items UI; save a rule there rather than relying on an invented vendor
  price, lore flag, or class restriction. Inspecting a drop in EQ with
  MQ2ItemDisplay loaded can expose full item data to the ordinary rule engine.
- Existing inventory/bank items or inspected items provide full `item` data.
  Previously learned Live `Items.db` data can supplement native rows with
  value, tribute, lore, and other stored attributes. A partial row never
  creates an incomplete item record in `Items.db`. Use `/lns importinv` after
  acquiring new items to learn their full details.
- If a rule requires unavailable data (for example CanUse, a positive minimum
  vendor value, or duplicate lore checks), the addon leaves the row for manual
  resolution. Quest quantities and reserved inventory space are checked
  against the whole native row; stacks are not split automatically.
- Pause, safe zones, invisibility, combat-looting, DoLoot, bag reservations,
  and no-drop settings still apply. Existing confirmation dialogs are left
  for the player to resolve. Advanced Loot does not navigate to NPC corpses,
  recover player corpses, acquire items just to destroy them, run LNS's separate
  MasterLooting mode, or interpret an EQ roll as a successful loot-history
  entry. Use the native loot window to confirm actual awards.

### Native data available in OpenVanilla

`AdvLoot.PList[n]` and `AdvLoot.SList[n]` expose the following row members.
`PRowCount` and `SRowCount` count UI rows; `PCount` and `SCount` retain
their backing-array counts. List indexes are 1-based.

| Member | Native information |
| --- | --- |
| `ID`, `Name`, `IconID`, `NoDrop` | Item identity and no-drop flag |
| `Stackable`, `MaxStack` | Whether it stacks and the maximum stack size |
| `StackSize`, `TotalQuantity` | First corpse quantity and quantity across all loot details |
| `LootID`, `Index` | Native loot identity and internal array index (not the UI row number) |
| `Corpse`, `CorpseID`, `CorpseName` | First loot detail's spawn, raw ID, and name (spawn may be absent) |
| `DetailCount` | Number of native loot details |
| `State`, `Status`, `FreeGrab`, `AutoRoll`, `ActivelyManaged` | Raw state enum, shared status, free-grab, auto-roll and active management flags |
| `Need`, `Greed`, `No`, `AlwaysNeed`, `AlwaysGreed`, `Never` | Native current and saved roll choices |

For example, with a personal loot row visible:

```text
/echo ${AdvLoot.PList[1].ID} ${AdvLoot.PList[1].Name} ${AdvLoot.PList[1].Stackable} ${AdvLoot.PList[1].TotalQuantity} ${AdvLoot.PList[1].MaxStack}
```

The native row has no vendor price, tribute value, lore, tradeskill, augment,
item link, equipment slots, class/race restrictions, or item stats. These
must come from a real item or previously learned metadata; they are not
exposed as fabricated TLO members.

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

`AdvLootRules.db` stores LootNScoot rules, separate from EverQuest's saved
need/greed filters. Back up the config and resources directories when
migrating builds.

## Validation and limitations

The Linux x64 build includes a native SQLite binding registered with the same
LuaJIT instance as MQ2Lua; this avoids the separate Lua DLL dependency of the
upstream LuaRocks installation. The Linux test suite exercises the link,
LuaJIT parsing, Live-mode selection, native rules/row revalidation, and a real
SQLite schema/rule/history round trip using mocked game APIs (host LuaJIT and SQLite development packages
are needed for the native database test).

After updating, restart your clients and MacroQuest to expose the new native
row members. Actual personal loot, shared rolls, corpse looting, merchant
transactions, and UI rendering still require an in-game Live test.

### Repeatable in-game probe

With MQ2Lua loaded, run:

```text
/lua run lootnscoot/tests/live_probe
```

This records the current mode, list counts, typed native row fields, and
out-of-range row checks in `Logs/advloot_live_<character>_<timestamp>.tsv`.
For a live loot row, with MQ2ItemDisplay loaded, first inspect the first row
in EverQuest by holding right-click on its icon. Then add `details` to verify
LootNScoot can resolve the inspected full item:

```text
/lua run lootnscoot/tests/live_probe details
```

The probe makes no loot selections and does not open item windows. Empty
lists validate the counts but do not establish that populated-row getters or
full-item lookup works. Actual collection and shared voting need separate tests.

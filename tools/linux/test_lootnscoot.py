"""Exercise LootNScoot installation, its Live loot modes and native rules, and SQLite schema."""
import os
import shlex
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SOURCE = REPO / "extras" / "lootnscoot"
LINK = REPO / "tools" / "linux" / "link-lootnscoot.sh"
LUAJIT = shutil.which("luajit")


class LootNScootLinkTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.lua = Path(temp.name) / "build with spaces" / "lua"

    def link(self):
        return subprocess.run([str(LINK), str(self.lua)], text=True, capture_output=True)

    def test_install_and_repeat(self):
        result = self.link()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.lua / "lootnscoot").resolve(), SOURCE)
        self.assertTrue((self.lua / "lootnscoot/modules/db.lua").is_file())
        self.assertEqual(self.link().returncode, 0)

    def test_existing_install_preserved(self):
        existing = self.lua / "lootnscoot"
        existing.mkdir(parents=True)
        (existing / "init.lua").write_text("-- existing install\n")
        self.assertNotEqual(self.link().returncode, 0)
        self.assertEqual((existing / "init.lua").read_text(), "-- existing install\n")
        self.assertFalse(existing.is_symlink())

    def test_dangling_link_preserved(self):
        self.lua.mkdir(parents=True)
        existing = self.lua / "lootnscoot"
        existing.symlink_to("missing")
        self.assertNotEqual(self.link().returncode, 0)
        self.assertEqual(existing.readlink(), Path("missing"))


@unittest.skipUnless(LUAJIT, "LuaJIT not installed")
class LootNScootLuaTests(unittest.TestCase):
    def run_lua(self, source, env=None):
        result = subprocess.run([LUAJIT, "-"], input=source, text=True,
                                capture_output=True, cwd=SOURCE, env=env)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_lua_syntax(self):
        for path in SOURCE.rglob("*.lua"):
            with self.subTest(path=path):
                subprocess.run([LUAJIT, "-b", str(path), os.devnull], check=True)

    def test_live_guard(self):
        self.run_lua("""
local preference, windowOpen = true, false
package.loaded.mq = { TLO = {
    Me = { UseAdvancedLooting = function() return preference end },
    Window = function(name)
        assert(name == 'AdvancedLootWnd')
        return { Open = function() return windowOpen end }
    end,
} }
local guard = require('lib.live_loot')
assert(guard.mode() == 'advanced' and not guard.canLoot())
preference = false
assert(guard.mode() == 'corpse' and guard.canLoot())
windowOpen = true
assert(guard.mode() == 'advanced' and not guard.canLoot())
windowOpen = false
assert(guard.canLoot())
preference = nil
assert(guard.mode() == 'unknown' and not guard.canLoot())
""")

    def test_native_rules(self):
        self.run_lua("""
package.loaded.mq = {}
local adv = require('lib.advanced_loot')
local cfg = { LootNoDrop = false, LootQuest = true, QuestKeep = 5,
    SaveBagSlots = 3, MinSellPrice = -1, StackPlatValue = 0, MinTributeValue = 100 }
local row = { list = 'personal', noDrop = false, quantity = 2, stackable = true, maxStack = 20 }
local function decide(rule, count, slots, details, classes, personal)
    return adv.nativeDecision(row, rule, classes or 'All', personal or false, cfg,
        'war', count or 0, slots or 4, details)
end
assert(decide(nil) == 'Ask')
assert(decide('Keep') == 'Keep')
assert(decide('Bank') == 'Bank')
assert(decide('Ignore') == 'Ignore')
assert(decide('Destroy') == 'Destroy')
assert(decide('Sell') == 'Sell')
assert(decide('CanUse') == 'Ask')
assert(decide('Tribute') == 'Ask')
assert(decide('Keep', 0, 3) == 'Ask')
assert(decide('Keep', 1) == 'Ask') -- lore unknown
assert(decide('Keep', 1, 4, {lore = 1}) == 'Ignore')
assert(decide('Keep', 1, 4, {lore = 0}) == 'Keep')
assert(decide('Keep', 0, 4, nil, 'CLR') == 'Ignore')
assert(decide('Keep', 0, 4, nil, 'CLR', true) == 'Keep')
assert(decide('Quest|1') == 'Ask') -- entire native row would exceed cap
assert(decide('Quest|2') == 'Quest')
assert(decide('Quest|2', 2, 4, {lore = 0}) == 'Ignore')
row.noDrop = true
assert(decide('Keep') == 'Ignore')
cfg.LootNoDrop = true
assert(decide('Keep') == 'Keep')
row.noDrop = false
cfg.MinSellPrice = 1
assert(decide('Sell') == 'Ask')
assert(decide('Sell', 0, 4, {sell_value = 2000, tribute_value = 0}) == 'Sell')
assert(decide('Sell', 0, 4, nil, nil, true) == 'Sell')
cfg.AlwaysAsk = true
assert(decide('Ignore') == 'Ask')
local actions = {Keep = true, Sell = true, Bank = true, Quest = true, Destroy = true}
assert(adv.action(row, 'Keep', actions) == 'loot')
assert(adv.action(row, 'Destroy', actions) == 'leave')
assert(adv.action(row, 'Ask', actions) == nil)
row.list = 'shared'
assert(adv.action(row, 'Keep', actions) == 'nd')
assert(adv.action(row, 'Quest', actions) == 'nd')
assert(adv.action(row, 'Sell', actions) == 'gd')
assert(adv.action(row, 'Ignore', actions) == 'no')
assert(adv.action(row, 'Destroy', actions) == 'no')
assert(adv.action(row, 'Tribute', actions) == nil)
""")

    def test_native_lists_and_stale_rows(self):
        self.run_lua("""
local now, busy, confirm, cursor, enabled, open = 0, false, false, false, true, true
local personal, shared, commands = {}, {}, {}
local function row(id, lootID, status, selected)
    return {ID=id, Name='Same Name', LootID=lootID, CorpseID=88, CorpseName='a corpse',
        IconID=500, TotalQuantity=1, NoDrop=false, Stackable=false, MaxStack=1,
        Status=status, ActivelyManaged=false, Need=selected or false, Greed=false, No=false,
        AlwaysNeed=false, AlwaysGreed=false, Never=false}
end
local function tlo(rows, i)
    return setmetatable({}, {__index=function(_, key)
        return function() return rows[i] and rows[i][key] end
    end})
end
package.loaded.mq = {
    gettime=function() return now end,
    delay=function(ms) now=now+ms end,
    cmdf=function(fmt, ...)
        local cmd=string.format(fmt, ...)
        table.insert(commands, cmd)
        local list, idx, act=cmd:match('^/advloot (%a+) (%d+) (%a+)$')
        if list == 'personal' then table.remove(personal, tonumber(idx))
        else shared[tonumber(idx)].Need=true end
    end,
    TLO={Me={UseAdvancedLooting=function() return enabled end},
        Window=function(name) return {Open=function()
            return (name=='AdvancedLootWnd' and open) or (name=='ConfirmationDialogBox' and confirm)
        end} end,
        Cursor=function() return cursor and 'item' or nil end,
        AdvLoot={LootInProgress=function() return busy end,
            PRowCount=function() return #personal end, SRowCount=function() return #shared end,
            PList=function(i) return tlo(personal,i) end, SList=function(i) return tlo(shared,i) end}}
}
local adv=require('lib.advanced_loot')
local function allow() return true end
local function decide(r) return r.list == 'personal' and 'loot' or 'nd' end
personal={row(11,101,nil,true),row(22,102)} -- awarded rows can retain Need flags
shared={row(33,103,'WAITING'),row(44,104,'ASKING',true),row(55,105,'ASKING')}
assert(adv.process(3,decide,allow))
assert(#commands==3 and commands[1]=='/advloot personal 1 loot' and commands[2]=='/advloot personal 1 loot')
assert(commands[3]=='/advloot shared 3 nd')
assert(not adv.process(10,decide,allow))
personal={row(66,106)}
personal[1].ActivelyManaged=true; assert(not adv.process(1,decide,allow)); personal[1].ActivelyManaged=false
busy=true; assert(not adv.process(1,decide,allow)); busy=false
confirm=true; assert(not adv.process(1,decide,allow)); confirm=false
cursor=true; assert(not adv.process(1,decide,allow)); cursor=false
open=false; assert(not adv.process(1,decide,allow)); open=true
assert(not adv.process(1,decide,function() return false end))
assert(not adv.process(1,function(r) personal[1]=row(77,107); return 'loot' end,allow))
assert(#commands==3) -- don't issue the command for a different row at the same index
assert(adv.process(1,decide,allow))
assert(#commands==4)
""")

    def test_sqlite_schema_and_rule_roundtrip(self):
        if not shutil.which("cc") or not shutil.which("pkg-config"):
            self.skipTest("host C compiler or pkg-config unavailable")
        flags = subprocess.run(["pkg-config", "--cflags", "--libs", "luajit", "sqlite3"],
                               capture_output=True, text=True)
        if flags.returncode:
            self.skipTest("host LuaJIT/SQLite development libraries unavailable")
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            subprocess.run(["cc", "-shared", "-fPIC", '-DLSQLITE_VERSION="0.9.6"',
                            str(REPO / "contrib/lsqlite3/lsqlite3.c"), "-o",
                            str(root / "lsqlite3.so"), *shlex.split(flags.stdout)], check=True)
            (root / "LootNScoot" / "Test_Server").mkdir(parents=True)
            env = dict(os.environ, LNS_TEST_ROOT=temp,
                       LUA_PATH=str(REPO / "src/plugins/lua/lua/?.lua") + ";;",
                       LUA_CPATH=str(root / "?.so") + ";;")
            self.run_lua("""
local root = os.getenv('LNS_TEST_ROOT')
local noop = function() end
package.loaded.mq = {
    TLO = {
        MacroQuest = { Path = function() return function() return root end end },
        Me = { DisplayName = function() return 'Tester' end },
        EverQuest = { Server = function() return 'Test Server' end },
    },
    pickle = noop,
}
package.loaded['modules.actor'] = {}
package.loaded['modules.loot_hist'] = {}
package.loaded['lib.Logger'] = { Info = noop, Debug = noop, Warn = noop,
    Error = function(_, fmt, ...) error(string.format(fmt, ...)) end }
printf = function(fmt, ...) error(string.format(fmt, ...)) end
_Version = 6
local sql = require('lsqlite3')
assert(sql.lversion() == '0.9.6')
local db = require('modules.db')
local lns = { GlobalItemsRules = {}, GlobalItemsClasses = {}, GlobalItemsMissing = {},
    GlobalMissingNames = {}, PersonalItemsRules = {}, PersonalItemsClasses = {},
    PersonalItemsMissing = {}, PersonalMissingNames = {}, ItemLinks = {}, ItemNames = {} }
db.SetLNS(lns)
db.SetupItemsTable()
db.LoadRuleDB()
assert(#db.LoadHistoricalData() == 0)
db.PrepareStatements()
assert(db.UpsertItemRule('Keep', 'Global_Rules', 'Test Item', 101, 'All', 'test-link'))
assert(db.UpsertItemRule('Ignore', 'Tester_Rules', 'Test Item', 101, 'All', 'test-link'))
local found, rule = db.CheckRulesDB(101, db.PreparedStatements.CHECK_DB_GLOBAL)
assert(found and rule == 'Keep')
found, rule = db.CheckRulesDB(101, db.PreparedStatements.CHECK_DB_PERSONAL)
assert(found and rule == 'Ignore')
assert(db.GetAdvancedItemData(101) == nil)
assert(db.GetAdvancedItemData(999) == nil)
local fixture = sql.open(root .. '/LootNScoot/Test_Server/Items.db')
assert(fixture:exec([[INSERT INTO Items (item_id, name, lore, sell_value, stackable, stack_size)
VALUES (101, 'Test Item', 1, 2500, 1, 20)]]) == sql.OK)
fixture:close()
local cached = db.GetAdvancedItemData(101)
assert(cached.name == 'Test Item' and cached.lore == 1 and cached.sell_value == 2500)
assert(cached.stackable == 1 and cached.stack_size == 20)
assert(db.GetAdvancedItemData(999) == nil)
db.InsertHistory('Test Item', 'Test Corpse', 'Keep', '2026-11-27', '01:00:00', 'test-link', 'Tester', 'testzone')
assert(#db.LoadDateHistory('2026-11-27') == 1)
""", env=env)
            for filename in ("Items.db", "AdvLootRules.db", "LootHistory.db"):
                self.assertTrue((root / "LootNScoot" / "Test_Server" / filename).is_file())

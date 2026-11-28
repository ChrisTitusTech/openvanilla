"""Exercise LootNScoot installation, its Live loot guard, and SQLite schema."""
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
local warnings = 0
package.loaded.mq = { TLO = {
    Me = { UseAdvancedLooting = function() return preference end },
    Window = function(name)
        assert(name == 'AdvancedLootWnd')
        return { Open = function() return windowOpen end }
    end,
} }
print = function() warnings = warnings + 1 end
local guard = require('lib.live_loot')
assert(not guard.canLoot())
assert(not guard.canLoot())
assert(warnings == 1)
preference = false
assert(guard.canLoot())
windowOpen = true
assert(not guard.canLoot())
assert(warnings == 2)
windowOpen = false
assert(guard.canLoot())
preference = nil
assert(not guard.canLoot())
assert(warnings == 3)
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
db.InsertHistory('Test Item', 'Test Corpse', 'Keep', '2026-11-27', '01:00:00', 'test-link', 'Tester', 'testzone')
assert(#db.LoadDateHistory('2026-11-27') == 1)
""", env=env)
            for filename in ("Items.db", "AdvLootRules.db", "LootHistory.db"):
                self.assertTrue((root / "LootNScoot" / "Test_Server" / filename).is_file())

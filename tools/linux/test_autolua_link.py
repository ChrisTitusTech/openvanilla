"""Verify that the build uses the tracked AutoLua files, without code copies."""
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("link-autolua.sh").resolve()
SOURCE = SCRIPT.parents[2] / "extras" / "automacros-gui"


class AutoLuaLinkTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.lua = Path(temp.name) / "build with spaces" / "lua"

    def link(self):
        return subprocess.run([str(SCRIPT), str(self.lua)], text=True, capture_output=True)

    def test_create_and_reuse_symlinks(self):
        result = self.link()
        self.assertEqual(result.returncode, 0, result.stderr)
        for name in ("automacros", "autolua_spell_audit.lua"):
            link = self.lua / name
            self.assertTrue(link.is_symlink())
            self.assertEqual(link.resolve(), SOURCE / name)
        self.assertTrue((self.lua / "automacros" / "mnk.lua").samefile(SOURCE / "automacros" / "mnk.lua"))
        self.assertEqual(self.link().returncode, 0)

    def test_preserve_existing_installation(self):
        old = self.lua / "automacros"
        old.mkdir(parents=True)
        (old / "init.lua").write_text("-- existing installation\n")
        result = self.link()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("already exists", result.stderr)
        self.assertFalse(old.is_symlink())
        self.assertEqual((old / "init.lua").read_text(), "-- existing installation\n")
        self.assertFalse((self.lua / "autolua_spell_audit.lua").exists())

    def test_conflicting_audit_does_not_leave_partial_install(self):
        self.lua.mkdir(parents=True)
        audit = self.lua / "autolua_spell_audit.lua"
        audit.symlink_to(self.lua / "missing_old_audit.lua")
        result = self.link()
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(audit.is_symlink())
        self.assertFalse((self.lua / "automacros").exists())

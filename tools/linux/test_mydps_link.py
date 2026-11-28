import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("link-mydps.sh").resolve()
SOURCE = SCRIPT.parents[2] / "extras" / "mydps"
HELPERS = SCRIPT.parents[2] / "src" / "plugins" / "lua" / "lua" / "mq"


class MyDPSLinkTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.lua = Path(temp.name) / "build with spaces" / "lua"

    def link(self):
        return subprocess.run([str(SCRIPT), str(self.lua)], text=True, capture_output=True)

    def test_create_and_reuse_link(self):
        result = self.link()
        self.assertEqual(result.returncode, 0, result.stderr)
        link = self.lua / "mydps"
        self.assertTrue(link.is_symlink())
        self.assertEqual(link.resolve(), SOURCE)
        self.assertTrue((link / "lib" / "common.lua").samefile(SOURCE / "lib" / "common.lua"))
        self.assertTrue((self.lua / "mq" / "Utils.lua").samefile(HELPERS / "Utils.lua"))
        self.assertEqual(self.link().returncode, 0)

    def test_existing_install_preserved(self):
        existing = self.lua / "mydps"
        existing.mkdir(parents=True)
        (existing / "init.lua").write_text("-- existing install\n")
        result = self.link()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("already exists", result.stderr)
        self.assertFalse(existing.is_symlink())
        self.assertEqual((existing / "init.lua").read_text(), "-- existing install\n")

    def test_dangling_link_preserved(self):
        self.lua.mkdir(parents=True)
        existing = self.lua / "mydps"
        existing.symlink_to("old-location")
        result = self.link()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(existing.readlink(), Path("old-location"))

    def test_conflicting_helpers_do_not_create_partial_link(self):
        existing = self.lua / "mq"
        existing.mkdir(parents=True)
        (existing / "Utils.lua").write_text("-- user utilities\n")
        result = self.link()
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse((self.lua / "mydps").exists())
        self.assertEqual((existing / "Utils.lua").read_text(), "-- user utilities\n")

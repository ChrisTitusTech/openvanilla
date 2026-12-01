"""Regression checks for applying overlapping submodule patch series."""
import importlib.util
from pathlib import Path
import tempfile
import subprocess
from unittest import mock
import unittest

spec = importlib.util.spec_from_file_location("apply_patches", Path(__file__).with_name("apply-patches.py"))
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class PatchSeriesTests(unittest.TestCase):
    def fixture(self, root):
        source = root / "source with spaces"
        source.mkdir()
        (source / "value.txt").write_text("value=old\n")
        (source / "personal.txt").write_text("preserve me\n")
        patches = []
        for i, (old, new) in enumerate([("old", "middle"), ("middle", "new")]):
            patch = root / f"{i} patch.patch"
            patch.write_text(f"--- a/value.txt\n+++ b/value.txt\n@@ -1 +1 @@\n-value={old}\n+value={new}\n")
            patches.append(patch)
        return source, patches

    def test_fresh_then_idempotent(self):
        with tempfile.TemporaryDirectory() as directory:
            source, patches = self.fixture(Path(directory))
            module.apply_series(source, patches)
            stamp = (source / "value.txt").stat().st_mtime_ns
            module.apply_series(source, patches)
            self.assertEqual((source / "value.txt").read_text(), "value=new\n")
            self.assertEqual((source / "value.txt").stat().st_mtime_ns, stamp)
            self.assertEqual((source / "personal.txt").read_text(), "preserve me\n")

    def test_upgrade_existing_prefix(self):
        with tempfile.TemporaryDirectory() as directory:
            source, patches = self.fixture(Path(directory))
            module.apply_series(source, patches[:1])
            module.apply_series(source, patches)
            self.assertEqual((source / "value.txt").read_text(), "value=new\n")

    def test_check_does_not_write(self):
        with tempfile.TemporaryDirectory() as directory:
            source, patches = self.fixture(Path(directory))
            module.apply_series(source, patches, check=True)
            self.assertEqual((source / "value.txt").read_text(), "value=old\n")

    def test_failed_preflight_does_not_partially_apply(self):
        with tempfile.TemporaryDirectory() as directory:
            source, patches = self.fixture(Path(directory))
            patches[1].write_text(patches[1].read_text().replace("value=middle", "value=conflict"))
            with self.assertRaises(RuntimeError):
                module.apply_series(source, patches)
            self.assertEqual((source / "value.txt").read_text(), "value=old\n")

    def test_conflicting_user_edit_is_preserved(self):
        with tempfile.TemporaryDirectory() as directory:
            source, patches = self.fixture(Path(directory))
            (source / "value.txt").write_text("value=personal\n")
            with self.assertRaises(RuntimeError):
                module.apply_series(source, patches)
            self.assertEqual((source / "value.txt").read_text(), "value=personal\n")

    def test_scratch_inside_an_existing_git_repository(self):
        with tempfile.TemporaryDirectory() as directory:
            source, patches = self.fixture(Path(directory))
            subprocess.run(["git", "-C", str(source), "init", "--quiet"], check=True)
            with mock.patch.object(tempfile, "tempdir", str(source)):
                module.apply_series(source, patches)
            self.assertEqual((source / "value.txt").read_text(), "value=new\n")

"""A stale but already-patched submodule must not pass the build preflight."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


BUILD_SCRIPT = Path(__file__).with_name("build.sh")


class EqlibRevisionTests(unittest.TestCase):
    def run_preflight(self, stale):
        with tempfile.TemporaryDirectory(prefix="mq revision ") as temporary:
            root = Path(temporary)
            repo = root / "repo with spaces"
            eqlib = repo / "src/eqlib"
            eqlib.mkdir(parents=True)
            script = repo / "tools/linux/build.sh"
            script.parent.mkdir(parents=True)
            shutil.copyfile(BUILD_SCRIPT, script)

            def git(directory, *args):
                return subprocess.check_output(
                    ["git", "-C", str(directory), *args], text=True).strip()

            git(repo, "init", "--quiet")
            git(eqlib, "init", "--quiet")
            for content in ("old\n", "new\n"):
                (eqlib / "source.txt").write_text(content)
                git(eqlib, "add", "source.txt")
                git(eqlib, "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                    "commit", "--quiet", "-m", content.strip())
            expected = git(eqlib, "rev-parse", "HEAD")
            git(repo, "update-index", "--add", "--cacheinfo", f"160000,{expected},src/eqlib")
            if stale:
                git(eqlib, "checkout", "--quiet", "--detach", "HEAD~1")
            # A local source edit must survive either failure path.
            sentinel = eqlib / "source.txt"
            sentinel.write_text("personal edit\n")
            tools = root / "limited path"
            tools.mkdir()
            for name in ("git", "dirname"):
                (tools / name).symlink_to(shutil.which(name))
            result = subprocess.run(
                [shutil.which("bash"), str(script)], capture_output=True, text=True,
                env={**os.environ, "PATH": str(tools)})
            self.assertEqual(sentinel.read_text(), "personal edit\n")
            self.assertEqual(result.returncode, 1)
            self.assertEqual(result.stdout, "")
            return result.stderr, expected

    def test_stale_pin_fails_before_patching_or_configuring(self):
        error, expected = self.run_preflight(stale=True)
        self.assertIn(f"but this checkout pins {expected}", error)
        self.assertIn("Preserve local edits", error)
        self.assertNotIn("missing required tool", error)

    def test_matching_pin_continues_to_tool_checks(self):
        error, _ = self.run_preflight(stale=False)
        self.assertEqual(error, "missing required tool: python3\n")

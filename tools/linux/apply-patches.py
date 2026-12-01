#!/usr/bin/env python3
"""Apply a patch series without losing recognition of overlapping applied patches."""

import argparse
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


def apply(directory, patch, reverse=False):
    return subprocess.run(
        ["git", "-C", str(directory), "apply", *(["--reverse"] if reverse else []), str(patch)],
        capture_output=True, text=True,
    )


def apply_series(directory, patches, check=False):
    directory = Path(directory).resolve()
    patches = [Path(p).resolve() for p in patches]
    files = set()
    for patch in patches:
        for name in re.findall(r"^(?:---|\+\+\+) [ab]/([^\n\t]+)", patch.read_text(), re.MULTILINE):
            path = Path(name)
            if path.is_absolute() or ".." in path.parts:
                raise ValueError(f"Unsafe path in {patch.name}: {name}")
            files.add(path)

    # Reverse later patches in a disposable copy before inspecting earlier ones.
    # Checking each patch separately fails when a follow-up changes the same lines.
    with tempfile.TemporaryDirectory(prefix="mq-patches-") as temporary:
        scratch = Path(temporary)
        for name in ("reverse", "forward"):
            target = scratch / name
            target.mkdir()
            subprocess.run(["git", "-C", str(target), "init", "--quiet"],
                           check=True, capture_output=True, text=True)
            for path in files:
                source = directory / path
                if source.exists():
                    (target / path).parent.mkdir(parents=True, exist_ok=True)
                    shutil.copyfile(source, target / path)
        applied = set()
        for patch in reversed(patches):
            if apply(scratch / "reverse", patch, reverse=True).returncode == 0:
                applied.add(patch)
        pending = [p for p in patches if p not in applied]
        # Validate every pending change before touching the real source files.
        for patch in pending:
            result = apply(scratch / "forward", patch)
            if result.returncode:
                raise RuntimeError(f"{patch.name} does not apply cleanly:\n{result.stderr}")
        if not check:
            for patch in pending:
                print(f"applying {patch.name} to {directory.name}", flush=True)
                result = apply(directory, patch)
                if result.returncode:
                    raise RuntimeError(result.stderr)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Validate without modifying source files")
    parser.add_argument("directory", type=Path)
    parser.add_argument("patches", nargs="+", type=Path)
    args = parser.parse_args()
    try:
        apply_series(args.directory, args.patches, args.check)
    except (OSError, RuntimeError, ValueError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Regenerate the reference inventory from the installed EQ client, not a web dump."""
import argparse
import json
import re
from pathlib import Path

CLASS_COLUMNS = {"WAR": 36, "CLR": 37, "MNK": 42, "BRD": 43}
ROOT = Path(__file__).resolve().parent
LUA_ROOT = ROOT / "automacros"
AA_HEADER = (
    "-- Client dbstr_us.txt type 1 (AA names). Global candidate list;\n"
    "-- Me.AltAbility[name].ID filters actual owned abilities for each character.\n"
    "return {\n"
)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("spells", type=Path, help="client spells_us.txt")
    parser.add_argument("dbstr", type=Path, help="client dbstr_us.txt")
    parser.add_argument("--max-level", type=int, default=130)
    parser.add_argument("--check", action="store_true", help="compare tracked snapshot without rewriting")
    args = parser.parse_args()
    rows = {cls: [] for cls in CLASS_COLUMNS}
    for line in args.spells.open(errors="replace"):
        fields = line.rstrip().split("^")
        for cls, column in CLASS_COLUMNS.items():
            if len(fields) > column and fields[column].isdigit():
                level = int(fields[column])
                if 1 <= level <= args.max_level:
                    rows[cls].append((level, int(fields[0]), fields[1]))
    names = set()
    for line in args.dbstr.open(errors="replace"):
        fields = line.rstrip().split("^")
        if len(fields) >= 4 and fields[1] == "1" and fields[2] and not any(c in fields[2] for c in "[]{}"):
            names.add(fields[2])
    inventory = "class\tlevel\tspell_id\tname\n" + "".join(
        f"{cls}\t{level}\t{spell_id}\t{name}\n"
        for cls, records in rows.items()
        for level, spell_id, name in sorted(records)
    )
    aa = AA_HEADER + "".join(f"    {json.dumps(name, ensure_ascii=False)},\n" for name in sorted(names)) + "}\n"
    for path, content in ((ROOT / "spell_inventory.tsv", inventory), (LUA_ROOT / "aa_name_candidates.lua", aa)):
        if args.check:
            if path.read_text() != content:
                raise SystemExit(f"Outdated inventory: {path}")
        else:
            path.write_text(content)
    # Check the curated role families against real names and required levels.
    known = {
        cls: {(re.sub(r" Rk\. I+$", "", name).casefold(), level)
              for level, _, name in records}
        for cls, records in rows.items()
    }
    current = None
    count = 0
    for line in (LUA_ROOT / "ability_catalog_data.lua").read_text().splitlines():
        match = re.fullmatch(r"    (war|clr|mnk|brd)=\{", line)
        if match:
            current = match.group(1).upper()
        for name, level in re.findall(r'\{("(?:[^"\\]|\\.)*"),(\d+)\}', line):
            entry = (json.loads(name).casefold(), int(level))
            if entry not in known[current]:
                raise SystemExit(f"Unknown/mismatched curated rank: {current} {entry}")
            count += 1
    print(", ".join(f"{cls} {len(records)} spell rows" for cls, records in rows.items()))
    print(f"{count} curated family entries and {len(names)} AA name candidates verified")


if __name__ == "__main__":
    main()

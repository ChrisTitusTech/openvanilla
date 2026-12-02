# EverQuest client patch HowTo

This guide is for updating MacroQuest/eqlib after an EverQuest Live client
patch. It covers native compatibility, not just running LaunchPad or replacing
a version string.

Read [the migration index](README.md), [SPEC.md](../../SPEC.md), and
[the Linux build README](../../tools/linux/README.md). Inspect repository
instructions and existing changes before editing. Use the current user's
scope and authorization; this document does not grant permission to push,
publish, replace a live installation or operate their game.

## 1. Establish the state before changing anything

From the repository root:

```bash
git status --short
git branch --show-current
git submodule status src/eqlib
git -C src/eqlib status --short
pgrep -x eqgame.exe
pgrep -af '^[A-Za-z]:\\.*\.exe /spawnedprocess'
```

`pgrep` returning 1 means no matching process. Inspect actual process paths:
old Proton wrapper processes can remain after a game exits. Do not kill
everything whose command contains Wine, Proton or EverQuest.

The loader usually runs as a renamed copy of `MacroQuest.exe` with
`/spawnedprocess`. Stopping `MacroQuest.exe` by name may leave the actual
loader running.

Record:

- The checked-out parent and eqlib commits, branch, existing modifications,
  active build directory and loader path.
- The game's build date/time and the precise target modules.
- Whether the user is playing, whether a build/promotion is authorized,
  and who will perform live tests.

While the user plays, default to read-only investigation and a separate,
low-priority build. Do not write the installed runtime, stop the loader,
reload plugins, issue game commands, or suspend game threads without the
user's authorization. Stopping a build halfway can leave the installation
partially rebuilt; report that state instead of calling it deployed.

When the user reserves live testing for themselves, hand over the verified
build and stop. Do not launch a smoke test anyway.

## 2. Back up the complete old client before LaunchPad

Keep `eqgame.exe`, `eqmain.dll` and `EQGraphics.dll` together. Saving only the
EXE loses the old login and graphics components needed for comparison.
Keep an independent known-good MacroQuest runtime and preserve its settings
before an authorized replacement.

This example copies the three client modules outside Git without changing
the installation. Adjust the game path first:

```bash
(
  set -euo pipefail
  eq_dir="$HOME/.steam/steam/steamapps/common/Everquest F2P"
  eq_snapshot="$HOME/.local/share/openvanilla/client-backups/$(date -u +%Y%m%dT%H%M%SZ)"
  mkdir -p -- "$(dirname -- "$eq_snapshot")"
  mkdir -m 700 -- "$eq_snapshot"
  for module in eqgame.exe eqmain.dll EQGraphics.dll; do
    cp -p -- "$eq_dir/$module" "$eq_snapshot/$module"
  done
  (
    cd "$eq_snapshot"
    sha256sum -- eqgame.exe eqmain.dll EQGraphics.dll > SHA256SUMS
  )
)
```

After backups and an authorized client exit, run `tools/linux/mq-patch` to
start the official patcher. Let patching finish and close LaunchPad before
MacroQuest validation. Confirm which modules actually changed by comparing
the new hashes with the saved manifest; a launched patcher is not proof that
an update completed. Keep the old and new manifests separate. Do not assume
the EXE and both DLLs changed together, or that LaunchPad started the game.

Also record file sizes, PE machine/image base and build identification strings.
The PE timestamp alone is not enough. Hash again after patching and immediately
before acceptance testing. Associate every result with those fingerprints.

Do not commit EXEs/DLLs, crash dumps, caches containing full PE images, or
copied login databases. Keep private artifacts outside Git or in ignored
locations with appropriate permissions.

If an old DLL is missing, do not invent a module-wide shift or treat that
as an automatic blocker. Analyze the current DLL using exports, unwind
ranges, callers, constructors, RIP-relative references and observable native
behavior. Treat any remaining comparison gap explicitly.

## 3. Check upstream and select a real baseline

Fetch the appropriate upstream branches, then inspect their declared client
build. Do not reset the modified eqlib checkout.

```bash
git fetch upstream master
git -C src/eqlib fetch origin live
git -C src/eqlib log -n 5 --oneline origin/live
git -C src/eqlib diff HEAD..origin/live -- include/eqlib/offsets/eqgame.h
```

Use their existing fix if it actually targets the same executable. A newer
commit date does not establish client compatibility. Live, Test and emulator
layouts can differ even when their dates are close.

Use a separate checkout/worktree when preparing a clean upstream diff. Do
not switch branches, reset submodules, or discard the user's existing edits
just to make the working directory clean.

## 4. Build an address inventory, then prove identities

Inventory more than `offsets/eqgame.h`:

- `offsets/eqmain.h` and `offsets/eqgraphics.h`.
- Absolute addresses embedded in C++ implementation files.
- Runtime patch lists, constructor/allocation annotations and vtables.
- Global pointers, pointer wrappers and in-place static objects.
- Inline member accesses and data tables that depend on layouts.

The November 24 port had 654 EXE declarations plus 26 runtime patch sites
embedded in `src/eqlib/src/EQLibImpl.cpp`. Updating the header alone left
initialization blocked.

A useful comparison sequence is:

1. Decode complete native functions, grouping chained x64 unwind entries.
2. Find unique whole-function matches with relocated addresses masked.
3. Corroborate direct callees, RIP-relative references and table entries.
4. Align changed functions using control flow, data flow and stable callers.
5. Verify the proposed method's behavior and ABI independently.

Record candidates separately from accepted mappings. Section permissions,
matching instruction shapes, short signatures and a high similarity score
are supporting evidence, not semantic proof.

### Address and disassembly traps

- A declared old symbol can already be mislabeled. Following its function
  perfectly into the new image can preserve the wrong binding.
- Equal shapes can hide changed field displacements, constants and arguments.
- Link-time folding can give unrelated getters the same short implementation.
- A leaf function may have no unwind entry. Conversely, a candidate can land
  inside a function or even inside an instruction.
- Chained unwind entries describe fragments; do not compare only the first.
- Linear decoding can stop at inline data or interpret a jump table as code.
  Bound the actual function and separate tables from instructions. If using
  Capstone skip-data mode, skip its synthetic data records before inspecting
  operands.
- Preferred PE addresses are not runtime addresses. Read the loaded module
  base and add its RVA; login/graphics DLLs may be rebased.
- An address being in `.data` does not prove it is the right global or the
  right level of indirection.

The historical STML binding pointed at a rectangle getter. The correct
horizontal-scroll routine consumed an integer width and updated horizontal
scroll position/range fields; comparing it with the adjacent vertical routine
provided semantic evidence. See [feedback evidence](2026-11-24/feedback-evidence.json).
Do not reuse its address for a different client.

## 5. Reconstruct layouts and call signatures

For each affected class, check:

- Allocation and sized-delete operands, complete size and alignment.
- Base subobjects, virtual bases, vbtable adjustments and vtordisp storage.
- Every used member, array element stride, count and capacity.
- Packing scopes, bitfields, tail padding and embedded component sizes.
- Constructor, destructor, copy, reset, serialization and getter/setter behavior.
- Virtual slot order and any non-virtual function binding used by the fork.

A larger allocation does not mean every later field simply shifts. Randomized
members can move independently. Coalesced clears can cover two fields;
raw copies prove byte ranges rather than field identities.

Distinguish a modeled prefix, the end of declared data, aligned C++ size and
native allocation size. A header can intentionally describe only a prefix of
a larger foreign object. Label that limit rather than claiming a full native
layout or adding guessed padding to make an assertion pass.

Keep unidentified bytes opaque. Do not assign a legacy name because a byte
happens to equal a plausible class/flag value in one process. Inspectors must
label inferred/raw storage honestly rather than decoding it as a proven enum.

Check all native arguments, including implicit `this`, hidden return buffers,
stack arguments and their widths. On x64 MSVC, an aggregate-return member
function can still have `this` in RCX and a hidden return buffer in RDX.
Do not globally assume that the return buffer moves `this` to RDX.

### Specific misses that must become explicit checks

<!-- markdownlint-disable MD013 -->

| Area | What went wrong | Required evidence/check |
| --- | --- | --- |
| Character selection | Packed `0x165` entries remained after native code switched to naturally aligned `0x170` records. First-entry names still looked valid. | Native array stride, all member offsets, packing scope, alignment, and multiple entries at runtime. |
| Options bindings | A decades-old `Binds[0xA1]` stub survived. | Constructor/destructor entry count and stride, actual array offset and sized-delete extent. Historical result: 532 entries of 16 bytes at `+0x7A0`, class size `0x2978`. |
| Expansion level | The new enum/name existed, but `MQ_EXPANSION_LEVEL` still selected the previous expansion. | Inspect `BuildType.h`, expansion names/bounds and conditional feature gates. |
| Login fields | Server ID and display-device index were confused; two byte flags were modeled as a DWORD. | Trace native writes and getters; verify widths and member roles, not just constructor size. |
| JoinServer ABI | An omitted fifth Boolean was first replaced with constant false. | Native caller behavior: some paths compare the requested ID with the cached joined ID. Historical UI callers used null userdata and a 30-second timeout. |
| Window bases | The game's window base retained its size while login's base shrank by eight bytes. | Verify each module's own base and derived layouts; do not reuse one module's offsets. |
| Player physics | Packed heading/acceleration fields moved within words. | Native masks/shifts, float comparisons and a probe compiled against the real header. |
| Global storage | Several login globals moved while graphics globals did not. | Direct references and initialization/assignment sites for each symbol. |
| Size trailers | Old comments, stub extents and unrounded data ends were mistaken for class sizes. | Compare actual `sizeof`, native allocation, alignment and the final annotated trailer. Virtual-base storage needs separate explanation. |

<!-- markdownlint-enable MD013 -->

Other November 24 changes included ItemBase/ItemDefinition, Collection Depot
character storage, Bank and Find Item controls, Zone Guide bounds and
keypress arrays. Use the dated evidence to understand the method, not as a
list of classes that can never change elsewhere.

For vtables, bound the intended table. A run of code pointers can continue
into the next table. The historical MapViewMap run contained 224 pointers,
but only its 112-slot modeled prefix belonged in that comparison.
RTTI scans may cover library classes while game classes have no RTTI.
Zero conflicts do not establish every virtual method's full ABI.

## 6. Carry reproducible source patches

In this fork, eqlib remains a pinned submodule. Carry changes in ordered
`tools/linux/patches/eqlib/*.patch` files. Keep Linux compiler fixes distinct
from native client fixes. Preserve unrelated submodule changes and do not
stage a dirty gitlink as a substitute for recording the source changes.

Before a build:

```bash
python3 tools/linux/apply-patches.py --check \
  src/eqlib tools/linux/patches/eqlib/*.patch
```

`build.sh` also requires eqlib's checked-out commit to match the parent's
recorded gitlink. A fully patched checkout at the old pin can pass patch
idempotency checks while still missing new upstream fields and feature flags.
Passing the patch check alone does not prove that the submodule is current.

Use the series applicator through `build.sh`. A later patch can change lines
introduced by an earlier patch, making individual reverse checks fail even
though the full series is already applied.

The applicator reverses recognizable later patches in a disposable copy,
preflights pending changes in another copy, then applies only pending changes
to the real checkout. Its scratch directories have their own Git roots:
otherwise `git apply` can silently skip paths when a scratch directory is
inside another repository.

Do not:

- Rewrite an old patch and assume all installations with the previous version
  already applied will upgrade cleanly.
- Assume `git apply --reverse --check P2 P1` simulates sequential overlapping
  states correctly.
- Treat a helper returning zero as proof that the expected files changed.
- Rely on an untracked `/tmp` script/cache for reproducibility.

Validate a pristine checkout, an existing applied prefix, full reapplication,
conflicting user edits and unrelated-file preservation. For example, in a
disposable checkout outside the live installation:

```bash
python3 /absolute/path/to/openvanilla/tools/linux/apply-patches.py \
  /absolute/path/to/disposable-eqlib \
  /absolute/path/to/openvanilla/tools/linux/patches/eqlib/*.patch
```

Compare all task-owned resulting files against the intended source, then
repeat the application and confirm no content changes. Do not reset the
real submodule to perform this test.

### When upstream incorporates our port

Merge the parent upstream commits so Git records them as ancestors. Updating
equivalent source lines alone leaves the fork behind in commit history.
Check the new eqlib pin as well as the parent source changes.

Rebase the patch series onto that pin in a disposable checkout. Remove patches
whose source changes are now upstream, retain verified fork corrections, and
adopt upstream changes that were missing locally. Compare ownership semantics
and feature flags as well as sizes and offsets: radio-group shared/weak
pointers and `HAS_COLLECTION_DEPOT` were gaps in the November 24 port.

Before switching the real submodule, save its binary diff and the old patch
series outside Git. Replay the old series from its old pin in a disposable
checkout and compare every patch-owned file. Reverse only reproduced changes;
preserve unrelated edits and stop on conflicts. Never force a submodule update
over an unexplained dirty checkout. Generated CMake differences are checked
separately from source patches.

The old patch series remains in Git history. After removing it from the active
series, do not apply it to the new pin. Prove a fresh replay and idempotency of
the reduced series, then regenerate CMake and repeat the ABI and build gates.
The [December 1 reconciliation](2026-11-24/upstream-sync.md) records this transition.

## 7. Compile against the actual MSVC ABI

Keep the client version guard enabled. Update the expected build only as
part of a verified source migration; bypassing it does not make offsets safe.

Compile layout checks using the Windows x64 flags from the configured Linux
build, not host GCC/Linux structure layout. Keep the forced header include,
but remove precompiled-header inputs and select a separate object output.

This reproduces a compile-only check from `compile_commands.json`. Choose the
verification file for the target migration:

```bash
python3 - build/linux-x64 \
  docs/client-migrations/2026-11-24/verify-layout.cpp <<'PY'
import json
from pathlib import Path
import shlex
import subprocess
import sys

build = Path(sys.argv[1]).resolve()
source = Path(sys.argv[2]).resolve()
entries = json.loads((build / "compile_commands.json").read_text())
entry = next(e for e in entries
             if e["file"].endswith("/src/eqlib/src/game/Items.cpp"))
args = entry.get("arguments") or shlex.split(entry["command"])
args = [a for a in args
        if a != entry["file"] and not a.startswith(("/Yu", "/Fp", "/Fo", "/Fd"))]
output = build / "client-layout-checks"
output.mkdir(exist_ok=True)
options = ["/Fo" + str(output / "verify-layout.obj"),
           "/clang:-Wno-invalid-offsetof", "/clang:-ferror-limit=0"]
position = args.index("--") if "--" in args else len(args)
args[position:position] = options
args.append(str(source))
log = output / "compile.log"
with log.open("w") as stream:
    result = subprocess.run(args, cwd=entry["directory"],
                            stdout=stream, stderr=subprocess.STDOUT)
print("Layout compile exit:", result.returncode, "log:", log)
raise SystemExit(result.returncode)
PY
```

Do not update assertions merely until they pass. Each new expected value needs
native evidence first. Assertions establish that the header matches those
values, not that the values match the executable. The old packed character
record could pass its old assertion and still be wrong.

When checking a clean upstream checkout with clang, isolate any existing
compiler-compatibility overlays needed for the check. Do not accidentally
compile the live fork's headers instead of the proposed upstream headers.
Keep such Linux-only overlays out of a native upstream PR.

## 8. Run the complete relevant build and checks

For an authorized normal-installation build, after confirming clients exited:

```bash
pgrep -x eqgame.exe
TARGETS=all CMAKE_BUILD_PARALLEL_LEVEL=4 tools/linux/build-plugins.sh
python3 -m unittest discover -s tools/linux
python3 tools/linux/check_filename_case.py --require-xwin
```

The first command is an inspection, not an automatic gate in this example:
do not run the following build against an active installation just because
the command block was copied.

`TARGETS=all` includes the loader, core, bundled/external plugins and helper
targets such as Nav's mesh generator. A plugin-only success can miss resource
compiler, SDK include-case, SDL/OpenGL or helper-target failures.
Generated CMake files come from the Visual Studio projects; do not hand-edit
them to hide a problem.

When an isolated candidate is authorized or needed, use a different build
directory. This is an example location, not a second maintained installation:

```bash
BUILD_DIR="$PWD/build/client-candidate" TARGETS=all \
  CMAKE_BUILD_PARALLEL_LEVEL=2 nice -n 15 tools/linux/build-plugins.sh
```

Do not let background builds target the normal installation while the user
plays. An output DLL being separate from the EXE does not make replacing it
during play safe. Preserve user configuration and identify the exact binaries
loaded during any later test.

Respect existing line endings. For changes to existing CRLF files, a
CRLF-aware whitespace check avoids treating the preserved carriage returns
as new trailing spaces:

```bash
git -c core.whitespace=cr-at-eol diff --check
```

Do not normalize entire files to resolve a three-line diff.

## 9. Validate runtime behavior in stages

Only run these stages within the user's authorized runtime scope. Otherwise
record them as untested and hand over the build.

1. **Injection and initialization:** verify the loaded core path, version guard,
   patch preconditions, module hooks and `MacroQuest Loaded`. Injection alone
   is not success.
2. **Login and character selection:** verify DLL globals, pointer indirection,
   UI reads, server joining, and multiple character records. A successful fresh
   login does not exercise cached-server/reconnect branches.
3. **World data:** check level/class, plausible HP bounds, zone/spawn data,
   actual occupied inventory slots, bag capacity/contents, active buffs,
   spell lookups and the changed windows.
4. **Feature coverage:** separately record what was tested for plugins,
   multiboxing, navigation, casting, combat or transfers. Loaded is not tested.
   Do not initiate gameplay actions the user did not authorize.
5. **Exit and restoration:** cleanly end only agent-owned test clients,
   restore the intended production loader, and preserve user settings.

The historical [verify-runtime.lua](2026-11-24/verify-runtime.lua) reads data
and writes a result file in the active Lua directory. It does not move, cast,
transfer items, camp or send chat. Only load/run it when authorized.
Use runtime slot bounds rather than assuming a fixed buff count.

A successful `pcall` means the parser did not throw; `NULL ok=true` is not a
successful data read. Explain nulls individually. An empty primary slot or
buff slot does not prove a layout failure, but other real items/buffs must
resolve. A bank child missing from a custom XML skin is different from a
wrong pointer: compare that skin with the patched default asset.

Inspect the complete relevant log run, with credentials/account secrets
redacted. Distinguish real exceptions from optional-component failures.
For example, a disabled-Crashpad error was a preference guard bug, not an
offset failure; hiding the log would not fix it.

Rebuild diagnostic probes when their headers or offsets change. A stale
hardcoded probe can report a false class/field mismatch. Some objects, such
as the main game object, are normally absent during the login frontend;
a probe's missing-object sentinel is not automatically a native error.

Resolve process IDs, module paths and window IDs again for each run. IDs can
be reused. A successful window-activation command does not prove keyboard
focus, especially across monitors or Wine windows with unusual focus hints.
Verify the actual target and focus before typing; otherwise input can reach
another application. Use local MQ output or result files, not player chat,
for diagnostics.

If native Windows probes are needed, use the supported same-prefix Windows
API path and exact module bases. `SPEC.md` excludes Linux `ptrace` or
`/proc/<pid>/mem` injection/access. Thread suspension is not a routine
read-only probe during active play; use it only when specifically authorized.

## 10. Promote, report and clean up

Before authorized promotion, verify that clients exited, fingerprints still
match, all required checks passed, and the exact candidate files are known.
An earlier passing run does not validate newly linked binaries or new source
changes automatically.

Record code revision, module/binary fingerprints, exact checks, runtime paths
and limits. Say explicitly whether the latest changes were tested in game.
Do not call the migration complete just because the version guard, injection,
one character name, one layout assertion, or one UI screenshot passed.

Commit coherent task-owned changes. Stage named files; do not include
unrelated plugin changes, executable backups, private configuration or logs.
Push only within the user's publication authorization.

If the user asks to remove the separate test build, first check no process or
launcher uses it. Preserve the agreed investigation evidence, then remove
only the verified candidate directory. Do not follow its symlinks into user
Lua/resources, delete the normal installation, or remove the pre-patch backup.
Leave one clearly identified maintained runtime and document any artifacts
that were intentionally retained.

## Upstream handoff

Most native client changes belong in `RedGuides/eqlib`, while OpenVanilla
tracks an eqlib submodule revision and may need a small caller change.

Prepare clean branches from the actual upstream bases. Share only native
source changes upstream: no Linux toolchains, launch scripts, patch-applier
infrastructure, analysis caches, huge evidence bundles or private settings.
Keep the fork's replay patches in this repository.

For a complete upstream handoff, obtain authorization for both repositories
when a companion PR is needed. Link the PRs, publish the eqlib commit first,
and make the OpenVanilla gitlink point at a remotely reachable commit.
Check the upstream workflow: a forced checkout of `live` can ignore a pinned
unmerged submodule revision, so the companion may need to merge first.

Keep the description short: client build, what changed, what passed, and what
remains untested. If Windows was not tested, say so. This migration's requested
closing sentence was: "Testing was done in a Linux environment."

Default to ready-for-review only when the user's requested milestone and
required gates permit it; create a draft when explicitly requested. Do not
reopen a closed upstream PR or post external follow-up messages without
authorization. Verify actual remote state and head SHA rather than assuming
a branch push updated a closed PR.

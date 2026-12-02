# December 1 upstream reconciliation

Merged RedGuides/OpenVanilla `b942caa0` and `e224b38c`, including the eqlib
pin `e182ce65875a4266ae9b25cec40eda2fd4ca7d08`. These target the same November
24 Live client as our port. This supersedes the original report's statement
that the available upstream sources still target November 12.

## Gaps covered

- Workflow fetches accept force-updated eqlib branch references.
- Collection Depot has upstream's expansion feature flag, typed window and
  global pointer, container inspector counts, and bank-open restrictions.
  Its items use a hash map, so `GetItemContainerByType` deliberately returns
  null rather than treating that memory as an `ItemContainer`.
- Radio groups use upstream's shared ownership in the screen window and
  weak ownership in buttons. `CRadioGroup` has no virtual destructor. The
  inspector holds one locked shared pointer throughout its display.
- Currency enumeration includes IDs 65 and 66 in the lookup range. Spell
  target type 55 and upstream's refreshed allocation/member comments are included.
- The old 19-patch series is reduced to three patches against the new pin:
  compiler compatibility, hash-list iteration, and the remaining native fixes.
  Already-upstream offsets and layouts are no longer duplicated locally.
- Build preflight rejects a stale eqlib commit before applying patches or
  configuring. An old checkout with our previous patches applied could pass
  patch-idempotency checks while missing upstream's new code.

## Fork corrections retained

- The four-argument `JoinServer` binding, AutoLogin caller, and corrected
  `LoginClient` fields.
- Complete `COptionsWnd` binding layout, 532 normal command slots, 16-byte
  `KeyboardAssignmentData`, and the `0x2978` window size.
- Item exports and the `0x110` `ItemBase` size assertion; corrected modeled
  data ends, character-select unknown-field name, login STML text offset,
  and the verified login-window allocation annotation.
- Player bytes at `0x4c0` and `0x58e` remain explicitly unknown. Upstream
  calls them `TitleVisible` and `CharClass`, but we have not independently
  established those identities. Code continues to use verified `GetClass()`.
- Linux compatibility, disabled-Crashpad behavior, and raw inspector labels.

All three address headers remain byte-identical to upstream. Its 26 runtime
patch addresses match ours. Earlier native evidence remains in this directory;
upstream agreement is corroboration, not a substitute for testing the client.

## Validation and installation boundary

The pre-update checkout exactly reproduced from its pin plus all 19 old
patches. The reduced series is checked through a fresh replay, repeated
application, the Linux checks, filename-case scan, and the x64 ABI verifier.
The verifier now also covers the depot members and radio-group ownership types.

Passed on Linux:

- Full Live x64 core and external-plugin build, using
  `BUILD_DIR=build/upstream-sync/build TARGETS=all CMAKE_BUILD_PARALLEL_LEVEL=2
  tools/linux/build-plugins.sh` (the actual invocation used an absolute build
  path and `nice -n 10`). The final wrapper completed with exit status 0.
- `python3 -m unittest discover -s tools/linux`: 46 tests.
- Compile-only MSVC x64 ABI verification: 823 assertions.
- `python3 tools/linux/check_filename_case.py --require-xwin`: zero problems.
- `bash -n tools/linux/build.sh`, `shellcheck tools/linux/build.sh`, and
  Markdown lint of the changed migration documents.
- Cold replay of all three patches: all 16 patch-owned source files match;
  a repeated application preserves their content and modification times.
- Completed `codex review --uncommitted`: no actionable regressions found.

The first compilation completed, but its running shell wrapper failed after
the script was edited during execution. The final unchanged wrapper was rerun
successfully; that first wrapper failure is not counted as a passing build.

Four clients were running when this work began. Validation builds go to
`build/upstream-sync/build`, outside the normal installation. No client,
loader, plugin, or installed DLL is restarted, reloaded, or replaced. The
installed executable/DLL hashes are compared before and after the work.
All 43 installed executable/DLL hashes remained unchanged after validation.

The normal installation remains the previous build. Relaunching it alone does
not install this update. Once clients have exited, promotion requires a normal
build using the documented command in [the HowTo](../PATCH-HOWTO.md#8-run-the-complete-relevant-build-and-checks).
In-game acceptance remains with the user, including Options key bindings,
radio-button inspection, Collection Depot bank restrictions, and AutoLogin
reconnect behavior. Windows testing remains outstanding.

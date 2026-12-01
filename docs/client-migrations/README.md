# EverQuest client patching

Start with [PATCH-HOWTO.md](PATCH-HOWTO.md) when a client patch makes this
fork incompatible. It describes the complete workflow, commands, evidence
requirements, and mistakes found during the November 24 port.

The maintained runtime is `build/linux-x64/bin/release`. A dated folder under
`docs/client-migrations/` contains investigation records, not another runtime
installation. Do not infer the installed build's status from an old report.

## Choose the task

| Task | Starting point |
| --- | --- |
| Run the official EverQuest patcher | [Main README](../../README.md) and `tools/linux/mq-patch` |
| Update MacroQuest for a changed executable | [Patch HowTo](PATCH-HOWTO.md) |
| Fix Linux build errors | [Linux build README](../../tools/linux/README.md) |
| Check an older migration | Its dated report and binary fingerprints |
| Share upstream | [Upstream handoff](PATCH-HOWTO.md#upstream-handoff) |

`mq-patch` starts LaunchPad. It does not update MacroQuest offsets and is not
the same executable as `eqgame.exe`. `mq-launch` starts the loader and game
clients using the configured installation.

## Historical migration records

| Client | Report | Important qualification |
| --- | --- | --- |
| November 24, 2026 Live | [Investigation and corrections](2026-11-24/README.md) | The later review-feedback record supersedes earlier address/layout assumptions. Latest feedback fixes passed build/static checks, but had not received a new in-game test when recorded. |

For that migration, the final recorded local gates were 44 Linux checks and
793 x64 ABI assertions. These counts and the documented addresses are historical
facts, not requirements or expected values for the next patch.

Read the records in this order:

1. [Dated README](2026-11-24/README.md), especially its current status and limits.
2. [Review feedback](2026-11-24/feedback-evidence.json), including the missed
   character-select layout and incorrect STML method identity.
3. [Skeptic login evidence](2026-11-24/skeptic-login-evidence.json), covering
   native argument values and adjacent field types.
4. [Installed acceptance](2026-11-24/installed-acceptance.json) and the older
   runtime records, comparing their binary fingerprints with the installation.
5. The detailed address, member, physics and vtable evidence as needed.

Some JSON files intentionally retain earlier candidate or pending labels.
The latest status must explain what supersedes them. Do not silently turn
unverified candidates into accepted results.

## What a new migration must leave behind

Create `docs/client-migrations/<client-date>/` with:

- A short README stating the source baseline, target build, installed state,
  completed checks, and unresolved limitations.
- Hashes and build identities for the baseline and target modules.
- Native evidence for changed addresses, member offsets, array strides,
  packing, virtual dispatch and call signatures.
- A compile-only layout verifier and read-only runtime diagnostic where useful.
- Results tied to the exact tested binaries, including failures and untested paths.

Carry eqlib changes as ordered patches in `tools/linux/patches/eqlib/` for
this fork. Do not commit game binaries, full-image analysis caches, encrypted
login databases, private settings or unsanitized runtime dumps.

Local records describe facts and procedures. They do not override the user's
requested stop point, active-play restrictions, or authorization to publish.

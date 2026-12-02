# November 24, 2026 client migration investigation

For the reusable procedure, read the [migration README](../README.md) and
[Patch HowTo](../PATCH-HOWTO.md). This dated record applies only to its
identified binaries.

December 1 source update: both missing OpenVanilla commits and eqlib
`e182ce6` are incorporated. See [upstream reconciliation](upstream-sync.md)
for the retained fork corrections, validation, and installation boundary.
The normal installation has not been replaced during active play.

Status: the normal installation includes the native review-feedback fixes.
All four reported issues were present in the earlier port: character-select
packing, the STML binding, the expansion level, and the Options binding stub.
The full normal build, 44 Linux checks, 793 ABI assertions and filename-case
scan pass. The separate test build has been removed; native evidence and
historical validation records remain here. See `feedback-evidence.json`.

These latest layout/function fixes have native-code and compile evidence;
they have not yet been exercised in a new in-game session. Windows testing
remains outstanding.

## Inputs

The baseline is `old-eqgame/eqgame.exe`, which the existing eqlib definitions
target. The target is the Steam installation's `eqgame.exe`. Both images use
preferred base `0x140000000`. The target's version strings read `Nov 24 2026`
and `11:49:18`. Exact file sizes and SHA-256 fingerprints, including those of
the target companion DLLs, are in `offset-candidates.json`.

The original investigation used eqlib `510d3f3` (November 12 Live definitions).
Its existing Linux compatibility edits were preserved. The fetched RedGuides Live
head, `65d7230`, still declares the November 12 client. MacroQuest's separate
public Live head, `b5598ba`, declares March 10, 2026. Neither was applied.
The November 19 Test branch is a different client; its layouts cannot be
copied into Live without validation.

## Address evidence

`offset-candidates.json` records candidates for all 654 address declarations
(653 distinct baseline addresses) in `offsets/eqgame.h`. The original report
labels each entry
explicitly unverified. The later address-acceptance record below supersedes
those investigation labels.

The comparison decoded PE unwind ranges, matched unique functions with
relocated RIP-relative operands and branch targets masked, and propagated
corresponding references. Additional passes matched operand shapes, short
code signatures, ordered vtable slots, pointer tables, and reference windows.
Operand-shape matching deliberately tolerates changed field displacements and
constants. That makes it useful for locating candidates but insufficient for
proving compatibility. Short signatures, code folding, and compiler-generated
aliases also require corroboration.

The last changed method, `CFindItemWnd::PickupSelectedItem`, has a candidate at
`0x140158070`. Instruction alignment is approximately 0.763; 46 aligned direct
calls agree with already mapped callees, with no conflicting mapped callees.
That corroborates its identity but does not verify changed control flow or
member accesses.

Consistency checks passed: every old and new address lies in a PE section of
the same code/data permission class, duplicate baseline declarations agree,
and the candidate version addresses contain the target version strings.
These are static report checks, not acceptance of the candidate offsets.

## Layout evidence and remaining work

`layout-size-evidence.json` records attempts to follow annotated size sites.
Only entries whose old instruction actually contains the documented size are
labelled allocation-operand candidates. Other annotations remain unresolved.
Allocation size agreement does not prove individual member locations.

Confirmed allocation operands show these incompatible sizes:

- PlayerClient: `0x20D8` to `0x20C8`.
- PcClient: `0x32C0` to `0x3308`.
- ItemDefinition: `0x688` to `0x6A8`.
- ZoneGuideManagerClient: `0xFA50` to `0xFC00`.

Matched function bodies also show shuffled fields. For example, accesses to
PlayerZoneClient::StandState move from `0x248` to `0x2A9`, MasterID from `0x298`
to `0x5E8`, and Mercenary from `0x578` to `0x5C4`. CharacterZoneClient's
location
within PcClient also changes. Updating only global and function addresses
would leave incompatible member reads and calls.

`member-candidates.json` contains exploratory typed register-tracking results.
The pass reached 80 PlayerZoneClient, 7 ItemBase, 55 PcBase, and 61
CharacterZoneClient changed members. It does not merge control-flow states,
reconstruct every member, or establish complete class layouts. Its absence
of a conflict is not independent verification. Do not generate headers from
this file without resolving those limitations.

The work required before applying a compatibility update is:

1. Independently verify address candidates, especially folded functions,
   signature matches, vtable changes, and the changed Find Item methods.
2. Reconstruct and verify all changed player, item, character, profile, UI,
   and zone-guide layouts, including virtual bases and array bounds.
3. Validate eqmain.dll and EQGraphics.dll offsets, interfaces, and layouts.
4. Carry the accepted changes as fork-owned patches, preserving local Linux
   fixes and the existing version check.
5. Rebuild the loader, core, bundled plugins, and external plugins. Run the
   repository gates and verify attachment, character reads, inventory, spell
   data, zoning, UI, and plugin behavior against the new client.

A build alone cannot validate offsets or layouts. An isolated build of the
partial migration is described below; a compatible definition set is still
required before runtime validation.

## Online baseline search

No verified November 12 eqmain.dll/EQGraphics.dll pair was found in the sources
checked. This is a bounded search result, not proof that no archive exists.

- [SteamDB depot 205711](https://steamdb.info/depot/205711/manifests/) lists its
  latest public content update as April 8, 2026, which does not match either
  November binary baseline.
- [EverQuestBot Live executable
archive](https://everquestbot.com/home/index.php/eqgame-files?sub_folder=EverQuest%20Live%20Archived%20Old%20EQGames)
  lists older eqgame executables, not the required November DLL pair.
- [dbsanfte/eq-archives](https://github.com/dbsanfte/eq-archives) is primarily a
  historical website/data archive; its examined listing did not supply the
  required binaries.
- [RedGuides eqlib Live
definitions](https://github.com/RedGuides/eqlib/blob/65d7230/include/eqlib/offsets/eqgame.h)
  and [MacroQuest eqlib Live
definitions](https://github.com/macroquest/eqlib/blob/b5598ba/include/eqlib/offsets/eqgame.h)
  do not target this executable.

No third-party executable was downloaded or installed. The local patcher log
confirms that the two companion DLLs were patched, but does not provide the
pre-patch contents.

## Local exploratory artifacts

The read-only comparison scripts, logs, and instruction-difference listing are
preserved under `build/client-migration-2026-11-24/` (ignored by Git). They use
an isolated Python environment at `/tmp/openvanilla-offset-tools/` with
`pefile==2024.8.26` and `capstone==5.0.9`. The locally generated analysis caches
remain under `/tmp/mq-offset-*.pickle`; load only caches generated locally by
these scripts. The caches include executable contents and are not committed.

The tracked JSON files preserve the current findings without requiring those
scratch caches. The scripts are exploratory, not production migration tools.

## Companion DLL corrections

The new binaries were inspected directly, without the old DLLs. The graphics
fopen wrapper is at `0x180285BA4`: it loads sharing mode `0x40` and tail-calls
the three-argument file-opening routine. The shader-resource accessor is at
`0x1801264F0`: it flushes uploads, checks the cached SRV at Texture offset
`0x58`, and calls ID3D11Device::CreateShaderResourceView when needed.

The login-module texture loader is at `0x18008ED00`. Its texture-index check,
texture cache, UI-path lookup/fallback, and graphics load call match the
corresponding executable implementation. The Test-branch address `0x18008EE80`
is inside this function and was rejected.

Static checks include complete functions assembled from chained unwind ranges,
not only the first unwind fragment. Details and code fingerprints are in
`companion-offset-evidence.json`. Runtime checks remain pending.

## Item layout corrections

All 36 ItemBase members were reconstructed from the matched deserializer,
member-access routines, virtual tables, and constructor initialization. The
new base is `0x110` bytes and ItemClient is `0x128` bytes. Its deleting
destructor explicitly passes `0x128` to sized delete at `0x1401F70F9`; the
shared factory allocates `0x138`, including the 16-byte ownership header.

ItemDefinition's HousepetFileName buffer grew to 64 bytes. The baseline
deserializer passes length `0x20` at `0x1406CE21E`; the target passes `0x40`
at `0x1406D42AE`, after taking the same member address `+0x5D8`. Trailing
fields move by `0x20`, and the target allocation is `0x6A8`.

The changes are carried in `0004-nov24-item-layout.patch`. An x64 MSVC ABI
compile passed 46 assertions covering every ItemBase member, the three class
sizes, derived ItemClient members, and the expanded ItemDefinition buffer.
The compile is static layout validation; live inventory behavior is pending.
See `item-layout-evidence.json`. Existing local export annotations were
preserved and are not included as new changes in this patch.

## Zone and character layout corrections

Seven matched constructor/reset/serialization sites change the zone bound
from 888 to 894. Six additional 72-byte zone records explain the complete
`0x1B0` manager growth. `0005-nov24-zone-guide-layout.patch` updates the count,
size guard, and trailing member annotations.

`0006-nov24-character-layout.patch` adds the Collection Depot hash map, saved
buffer, capacity, and populated flag. Existing member accesses corroborate
the three insertion boundaries and the total `0x48` increase. PcClient is
`0x3308` bytes, CharacterZoneClient starts at `0x2880`, and the actual
CharacterBase virtual base starts at `0x2F48`. The historical CharacterBase
annotations were stale; the new annotation follows Clang's complete-object
MSVC layout, including the hidden vtordisp immediately before that base.

The combined item, zone, and character compile passed 197 ABI assertions.
The character checks cover 139 recovered existing members, the four new
members, and class sizes. The 36-member item reconstruction remains separate
from the still incomplete player shuffle. Live behavior and a complete core
and plugin rebuild remain pending.

## Find Item window correction

The target constructor looks up `FIW_SearchCollectionDepotButton` and stores it
at `+0x398`. All 25 existing named controls were matched by their XML strings
and native member stores; controls after this insertion move by eight bytes.
`0007-nov24-find-item-layout.patch` adds the control and updates the class size
to `0x410`. See `find-item-layout-evidence.json`. The combined ABI compile now
passes 223 assertions. Runtime behavior remains pending.

## Bank window correction

The bank adds a Collection Depot button pointer at `+0x538` and a
`UIButtonComponent` at `+0x9D8`. Existing components move by `0x8` or `0xB0`
at the corresponding insertion boundaries. Native XML-name lookups, component
initializers, and the deleting destructor corroborate the new `0x2410` size
(the latter passes that size at `0x140391B7F`).

`0008-nov24-bank-layout.patch` updates the members and adds a button accessor
that supports the classic and component UI paths. The combined ABI compile
passes 238 assertions. See `bank-layout-evidence.json`; runtime is pending.

## Isolated build validation

A full Release cross-build completed in
`build/client-migration-2026-11-24/build`, including the core, loader, bundled
plugins, all 19 selected external plugins, and Nav's mesh generator. This is
a build check of the partial migration; the executable offsets and version
guard are not yet migrated. These binaries must not be used as a compatible
client build. The active `build/linux-x64` installation was not overwritten.

The complete build exposed Nav mesh-generator portability issues that the
plugin-only target did not compile. Two fork patches preserve resource-header
text in UTF-8 and fix the SDL OpenGL header spelling. CMake creates a
build-local alias for the SDK's `GL/gl.h` include. No shared SDK file changed.
All 38 Linux tests and the filename-case check pass. Full logs are retained
in the ignored migration build directory. Runtime validation is pending.

## Window base correction

`0009-nov24-window-layout.patch` reconstructs the 105 shuffled window members
in the game and login DLL. Of these, 98 have paired control-flow access
evidence, six are corroborated by constructor and window-manager operations,
and the last four-byte slot follows the complete-layout constraint. That
last slot (`BackgroundDrawType`, `+0x148`) has no recovered direct native
access and remains an inference, recorded explicitly in the evidence.

The game window remains `0x268` bytes; its two fixed flags move to `+0x260`
and `+0x261`. The login window shrinks to `0x260` bytes: its native deleting
destructor passes that size at `0x1800778E9`. Login edit, list, and STML fields
follow the smaller base. The actual login base vtable is `0x180136D88`; a
`0x268` deleting destructor on another derived vtable is not base-size proof.
The combined compile passes 456 ABI assertions. See
`window-layout-evidence.json`. A rebuild after this window patch is pending.

## Player and packed physics correction

`0010-nov24-player-layout.patch` updates PlayerZoneClient's shuffled region,
its trailing fields, and PlayerClient's `0x20C8` size. Native reset, packet,
resource-gauge, copy, and member-access evidence cover the retained fields.
Two legacy byte names (`CharClass` and `TitleVisible`) cannot be distinguished
from native copy operations. Their bytes are retained as `Unknown0x4c0` and
`Unknown0x58e`; unverified names are not assigned to offsets. The core and
selected plugins do not use those data members. `GetClass()` continues to
read the verified actor class. This is an explicit source API limitation.

PZCPhysicsInfo also changes internally. Heading occupies the low 12 bits at
`+0x14`; ZHeading and Acceleration share `+0x04`, with Acceleration starting
at bit 12. DeltaHeading occupies the low 10 bits at `+0x1C`. The matched
native comparisons change the heading mask from `0xFFF000` to `0xFFF` and the
acceleration mask from `0x3FF` to `0x3FF000`. A Windows executable compiled
against the actual header and run under Proton produced the expected packed
words (`0x155ABC`, `0x345`, `0x2AA`).

The read-only Windows process probe found no running EverQuest client in the
launcher prefix, so no in-game player values were validated. The combined
item, character, UI, player, physics, and key-binding compile passes 731 ABI
assertions. See `player-layout-evidence.json`; in-game validation is pending.

## Key-binding count correction

`0011-nov24-key-binding-count.patch` changes the mappable command count from
553 to 554. Both the native key loop bound and the complete binding-name
table corroborate the extra `CMD_TOGGLE_COLLECTION_DEPOT_WND` entry. Normal
keys occupy `0x8A8` bytes; alternate keys and command states start at `+0x8A8`
and `+0x1150`. The model's byte extent is `0x137A`; no separate native
allocation-size claim is made. EverQuestinfo's immediately following tell
name buffer moves by one byte, with the next aligned integer unchanged.
See `key-binding-evidence.json`.

## Executable address acceptance

`0013-nov24-executable-offsets.patch` applies all 654 address declarations and
changes the version guard to `Nov 24 2026 11:49:18`. The guard remains enabled.
All four input binary fingerprints were checked again before applying it.

`address-verification.json` records the accepted static evidence. There are
439 complete-function matches and 575 unambiguous paired-reference matches
(with overlap), covering 634 declarations. The remaining 20 use complete
leaf bodies, ordered native tables, constructor-identified virtual slots,
or changed-method call alignment. The 421 command names match in order; all
27 extended-target role strings match; both throttle sites call the imported
KERNEL32 Sleep function. No mapped-call conflicts were found in the reviewed
changed methods. See `address-identity-evidence.json`.

The initial `offset-candidates.json` is retained as investigation history.
Its candidate-unverified labels have not been rewritten; the later acceptance
record above supersedes those labels for this source migration. These are
static address proofs; the later runtime acceptance tests exercised the
production binaries through login and world entry. The two unidentified
player byte names remain documented as a source API limitation.

## Collection container identifier

The target's native container-name pointer table begins at `0x140DA5230`.
Slot 46 (`0x140DA53A0`) names `eItemContainerCollectionDepot`; the preceding
slot names Persona Equipment and the next is the terminator.
`0012-nov24-collection-container.patch` adds that enum value, updates the name
lookup, and exposes the character's depot capacity/populated state. Hash-map
depots do not acquire a fabricated ItemContainer representation.
See `collection-container-evidence.json`.

## Reproducing static layout checks

`verify-layout.cpp` contains the 735 x64 MSVC ABI assertions used for the
port. Compile it with the eqlib compile flags from the configured Windows
cross-build (for example the `Items.cpp` entry in `compile_commands.json`),
removing `/Yu` and `/Fp`, retaining the forced header include, and selecting
a separate object output. It is a compile-only check; do not link it as a
plugin. The Windows packed-physics probe was compiled against the actual
header and run in the same Proton prefix.

## Runtime-discovered patch-site list

The first rebuilt client reached the login screen, but core initialization
stopped in EQLibImpl::InitializeEQGame: the executable has 26 additional
patch sites stored directly in EQLibImpl.cpp. They are separate from the 654
header declarations. A read-only Windows thread/stack probe located the
blocking failure path; no Linux ptrace or process-memory access was used.

`0014-nov24-runtime-patch-sites.patch` maps all 26 sites within the matched
`0x140280820` to `0x140286AD0` function pair. Each source and target site
passes the existing compare/conditional-branch byte precondition. All 26
distinct
condition-byte identities map consistently. The runtime precondition and
failure behavior remain enabled. The source scan found no other absolute
client code/data addresses outside the offset headers, apart from these
sites and the unchanged preferred image-base constants.

See `runtime-patch-evidence.json`. Repeated startup checks now pass these
sites and complete core initialization and AutoLogin, as recorded in the
runtime acceptance below.

## Login globals and server-call ABI

The next runtime check passed executable initialization and reached
InitializeWindowList, exposing six stale eqmain data addresses.
`0015-nov24-login-global-addresses.patch` moves these globals down by
`0x1000`. Direct native references identify each manager/controller/API
object and the in-place texture loader; the derived LoginClient pointer
remains eight bytes before LoginViewManager. The two EQGraphics data
addresses were independently checked and remain unchanged.

`0016-nov24-login-server-call-abi.patch` supplies the fifth Boolean argument
read by LoginServerAPI::JoinServer. Native callers explicitly initialize
that stack argument; the binding previously omitted it. Its meaning is
unknown, so it is named unknownFlag and defaults to false. Existing calls
remain source compatible. The used LoginClient prefix was checked against
its native constructor and has not moved.

See `companion-global-evidence.json`. The complete isolated build, nine
build/patch checks, and all 735 ABI assertions pass after both corrections.
The subsequent runtime checks completed login and world entry; see the
acceptance below for the exercised operations and remaining limits.

## Collection Depot window registration

The first successful in-world startup reported CollectionDepotWnd as
untracked. `0017-nov24-collection-depot-window.patch` adds its exported
ForeignPointer and screen-manager registration, using CSidlScreenWnd for
the verified common interface. It does not invent a derived depot layout.
The screen manager discovers the live window pointer, so no absolute data
address is needed. The isolated full build and nine patch/build checks pass;
the filename-case scan reports zero problems.

## Runtime acceptance and installed build

The final check used the actual production binaries from
`build/linux-x64/bin/release`, copied into an isolated settings directory.
SHA-256 fingerprints of the 37 production loader/DLL artifacts staged for
that check are in `runtime-acceptance.json`. At that acceptance point, the
normal `mq-launch` path used the rebuilt
installation. See the later skeptic audit for current deployment status. The
temporary game client camped to desktop
cleanly; the normal production loader was restarted afterward. User settings
were preserved, and test Lua startup files remain only in the ignored
isolated build.

The check completed MacroQuest initialization, AutoLogin, character
selection and world entry with ChatWnd, Lua, Map, Nav, Cast, DPSAdv and
GroupInfo loaded. Read-only queries resolved the player level/class, HP and
endurance, zone/spawn list, 32 occupied inventory slots, named equipment, a
32-slot bag with 21 contents, six active long buffs, combat-ability/spell
lookups, Find Item's new Collection Depot button, Zone Guide and the new
Collection Depot window. The untracked-window warning is gone.

The first diagnostic's null results were checked individually: the primary
slot and first buff slot are empty; other items and buffs resolve. The bank
window's XML name is BigBankWnd. Its Collection Depot child is absent because
the active Freq_di28889 custom bank XML lacks that control; the patched
default bank XML contains it. This is a custom-skin asset limitation, not
evidence of a stale pointer. The skin was not changed.

`verify-runtime.lua` is a reusable read-only diagnostic: copy it into the
active Lua directory, load MQ2Lua, and run `/lua run verify-runtime` while
in game. It writes `migration-observed.txt` there and does not move, cast,
transfer items, camp, or send chat to other players.

This acceptance does not exercise navigation movement, combat, spell casting,
item transfers or multiboxing. Nav loaded without a mesh for this zone. The
test log also contains an optional Crashpad database initialization error
despite reporting being disabled; no game exception occurred in the accepted
runs. The two unused byte names and BackgroundDrawType's gap-based inference
remain explicitly documented rather than being presented as native proofs.

## Independent skeptic audit

The review found native LoginClient fields that the earlier constructor-only
check had not identified semantically:

- `+0x168` is the successfully joined server ID, initialized to -1, rather
  than a display-device index.
- `+0x16c` is the full four-byte display-device index, rather than a Boolean.
- `+0x170/+0x171` are separate one-byte login-success and connection-termination
  flags. The next six bytes remain opaque; ServerList and QuickConnectServer
  stay at `+0x178/+0x1b0`.

`0018-nov24-login-client-server-state.patch` corrects these declarations.
AutoLogin now passes the same cached-server equality flag used by three
native server-selection paths, plus their null userdata and 30-second
timeout. The low-level API's optional false/10 defaults remain available;
AutoLogin no longer relies on them. Exact constructor, callback, getter and
caller disassembly is in `skeptic-login-evidence.json`.

The review also rejected semantic certainty for BackgroundDrawType: its
legacy name remains for source compatibility, but both inspector paths now
show raw `+0x148` storage labeled unverified, rather than decoding an enum.
The native drawing code uses the draw-template member instead. A previous
non-instruction-boundary citation was removed from the window evidence.

The optional Crashpad error had a separate cause: an empty loader response
called InitializeCrashpad even when reporting was disabled. An early guard
now honors that preference on this path too.

The reusable Lua diagnostic now scans the character's reported maximum buff
slots instead of stopping at the hardcoded slot 42. The previous observed
six buffs were within that old range; it was a coverage limitation, not a
missed buff in the recorded acceptance.

`skeptic-vtable-evidence.json` records the vtable audit. Seven declared game
vtable prefixes show no
conflicting mapped function identity. Equal instruction shapes are supporting
evidence, not complete method ABI proofs. A separate RTTI scan found the same
209 library-oriented tables and pointer-run counts in both binaries; it does
not cover all game classes. All four input binary fingerprints are unchanged.

The skeptic rechecked the revised fixes and found no remaining code blocker.
The compiler verification now has 747 assertions. The full isolated build, 38
checks, 747 ABI assertions and filename-case
scan pass. `skeptic-audit.json` records that validation. The normal-install
build was intentionally interrupted, so it is not claimed as a completed
validation or deployment. All 43 frozen installed binaries remained unchanged
during the final isolated build, and all four game processes remained running.
Live login/reconnect testing and promotion remain deferred while the user plays.
No claim is made that the
matching-server branch has been exercised at runtime.

## Final installation after the play session

After the user exited the game, the full normal build completed successfully.
The 38 tests, 747 x64 layout assertions and filename-case scan passed again.
A clean eqlib checkout plus the 18 tracked patches reproduces every one of
the 24 modified eqlib files exactly, so the port does not depend on untracked
submodule edits. Unrelated external-plugin changes were not staged.

The installed binaries were smoke-tested with isolated settings: login,
character selection, world entry, live player/inventory/buff/spell/window
queries, and clean camp to desktop all passed. The optional disabled-Crashpad
initialization error no longer appears. User configuration was preserved;
the normal production loader was restored afterward. Binary fingerprints and
observations are in `installed-acceptance.json`.

This completes installation of the candidate held during active play. The
matching cached-server branch remains statically verified rather than
runtime-exercised, and the native Windows build is still untested.

## Reported patch feedback

All points were valid and had not been addressed by the previous runtime
smoke test. That test did not exercise every character-select entry, this
STML method, expansion bounds, or direct Options binding access.

- Character-select records now use natural alignment: `0x170` bytes, with
  updated member offsets. Native array indexing, construction and destruction
  independently use that stride; the old packed `0x165` record was incorrect.
- CStmlWnd::CalculateHSBRange now targets `0x1405FCF30`. The former address
  returned a rectangle and was not a horizontal-scroll-range method. The
  abbreviated address in the feedback is clarified by the adjacent vertical
  routine and native horizontal field accesses.
- MQ_EXPANSION_LEVEL now selects Favors of Fortune (33), not Shattering of
  Ro (32). The expansion enum and name were already present.
- COptionsWnd now models its binding array at `+0x7A0`: 532 normal-command
  entries of 16 bytes. The native constructor/destructor agree on both
  values, and sized deletion confirms `sizeof(COptionsWnd) == 0x2978`.
  Unmapped fields remain opaque.
- KeyboardAssignmentData and Options size trailers are corrected. Bank and
  Zone Guide trailers now include their known tail alignment.

`0019-nov24-review-feedback.patch` carries these fixes. The patch applicator
now recognizes overlapping follow-up patches using disposable copies,
preflights pending changes before touching sources, and preserves unrelated
edits. Both clean installation and repeat application reproduce the source
exactly; regression checks cover existing installs, conflicts, paths with
spaces and scratch directories inside another Git repository. The upstream
draft contains only native source changes, not the Linux patch tooling.

The old isolated runtime directory `build/client-migration-2026-11-24/build`
was removed at the user's request. Runtime logs were archived separately; the
tracked native investigation and pre-patch executable backup were preserved.
Desktop launchers continue to use the normal installation.

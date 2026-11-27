# AutoLua configuration window and class extensions

In-game ImGui configuration for the locally installed AutoLua 1.5 port
of AutoMacros. This is an optional overlay, not a replacement for the
underlying AutoLua scripts.

## In-game use

Start AutoLua normally with `/lua run automacros`. The configuration
window opens automatically. Close or hide it without stopping the script;
`/autolua gui` opens it again. During startup, the window shows the
current startup phase and elapsed time. Settings become visible as soon as
they are loaded and unlock once the runtime can process changes.

- All classes: auto melee, return to camp, camp
  radius, assist HP, follow, fellowship, instant release, verbose
  notifications and backoff.
- Bard: slow, mez and bring your own spells.
- Monk: auto pull, pull radius, vertical radius, NPC exclusion list,
  readiness thresholds, combat abilities and burn policy. See the monk section below.
- Cleric: resurrection, Promised heals, Divine buff, druid buffs, heal
  and mana thresholds, mount item, Quiet Miracle recipient and tank
  selection. The cure suppression setting applies only to this session.

Checkboxes apply immediately on the next runtime event pump. Sliders and
the mount item use their individual Apply buttons. The existing
`config/automacros/Auto_Player_<character>.ini` remains the single
persistent configuration per character. The existing aliases still work.
Bring your own spells affects spell setup when the script restarts.
The **Reload AutoLua** button at the bottom of every class's window saves
pending settings, gracefully stops the current script, and starts a fresh
instance one second later on that character. Reload when safe; the monk
requires a fresh camp anchor after restart.

After installing or updating this overlay, use **Reload AutoLua** if
available, or restart only AutoLua on the character when safe to do so:

```text
/autolua stop
/lua run automacros
```

No client restart or MacroQuest rebuild is needed.

## Apply to an existing AutoLua 1.5 installation

The AutoLua sources are not tracked in this repository; the overlay is
kept here so it survives removal of the local build output. The integration
patch targets the existing AutoLua 1.5 runtime and offline test suite.
From the repository root:

```bash
overlay="$PWD/extras/automacros-gui"
lua_dir="$PWD/build/linux-x64/bin/release/lua"
cd "$lua_dir/automacros"
patch --dry-run -p1 < "$overlay/integration.patch"
patch -p1 < "$overlay/integration.patch"
patch --dry-run -p1 < "$overlay/selo-refresh.patch"
patch -p1 < "$overlay/selo-refresh.patch"
patch --dry-run -p1 < "$overlay/monk-integration.patch"
patch -p1 < "$overlay/monk-integration.patch"
cp "$overlay/gui.lua" gui.lua
cp "$overlay/ability_catalog.lua" "$overlay/ability_catalog_data.lua" "$overlay/aa_name_candidates.lua" .
cp "$overlay/mnk.lua" mnk.lua
cp "$overlay/coordination.lua" coordination.lua
cp "$overlay/test_gui.lua" tests/test_gui.lua
cp "$overlay/test_monk.lua" tests/test_monk.lua
cd "$lua_dir"
luajit automacros/tests/test.lua
```

Apply the integration patch to unmodified AutoLua 1.5 sources. For an
installation with the earlier GUI overlay, reverse the earlier integration
patch first (available at commit `5520e30c`), then apply the updated patch.
The updated patch also fixes the unnecessary zone-settle wait when the
configured follow target is the legacy placeholder. The tests use mocked
MQ data and do not operate on the game or real INIs. Actual startup timing
depends on the client and spell setup.


## Bard Selo refresh

The additional `selo-refresh.patch` applies to the AutoLua 1.5 Bard
runtime and its offline tests. It resolves the actual rank-I/II triggered
speed buffs (Selo's Accelerando/Accelerato), checks their remaining
duration at least every five seconds when idle between casts, and refreshes
the instant AA during combat as well as downtime. Attempts are paced at
15 seconds if the buff does not appear. Active casts, invisibility, and
feign death remain protected. The log records the observed buff name and
duration after a successful observation.

For an existing installation with the GUI overlay already applied, apply
only `selo-refresh.patch` once and restart AutoLua on the bard. The offline
suite covers early buff disappearance, rank lookup fallback, combat
refresh, and the inter-song casting boundary.


## Bard combat readiness and song priorities

The additional `bard-priority.patch` applies to the installed AutoLua
1.5 Bard scheduler after the Selo refresh. It maintains Aria, War March
and Pulse during safe downtime, without slowing a selected NPC or
using combat bursts. Secondary songs and clickies must fit within the
next core song's actual casting deadline. If a secondary would cause a
core buff to expire, the scheduler refreshes that core song first.
The clicky check uses its actual cast time plus a safety allowance.
`bard-recovery.patch` additionally schedules Crescendo only for real
group health, mana or endurance deficits, after protecting the core
song deadlines. Non-mana classes do not count as mana deficits.
`bard-recovered-stand.patch` makes a fully recovered bard stand and
resume core songs without waiting for a new encounter.
`bard-combat-aa.patch` prioritizes Shield of Notes at 70% bard HP,
and schedules Fierce Eye, Quick Time, Dance of Blades, Funeral Dirge,
Bladed Song, Song of Stone, the epic and Thousand Blades on named or
three-plus nearby hostile NPCs. Only one burn action is attempted per
safe inter-song slot so core song deadlines remain protected.

From the installed `lua/automacros` directory, apply the patch once:

```bash
patch --dry-run -p1 < "$overlay/bard-priority.patch"
patch -p1 < "$overlay/bard-priority.patch"
patch --dry-run -p1 < "$overlay/bard-recovery.patch"
patch -p1 < "$overlay/bard-recovery.patch"
patch --dry-run -p1 < "$overlay/bard-recovered-stand.patch"
patch -p1 < "$overlay/bard-recovered-stand.patch"
patch --dry-run -p1 < "$overlay/bard-combat-aa.patch"
patch -p1 < "$overlay/bard-combat-aa.patch"
```

Run the offline tests and restart the bard while the group is idle.

## Cleric defensive AA priority

`cleric-priority-aa.patch` makes Divine Guardian and Focused Celestial
Regeneration proactive during named, multi-mob or high-damage encounters.
Burst of Life is prioritized at 55% tank HP in those encounters, Divine
Arbitration is considered only when healthy allies can support a critical
tank, and Beacon of Life is prioritized for multiple injured members.
An already-busy MQ2Cast is allowed to finish instead of falling through to
optional actions after a distracted priority heal.

From the installed `lua/automacros` directory, apply this patch once, run
the offline suite and restart the cleric while the group is idle.

```bash
patch --dry-run -p1 < "$overlay/cleric-priority-aa.patch"
patch -p1 < "$overlay/cleric-priority-aa.patch"
```

## Shared group camp coordinates

`group-camp.patch` and `camp.lua` add an exact, zone-scoped Y/X/Z camp
anchor to all four classes. On a safe idle group, restart the scripts and
broadcast one set of coordinates from any game client:

```text
/dgga /autolua stop
/dgga /lua run automacros
/dgga /autolua campcoords <Y> <X> <Z> [zone ID]
/dgga /autolua campstatus
```

Wait for all clients to finish initialization before setting the coordinates.
The **Set group camp here** GUI button broadcasts the current character's
coordinates and zone ID; **Group camp off** disables all members' camps.
Local **Set camp here** remains independent. If a coordinate update arrives
during combat it is deferred until safe. A combat stick no longer disables
the camp, and the warrior, cleric and bard return with XYZ-aware navigation
when outside their camp radii. Camp anchors are session-scoped.

From the installed `lua/automacros` directory, after the other patches:

```bash
patch --dry-run -p1 < "$overlay/group-camp.patch"
patch -p1 < "$overlay/group-camp.patch"
cp "$overlay/camp.lua" camp.lua
cp "$overlay/campfire.lua" campfire.lua
```

## Hard-encounter survival and recovery

Apply `hard-encounter-recovery.patch` after `group-camp.patch`. The
warrior starts major mitigation on named or three-plus hostile encounters
before routine threat actions. Cleric instant heals and safe Divine
Arbitration are eligible earlier on hard fights, including guarded
preemption of long casts. Bard crowd control and critical group-support
AAs receive priority as packs approach camp. The monk rejects crowded
close-range pull approaches, attempts an emergency feign for three or more
accidental adds away from camp, and will not resume camp combat while its
group tank is dead. Endurance recovery sits below the configured threshold
even when no camp is set, and incidental aura maintenance cannot delay rest.

```bash
patch --dry-run -p1 < "$overlay/hard-encounter-recovery.patch"
patch -p1 < "$overlay/hard-encounter-recovery.patch"
```

Apply `named-pull-readiness.patch` next. **Wait for named-pull defensive
AAs** uses fresh, identity-checked DanNet observations to hold a named
pull until the warrior's sustained defense, at least one cleric emergency
heal, and at least one bard group-support AA are ready for present classes.
`/autolua namedstatus` reports each class's readiness. Ordinary pulls
remain eligible; named NPCs are not excluded. A monk feigned after a tank
death also waits for the resurrected tank to regain health and endurance.
The monk also requests revival of its own dead mercenary during safe
downtime; it waits for the group mercenary to return before pulling.

```bash
patch --dry-run -p1 < "$overlay/named-pull-readiness.patch"
patch -p1 < "$overlay/named-pull-readiness.patch"
```

Apply `warrior-defense-policy.patch` after `named-pull-readiness.patch`.
Long defensive cooldowns (Last Stand, Fortitude, Dichotomic Shield,
Brace for Impact, Warlord's Tenacity and Imperator's Command) are reserved
for named NPCs or at least three distinct living hostile NPCs within
100 units. Nearby neutral spawns and duplicate extended-target slots do
not count. Routine AC defense, absorption, shield reactions and short
emergency Flash of Anger remain available on ordinary encounters.

```bash
patch --dry-run -p1 < "$overlay/warrior-defense-policy.patch"
patch -p1 < "$overlay/warrior-defense-policy.patch"
```

Apply `warrior-camp-engagement.patch` next. The tank can engage a validated
living encounter beyond the legacy 60-unit gate when it is visible and
within the current zone's camp radius plus 40 units (minimum 60, maximum
100 units). This preserves the hostile scan cap and avoids standing idle
while the monk fights a mob slightly outside the default tank radius.

```bash
patch --dry-run -p1 < "$overlay/warrior-camp-engagement.patch"
patch -p1 < "$overlay/warrior-camp-engagement.patch"
```

Apply `warrior-ranged-pickup.patch` next. Before starting melee, the warrior
may draw a confirmed living extended target toward camp with a learned
Warlord's Grasp or Grappling Strike AA, or use single-target hate (Blast
of Anger, learned Roar/Shout discipline, Ageless Enmity). It checks actual
ability range, line of sight and readiness. A native spawn scan covering
45 units around both the tank and target defers distant pickup if three
or more NPCs are present or the local encounter already has three mobs.
Normal melee taunt still works. Area hate abilities are eligible only
when at least two NPCs within 60 units of either center are already on
XTarget and there are no untracked NPCs in those areas.

```bash
patch --dry-run -p1 < "$overlay/warrior-ranged-pickup.patch"
patch -p1 < "$overlay/warrior-ranged-pickup.patch"
```

Apply `group-kill-focus.patch` and copy `coordination.lua` next. The
warrior selects the lowest-HP living encounter NPC and holds it once
damage is underway. It publishes a stable kill-target heartbeat through
DanNet, independent of its actual target during short add-taunt detours.
The monk and bard follow the validated tank focus instead of splitting
damage. Attack and stick are stopped before off-target threat checks;
area damage disciplines are not used to break mezzed adds. The bard
replaces the area-mez gem with its highest learned single-target lullaby,
keeps the kill target slowed, mezzes eligible unengaged adds, and slows
immune or otherwise unmezzable targets. Control is tracked per NPC and targeted
songs stop before switching back to the main kill target.

```bash
patch --dry-run -p1 < "$overlay/group-kill-focus.patch"
patch -p1 < "$overlay/group-kill-focus.patch"
cp "$overlay/coordination.lua" coordination.lua
```

## Automatic Fellowship of Honor campfire

Every local or group camp-setting action also queues a campfire check.
If the character has an existing fellowship campfire (even in another
zone), it is retained. Otherwise, creation requires at least three living
party PCs, including the creator, who belong to the same fellowship and
are within 50 units of the creator. The creator must be within 20 units of
the camp anchor. Mercenaries, other-zone and non-party fellowship members
do not count. The exact **Fellowship of Honor** kit is selected by name,
not list position; the create button is clicked once only after the live
selection and eligibility are checked again. The request does not destroy
a campsite. Group clients stagger their attempts, stop when any existing
fire is observed, and leave combat/recovery active while the monk waits
to start another pull. Requests expire and are canceled on camp-off or
zoning.

Apply after the group kill-focus patch, then restart AutoLua:

```bash
patch --dry-run -p1 < "$overlay/fellowship-campfire.patch"
patch -p1 < "$overlay/fellowship-campfire.patch"
cp "$overlay/camp.lua" camp.lua
cp "$overlay/campfire.lua" campfire.lua
cp "$overlay/mnk.lua" mnk.lua
cp "$overlay/test_campfire.lua" tests/test_campfire.lua
```

## Party wipe prevention and recovery

After the 2026-11-26 20:16-20:18 encounter, the following policy changes
address an accidental multi-pull, the monk remaining feigned while the
tank fought four mobs, no recorded add-mez attempts, a tank reaching 2%
HP under Last Stand, and the same tank being rezzed back into combat
with zero endurance:

- Monk checks the crowd around the ranged target as well as its own
  approach, rejoins a pack already held in camp, and keeps doing DPS
  until the tank goes down.
- Bard verifies the exact learned and memorized mez rank; the AA has
  its own range and level capability. Eligible add mez takes priority
  over slowing other mobs and may interrupt a long ordinary song in a
  three-plus encounter. Log why a particular add cannot be mezzed.
- Warrior taunts adds whose actual victim indicates lost hate even if
  the meter is stale, without holding off for the kill target's pickup
  timer. On a hard fight at 25% HP or less, allow Fortitude to supersede
  a failing sustained disc; keep ordinary-fight cooldown preservation.
- Cleric uses emergency AAs sooner and independently on hard fights,
  holds optional casts briefly for soon-ready direct heals, and defers
  automatic resurrection until group combat clears.

Apply after `fellowship-campfire.patch` and copy the updated tracked
modules before the next AutoLua startup:

```bash
patch --dry-run -p1 < "$overlay/party-wipe-recovery.patch"
patch -p1 < "$overlay/party-wipe-recovery.patch"
cp "$overlay/gui.lua" gui.lua
cp "$overlay/mnk.lua" mnk.lua
cp "$overlay/test_monk.lua" tests/test_monk.lua
```

The offline suite simulates the observed failure paths, including four
hostiles persisting after an FD. It does not claim that a future live
encounter is guaranteed survivable.

## Warrior Field Protector refresh

Apply the following patches in order. Field Protector is recast only
when missing from both normal buffs and songs and the selected discipline
is ready. Both the learned rank and its base name are checked; a visible
buff is protected even if its timer reads zero or cannot be read.
If a cast never produces an observable buff, retry after 30 seconds
rather than spamming the ability. If it was observed and disappears, a
new cast may occur as soon as the discipline is ready (with a two-second
client update guard).

MQ2Melee also has an independent `fieldarm` scheduler for combat. Set the
following in the warrior's character INI (for example,
`config/erollisi_Zeakus.ini`), using the base name of the learned Field
discipline. The condition only permits casting when the short buff is
absent; MQ2Melee already checks discipline readiness and endurance.

```ini
[MQ2Melee]
fieldarm=20
fieldarmif=${If[!${Me.Song[Field Protector].ID},1,0]}
```

Use `/melee reload` to load the INI. AutoLua reads the loaded condition
and leaves the guarded combat scheduler enabled, while maintaining the
buff during safe downtime. If an enabled scheduler lacks the expected
condition, AutoLua suppresses only that option at runtime and restores
its previous value on normal script shutdown. It does not save changes
to the plugin INI or disable unrelated abilities.

```bash
patch --dry-run -p1 < "$overlay/warrior-field-protector-refresh.patch"
patch -p1 < "$overlay/warrior-field-protector-refresh.patch"
patch --dry-run -p1 < "$overlay/warrior-field-protector-pacing.patch"
patch -p1 < "$overlay/warrior-field-protector-pacing.patch"
patch --dry-run -p1 < "$overlay/warrior-field-protector-30s.patch"
patch -p1 < "$overlay/warrior-field-protector-30s.patch"
patch --dry-run -p1 < "$overlay/warrior-field-protector-missing-only.patch"
patch -p1 < "$overlay/warrior-field-protector-missing-only.patch"
patch --dry-run -p1 < "$overlay/warrior-field-protector-conditional.patch"
patch -p1 < "$overlay/warrior-field-protector-conditional.patch"
```

If the previous four Field patches are already installed, apply only the
conditional patch. Run the offline suite, reload MQ2Melee, and restart
AutoLua on the warrior while idle.

## Bard spellbook-driven multi-target control

Apply `bard-spellbook-control.patch` after the preceding overlays. The
bard now catalogs exact learned ranks using `Me.Book[spell]` for
single-target mez, single-target slow, point-blank area slow, and
area mez. It reads the actual mez effect's level cap and slow potency
from spell data, verifies the memorized gem, and logs the learned
catalog. At level changes and every 60 seconds during safe downtime,
the catalog is checked again; newly learned upgrades replace the
macro-owned gem, not unrelated spells. Bring Your Own Spells is
respected. Single-target mez prefers the highest learned cap;
single-target slow prefers strength and area slow follows the newest
learned spell line.

Mildgyth's live level-108 spellbook confirmed:

- Slumber of Silisia Rk. II: book slot 335, cap 108, not gemmed
  (the original Lullaby of Silisia in gem 7 caps at 105).
- Dirge of the Sleepwalker XV: AA 3701, independent cap 108.
- Requiem of Time: gem 9, 12-second recast, slow 55%.
- Protan's Melodic Binding: gem 10, point-blank radius 30.
- Wave of Torpor Rk. II: learned, cap 108, not gemmed.

The kill target is never intentionally slept. Mezzing adds uses the
ready fast AA or highest learned reliable single-target song. Mez
refresh starts six seconds before expiration, and an awakened-mob
event clears that mob's cached mez timer. Explicit immunity is
attributed to the last attempted target rather than whichever NPC
is currently selected. Unconfirmed casts retry rather than marking
transient resists permanently immune. The scan includes NPCs with a
confirmed party victim even when absent from the bard's own XTarget,
but excludes player pets, encounter-locked NPCs and unrelated mobs.

When three or more confirmed, awake encounter NPCs are within the
actual area-slow radius, and at least two lack slow, use the learned
area slow if none can be safely mezzed. A neutral NPC, a sleeping
add, or uncertain animation blocks the area cast. Each intended
recipient's slow buff is verified separately. Area mez is cataloged
but not cast indiscriminately because it can sleep the group's kill
target. This preserves focused melee and avoids pulling bystanders.

Reference: [RG Mercs Live bard config](https://github.com/DerpleDude/rgmercs/blob/a4b1ffc3f97a9c13a97510e4693b4d6ca6501b40/class_configs/Live/brd_class_config.lua)
and [mez tracker](https://github.com/DerpleDude/rgmercs/blob/a4b1ffc3f97a9c13a97510e4693b4d6ca6501b40/modules/mez.lua).
The offline tests validate spellbook upgrades, per-target control,
group-victim discovery, safe area coverage and buff confirmation.

```bash
patch --dry-run -p1 < "$overlay/bard-spellbook-control.patch"
patch -p1 < "$overlay/bard-spellbook-control.patch"
```

## Bard Dichotomic Psalm endurance gate

Apply `bard-psalm-endurance.patch` after the bard spellbook and combat
priority overlays. During ordinary combat, cast the periodic group burst
only when a living, present monk or warrior is below 80% endurance and
the bard is above 50% endurance. A named or three-plus nearby NPC
encounter overrides those percentage gates, but the bard must still
have enough endurance to pay the actual spell cost. Core song deadlines,
spell readiness, the one-minute cooldown and no downtime burst remain
unchanged. The log identifies the triggering melee class or encounter.

```bash
patch --dry-run -p1 < "$overlay/bard-psalm-endurance.patch"
patch -p1 < "$overlay/bard-psalm-endurance.patch"
```

Run the offline Lua tests and restart the bard's AutoLua while idle.

## Level 130 learned ability progression

The four class macros use verified spell names and required levels from
the installed client spell database. The reference [spell inventory](spell_inventory.tsv)
contains 4,677 class spell records through level 130, including ranks and
trigger/mercenary records. Those records are an inventory, not an instruction
to cast every spell. The curated [role families](ability_catalog_data.lua)
are cross-checked against the client and the RG Mercs Live class configs.
Unused role families remain catalog-only; situational, pet, charm,
area damage and indiscriminate mez spells are not automatically enabled.

- Warrior: upgraded mitigation, AC/Field buff, hate, shield, aura and
  endurance lines. The exact selected sustained-defense rank is published
  for the monk's named-pull readiness gate.
- Cleric: remedy, clutch, emergency, group, renewal, ward, HP, symbol, Vie,
  Shining, aura and other existing heal/buff lines. Complementary heal
  slots use distinct spells rather than different ranks of the same spell.
  The temporary buff gem and enabled Promised/Divine slots are protected.
- Bard: core songs, aura, crescendo, Psalm, mez and slow progressions.
  The newer Psalm retains the endurance/hard-encounter gate.
- Monk: learned disciplines, including max-era fists, synergy, phantom
  pet, sting, defensive reflexes and Counterforce. New offensive cooldowns
  remain restricted to the existing hard-fight/burn policies.

The caster/bard selections query exact `Me.Book[spell]` entries, and
warrior/monk use learned `Me.CombatAbility` disciplines. At a level change
or every 60 seconds of safe downtime, all four classes reconsider their selected ranks. A spell
upgrade replaces its own memorized gem only after successful memorization.
Bring Your Own Spells is respected, and an unlearned slot never causes a
cast attempt. The asynchronous incremental inventory scan avoids delaying
startup and pauses during combat. It catalogs learned book entries,
disciplines, class skill unlocks and caps, and owned AA ranks/maximum
ranks. The complete learned snapshot is written alongside the character's
AutoLua log as `auto_LUA_<character>_abilities.tsv`.

Apply after `bard-psalm-endurance.patch`, then copy the updated modules:

```bash
patch --dry-run -p1 < "$overlay/ability-catalog-level130.patch"
patch -p1 < "$overlay/ability-catalog-level130.patch"
cp "$overlay/ability_catalog.lua" "$overlay/ability_catalog_data.lua" "$overlay/aa_name_candidates.lua" .
cp "$overlay/mnk.lua" mnk.lua
cp "$overlay/test_catalog.lua" tests/test_catalog.lua
cd ..
luajit automacros/tests/test.lua
```

Reload all four AutoLua scripts when safe; the new warrior and monk
named-readiness query must use the same version. No game-client rebuild is
needed.

To verify the generated inventory and curated entries against the local
client files, run from the repository root:

```bash
python extras/automacros-gui/generate_inventory.py /path/to/spells_us.txt /path/to/dbstr_us.txt --check
```

Omit `--check` to regenerate the reference inventory and AA candidate
dictionary. Expansion changes to active role families still require
review of the client spell effects and the class rotation.

### Live spellbook audit

Copy `autolua_spell_audit.lua` into the installed Lua directory (the
parent of the `automacros` package). Run `/lua run autolua_spell_audit.lua`
on each character after scribing spells. This is read-only: it uses the
same role selectors and monk discipline discovery without sending combat
or memorization commands. The report at
`Logs/automacros/spell_audit_<character>.tsv` records the live level,
script status, actual learned book/discipline slots, memorized gems and
the preferred learned role ranks. Compare the report with the running
macro's selection and cast logs. Reload a macro only while safe if its
loaded source predates a catalog correction.

## Failed feign and resurrection recovery

The Nov 27 04:28 death showed a confirmed Feign Death pose without an
actual hate reset. After the monk took approximately 202,000 damage in
four seconds, the old macro misclassified the death animation as feign
recovery. The five-minute bind timer expired while the group was still
fighting.

- The monk now cancels its camp/pull state on death even before Hovering
  is set. A feigned monk losing HP under retained hate tries the alternate
  escape, or uses self-protection and retreats toward the group if neither
  escape is ready. An accidental pack is quarantined for 30 seconds after
  the unsafe pull so it cannot be immediately reacquired.
- The cleric prioritizes a hurt, in-range monk even before the cleric has
  an XTarget. It uses the learned Burst of Life or a ready direct heal.
  The tank and more critically injured living allies retain priority.
- Automatic resurrection remains deferred during dangerous combat.
  In a confirmed ordinary one- or two-mob encounter with a healthy tank
  holding every observed hostile, the learned resurrection AA can rez
  a fallen non-tank. It uses the AA's actual range, verifies line of sight
  and activation, and never combat-rezzes a tank or rezzes into a named or
  three-plus pack. Out of combat, an AA cooldown no longer blocks the
  96% epic/spell fallback.
- All AutoLua classes ensure MQ2Rez acceptance is enabled at startup;
  the character's existing minimum resurrection percentage and
  release-to-bind setting are preserved.

Apply after `ability-catalog-level130.patch`:

```bash
patch --dry-run -p1 < "$overlay/failed-feign-rez-recovery.patch"
patch -p1 < "$overlay/failed-feign-rez-recovery.patch"
cp "$overlay/mnk.lua" mnk.lua
cp "$overlay/test_monk.lua" tests/test_monk.lua
cd ..
luajit automacros/tests/test.lua
```

The patch cannot guarantee a rez before the bind timer if the corpse
is out of range or the living party remains critically threatened. The
existing five-minute server respawn timer is not altered.

## Monk AutoLua

The new native Lua class module is selected automatically on a monk by
`/lua run automacros`. It does not require a legacy `auto_MNK.mac`.

1. Move the monk to the desired camp with the group and click
   **Set camp here** (or use `/autolua camphere`).
2. On the monk's GUI, optionally add NPC names or name fragments to the
   **Excluded NPC names** list and adjust the pull radius (default 350
   units) and camp radius (default 30 units). Use **Remove** beside a name
   to allow it again. Entries are literal, case-insensitive substring
   matches, saved per character and applied immediately. An empty list
   excludes no NPCs by name.
3. Enable **Auto pull**, or run `/autolua pullon`.

Auto pull is off on the first run and requires a freshly anchored camp
each script session or zone change. A loaded MQ2Nav zone mesh is required.
The monk enumerates loaded NPCs through the native MQ Lua spawn API.
Horizontal camp radius and vertical radius (default 90) are independent.
Living, targetable non-pet NPCs are filtered for special service classes,
encounter locks, trap NPCs and optional literal name exclusions. The exclusion
applies only to new pulls; hostile mobs at camp remain valid combat targets. Unknown or
partial NPC HP does not disqualify a living pull candidate. Valid targets
must have an MQ2Nav path within the recommended maximum path distance of
1000 units; this is no longer a user-adjustable setting.
NPCs already within the ready pull ability's range and line of sight
are preferred; actual path length ranks candidates within each tier.
The GUI and log report candidate counts and rejection reasons. While
navigating out, the monk rescans every five seconds and switches if a
direct tag or materially shorter path becomes available, unless the
current target is already in tag range and visible.
If MQ2Nav reports arrival before the actual NPC is in tag range and line
of sight, the monk tightens the navigation approach down to 10 units,
rather than repeating an identical path. Distant Strike retries approach
in steps of at most 25 units from the actual NPC distance or previous
approach range, whichever is shorter. If that still fails, the target
is temporarily skipped.

The monk uses **Distant Strike** when ready, falling back to **Throw Stone**.
It uses the AA's full client-reported range (300 units for the observed
rank), without shaving off eight units. It stops the moment the selected
NPC is within that 3D range and has line of sight, waits for movement to
stop, and tags without approaching farther. If Distant Strike becomes
ready during a Throw Stone retry, its full range takes precedence.
It resolves the actual AA ID, confirms its target and ability activation
using casting/cooldown state, and retries or moves closer until actual
extended-target aggro is confirmed (default timeout 15 seconds). Combat
state and the current hate meter alone do not initiate camp return.
Confirmed activation gets a three-second aggro grace period before a
fallback approach. If the last XTarget disappears during the return,
stop owned navigation immediately and hold position to reacquire the
same NPC. For confirmed Chokidai Fade, wait until the effect clears
before retagging. Resume the camp return only after an extended target
reappears; if the group is already fighting, return to assist instead.
Reacquisition permits at most two follow-up attempts before a safety
abort, and never bypasses health, group readiness, or crowded-pull
checks. When already at camp, an incoming NPC that disappears from
extended targets gets a travel-time allowance of 40–60 seconds;
observed progress toward camp extends that wait. Nearby pull candidates
are briefly deferred after an unresolved arrival to avoid re-aggroing
the same pack. AutoLua
disables MQ2Melee throughout the entire monk session, including in camp,
during combat, when pulling is off, and when zoning. On a graceful
AutoLua stop, it restores the plugin's original enabled state without
saving changes to MQ2Melee's configuration. A manual feign or invisibility
pauses navigation and retains the return state until the monk is standing
and visible again.

**Emergency feign death** is enabled by default. Once camp combat is
underway, the monk remains fighting the shared kill target while the
group tank is alive, including when the monk gains top hate. Silent
Strikes and self-protection remain available. If the group tank goes
down, the monk prefers learned Imitate Death and falls back to the Feign
Death skill. Attack and stick stop before the request; AutoLua confirms
the actual feigned state and waits for the tank and monk to recover
before standing, removing the AA's temporary invisibility if needed.
The monk holds attack only for the initial handoff before the tank
engages. An accidental pack aborted outside camp can be rejoined when
the tank takes it over in camp, using the shared focus or local victim
evidence even if the monk still has extended targets.

On pulls and returns, instant Mend, Purify Body and usable self-only
defensives may protect the monk without stopping navigation. Critical
health (default 50%, configurable) triggers an emergency feign on an
uncontrolled pull or when solo; a stalled return under attack can
trigger one earlier at 65% HP. Before tagging, check for three or more
NPCs within 45 units of the intended target, even at Distant Strike
range. Temporarily skip a crowded cluster instead of tagging it. After
an emergency abort, return to the saved camp when safe. Stalled
navigation is replanned when the monk is not rooted or stunned.

At camp, the monk scans all occupied extended-target slots for living
NPCs. It prioritizes an eligible group assist target, otherwise the
lowest-health eligible NPC, confirms the target, closes to melee range
with stick when needed, and only then enables attack. Other mobs already in camp can be fought immediately,
even while the pulled mob is still on its way. After a target dies, AutoLua
releases its attack and stick before engaging the next NPC.

With **Monk combat and recovery abilities** enabled (default), AutoLua
enumerates learned combat abilities at startup and chooses the highest
learned line and rank. It refreshes its ability list during downtime
after a level change or every five minutes. It uses trained melee
skills (Flying Kick, Tiger Claw and applicable alternatives), the
Synergy, Fists, Phantom, Fang, Curse and Shuriken discipline lines,
combat buff AAs and disciplines, Mend, Purify Body when needed,
endurance recovery and the monk aura. Defensive discs are prioritized
when health is low. Major damage discs and burn AAs are used against
named targets or when at least three live encounter NPCs are inside
the configured camp radius plus a 20-unit combat margin. The margin
lets the monk assist the tank when NPCs stop just outside camp but does
not change pull or return-to-camp distances. When a living nearby tank has
intercepted a damaged extended target, a bounded 50-unit margin permits
joining that fight only when the NPC is within 35 units of the tank.
Repeated expensive Fists, Phantom, Fang and Storm disciplines are
reserved for named targets or at least two live NPCs in camp. On ordinary
single targets, Synergy and Curse are used at most once per target,
and cheaper damage disciplines maintain a five-percentage-point
reserve above the pull endurance minimum. Free melee skills remain active.
Drunken Monkey Style is refreshed on normal targets only when endurance
is at least fifteen percentage points above the pull minimum. Ordinary
fights, elapsed fight time and extended targets outside camp do not
trigger major burns.
Long-duration active discs are not overwritten. Offensive abilities require a
valid target and range; readiness, health and endurance reserves are checked. Requests are
confirmed from cooldown or cast state and failed requests back off.
The log records the resolved ability list, unclassified learned
disciplines, requests and activation results; the GUI displays the last
confirmed ability. Automatic FD is limited to uncontrolled pulls, tank
loss and solo emergency survival. No forced target movement, area damage, veteran AA or
equipment clicky rotation is enabled.

Auto-pulls also hold whenever a non-party PC is within 1,000 units of
the monk. The native spawn filter excludes the monk and current party
members. If another player enters range during an outbound pull, the monk
returns to camp without starting another tag. Ongoing camp combat and
recovery continue; pulling resumes when the area is clear.

The next pull waits for combat to finish and for monk/group health
(default 80%), monk endurance (50%), healer mana (50%) and tank endurance
(30%, when available for warrior, paladin or shadow knight). During safe
downtime the monk uses available endurance recovery, respects the
learned recovery discipline's activation cap (Breather Rk. III: 29%),
and sits until its configured health/endurance requirements are met.
It also recovers endurance while safely waiting at camp for an incoming mob.
The GUI status displays recovery progress; the monk stands for incoming
combat or when ready to resume pulling.
If the group starts fighting or falls below readiness during approach,
the monk returns to camp. Failed/unreachable targets are skipped for
30 seconds. This is single-pull automation; it does not implement
automatic feign-death splitting or coordinated raid burn rotations.

Commands:

- `/autolua pullon` and `/autolua pulloff` enable/disable new pulls.
- `/autolua pullradius 200` sets a radius from 50 to 10000 units.
- `/autolua pullstatus` displays the current state.
- `/autolua camphere` re-anchors camp and `/autolua campoff` clears it.
- `/autolua meleeoff` disables basic auto melee without enabling MQ2Melee.
- `/autolua backoff` stops pulling and auto melee; MQ2Melee remains off.
- `/autolua stop` stops the script, releases its owned attack, stick
  and navigation, and restores MQ2Melee's previous enabled state.
  The GUI Stop AutoLua button does the same. Reload AutoLua performs
  the same cleanup before restarting. Use graceful stop rather than
  forcibly terminating the Lua process to ensure cleanup.

For an already-installed GUI/Selo overlay, apply only
`monk-integration.patch`, copy the updated `gui.lua`, new `mnk.lua`, and
`test_monk.lua` as shown above. No rebuild or relog is required. The
offline suite exercises the pull cycle, 3D camp coordinates, group
readiness, native spawn enumeration, path ranking, AA activation and
retry, rescan, trap rejection, early navigation arrival, aggro dump and emergency feign recovery, plugin suspension/restoration, multi-target
camp combat, learned-rank selection, capped endurance recovery, sit/resume, burn coordination, mob-arrival wait, GUI persistence, timeout, cancellation,
and zone invalidation. Existing character INI settings are preserved
when upgrading. A legacy `PullExcludeName` value is migrated once to the
new `PullExcludeNames` list; the old `PullName` inclusion and `PullMaxPath`
settings are ignored. Live pathing and ability activation still need
verification in the current zone.

The scan/path-ranking and action-confirmation design is informed by the
open-source [RG Mercs pull module](https://github.com/DerpleDude/rgmercs/blob/a4b1ffc3f97a9c13a97510e4693b4d6ca6501b40/modules/pull.lua)
and [casting utilities](https://github.com/DerpleDude/rgmercs/blob/a4b1ffc3f97a9c13a97510e4693b4d6ca6501b40/utils/casting.lua);
AutoLua implements its own camp-specific state machine.

## Dantea standalone MQ2Melee profile

`dantea-mq2melee.ini` configures MQ2Melee for the monk's verified learned
discipline ranks, AAs and activated skills when AutoLua is not running.
Native skills and Mend are enabled. Conditional combat and downtime rules
handle the remaining abilities without the duplicate native discipline
schedulers. Heavy damage is reserved for named or multiple nearby hostile
NPCs; long burns require a named or three-plus nearby XTarget haters.
Ordinary combat reserves 55% endurance after an ability's actual cost.
Emergency defensive cooldowns, detrimental-effect cures, aggro reduction,
tank-aware feign, aura maintenance and idle endurance recovery are gated
independently. Obsolete ranks, pulling lulls, area damage and indiscriminate
crowd control remain manual. Automatic standing after feign is disabled.
Custom sticking follows the target at its maximum melee range, capped at
30 units, and starts from within 75 units.

The profile does not change the existing rule that the monk AutoLua
disables MQ2Melee while it owns the character. For standalone MQ2Melee,
stop AutoLua while safe and use `/melee load` on Dantea to reload the INI.
To refresh the profile from a newer learned ability inventory, run from
the repository root:

```bash
python extras/automacros-gui/configure_monk_melee.py \
  build/linux-x64/bin/release/Logs/automacros/auto_LUA_Dantea.log \
  --profile extras/automacros-gui/dantea-mq2melee.ini \
  --install build/linux-x64/bin/release/config/erollisi_Dantea.ini
python extras/automacros-gui/test_monk_melee.py
```

Installation backs up the character's original INI and changes only its
MQ2Melee section. No game commands are issued by the generator.

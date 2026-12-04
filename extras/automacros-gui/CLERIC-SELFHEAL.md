# Standalone cleric self-preservation

Research checked December 3, 2026. This implements `/selfheal` in
`cleric-heal-aliases.cfg`, with no AutoLua, macro, Lua runtime, or MQ2Cast
dependency. It supplements the existing quick, emergency, group, and
Arbitration aliases.

## Behavior

Load `/loadcfg cleric-heal-aliases` on Tums and put `/selfheal` alone in an
EQ social. Each press attempts the first ready ability below. Press again
between heals if still in danger.

- Only acts on a cleric who is alive and below 90% HP. At 90% or above it
  does nothing, so a successful self-heal does not immediately spend the
  next defensive cooldown on another press.
- Preserves the current target, including a tank, an NPC, or no target.
  Every included ability affects self or the caster's own group.
- Does nothing while `Me.Casting.ID` is set or `CastingWindow` is open.
  It never interrupts, queues, retries, or starts an ongoing rotation.
  A press during a heal is discarded; press again in the recovery gap.
- Checks ownership/readiness by AA name and requires the learned rank's
  `Spell.CastTime.Raw` to be zero. Missing AA data is converted to an
  integer safely, and an unowned AA still fails its readiness check.
- One AA per press, rather than firing every cooldown together. A rejected
  activation does not automatically retry or advance to the next ability.
- Does not assess encounter mechanics, incoming damage, stacking, or the
  success of an activation. This preserves control, not guaranteed survival.

## Included priority

The AA IDs are activation group IDs, not rank-specific spell IDs. Effects
and healing amounts depend on the rank actually learned. All eight entries
appear in Tums' saved learned-AA snapshot; that snapshot is level 109 and
is not proof of the character's current rank. Runtime checks remain the
authority for ownership and readiness.

| Order | AA / activation ID | Why included | Data |
| --- | --- | --- | --- |
| 1 | Sanctuary / 396 | Immediate self-heal without changing targets. Its sanctuary protection ends when healing someone else; it does not forbid that heal. | [Sanctuary VI](https://spells.eqresource.com/spells.php?id=52140) |
| 2 | Veturika's Perseverance / 798 | Immediate self HP and mana recovery. Shares its timer with Quiet Prayer. | [Veturika IV](https://spells.eqresource.com/spells.php?id=8408), [AA timers](https://www.raidloot.com/aa/cleric) |
| 3 | Armor of Experience / 2000 | Immediate phased melee absorption buys time when direct recovery is unavailable. This is a long veteran cooldown, not a routine heal. | [Armor](https://spells.eqresource.com/spells.php?id=7619), [AA reuse](https://www.raidloot.com/aa/cleric) |
| 4 | Celestial Regeneration / 38 | Instant activation of a caster-group HoT includes you while preserving your tank target. Healing arrives over time; it is not an immediate direct heal. | [Celestial Regeneration](https://spells.eqresource.com/spells.php?id=53684) |
| 5 | Divine Retribution / 392 | Self defensive proc: melee attackers can be stunned and lose hate, with a chance of self-healing/AC. Requires being hit; recovery is not guaranteed. | [Retribution](https://spells.eqresource.com/spells.php?id=52137), [AA description](https://www.raidloot.com/aa/cleric) |
| 6 | Spire of the Vicar / 1470 | Instant self defense and healing enhancement; supports continued healing. Shares its cooldown with any other use of this AA. | [Spire](https://spells.eqresource.com/spells.php?id=3680) |
| 7 | Exquisite Benediction / 255 | Instant summon of a stationary healing ward. Its pulses are support, not guaranteed immediate rescue; moving away loses its benefit. | [Benediction](https://spells.eqresource.com/spells.php?id=13603), [AA description](https://www.raidloot.com/aa/cleric) |
| 8 | Divine Peace / 464 | Last fallback for an aggro escape without changing targets or preventing subsequent casts. Requires at least 8% mana; the escape has an NPC-level limit. Its sanctuary protection breaks when you heal others. | [Divine Peace](https://spells.eqresource.com/spells.php?id=30665), [AA mana cost](https://www.raidloot.com/aa/cleric) |

Priority is a policy choice: direct recovery, strong absorption, ongoing
recovery/defenses, then aggro escape. It is not a universally optimal raid
rotation. Armor spends a roughly daily cooldown; Divine Peace spends mana;
Celestial Regeneration and Spire also serve group healing. They are included
because this is a deliberate save-myself button.

## Other candidates researched

Including every AA blindly would conflict with keeping normal healing
available. The full [cleric activated-AA list](https://www.raidloot.com/aa/cleric)
was checked, not just abilities with "heal" in their name.

| Candidate | Why not part of this alias |
| --- | --- |
| Divine Aura / Bestow Divine Aura | Invulnerability can prevent healing spells. Reserve for a separate last-resort decision. [Spell](https://spells.eqresource.com/spells.php?id=70761), [firsthand cleric discussion](https://forums.everquest.com/index.php?threads/how-to-cleric.247326/post-3635433). |
| Staunch Recovery | Although the effect says it restores HP instantly, activation has a **3-second cast**. [Actual spell data](https://spells.eqresource.com/spells.php?id=6885). |
| Steadfast Servant | **3-second cast** and periodic, randomly distributed assistance; unsuitable for an instant self-rescue path. [Spell](https://spells.eqresource.com/spells.php?id=6884), [AA behavior](https://www.raidloot.com/aa/cleric). |
| Silent Casting | Reduces new hate rather than directly restoring HP or clearing existing hate. Its base spell casts in **0.1 seconds**, so it fails the zero-cast-time policy even though AA haste can shorten it. [Spell](https://spells.eqresource.com/spells.php?id=8058). |
| Burst of Life, Blessing of Sanctuary, Focused Celestial Regeneration, Divine Guardian | Single-target abilities could land on the tank instead of you unless you retarget. This alias deliberately preserves your target. They remain useful on individual buttons. [AA target/effect data](https://www.raidloot.com/aa/cleric). |
| Beacon of Life | Target-group healing is not guaranteed to include you if healing outside your own group. Keep it in `/gheal`. [Target data](https://www.raidloot.com/aa/cleric). |
| Divine Arbitration / epic 2.0 | Remain isolated in `/arbheal` as requested. Their group-health redistribution requires a separate decision. |
| Purified Spirits / other cures / Ward of Purity | Purified Spirits is an instant self cure, not a direct self-heal. Automatic curing can interfere with encounter-specific cure timing. Keep cure control separate. [Purified Spirits](https://spells.eqresource.com/spells.php?id=48576). |
| Infusion of the Faithful / healing burns / spell refresh AAs | Support abilities rather than reliable direct recovery; indiscriminate use consumes other planned cooldowns. [AA effects](https://www.raidloot.com/aa/cleric). |
| Glyph of Dragon Scales | A consumable-AA defense rather than a renewable learned cooldown; not automatically spent by this alias. [AA list](https://www.raidloot.com/aa/cleric). |
| Touch of the Divine, Shield of Reverence, Recourse of Life, other passives | Passive/proc abilities have no manual activation to cycle through. [AA list](https://www.raidloot.com/aa/cleric). |

## What "without impacting healing" means here

The alias never stops a heal, changes your target, applies invulnerability,
or starts a nonzero-cast-time ability. Cleric AAs can be used in the normal
spell recovery gap; that is distinct from activation during an already
running spell. [Firsthand explanation of the recovery gap](https://forums.everquest.com/index.php?threads/how-to-cleric.247326/post-3635433).

Instant spell data does **not** prove that every AA can activate during an
existing cast. No reliable evidence established that for all included
abilities, so this alias refuses to act during a cast. It cannot guarantee
zero server/client processing delay, avoid spending shared cooldowns, or
replace encounter judgment. Continuing to heal will break sanctuary effects
as documented; the immediate healing already received remains useful.

Local implementation evidence: `MQ2CharacterType.cpp` handles learned AA
readiness, `MQ2AltAbilityType.cpp` exposes the owned AA spell,
`MQ2SpellType.cpp` exposes base cast time, and `MQ2BasicTypes.cpp` exposes
timestamp milliseconds and safe integer conversion. `MAX_STRING` is 2048
in `include/mq/base/Base.h`; the alias remains below that size.

## Validation and remaining runtime check

Run `python3 extras/automacros-gui/tests/test_selfheal_alias.py` from the
repository root. The test evaluates the actual alias expression with mocked
MQ values: cooldown/ownership fallbacks, every candidate reachable, cast-time
filtering, healthy/dead/non-cleric suppression, current-cast preservation,
fade mana, and no target-changing/interrupting commands. It is a decision
dry run, not execution by the native MQ parser.

In-game activation is not yet verified. After loading, confirm `/selfheal`
is listed by `/alias list`. A press while healthy should do nothing. During
a controlled low-HP check with a friendly target selected, verify the chosen
AA activates and that target stays selected. A press during a heal should
leave the heal untouched. These checks spend cooldowns when injured and are
left for a suitable controlled situation, not an active encounter.

Remove with `/alias /selfheal delete` if no longer wanted.

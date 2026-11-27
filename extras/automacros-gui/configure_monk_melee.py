#!/usr/bin/env python3
"""Generate standalone MQ2Melee conditions from a monk AutoLua learned-ability log."""
import argparse
import datetime
import re
import os
import tempfile
from pathlib import Path


def tlo(name):
    return "${" + name + "}"


def learned(log):
    resolved = None
    extra = []
    with log.open(errors="replace") as stream:
        for line in stream:
            if "Monk abilities resolved:" in line:
                resolved = line.split("Monk abilities resolved:", 1)[1].strip()
                extra = []
            elif "Monk learned disciplines not auto-used:" in line:
                extra = line.split("Monk learned disciplines not auto-used:", 1)[1].strip().split("; ")
    if not resolved:
        raise ValueError("No learned monk ability inventory found in log")
    disciplines, aas, skills = {}, set(), set()
    for entry in resolved.split("; "):
        key, sep, value = entry.partition("=")
        if not sep:
            continue
        if key == "AA":
            aas.add(value)
        elif key == "skill":
            skills.add(value)
        else:
            disciplines[key] = re.sub(r" \(endurance cap \d+%\)$", "", value)
    for key, prefixes in {
        "sting": ("Sting of the ",),
        "reflexes": ("Nimble Reflexes", "Swift Reflexes"),
        "counterforce": ("Counterforce Discipline",),
    }.items():
        if key not in disciplines:
            for prefix in prefixes:
                known = [x for x in extra if x.startswith(prefix)]
                if known:
                    disciplines[key] = max(known, key=lambda x: (x.endswith(" Rk. III"), x.endswith(" Rk. II")))
                    break
    return disciplines, aas, skills


def build(disc, aas, skills, reserve=55):
    # Native skill options are efficient. Disable their native discipline
    # counterparts so the guarded custom actions cannot compete with them.
    out = {"plugin": "1", "melee": "1", "aggro": "0", "stickmode": "1", "stickrange": "75",
           "stickcmd": "${If[${Target.MaxRangeTo}>30,30,${Target.MaxRangeTo}]} id ${Target.ID} moveback loose uw",
           "standup": "0",
           "resume": "100", "feigndeath": "0", "falls": "0", "backoff": "0",
           "enrage": "1", "infuriate": "1",
           "cloud": "0", "leopardclaw": "0", "monkey": "0", "synergy": "0",
           "vigshuriken": "0", "fistsofwu": "0"}
    safe = "&&".join((tlo("Me.Standing"), "!" + tlo("Me.Invis"), "!" + tlo("Me.Stunned"),
                     "!" + tlo("Me.Casting.ID"), "!" + tlo("Me.Moving")))
    target = "&&".join((tlo("Me.Combat"), tlo("Target.ID"), tlo("Target.Type.Equal[NPC]"),
                       tlo("Target.PctHPs") + ">0", tlo("Target.LineOfSight"),
                       "!" + tlo("Target.Mezzed.SpellID"),
                       tlo("Target.MaxRangeTo") + ">0",
                       tlo("Target.Distance3D") + "<=" + tlo("Target.MaxRangeTo")))
    combat = safe + "&&" + target
    idle = safe + "&&!" + tlo("Me.Combat") + "&&" + tlo("Me.XTarget") + "==0"
    near = tlo("SpawnCount[npc xtarhater radius 65 zradius 50]")
    hard = "(" + tlo("Target.Named") + "||" + near + ">=2)"
    burn = "(" + tlo("Target.Named") + "||" + near + ">=3)"
    hp, end = tlo("Me.PctHPs"), tlo("Me.PctEndurance")
    normal = end + ">" + str(reserve)
    active = "!" + tlo("Me.ActiveDisc.ID")
    healthy = hp + ">65"
    mobhp = tlo("Target.PctHPs")
    skill_ready = lambda name: tlo("Me.AbilityReady[" + name + "]")
    def ifopt(key, condition):
        out[key + "if"] = tlo("If[" + condition + ",1,0]")
    for key, name, condition in (
        ("flyingkick", "Flying Kick", target),
        ("roundkick", "Round Kick", target + "&&!" + skill_ready("Flying Kick")),
        ("kick", "Kick", target + "&&!" + skill_ready("Flying Kick") + "&&!" + skill_ready("Round Kick")),
        ("tigerclaw", "Tiger Claw", target + "&&!" + skill_ready("Flying Kick")),
        ("dragonpunch", "Dragon Punch", target + "&&!" + skill_ready("Flying Kick") + "&&!" + skill_ready("Tiger Claw")),
        ("eaglestrike", "Eagle Strike", target + "&&" + end + "<25&&!" + skill_ready("Flying Kick")),
        ("intimidation", "Intimidation", target + "&&" + tlo("Me.AltAbility[Intimidation].Rank") + ">1"),
    ):
        out[key] = str(int(name in skills))
        ifopt(key, condition)
    out["mend"] = "70" if "Mend" in skills else "0"
    ifopt("mend", safe)
    counts = {"holy": 0, "down": 0}
    scheduled = set()
    def rule(kind, condition, command, name):
        i = counts[kind]
        counts[kind] += 1
        out[kind + "flag" + str(i)] = "3"
        out[kind + "shit" + str(i)] = "/if (" + condition + ") " + command
        scheduled.add(name)
    def buff_missing(name):
        return "!" + tlo("Me.Buff[" + name + "].ID") + "&&!" + tlo("Me.Song[" + name + "].ID")
    def disc_rule(key, cond, kind="holy", slot=False, buff=False, conserve=False, defensive=False):
        name = disc.get(key)
        if not name:
            return
        spell = "Spell[" + name + "]"
        cost = tlo(spell + ".EnduranceCost")
        checks = [tlo("Me.CombatAbility[" + name + "]"), tlo("Me.CombatAbilityReady[" + name + "]"),
                  tlo("Me.CurrentEndurance") + ">=" + cost]
        if slot:
            checks.append("(" + active + "||" + tlo(spell + ".StacksWithDiscs") + ")" if defensive else active)
        if buff:
            checks.extend((buff_missing(name), tlo(spell + ".Stacks")))
        if conserve:
            checks.append("(" + hard + "||(" + normal + "&&" + tlo("Me.CurrentEndurance") + "-" + cost +
                          ">=" + tlo("Me.MaxEndurance") + "*" + str(reserve / 100) + "))")
        rule(kind, cond + "&&" + "&&".join(checks), '/doability "' + name + '"', name)
    def aa_rule(name, cond, kind="holy", buff=False, command=None):
        if name not in aas:
            return
        prefix = "Me.AltAbility[" + name + "]"
        checks = [tlo(prefix + ".ID"), tlo("Me.AltAbilityReady[" + name + "]")]
        if buff:
            checks.append(buff_missing(tlo(prefix + ".Spell.Name")))
        rule(kind, cond + "&&" + "&&".join(checks),
             command or "/alt act " + tlo(prefix + ".ID"), name)
    # Do not feign away from a living group tank. When there is no tank,
    # a solo/unsupported monk only escapes at critical HP under aggro.
    is_tank = lambda member: tlo("Select[" + tlo(member + ".Class.ShortName") + ",WAR,PAL,SHD]")
    assigned = "(" + tlo("Group.MainTank.ID") + "&&" + tlo("Group.MainTank.ID") + "!=" + tlo("Me.ID") + ")"
    group_tank = "(" + "||".join([assigned] +
        [is_tank(f"Group.Member[{i}]") for i in range(1, 6)]) + ")"
    living = "(" + "||".join(["(" + assigned + "&&" + tlo("Group.MainTank.PctHPs") + ">0&&!" + tlo("Group.MainTank.Hovering") + ")"] +
        ["(" + is_tank(f"Group.Member[{i}]") + "&&" + tlo(f"Group.Member[{i}].ID") + "&&" +
         tlo(f"Group.Member[{i}].PctHPs") + ">0&&!" + tlo(f"Group.Member[{i}].Hovering") +
         "&&!" + tlo(f"Group.Member[{i}].OtherZone") + "&&!" + tlo(f"Group.Member[{i}].Offline") + ")"
         for i in range(1, 6)]) + ")"
    escape = (combat + "&&!" + living + "&&(" + group_tank + "||(" + hp + "<=50&&(" +
              tlo("Me.PctAggro") + ">=95||" + hp + "<=30)))")
    aa_rule("Imitate Death", escape, command="/multiline ; /attack off ; /alt act " + tlo("Me.AltAbility[Imitate Death].ID"))
    if "Feign Death" in skills:
        rule("holy", escape + "&&!" + tlo("Me.AltAbilityReady[Imitate Death]") + "&&" + skill_ready("Feign Death"),
             '/multiline ; /attack off ; /doability "Feign Death"', "Feign Death")
    detrimental = "(" + "||".join([tlo("Me.Counters" + k) + ">0" for k in ("Disease", "Poison", "Curse", "Corruption")] +
        [tlo("Me." + k + ".ID") + ">0" for k in ("Dotted", "Rooted", "Snared", "Slowed", "Silenced")]) + ")"
    aa_rule("Purify Body", safe + "&&" + detrimental)
    hate = "(" + "||".join([tlo("Me.PctAggro") + ">=80"] +
        [tlo(f"Me.XTarget[{i}].PctAggro") + ">=80" for i in range(1, 21)]) + ")"
    aa_rule("Silent Strikes", combat + "&&" + hate, buff=True)
    disc_rule("death", combat + "&&" + hp + "<=35", slot=True, defensive=True)
    for key in ("counterforce", "earth", "shade", "dodge", "reflexes"):
        disc_rule(key, combat + "&&" + hp + "<=65", slot=True, defensive=True)
    # Only use recovery abilities at a real endurance deficit; spells consume
    # their own costs, which are checked above even on named encounters.
    aa_rule("Swift Tails' Chant", combat + "&&" + end + "<=25", buff=True)
    for key in ("combatRecovery", "wind"):
        disc_rule(key, combat + "&&" + end + "<=25", buff=True)
    aa_rule("Zan Fi's Whistle", combat, buff=True)
    disc_rule("drunken", combat + "&&(" + hard + "||" + end + ">=" + str(reserve + 10) + ")", buff=True, conserve=True)
    disc_rule("wu", combat, buff=True, conserve=True)
    burn_cond = combat + "&&" + burn + "&&" + healthy + "&&" + mobhp + ">20"
    for key in ("form", "heel", "speed", "iron", "palm", "stance", "balance", "technique"):
        disc_rule(key, burn_cond, slot=key in ("heel", "speed", "iron", "palm"))
    for name in ("Ton Po's Stance", "Spire of the Sensei", "Infusion of Thunder"):
        aa_rule(name, burn_cond + ("&&" + end + ">=70" if name == "Ton Po's Stance" else ""), buff=True)
    if "speed" in disc:
        aa_rule("Focused Destructive Force", burn_cond + "&&" + tlo("Me.ActiveDisc.Name.Equal[" + disc["speed"] + "]"), buff=True)
    disc_rule("storm", combat + "&&" + hard + "&&" + healthy, slot=True)
    # Synergy and curse are debuffs/triggers: avoid reapplying while visible.
    for key in ("synergy", "curse"):
        name = disc.get(key)
        if name:
            # Synergy triggers its NPC vulnerability in effect slot 4;
            # the curse triggers its debuff in slot 1.
            trigger = tlo("Spell[" + name + "].Trigger[" + ("4" if key == "synergy" else "1") + "].Name")
            cond = combat + "&&" + mobhp + ">25&&!" + tlo("Target.Buff[" + trigger + "].ID")
            disc_rule(key, cond, conserve=True)
    aa_rule("Two-Finger Wasp Touch", combat + "&&" + mobhp + ">25")
    for key in ("fists", "phantom", "fang", "sting"):
        disc_rule(key, combat + "&&" + hard)
    for key in ("precision", "shuriken"):
        disc_rule(key, combat, conserve=True)
    aa_rule("Five Point Palm", combat + "&&" + hp + ">=80&&" + mobhp + ">20")
    # Out of combat only; the slow 12s breath is never started on a pull.
    recovery_name = disc.get("recovery")
    recovery_missing = buff_missing(recovery_name) if recovery_name else "1"
    if recovery_name:
        disc_rule("recovery", idle + "&&" + end + "<=" + tlo("Spell[" + recovery_name + "].Base[3]"), "down", buff=True)
    for key in ("combatRecovery", "wind"):
        disc_rule(key, idle + "&&" + end + "<50&&" + recovery_missing, "down", buff=True)
    aa_rule("Swift Tails' Chant", idle + "&&" + end + "<50&&" + recovery_missing, "down", buff=True)
    disc_rule("breaths", idle + "&&" + end + "<=25&&" + recovery_missing, "down")
    disc_rule("aura", idle + "&&" + end + ">=50&&!" + tlo("Me.Aura[1].ID"), "down")
    aa_rule("Purify Body", idle + "&&" + detrimental, "down")
    # Sit only when a usable regeneration action is not waiting for its turn.
    recover_ready = []
    for key in ("recovery", "wind", "combatRecovery", "breaths"):
        name = disc.get(key)
        if not name:
            continue
        cap = (end + "<=" + tlo("Spell[" + name + "].Base[3]") if key == "recovery"
               else end + "<=25" if key == "breaths" else end + "<50")
        check = [cap, tlo("Me.CombatAbility[" + name + "]"), tlo("Me.CombatAbilityReady[" + name + "]"),
                 tlo("Me.CurrentEndurance") + ">=" + tlo("Spell[" + name + "].EnduranceCost"),
                 buff_missing(name)]
        if key != "breaths":
            check.append(tlo("Spell[" + name + "].Stacks"))
        if key != "recovery":
            check.append(recovery_missing)
        recover_ready.append("(" + "&&".join(check) + ")")
    if "Swift Tails' Chant" in aas:
        recover_ready.append("(" + tlo("Me.AltAbility[Swift Tails' Chant].ID") + "&&" + tlo("Me.AltAbilityReady[Swift Tails' Chant]") + "&&" +
                             buff_missing(tlo("Me.AltAbility[Swift Tails' Chant].Spell.Name")) +
                             "&&" + recovery_missing + ")")
    rule("down", idle + "&&" + end + "<50&&!(" + "||".join(recover_ready or ["0"]) + ")", "/sit", "endurance rest")
    for kind, count in counts.items():
        if count > 91:
            raise ValueError(f"Too many {kind} conditions")
    if any(len(value) >= 2048 for value in out.values()):
        raise ValueError("A condition exceeds MQ2Melee's string capacity")
    return out, scheduled


def section_text(options):
    return "[MQ2Melee]\n" + "\n".join(f"{key}={value}" for key, value in options.items()) + "\n"


def install(path, text):
    original = path.read_bytes()
    newline = b"\r\n" if b"\r\n" in original else b"\n"
    decoded = original.decode("utf-8")
    pattern = re.compile(r"(?im)^\[MQ2Melee\]\s*\r?\n.*?(?=^\[|\Z)", re.S | re.M)
    replacement = text.replace("\n", newline.decode())
    if pattern.search(decoded):
        updated = pattern.sub(lambda _: replacement, decoded, count=1)
    else:
        updated = decoded + ("" if decoded.endswith(("\n", "\r")) else newline.decode()) + replacement
    backup = path.with_name(path.name + ".before-melee-" + datetime.datetime.now().strftime("%Y%m%d-%H%M%S"))
    mode = path.stat().st_mode & 0o777
    with backup.open("xb") as f:
        f.write(original)
    backup.chmod(mode)
    fd, tmp = tempfile.mkstemp(prefix=path.name + ".", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(updated.encode())
        os.chmod(tmp, mode)
        if path.read_bytes() != original:
            raise RuntimeError("INI changed concurrently; refusing to overwrite it")
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)
    return backup


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    parser.add_argument("--profile", type=Path)
    parser.add_argument("--install", type=Path)
    args = parser.parse_args()
    disc, aas, skills = learned(args.log)
    options, scheduled = build(disc, aas, skills)
    text = section_text(options)
    if args.profile:
        args.profile.write_text(text)
    if args.install:
        print("Backup:", install(args.install, text))
    print(f"{len(disc)} learned discipline families, {len(aas)} AAs, {len(skills)} skills")
    print(f"{sum(k.startswith('holyflag') for k in options)} combat, {sum(k.startswith('downflag') for k in options)} downtime rules")
    print("Unscheduled learned disciplines:", sorted(set(disc.values()) - scheduled))
    print("Unscheduled learned AAs:", sorted(aas - scheduled))


if __name__ == "__main__":
    main()

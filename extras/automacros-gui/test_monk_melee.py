import configparser
import re
import tempfile
import unittest
from pathlib import Path

from configure_monk_melee import install

ROOT = Path(__file__).resolve().parent
PROFILE = ROOT / "dantea-mq2melee.ini"
PLUGIN = ROOT.parents[1] / "plugins/MQ2Melee/MQ2Melee.cpp"


def rules():
    cfg = configparser.ConfigParser(interpolation=None)
    cfg.read(PROFILE)
    return dict(cfg["MQ2Melee"])


def condition(rule):
    return re.match(r"/if \((.*)\) /", rule).group(1)


def evaluate(rule, **values):
    expression = condition(rule)
    defaults = {
        "Me.Standing": 1, "Me.Combat": 1, "Me.PctHPs": 100,
        "Me.PctEndurance": 60, "Me.CurrentEndurance": 6000,
        "Me.MaxEndurance": 10000, "Me.ID": 42, "Target.ID": 123,
        "Target.Type.Equal[NPC]": 1, "Target.PctHPs": 90,
        "Target.LineOfSight": 1, "Target.MaxRangeTo": 20,
        "Target.Distance3D": 15, "Me.XTarget": 1,
        "SpawnCount[npc xtarhater radius 65 zradius 50]": 1,
    }
    defaults.update(values)

    def expand(m):
        key = m.group(1)
        if key in defaults:
            return str(defaults[key])
        if key.startswith("Select["):
            selection, *choices = key[7:-1].split(",")
            return str(choices.index(selection) + 1 if selection in choices else 0)
        if key.endswith(".EnduranceCost"):
            return "500"
        if key.endswith(".Base[3]"):
            return "29"
        if key.endswith(".Stacks") or key.endswith(".StacksWithDiscs"):
            return "1"
        if key.startswith(("Me.CombatAbility[", "Me.CombatAbilityReady[", "Me.AltAbilityReady[")):
            return "1"
        if key.startswith("Me.AltAbility[") and key.endswith(".ID"):
            return "1"
        if key.startswith("Me.AbilityReady["):
            return "1"
        return "0"

    while "${" in expression:
        expression, n = re.subn(r"\$\{([^{}]+)\}", expand, expression)
        if not n:
            raise ValueError("Unbalanced TLO")
    expression = expression.replace("&&", " and ").replace("||", " or ")
    expression = re.sub(r"!(?!=)", " not ", expression)
    # Only the generated numeric boolean arithmetic is evaluated.
    assert re.fullmatch(r"[\d\s.()<>!=+*/-]+|[\d\s.()<>!=+*/andort-]+", expression)
    return bool(eval(expression.strip(), {"__builtins__": {}}))


class MonkMelee(unittest.TestCase):
    def setUp(self):
        self.opts = rules()

    def find(self, name, kind="holy"):
        return next(v for k, v in self.opts.items() if k.startswith(kind + "shit") and
                    (v.endswith('"' + name + '"') or v.endswith("[" + name + "].ID}") or v.endswith(name)))

    def test_real_plugin_options_and_balanced_conditions(self):
        src = PLUGIN.read_text()
        known = set(re.findall(r'DECLARE_ABILITY_OPTION\(\w+, "([^"]+)"', src))
        known.update(re.findall(r'MapInsert\(&IniListe, Option\("([^"]+)"', src))
        self.assertFalse(self.opts.keys() - known)
        for k, v in self.opts.items():
            self.assertLess(len(v), 2048, k)
            if k.startswith(("holyshit", "downshit")) or k.endswith("if"):
                stack = []
                for c in v:
                    if c in "{[(":
                        stack.append(c)
                    elif c in "}])":
                        self.assertTrue(stack, k)
                        self.assertEqual(stack.pop(), {"}": "{", "]": "[", ")": "("}[c], k)
                self.assertFalse(stack, k)
        for kind in ("holy", "down"):
            self.assertEqual(sum(k.startswith(kind + "flag") for k in self.opts),
                             sum(k.startswith(kind + "shit") for k in self.opts))
        self.assertEqual(self.opts["mend"], "70")
        self.assertEqual(self.opts["flyingkick"], "1")
        self.assertEqual(self.opts["feigndeath"], "0")
        self.assertEqual(self.opts["stickmode"], "1")
        self.assertEqual(self.opts["stickrange"], "75")
        self.assertEqual(self.opts["stickcmd"],
                         "${If[${Target.MaxRangeTo}>30,30,${Target.MaxRangeTo}]} id ${Target.ID} moveback loose uw")

    def test_heavy_abilities_and_burns(self):
        fists = self.find("Torrent of Fists Rk. III")
        heel = self.find("Heel of Zagali Rk. II")
        near = "SpawnCount[npc xtarhater radius 65 zradius 50]"
        self.assertFalse(evaluate(fists))
        self.assertTrue(evaluate(fists, **{near: 2}))
        self.assertFalse(evaluate(heel, **{near: 2}))
        self.assertTrue(evaluate(heel, **{near: 3}))
        self.assertTrue(evaluate(heel, **{"Target.Named": 1}))
        self.assertFalse(evaluate(heel, **{"Target.Named": 1, "Me.ActiveDisc.ID": 99}))
        self.assertFalse(evaluate(fists, **{"Target.Named": 1, "Me.CurrentEndurance": 100}))
        self.assertFalse(evaluate(fists, **{"Target.Named": 1, "Target.Mezzed.SpellID": 123}))

    def test_endurance_reserve_and_readiness(self):
        name = "Doomwalker's Precision Strike Rk. III"
        ability = self.find(name)
        self.assertTrue(evaluate(ability))
        self.assertFalse(evaluate(ability, **{"Me.CurrentEndurance": 5800}))
        self.assertFalse(evaluate(ability, **{"Me.CombatAbilityReady[" + name + "]": 0}))
        self.assertTrue(evaluate(ability, **{"Me.CurrentEndurance": 5800, "Target.Named": 1}))

    def test_feign_only_without_living_tank(self):
        imitate = self.find("Imitate Death")
        tank = {"Group.Member[1].Class.ShortName": "WAR", "Group.Member[1].ID": 7,
                "Group.Member[1].PctHPs": 80, "Me.PctHPs": 40, "Me.PctAggro": 100}
        self.assertFalse(evaluate(imitate, **tank))
        tank["Group.Member[1].PctHPs"] = 0
        self.assertTrue(evaluate(imitate, **tank))
        self.assertFalse(evaluate(imitate, **{"Me.PctHPs": 90, "Me.PctAggro": 100}))
        self.assertTrue(evaluate(imitate, **{"Me.PctHPs": 40, "Me.PctAggro": 100}))
        self.assertFalse(evaluate(imitate, **{"Me.PctHPs": 40, "Me.PctAggro": 100,
                                             "Me.AltAbilityReady[Imitate Death]": 0}))

    def test_recovery_and_rest(self):
        recovery = self.find("Breather Rk. III", "down")
        rest = self.find("/sit", "down")
        idle = {"Me.Combat": 0, "Me.XTarget": 0, "Me.PctEndurance": 28}
        self.assertTrue(evaluate(recovery, **idle))
        self.assertFalse(evaluate(recovery, **(idle | {"Me.PctEndurance": 30})))
        self.assertFalse(evaluate(recovery, **(idle | {"Me.Combat": 1})))
        self.assertFalse(evaluate(rest, **idle))
        no_recovery = idle | {
            "Me.CombatAbilityReady[Breather Rk. III]": 0,
            "Me.CombatAbilityReady[Seventh Wind Rk. II]": 0,
            "Me.CombatAbilityReady[Eight Breaths Rk. III]": 0,
            "Me.AltAbilityReady[Swift Tails' Chant]": 0,
        }
        self.assertTrue(evaluate(rest, **no_recovery))
        self.assertFalse(evaluate(rest, **(no_recovery | {"Me.XTarget": 1})))

    def test_install_preserves_other_sections_and_crlf(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "character.ini"
            original = b"[MQ2Rez]\r\nAccept=0\r\n[MQ2Melee]\r\nplugin=0\r\n[Other]\r\nkey=value\r\n"
            path.write_bytes(original)
            path.chmod(0o600)
            backup = install(path, PROFILE.read_text())
            self.assertEqual(backup.read_bytes(), original)
            actual = path.read_bytes()
            self.assertIn(b"[MQ2Rez]\r\nAccept=0\r\n", actual)
            self.assertIn(b"[Other]\r\nkey=value\r\n", actual)
            self.assertEqual(actual.count(b"[MQ2Melee]"), 1)
            self.assertIn(b"plugin=1\r\n", actual)
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)


if __name__ == "__main__":
    unittest.main()

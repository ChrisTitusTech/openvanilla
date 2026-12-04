"""Offline decision checks of the actual config; not an in-game MQ parser test."""
import ast
from pathlib import Path
import re
import unittest

CONFIG = Path(__file__).resolve().parents[1] / "cleric-heal-aliases.cfg"
LEAF = re.compile(r"\$\{([^{}]*)\}")


def calculate(expression):
    expression = expression.replace("&&", " and ").replace("||", " or ")
    expression = re.sub(r"!(?!=)", " not ", expression).strip()
    tree = ast.parse(expression, mode="eval")
    allowed = (ast.Expression, ast.Constant, ast.BoolOp, ast.And, ast.Or,
               ast.UnaryOp, ast.Not, ast.Compare, ast.Lt, ast.Gt, ast.LtE,
               ast.GtE, ast.Eq, ast.NotEq)
    if any(not isinstance(node, allowed) for node in ast.walk(tree)):
        raise ValueError(expression)
    return bool(eval(compile(tree, "<alias condition>", "eval"), {"__builtins__": {}}, {}))


def decision(ready=(), cast_times=None, hp=35, mana=50, casting=0, window=0, cleric=1):
    line = next(line for line in CONFIG.read_text().splitlines()
                if line.startswith("/noparse /alias /selfheal "))
    body = line.removeprefix("/noparse /alias /selfheal ")
    values = {"Me.Class.ShortName.Equal[CLR]": cleric, "Me.PctHPs": hp,
              "Me.PctMana": mana, "Me.Casting.ID": casting,
              "Window[CastingWindow].Open": window}
    cast_times = cast_times or {}

    def substitute(match):
        token = match[1]
        if token.startswith("If["):
            condition, yes, no = token[3:-1].split(",", 2)
            return yes if calculate(condition) else no
        if token.startswith("Int["):
            value = token[4:-1]
            return str(int(value)) if value.isdecimal() else "0"
        if token.startswith("Me.AltAbilityReady["):
            return str(int(token[19:-1] in ready))
        aa = re.fullmatch(r"Me.AltAbility\[(.*)\]\.Spell.CastTime.Raw", token)
        if aa:
            return str(cast_times.get(aa[1], 0)) if aa[1] in ready else "NULL"
        return str(values[token])

    while "${" in body:
        body, count = LEAF.subn(substitute, body)
        if not count:
            raise ValueError("Unbalanced alias expressions")
    guard, command = body.removeprefix("/if (").split(") /docommand ", 1)
    return command if calculate(guard) else None


class SelfHealAliasTests(unittest.TestCase):
    def test_each_owned_ready_aa_can_be_reached(self):
        for name, aa_id in [("Sanctuary", 396), ("Veturika's Perseverance", 798),
                            ("Armor of Experience", 2000), ("Celestial Regeneration", 38),
                            ("Divine Retribution", 392), ("Spire of the Vicar", 1470),
                            ("Exquisite Benediction", 255), ("Divine Peace", 464)]:
            with self.subTest(name=name):
                self.assertEqual(decision(ready=[name]), f"/alt activate {aa_id}")

    def test_direct_heal_priority_and_noninstant_rank_skip(self):
        ready = ["Sanctuary", "Veturika's Perseverance", "Armor of Experience"]
        self.assertEqual(decision(ready=ready), "/alt activate 396")
        self.assertEqual(decision(ready=ready, cast_times={"Sanctuary": 100}),
                         "/alt activate 798")
        self.assertEqual(decision(ready=ready, cast_times={"Sanctuary": 100,
                         "Veturika's Perseverance": 3000}), "/alt activate 2000")

    def test_preserves_cast_and_does_not_spend_when_healthy_or_dead(self):
        for state in [{"casting": 123}, {"window": 1}, {"hp": 90},
                      {"hp": 100}, {"hp": 0}, {"cleric": 0}]:
            with self.subTest(state=state):
                self.assertIsNone(decision(ready=["Sanctuary"], **state))
        self.assertEqual(decision(ready=["Sanctuary"], hp=89), "/alt activate 396")

    def test_unowned_cooldowns_and_insufficient_fade_mana(self):
        self.assertTrue(decision().startswith("/echo "))
        self.assertTrue(decision(ready=["Divine Peace"], mana=7).startswith("/echo "))
        self.assertEqual(decision(ready=["Divine Peace"], mana=8), "/alt activate 464")

    def test_no_target_changes_or_cast_interruption_and_buffer_fits(self):
        line = next(line for line in CONFIG.read_text().splitlines()
                    if line.startswith("/noparse /alias /selfheal "))
        self.assertLess(len(line.encode()), 2048)
        for forbidden in ["/target", "Target.", "/stopcast", "/cast ", "/timed",
                          "/delay", "/multiline", "/lua", "/useitem"]:
            self.assertNotIn(forbidden, line)


if __name__ == "__main__":
    unittest.main()

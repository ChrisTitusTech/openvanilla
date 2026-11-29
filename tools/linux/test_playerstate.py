"""Exercise external state reporting and safe addon installation."""
import contextlib
import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import playerstate


class PlayerStateTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.directory = Path(directory.name)
        self.path = self.directory / 'state.json'
        self.data = {
            'schema_version': 1, 'updated_at_epoch': 100,
            'characters': [{'character': 'Tank', 'server': 'test', 'class': 'Warrior',
                            'level': 125, 'zone': 'Some Zone', 'hp_pct': 99,
                            'mana_pct': None, 'endurance_pct': 80, 'group': ['Tank', 'Merc'],
                            'target': None, 'combat_status': 'RESTING', 'corpses': [],
                            'corpses_in_zone': 0, 'updated_at_epoch': 100,
                            'received_at_epoch': 100, 'updated_at': '1970-01-01T00:01:40Z'}]}

    def read(self, now):
        self.path.write_text(json.dumps(self.data))
        return playerstate.read_state(self.path, now=now)

    def test_fresh_and_stopped_collector(self):
        self.assertFalse(self.read(130)['characters'][0]['stale'])
        result = self.read(131)
        self.assertTrue(result['stale'])
        self.assertTrue(result['characters'][0]['stale'])
        self.assertIn('STALE COLLECTOR', playerstate.format_state(result))

    def test_stopped_character_with_live_collector(self):
        self.data['updated_at_epoch'] = 150
        result = self.read(150)
        self.assertFalse(result['stale'])
        self.assertTrue(result['characters'][0]['stale'])

    def test_format_null_and_group(self):
        output = playerstate.format_state(self.read(101))
        for value in ('Mana ?', 'Target: none', 'Group: Tank, Merc', 'Corpses in zone: 0'):
            self.assertIn(value, output)

    def test_schema_error(self):
        self.data['schema_version'] = 99
        with self.assertRaises(ValueError):
            self.read(100)

    def test_cli_status(self):
        self.path.write_text(json.dumps(self.data))
        for now, status in ((100, 0), (131, 2)):
            with patch('sys.argv', ['playerstate', '--file', str(self.path), '--json']), \
                    patch('time.time', return_value=now), contextlib.redirect_stdout(io.StringIO()) as out:
                self.assertEqual(playerstate.main(), status)
                self.assertEqual(json.loads(out.getvalue())['stale'], status == 2)

    def test_missing_file_cli_error(self):
        with patch('sys.argv', ['playerstate', '--file', str(self.path)]), \
                contextlib.redirect_stderr(io.StringIO()) as err:
            self.assertEqual(playerstate.main(), 1)
            self.assertIn('playerstate:', err.getvalue())

    def test_link_idempotent_and_preserves_conflict(self):
        script = Path(__file__).with_name('link-playerstate.sh').resolve()
        lua = self.directory / 'build with spaces' / 'lua'
        for _ in range(2):
            result = subprocess.run([str(script), str(lua)], capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
        link = lua / 'playerstate'
        self.assertEqual(link.resolve(), script.parents[2] / 'extras/playerstate')
        link.unlink()
        link.mkdir()
        marker = link / 'init.lua'
        marker.write_text('user code')
        result = subprocess.run([str(script), str(lua)], capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(marker.read_text(), 'user code')


if __name__ == '__main__':
    unittest.main()

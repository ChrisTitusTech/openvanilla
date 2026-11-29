"""Exercise the actual HTTP interface without exposing a test server to the LAN."""
from functools import partial
from http.server import ThreadingHTTPServer
import json
from pathlib import Path
import tempfile
import threading
import time
import unittest
from urllib.error import HTTPError
from urllib.request import urlopen, Request

from playerstate_web import DashboardHandler


class DashboardTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.path = Path(temp.name) / 'playerstate.json'
        server = ThreadingHTTPServer(('127.0.0.1', 0), partial(DashboardHandler, snapshot_path=self.path))
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(server.server_close)
        self.addCleanup(thread.join)
        self.addCleanup(server.shutdown)
        self.base = 'http://127.0.0.1:' + str(server.server_port)

    def get(self, path, method='GET'):
        try:
            return urlopen(Request(self.base + path, method=method), timeout=2)
        except HTTPError as error:
            return error

    def write_state(self, age=0):
        now = time.time() - age
        self.path.write_text(json.dumps({
            'schema_version': 1, 'updated_at_epoch': now,
            'characters': [{'character': '<script>alert(1)</script>', 'server': 'test',
                            'updated_at_epoch': now, 'received_at_epoch': now}]}))

    def test_dashboard_and_assets(self):
        for path, content_type in (('/', 'text/html'), ('/app.js', 'text/javascript'),
                                   ('/style.css', 'text/css'), ('/icon.svg', 'image/svg+xml')):
            with self.get(path) as response:
                self.assertEqual(response.status, 200)
                self.assertIn(content_type, response.headers['Content-Type'])
                self.assertEqual(response.headers['X-Content-Type-Options'], 'nosniff')
                self.assertIn("default-src 'self'", response.headers['Content-Security-Policy'])
                self.assertTrue(response.read())

    def test_api_and_head(self):
        self.write_state()
        with self.get('/api/state?ignored=yes') as response:
            self.assertEqual(response.headers['Cache-Control'], 'no-store')
            data = json.load(response)
            self.assertFalse(data['stale'])
            self.assertEqual(data['characters'][0]['character'], '<script>alert(1)</script>')
        with self.get('/api/state', method='HEAD') as response:
            self.assertEqual(response.status, 200)
            self.assertEqual(response.read(), b'')

    def test_stale_collector(self):
        self.write_state(age=40)
        with self.get('/api/state') as response:
            data = json.load(response)
            self.assertTrue(data['stale'])
            self.assertTrue(data['characters'][0]['stale'])

    def test_missing_invalid_and_recovered_state(self):
        for contents in (None, 'incomplete json', '[]', '{"schema_version": 99}'):
            if contents is not None:
                self.path.write_text(contents)
            with self.get('/api/state') as response:
                self.assertEqual(response.code, 503)
                self.assertIn('Waiting for game data', json.load(response)['error'])
        self.write_state()
        with self.get('/api/state') as response:
            self.assertEqual(response.status, 200)

    def test_only_dashboard_files_are_public(self):
        for path in ('/../playerstate.json', '/%2e%2e/playerstate.json', '/config/', '/playerstate.py', '/api/state/other'):
            with self.get(path) as response:
                self.assertEqual(response.code, 404)


if __name__ == '__main__':
    unittest.main()

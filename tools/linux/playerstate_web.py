#!/usr/bin/env python3
"""Serve the read-only character dashboard to the local network."""
import argparse
from functools import partial
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
import re
import uuid
import time
from pathlib import Path
import sys
from urllib.parse import urlsplit

from playerstate import DEFAULT_MQ, read_state

ASSETS = Path(__file__).resolve().parents[2] / 'extras/playerstate/web'
ROUTES = {
    '/': ('index.html', 'text/html; charset=utf-8'),
    '/app.js': ('app.js', 'text/javascript; charset=utf-8'),
    '/style.css': ('style.css', 'text/css; charset=utf-8'),
    '/icon.svg': ('icon.svg', 'image/svg+xml'),
}


class DashboardHandler(BaseHTTPRequestHandler):
    def __init__(self, *args, snapshot_path, max_age=30, **kwargs):
        self.snapshot_path = snapshot_path
        self.max_age = max_age
        super().__init__(*args, **kwargs)

    def log_request(self, code='-', size='-'):
        # Polling clients should not generate a continuous access log.
        if isinstance(code, int) and code >= 400 and code != 503:
            super().log_request(code, size)

    def respond(self, status, content, content_type, head=False):
        self.send_response(status)
        self.send_header('Content-Type', content_type)
        self.send_header('Content-Length', str(len(content)))
        self.send_header('Cache-Control', 'no-store')
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.send_header('Content-Security-Policy',
                         "default-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'")
        self.end_headers()
        if not head:
            self.wfile.write(content)

    def serve(self, head=False):
        route = urlsplit(self.path).path
        if route == '/api/state':
            try:
                data = read_state(self.snapshot_path, self.max_age)
                status = 200
            except (OSError, ValueError, KeyError, TypeError, AttributeError):
                data = {'error': 'Waiting for game data. Run /lua run playerstate on your characters.'}
                status = 503
            self.respond(status, json.dumps(data, allow_nan=False).encode('utf-8'),
                         'application/json; charset=utf-8', head)
        elif route in ROUTES:
            name, content_type = ROUTES[route]
            self.respond(200, (ASSETS / name).read_bytes(), content_type, head)
        else:
            self.respond(404, b'Not found\n', 'text/plain; charset=utf-8', head)

    def do_POST(self):
        try:
            if self.path != '/api/tell' or self.headers.get('Sec-Fetch-Site') == 'cross-site':
                raise ValueError('Invalid request')
            if self.headers.get('Content-Type') != 'application/json':
                raise ValueError('JSON required')
            size = int(self.headers.get('Content-Length', '0'))
            if not 0 < size <= 4096:
                raise ValueError('Invalid request size')
            data = json.loads(self.rfile.read(size))
            recipient, message = data['recipient'], data['message']
            if not isinstance(recipient, str) or not re.fullmatch(r'[A-Za-z][A-Za-z0-9_.]*', recipient):
                raise ValueError('Invalid recipient')
            if not isinstance(message, str) or not message.strip() or len(message) > 500 or any(ord(c) < 32 for c in message):
                raise ValueError('Invalid message')
            state = read_state(self.snapshot_path, self.max_age)
            if not any(c['character'] == data['character'] and c['server'] == data['server'] and not c['stale'] for c in state['characters']):
                raise ValueError('Character is not active')
            queue = self.snapshot_path.parent / 'playerstate-tells'
            queue.mkdir(exist_ok=True)
            if not all(re.fullmatch(r'[A-Za-z0-9_]+', data[k]) for k in ('character', 'server')):
                raise ValueError('Invalid character identity')
            target = queue / (data['server'] + '-' + data['character'] + '.tell')
            temp = queue / (uuid.uuid4().hex + '.tmp')
            temp.write_text(str(int(time.time()) + 30) + '\n' + recipient + '\n' + message, encoding='utf-8')
            os.replace(temp, target)
            self.respond(202, b'{"status":"queued"}', 'application/json')
        except (ValueError, KeyError, TypeError, OSError) as error:
            self.respond(400, json.dumps({'error': str(error)}).encode(), 'application/json')

    def do_GET(self):
        self.serve()

    def do_HEAD(self):
        self.serve(head=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--host', default='0.0.0.0', help='listen address (default: all IPv4 interfaces)')
    parser.add_argument('--port', type=int, default=8787)
    parser.add_argument('--file', type=Path,
                        default=Path(os.environ.get('MQ_DIR', DEFAULT_MQ)) / 'config/playerstate.json')
    parser.add_argument('--max-age', type=float, default=30)
    args = parser.parse_args()
    if not 1 <= args.port <= 65535 or not 0 < args.max_age < float('inf'):
        parser.error('port must be 1-65535 and max-age must be positive and finite')
    handler = partial(DashboardHandler, snapshot_path=args.file, max_age=args.max_age)
    try:
        with ThreadingHTTPServer((args.host, args.port), handler) as server:
            print(f'Character dashboard listening on http://{args.host}:{args.port}', flush=True)
            server.serve_forever()
    except KeyboardInterrupt:
        return 0
    except OSError as error:
        print(f'playerstate-web: {error}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())

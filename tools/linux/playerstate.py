#!/usr/bin/env python3
"""Read the local MacroQuest Actors snapshot without opening a game window."""
import argparse
import json
import os
from pathlib import Path
import sys
import time

DEFAULT_MQ = Path(__file__).resolve().parents[2] / 'build/linux-x64/bin/release'


def read_state(path, max_age=30, now=None):
    now = time.time() if now is None else now
    with path.open(encoding='utf-8') as stream:
        snapshot = json.load(stream)
    if snapshot.get('schema_version') != 1 or not isinstance(snapshot.get('characters'), list):
        raise ValueError('unsupported playerstate snapshot')
    snapshot['age_seconds'] = max(0, int(now - snapshot['updated_at_epoch']))
    snapshot['stale'] = now - snapshot['updated_at_epoch'] > max_age
    for character in snapshot['characters']:
        character['age_seconds'] = max(0, int(now - character['updated_at_epoch']))
        character['stale'] = (snapshot['stale'] or bool(character.get('stale'))
                              or now - character['updated_at_epoch'] > max_age
                              or now - character['received_at_epoch'] > max_age)
    return snapshot


def format_state(snapshot):
    rows = []
    if snapshot['stale']:
        rows.append('STALE COLLECTOR: last snapshot {} seconds ago'.format(snapshot['age_seconds']))
    if not snapshot['characters']:
        rows.append('No character updates received yet.')
    for char in snapshot['characters']:
        percent = lambda key: '?' if char.get(key) is None else str(char[key]) + '%'
        target = char.get('target')
        rows.append('{}:{} | {} {} | {} | HP {} Mana {} End {} | {} | {}s old{}'.format(
            char['server'], char['character'], char.get('level', '?'), char.get('class', '?'),
            char.get('zone', '?'), percent('hp_pct'), percent('mana_pct'), percent('endurance_pct'),
            char.get('combat_status', '?'), char['age_seconds'], ' | STALE' if char['stale'] else ''))
        rows.append('  Group: ' + ', '.join(char.get('group', [])))
        rows.append('  Target: ' + (target.get('name', '?') if target else 'none'))
        rows.append('  Corpses in zone: ' + str(char.get('corpses_in_zone', '?')))
        for corpse in char.get('corpses', []):
            rows.append('    ID {} at ({}, {}, {}), distance {}'.format(
                corpse.get('id'), corpse.get('x'), corpse.get('y'), corpse.get('z'), corpse.get('distance')))
        rows.append('  Updated: ' + char['updated_at'])
    return '\n'.join(rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--file', type=Path, default=Path(os.environ.get('MQ_DIR', DEFAULT_MQ)) / 'config/playerstate.json')
    parser.add_argument('--json', action='store_true', help='emit JSON with current age and staleness')
    parser.add_argument('--watch', action='store_true', help='read again every ten seconds')
    parser.add_argument('--max-age', type=float, default=30, help='stale threshold in seconds (default: 30)')
    args = parser.parse_args()
    if args.max_age <= 0:
        parser.error('--max-age must be positive')
    while True:
        try:
            snapshot = read_state(args.file, args.max_age)
            print(json.dumps(snapshot, indent=2) if args.json else format_state(snapshot), flush=True)
            status = 2 if snapshot['stale'] or not snapshot['characters'] or any(
                char['stale'] for char in snapshot['characters']) else 0
        except (OSError, ValueError, KeyError, TypeError) as error:
            print('playerstate: {}: {}'.format(args.file, error), file=sys.stderr, flush=True)
            status = 1
        if not args.watch:
            return status
        time.sleep(10)


if __name__ == '__main__':
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(0)

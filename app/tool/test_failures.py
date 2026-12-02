#!/usr/bin/env python3
"""Summarise a `flutter test --file-reporter json:` log.

Default: one GitHub annotation per failing test (the checks API carries them, the job log needs a
token). `--list`: a Markdown list instead, for a commit comment.
"""

import json
import sys


def failures(path):
    tests = {}
    failed = []
    try:
        with open(path, encoding='utf-8') as handle:
            for line in handle:
                line = line.strip()
                if not line:
                    continue
                try:
                    event = json.loads(line)
                except json.JSONDecodeError:
                    continue
                kind = event.get('type')
                if kind == 'testStart':
                    tests[event['test']['id']] = event['test'].get('name') or ''
                elif kind == 'testDone' and event.get('hidden') is not True and event.get('result') in ('failure', 'error'):
                    failed.append(tests.get(event.get('testID'), str(event.get('testID'))))
    except FileNotFoundError:
        return []
    seen = []
    for name in failed:
        if name and name not in seen:
            seen.append(name)
    return seen


def main(argv):
    listing = '--list' in argv
    args = [a for a in argv[1:] if not a.startswith('--')]
    names = failures(args[0] if args else 'shard.json')
    if listing:
        print(f'{len(names)} failing tests')
        for name in names:
            print(f'- `{name}`')
        return 0
    for name in names[:100]:
        print('::error::' + name.replace('%', '%%').replace('\r', ' ').replace('\n', ' '))
    print(f'::warning::{len(names)} failing tests in this shard')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))

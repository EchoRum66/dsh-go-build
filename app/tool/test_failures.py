#!/usr/bin/env python3
"""Print one GitHub annotation per failing test in a `flutter test --file-reporter json:` log.

The shard's failures are otherwise only in the job log, which a read-only token cannot fetch;
annotations are readable through the checks API.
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
    names = failures(argv[1] if len(argv) > 1 else 'shard.json')
    for name in names[:100]:
        print('::error::' + name.replace('%', '%%').replace('\r', ' ').replace('\n', ' '))
    print(f'::warning::{len(names)} failing tests in this shard')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))

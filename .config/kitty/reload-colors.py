#!/usr/bin/env python3
"""Apply Matugen colors to running kitty PTYs without rebuilding font caches."""
from pathlib import Path
import argparse
import os
import re

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('palette', nargs='?', type=Path, default=Path.home() / '.config/kitty/matugen-colors.conf')
parser.add_argument('--pid', type=int, help='Update only this kitty instance')
args = parser.parse_args()
palette = args.palette
colors = {}
for line in palette.read_text().splitlines():
    match = re.fullmatch(r'(foreground|background|cursor|color\d+)\s+#([0-9a-fA-F]{6})', line)
    if match:
        colors[match[1]] = match[2]

sequences = []
for key, value in colors.items():
    rgb = '/'.join(value[i:i + 2] for i in (0, 2, 4))
    if key.startswith('color'):
        sequences.append(f'\x1b]4;{key[5:]};rgb:{rgb}\x1b\\')
    else:
        code = {'foreground': 10, 'background': 11, 'cursor': 12}[key]
        sequences.append(f'\x1b]{code};rgb:{rgb}\x1b\\')
payload = ''.join(sequences).encode('ascii')

def descendants(pid):
    yield pid
    try:
        children = Path(f'/proc/{pid}/task/{pid}/children').read_text().split()
    except OSError:
        return
    for child in children:
        yield from descendants(child)

terminals = set()
for process in Path('/proc').iterdir():
    if not process.name.isdigit():
        continue
    if args.pid is not None and process.name != str(args.pid):
        continue
    try:
        if process.stat().st_uid != os.getuid() or (process / 'comm').read_text().strip() != 'kitty':
            continue
        for pid in descendants(process.name):
            tty = Path(f'/proc/{pid}/fd/0').resolve()
            if re.fullmatch(r'/dev/pts/\d+', str(tty)):
                terminals.add(tty)
    except OSError:
        continue

for tty in terminals:
    try:
        fd = os.open(tty, os.O_WRONLY | os.O_NOCTTY | os.O_NONBLOCK)
        try:
            os.write(fd, payload)
        finally:
            os.close(fd)
    except OSError:
        continue

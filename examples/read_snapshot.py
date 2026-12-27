#!/usr/bin/env python3
"""Prints the newest snapshot in the log of the game as JSON.

    python3 read_snapshot.py "/Applications/World of Warcraft/_forever_"
"""
import json
import re
import sys
from pathlib import Path

LINE = re.compile(r"CHARACTERSNAPSHOT (\d+) (\d+)/(\d+) (.*)")


def newest(game):
    found = {}
    for line in (Path(game) / "Logs/General.log").read_text(encoding="utf-8", errors="replace").splitlines():
        if match := LINE.search(line):
            at, part, parts, text = match.groups()
            found.setdefault((int(at), int(parts)), {})[int(part)] = text
    # The game may still be writing the last one.
    whole = [key for key, texts in found.items() if len(texts) == key[1]]
    if not whole:
        return None
    texts = found[max(whole)]
    return json.loads("".join(texts[part] for part in sorted(texts)))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    snapshot = newest(sys.argv[1])
    if snapshot is None:
        sys.exit("There is no snapshot in the log yet.")
    print(json.dumps(snapshot, ensure_ascii=False, indent=2))

#!/usr/bin/env python3
"""Uploads the zip of a release to CurseForge. .github/workflows/curseforge.yml runs it.

    CURSEFORGE_TOKEN=... UPLOAD=true python3 curseforge.py CharacterSnapshot-1.2.3.zip release.json

Without UPLOAD=true it only checks.
"""
import json
import os
import re
import sys
import urllib.error
import urllib.request
import uuid
import zipfile
from pathlib import Path

SITE = "https://wow.curseforge.com"
PROJECT = 1912984


def ask(path, token, body=None, kind=None):
    headers = {"X-Api-Token": token, "User-Agent": "character-snapshot-release"}
    if kind:
        headers["Content-Type"] = kind
    try:
        with urllib.request.urlopen(urllib.request.Request(SITE + path, body, headers), timeout=60) as answer:
            return json.load(answer)
    except urllib.error.HTTPError as error:
        sys.exit(f"CurseForge said {error.code}: {error.read(500).decode('utf-8', 'replace')}")


def game_version(toc):
    """16001 is 1.60.1."""
    number = int(re.search(r"^## Interface: (\d+)\s*$", toc, re.M).group(1))
    return f"{number // 10000}.{number // 100 % 100}.{number % 100}"


def form(metadata, file):
    border = uuid.uuid4().hex
    return f"multipart/form-data; boundary={border}", b"".join([
        f'--{border}\r\nContent-Disposition: form-data; name="metadata"\r\n\r\n'.encode(), json.dumps(metadata).encode(),
        f'\r\n--{border}\r\nContent-Disposition: form-data; name="file"; filename="{file.name}"\r\n'.encode(),
        b"Content-Type: application/zip\r\n\r\n", file.read_bytes(), f"\r\n--{border}--\r\n".encode(),
    ])


def main():
    file, release = Path(sys.argv[1]), json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
    token = os.environ.get("CURSEFORGE_TOKEN")
    if not token:
        sys.exit("The secret CURSEFORGE_TOKEN is missing.")
    toc = zipfile.ZipFile(file).read("CharacterSnapshot/CharacterSnapshot.toc").decode("utf-8")
    version = re.search(r"^## Version: (\S+)", toc, re.M).group(1)
    if file.name != f"CharacterSnapshot-{version}.zip":
        sys.exit(f"{file.name} holds version {version}.")
    game = game_version(toc)
    found = [one for one in ask("/api/game/versions", token) if one["name"] == game]
    if len(found) != 1:
        sys.exit(f"CurseForge should know the game version {game} once, but has: {found}")
    metadata = {
        "changelog": release["body"], "changelogType": "markdown", "displayName": f"Character Snapshot {version}",
        "gameVersions": [found[0]["id"]], "releaseType": "beta" if release["isPrerelease"] else "release",
    }
    if os.environ.get("UPLOAD") != "true":
        print(f"Only checked: {file.name} for WoW {game} could be uploaded.")
        return
    kind, body = form(metadata, file)
    print(f"Uploaded {file.name} for WoW {game}: file", ask(f"/api/projects/{PROJECT}/upload-file", token, body, kind)["id"])


if __name__ == "__main__":
    main()

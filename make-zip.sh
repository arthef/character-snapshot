#!/bin/sh
# Builds dist/CharacterSnapshot-<version>.zip, with one folder in it, as the game and CurseForge want it.
set -e
cd "$(dirname "$0")"
version=$(sed -n 's/^## Version: //p' CharacterSnapshot/CharacterSnapshot.toc)
work=$(mktemp -d)
cp -R CharacterSnapshot "$work/"
cp LICENSE "$work/CharacterSnapshot/LICENSE.txt"
find "$work" -name .DS_Store -delete
mkdir -p dist
zip="$PWD/dist/CharacterSnapshot-$version.zip"
rm -f "$zip"
(cd "$work" && zip -qrX "$zip" CharacterSnapshot)
rm -r "$work"
echo "$zip"

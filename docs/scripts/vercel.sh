#!/usr/bin/env bash
# Builds the website on Vercel, with the playable example game. Vercel has no
# Godot, so this downloads it, and of the export templates keeps only the web's.
set -euo pipefail

VERSION=4.7.2
release="https://github.com/godotengine/godot-builds/releases/download/$VERSION-stable"
binary="Godot_v$VERSION-stable_linux.x86_64"
templates="$HOME/.local/share/godot/export_templates/$VERSION.stable"
work=$(mktemp -d)

curl -fsSL --retry 3 -o "$work/godot.zip" "$release/$binary.zip" &
godot=$!
curl -fsSL --retry 3 -o "$work/templates.tpz" "$release/Godot_v$VERSION-stable_export_templates.tpz"
wait "$godot"

# Python, because Vercel's machines have no unzip.
mkdir -p "$templates"
python3 - "$work" "$templates" <<'PY'
import pathlib, sys, zipfile
work, templates = map(pathlib.Path, sys.argv[1:])
zipfile.ZipFile(work / 'godot.zip').extractall(work)
with zipfile.ZipFile(work / 'templates.tpz') as archive:
    for name in archive.namelist():
        if name.startswith('templates/web_') or name == 'templates/version.txt':
            (templates / pathlib.Path(name).name).write_bytes(archive.read(name))
PY
export GODOT_PATH="$work/$binary"
chmod +x "$GODOT_PATH"
rm "$work"/*.zip "$work"/*.tpz

"$GODOT_PATH" --headless --path .. --import
npm run demo
DOCS_BASE=/ npm run build

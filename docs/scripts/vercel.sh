#!/usr/bin/env bash
# Builds the website on Vercel, with the playable example game. Vercel has no
# Godot, so this downloads it, and of the export templates keeps only the web's.
# The game needs xeno's core, so this gets what native/build.sh needs, too.
set -euo pipefail

VERSION=4.7.2
# As in .github/actions/setup-blood.
BLOOD_VERSION=0.0.27
BLOOD_HASH=cf8ed8424b7a6bf28425c3464ba9f4d4c005bd0a3c424a14df612ece0e28878a
release="https://github.com/godotengine/godot-builds/releases/download/$VERSION-stable"
binary="Godot_v$VERSION-stable_linux.x86_64"
templates="$HOME/.local/share/godot/export_templates/$VERSION.stable"
work=$(mktemp -d)

curl -fsSL --retry 3 -o "$work/godot.zip" "$release/$binary.zip" &
godot=$!
curl -fsSL --retry 3 -o "$work/templates.tpz" "$release/Godot_v$VERSION-stable_export_templates.tpz"
wait "$godot"

dnf install -y -q clang18 lld18 llvm18
export PATH="/usr/lib64/llvm18/bin:$PATH"
mkdir "$work/blood"
curl -fsSL --retry 3 -o "$work/blood.tar.gz" "https://github.com/anomalyco/blood/releases/download/v$BLOOD_VERSION/blood-$BLOOD_VERSION-linux-x86_64.tar.gz"
echo "$BLOOD_HASH  $work/blood.tar.gz" | sha256sum -c --quiet
tar -xzf "$work/blood.tar.gz" -C "$work/blood"
BLOOD="$(find "$work/blood" -maxdepth 2 -type f -name blood)"
export BLOOD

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
rm "$work"/*.zip "$work"/*.tpz "$work"/*.tar.gz

../native/build.sh
../native/build.sh web
# Twice, see native/test.sh.
"$GODOT_PATH" --headless --path .. --import || true
"$GODOT_PATH" --headless --path .. --import
npm run demo
DOCS_BASE=/ npm run build

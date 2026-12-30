#!/usr/bin/env bash
# Runs xeno's own tests on the native addon.
#   GODOT=/path/to/godot native/test.sh [ADDON]
# ADDON is what build.sh made. Without it, this builds one.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(dirname "$here")"
godot="${GODOT:-godot}"
project="$(mktemp -d)"
trap 'rm -rf "$project"' EXIT

if [ $# -gt 0 ]; then cp -r "$1/addons" "$project/"; else "$here/build.sh" "$project" || exit 1; fi
cp -r "$root/addons/gut" "$project/addons/"
cp -r "$root/tests" "$root/.gutconfig.json" "$project/"
grep -v "^run/main_scene\|^config/icon" "$root/project.godot" > "$project/project.godot"

# Godot 4.7.2 aborts at the end of the first headless import of a new extension that registers a
# class, whatever it is written in. The import itself is done by then; the second one is clean.
"$godot" --headless --path "$project" --import > /dev/null 2>&1
"$godot" --headless --path "$project" --import > "$project/import.log" 2>&1 || { cat "$project/import.log"; exit 1; }

log="$project/tests.log"
"$godot" --headless --path "$project" -s res://addons/gut/gut_cmdln.gd -gexit 2>&1 | tee "$log"
# A test file that does not load is skipped, not failed. So count the files.
want="$(find "$root/tests" -name 'test_*.gd' | wc -l | tr -d ' ')"
have="$(sed -n 's/^Scripts *//p' "$log" | tr -d ' \r')"
[ "$have" = "$want" ] || { echo "Only ${have:-0} of $want test files ran"; exit 1; }
grep -q "All tests passed" "$log"

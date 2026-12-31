#!/usr/bin/env bash
# Runs the tests on the core that build.sh made.
#   GODOT=/path/to/godot native/test.sh
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
godot="${GODOT:-godot}"
log="$(mktemp)"
trap 'rm -f "$log"' EXIT

# Godot 4.7.2 aborts at the end of the first headless import of a new extension that registers a
# class, whatever it is written in. The import itself is done by then; the second one is clean.
"$godot" --headless --path "$root" --import > /dev/null 2>&1
"$godot" --headless --path "$root" --import > "$log" 2>&1 || { cat "$log"; exit 1; }

"$godot" --headless --path "$root" -s res://addons/gut/gut_cmdln.gd -gexit 2>&1 | tee "$log"
# A test file that does not load is skipped, not failed. So count the files.
want="$(find "$root/tests" -name 'test_*.gd' | wc -l | tr -d ' ')"
have="$(sed -n 's/^Scripts *//p' "$log" | tr -d ' \r')"
[ "$have" = "$want" ] || { echo "Only ${have:-0} of $want test files ran"; exit 1; }
grep -q "All tests passed" "$log"

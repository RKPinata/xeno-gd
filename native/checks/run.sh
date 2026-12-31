#!/usr/bin/env bash
# run.sh [CHECK...]: runs each check in a temporary project, with the core that ../build.sh made.
# Each one's first comment says what it is about.
#   GODOT=path   the Godot binary (default: godot)
#   VG=1         under valgrind; VG_LOG=file for its report. See lib/nocache.c for what it preloads
#   T=60         seconds before a check is stopped
#   MEM=6000000  most KB of memory, so that a chain gone wrong does not take the machine down
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$here/../.."
project="$(mktemp -d)"; trap 'rm -rf "$project"' EXIT
mkdir -p "$project/addons" "$project/checks"
cp -r "$root/addons/xeno" "$project/addons/"
cp -r "$here"/*.gd "$here/lib" "$root/tools/fuzz/usage.gd" "$project/checks/"
grep -v "^run/main_scene\|^config/icon" "$root/project.godot" > "$project/project.godot"
sed -i '/^gdscript\/warnings/d' "$project/project.godot"  # the checks are written loosely
run=(timeout "${T:-60}")
if [ -n "${VG:-}" ]; then
	cc -shared -fPIC -o "$project/nocache.so" "$here/lib/nocache.c"
	run+=(env "LD_PRELOAD=$project/nocache.so" valgrind --leak-check=full --show-leak-kinds=definite --num-callers=25 --error-limit=no "--log-file=${VG_LOG:-/dev/stderr}")
else
	ulimit -v "${MEM:-6000000}"
fi
printf '\n[autoload]\n\nKeepsStates="*res://checks/lib/auto.gd"\n' >> "$project/project.godot"
[ $# -gt 0 ] || set -- $(cd "$here" && ls *.gd | sed 's/\.gd$//')
for _ in 1 2; do "${GODOT:-godot}" --headless --path "$project" --import > /dev/null 2>&1; done  # See ../test.sh.
failed=0
for check in "$@"; do
	echo "== $check"
	"${run[@]}" "${GODOT:-godot}" --headless --path "$project" -s "res://checks/$check.gd" 2>&1; code=$?
	echo "== $check: exit $code"; [ $code = 0 ] || failed=1
done
exit $failed

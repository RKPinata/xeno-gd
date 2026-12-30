#!/usr/bin/env bash
# run.sh PROJECT [CHECK...]: copies the checks into a Godot project that has the addon, and runs each one.
# The same scripts run on the GDScript addon, to compare. Each check's first comment says what it is about.
#   GODOT=path   the Godot binary (default: godot)
#   VG=1         under valgrind; VG_LOG=file for its report. See lib/nocache.c for what it preloads
#   T=60         seconds before a check is stopped
#   MEM=6000000  most KB of memory, so that a chain gone wrong does not take the machine down
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; project="${1:?usage: run.sh PROJECT [CHECK...]}"; shift
mkdir -p "$project/checks/lib"; cp "$here"/*.gd "$project/checks/"; cp "$here"/lib/* "$project/checks/lib/"
sed -i '/^gdscript\/warnings/d' "$project/project.godot"  # the checks are written loosely
run=(timeout "${T:-60}")
if [ -n "${VG:-}" ]; then
	stub="$(mktemp -d)"; trap 'rm -rf "$stub"' EXIT
	cc -shared -fPIC -o "$stub/nocache.so" "$here/lib/nocache.c"
	run+=(env "LD_PRELOAD=$stub/nocache.so" valgrind --leak-check=full --show-leak-kinds=definite --num-callers=25 --error-limit=no "--log-file=${VG_LOG:-/dev/stderr}")
else
	ulimit -v "${MEM:-6000000}"
fi
grep -q '^\[autoload\]' "$project/project.godot" || printf '\n[autoload]\n\nKeepsStates="*res://checks/lib/auto.gd"\n' >> "$project/project.godot"
[ $# -gt 0 ] || set -- $(cd "$here" && ls *.gd | sed 's/\.gd$//')
failed=0
for check in "$@"; do
	echo "== $check"
	"${run[@]}" "${GODOT:-godot}" --headless --path "$project" -s "res://checks/$check.gd" 2>&1; code=$?
	echo "== $check: exit $code"; [ $code = 0 ] || failed=1
done
exit $failed

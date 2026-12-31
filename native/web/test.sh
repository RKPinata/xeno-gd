#!/usr/bin/env bash
# Runs xeno's own tests in a browser: exports them as a web game and opens that in headless Chromium.
#   GODOT=/path/to/godot WEB_TEMPLATE=/path/to/web_dlink_nothreads_debug.zip native/web/test.sh [ADDON [OPTION...]]
# ADDON is a folder with addons/xeno in it, by default this repository.
# The options are GUT's, such as -gselect=test_api for one file.
#   WEB_TEMPLATE  without it, Godot uses the templates that are installed. A debug one: release has no assert()
#   TESTS         another folder with tests
#   TIMEOUT       when to give up on the browser (default: 120)
# Needs Node.js, and Playwright with its Chromium.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
godot="${GODOT:-godot}"
addon="${1:-$root}"; [ $# = 0 ] || shift
tests="${TESTS:-$root/tests}"
template="${WEB_TEMPLATE:-}"
[ -z "$template" ] || template="$(cd "$(dirname "$template")" && pwd)/$(basename "$template")"
project="$(mktemp -d)"
trap 'rm -rf "$project"' EXIT

mkdir "$project/tests" "$project/web"
cp -r "$addon/addons" "$project/" || exit 1
cp -r "$root/addons/gut" "$project/addons/"
cp -r "$tests/." "$project/tests/"
cp "$root/.gutconfig.json" "$project/"
# An exported game ignores -s, so GUT's script is the main loop of the project. That takes a class name.
echo 'class_name WebTests extends "res://addons/gut/gut_cmdln.gd"' > "$project/web_tests.gd"
{
	grep -v "^run/main_scene\|^config/icon" "$root/project.godot"
	printf '\n[application]\n\nrun/main_loop_type="WebTests"\n'
} > "$project/project.godot"
# Scripts stay text, because GUT looks for .gd files. It also needs its own .txt files.
cat > "$project/export_presets.cfg" <<END
[preset.0]

name="Web"
platform="Web"
runnable=true
export_filter="all_resources"
include_filter=".gutconfig.json, *.txt"
exclude_filter=""
export_path="web/index.html"
script_export_mode=0

[preset.0.options]

custom_template/debug="$template"
variant/extensions_support=true
variant/thread_support=false
vram_texture_compression/for_desktop=false
html/export_icon=false
END

# Twice, see ../test.sh.
"$godot" --headless --path "$project" --import > /dev/null 2>&1
"$godot" --headless --path "$project" --import > "$project/import.log" 2>&1 || { cat "$project/import.log"; exit 1; }
"$godot" --headless --path "$project" --export-debug Web web/index.html > "$project/export.log" 2>&1 &&
	[ -f "$project/web/index.pck" ] || { grep -v "savepack" "$project/export.log"; echo "The export failed"; exit 1; }

log="$project/tests.log"
node "$here/run.cjs" "$project/web" "${TIMEOUT:-120}" -gexit "$@" 2>&1 | tee "$log"
# 1 is GUT's own code for failing tests.
[ "${PIPESTATUS[0]}" -le 1 ] || exit 1
# A test file that does not load is skipped, not failed. So count the files, unless options chose some.
if [ $# = 0 ]; then
	want="$(find "$tests" -name 'test_*.gd' | wc -l | tr -d ' ')"
	have="$(sed -n 's/^Scripts *//p' "$log" | tr -d ' \r')"
	[ "$have" = "$want" ] || { echo "Only ${have:-0} of $want test files ran"; exit 1; }
fi
grep -q "All tests passed" "$log" || { echo "Not all tests passed"; exit 1; }

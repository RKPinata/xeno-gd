#!/usr/bin/env bash
# Tests all versions of both games, and plays the two card fights against each other.
#   GODOT=/path/to/godot experiments/effects/run.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
godot="${GODOT:-godot}"
project="$(mktemp -d)"
trap 'rm -rf "$project"' EXIT
for game in cards tactics; do
	cp -r "$here/$game" "$project/"
	cp "$here/resolver.gd" "$project/$game/on_resolver/" # The same file for both games.
	printf 'config_version=5\n[application]\nconfig/name="%s"\n' "$game" > "$project/$game/project.godot"
done
run() {
	echo "== $1: ${*:2}"
	timeout 120 "$godot" --headless --path "$project/$1" -s "res://$2" -- "${@:3}"
}
run cards tests.gd res://plain/fight.gd
run cards tests.gd res://on_resolver/fight.gd
run cards diff.gd res://plain/fight.gd res://on_resolver/fight.gd
run cards round2/tests.gd res://round2/plain/fight.gd
run cards round2/tests.gd res://round2/on_resolver/fight.gd
run cards round2/diff.gd res://round2/plain/fight.gd res://round2/on_resolver/fight.gd
run tactics tests.gd res://plain/battle.gd
run tactics tests.gd res://on_resolver/battle.gd

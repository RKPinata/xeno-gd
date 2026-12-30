#!/usr/bin/env bash
# Puts an experiment together with the addon in a temporary project and runs it.
#   GODOT=/path/to/godot experiments/run.sh sync_each|native|crowd
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
godot="${GODOT:-godot}"
project="$(mktemp -d)"
trap 'rm -rf "$project"' EXIT
mkdir "$project/addons"
cp -r "$here/../addons/xeno" "$project/addons/"
printf 'config_version=5\n[application]\nconfig/name="experiment"\n' > "$project/project.godot"

case "${1:-}" in
	sync_each)
		cp "$here/sync_each/addon/reactive_each.gd" "$project/addons/xeno/"
		patch -s "$project/addons/xeno/x.gd" "$here/sync_each/addon/x.gd.patch"
		cp -r "$here/sync_each/demo" "$project/"
		scripts="demo/show_rows demo/random_lists demo/random_sorting demo/compare_panels demo/bench" ;;
	native)
		cargo build --release --manifest-path "$here/native/Cargo.toml"
		cp "$here"/native/project/* "$here/native/target/release/libxeno_native.so" "$project/"
		scripts="check verify bench" ;;
	crowd)
		cp "$here"/crowd/*.gd "$project/"
		scripts="run" ;;
	*)
		echo "Usage: GODOT=/path/to/godot $0 sync_each|native|crowd" >&2
		exit 1 ;;
esac

"$godot" --headless --path "$project" --import > /dev/null 2>&1 || true
for script in $scripts; do
	echo "== $script"
	"$godot" --headless --path "$project" -s "res://$script.gd"
done

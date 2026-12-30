#!/usr/bin/env bash
# Puts an experiment together with the addon in a temporary project and runs it.
#   GODOT=/path/to/godot experiments/run.sh sync_each|native|blood|crowd
# blood also needs the compiler: BLOOD=/path/to/blood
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
		scripts="check edge same verify bench" ;;
	blood)
		# The same scripts as for the Rust core.
		(cd "$here/blood" && "${BLOOD:-blood}" build xeno_native --release --emit cdylib -o "$project/libxeno_blood.so")
		cp "$here"/native/project/*.gd "$here/blood/xeno_blood.gdextension" "$project/"
		scripts="check edge same verify bench" ;;
	crowd)
		cp "$here"/crowd/*.gd "$project/"
		scripts="run" ;;
	*)
		echo "Usage: GODOT=/path/to/godot $0 sync_each|native|blood|crowd" >&2
		exit 1 ;;
esac

# Godot 4.7.2 aborts at the end of the first headless import of a new extension that registers a
# class, in any language. The import itself is done by then.
"$godot" --headless --path "$project" --import > /dev/null 2>&1 || true
for script in $scripts; do
	echo "== $script"
	# A script error can keep a script from reaching quit().
	timeout 120 "$godot" --headless --path "$project" -s "res://$script.gd"
done

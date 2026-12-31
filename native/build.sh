#!/usr/bin/env bash
# Builds the native addon for the machine this runs on, or for the web, as OUT/addons/xeno.
#   native/build.sh OUT [web]
# Needs the Blood compiler, on PATH or as BLOOD=/path/to/blood, and Clang 16 or newer. The web also
# needs LLD and LLVM's tools, of the same version as Clang.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$1/addons/xeno"
out="$(cd "$1/addons/xeno" && pwd)"
blood="$(command -v "${BLOOD:-blood}")"

case "${2:-$(uname -sm)}" in
	web) library=libxeno_core.web.wasm32.wasm ;;
	"Linux x86_64") library=libxeno_core.linux.x86_64.so ;;
	"Linux aarch64") library=libxeno_core.linux.arm64.so ;;
	"Darwin arm64") library=libxeno_core.macos.arm64.dylib ;;
	MINGW*x86_64 | MSYS*x86_64) library=xeno_core.windows.x86_64.dll ;;
	*) echo "Not set up for $(uname -sm)" >&2; exit 1 ;;
esac

# Blood would use the newest instructions by default. Players have older machines.
case "$library" in *x86_64*) export BLOOD_CPU="${BLOOD_CPU:-x86-64-v2}" ;; esac
export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-15.0}"

# Not straight to the addon: Windows adds files that nobody needs.
mkdir -p "$here/target/library"
target=()
if [ "${2:-}" = web ]; then
	export BLOOD_WASM_LD="$here/web/link.sh"
	target=(--target wasm32-unknown)
fi
(cd "$here" && "$blood" build xeno_core --release --lto full --emit cdylib ${target[@]+"${target[@]}"} -o "target/library/$library")
cp "$here/target/library/$library" "$out/"
cp "$here"/addon/* "$out/"
# Written on top of X alone, so both versions share it.
cp "$here"/../addons/xeno/{LICENSE,reactive_each.gd} "$out/"
# The same ids as in the GDScript version, so that switching changes nothing in a project.
cp "$here"/../addons/xeno/{x,reactive_runtime,reactive_each}.gd.uid "$out/"
# Parts of Blood's own library end up in ours.
licenses="$(dirname "$blood")"
[ -f "$licenses/LICENSE" ] || licenses="$(dirname "$licenses")"  # On Windows, blood.exe is in bin/.
cat "$licenses/LICENSE" "$licenses/THIRD-PARTY-NOTICES.md" "$licenses/UNICODE-LICENSE.txt" > "$out/LICENSE-blood.txt"

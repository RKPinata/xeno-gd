#!/usr/bin/env bash
# Builds the core for the machine this runs on, for the web, or on Linux for macOS, and puts it in
# addons/xeno.
#   native/build.sh [web | macos]
# Needs the Blood compiler, on PATH or as BLOOD=/path/to/blood, and Clang 16 or newer. The web and
# macOS also need LLD, and the web LLVM's tools, of the same version as Clang.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$here/../addons/xeno"
blood="$(command -v "${BLOOD:-blood}")"

case "${1:-$(uname -sm)}" in
	web) library=libxeno_core.web.wasm32.wasm ;;
	"Linux x86_64") library=libxeno_core.linux.x86_64.so ;;
	"Linux aarch64") library=libxeno_core.linux.arm64.so ;;
	"Darwin arm64" | macos) library=libxeno_core.macos.arm64.dylib ;;
	MINGW*x86_64 | MSYS*x86_64) library=xeno_core.windows.x86_64.dll ;;
	*) echo "Not set up for ${1:-$(uname -sm)}" >&2; exit 1 ;;
esac

# Blood would use the newest instructions by default. Players have older machines.
case "$library" in *x86_64*) export BLOOD_CPU="${BLOOD_CPU:-x86-64-v2}" ;; esac
export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-15.0}"
target=()
if [ "${1:-}" = web ]; then
	export BLOOD_WASM_LD="$here/web/link.sh"
	target=(--target wasm32-unknown)
elif [ "${1:-}" = macos ]; then
	export BLOOD_CC="$here/macos/macos-clang"
	target=(--target aarch64-apple-darwin)
fi

# Not straight to the addon: Windows adds files that nobody needs.
mkdir -p "$here/target/library"
(cd "$here" && "$blood" build xeno_core --release --lto full --emit cdylib ${target[@]+"${target[@]}"} -o "target/library/$library")
cp "$here/target/library/$library" "$out/"
# Parts of Blood's own library end up in ours.
licenses="$(dirname "$blood")"
[ -f "$licenses/LICENSE" ] || licenses="$(dirname "$licenses")"  # On Windows, blood.exe is in bin/.
cat "$licenses/LICENSE" "$licenses/THIRD-PARTY-NOTICES.md" "$licenses/UNICODE-LICENSE.txt" > "$out/LICENSE-blood.txt"

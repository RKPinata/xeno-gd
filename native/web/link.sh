#!/usr/bin/env bash
# Links xeno for the web. Blood calls this as its linker: see build.sh.
# Blood would make a program with memory of its own. Godot loads libraries into its own memory, which
# the linker calls a shared library, and Emscripten a side module.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tool() { "${CC:-clang}" -print-prog-name="$1"; }
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT

flags=() objects=() out=
while [ $# -gt 0 ]; do
	case "$1" in
		@*) while IFS= read -r object; do objects+=("$object"); done < <(xargs -n 1 < "${1#@}") ;;
		-o) out="$2"; shift ;;
		--rsp-quoting=* | --stack-first | --export-memory) ;;
		-z) case "$2" in stack-size=*) ;; *) flags+=(-z "$2") ;; esac; shift ;;
		*) flags+=("$1") ;;
	esac
	shift
done

# Blood's allocator, which would write over Godot's memory. Without it, these are imported.
own=(malloc free calloc realloc posix_memalign blood_alloc blood_free)
for i in "${!objects[@]}"; do
	if "$(tool llvm-nm)" --defined-only "${objects[$i]}" 2> /dev/null | grep -q ' malloc$'; then
		"$(tool llvm-extract)" -delete "${own[@]/#/--func=}" "${objects[$i]}" -o "$work/runtime.o"
		objects[$i]="$work/runtime.o"
	fi
done
[ -f "$work/runtime.o" ] || { echo "Blood's allocator is not where it was. See native/web/link.sh" >&2; exit 1; }

"${CC:-clang}" --target=wasm32-unknown-emscripten -fPIC -O2 -c "$here/godot.c" -o "$work/godot.o"
objects+=("$work/godot.o")
flags+=(--export=xeno_init)

# A library may miss anything, and only fails when it needs that. So link a program first, which may not,
# except for what Godot has.
printf '%s\n' malloc free calloc realloc posix_memalign > "$work/godots"
"$(tool wasm-ld)" "${flags[@]}" --allow-undefined-file="$work/godots" -o "$work/program.wasm" "${objects[@]}"
"$(tool wasm-ld)" "${flags[@]}" --experimental-pic --shared -o "$out" "${objects[@]}"

# If Blood ever gets memory in another way, this is where to notice.
if "$(tool llvm-objdump)" -d "$out" | grep -q 'memory\.grow'; then
	echo "Blood still takes memory by itself. See native/web/link.sh" >&2; exit 1
fi

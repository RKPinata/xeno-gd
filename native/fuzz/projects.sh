#!/usr/bin/env bash
# Makes the projects that the fuzzers and checks run in.
#   GODOT=/path/to/godot native/fuzz/projects.sh ADDON DIR
# ADDON is what build.sh made. Makes DIR/native, DIR/gdscript for compare.py and DIR/prompt for more.py.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
[ ! -e "$2" ] || { echo "$2 exists already" >&2; exit 1; }

for name in native gdscript prompt; do
	project="$2/$name"
	mkdir -p "$project/addons" "$project/tools"
	if [ $name = native ]; then cp -r "$1/addons/xeno" "$project/addons/"; else cp -r "$root/addons/xeno" "$project/addons/"; fi
	cp -r "$root/tools/fuzz" "$project/tools/"
	cp "$here"/*.gd "$project/tools/fuzz/"
	grep -v "^run/main_scene\|^config/icon" "$root/project.godot" > "$project/project.godot"
	[ $name = native ] || cp "$here/usage_gdscript.gd" "$project/tools/fuzz/usage.gd"
	rm "$project/tools/fuzz/usage_gdscript.gd"
done

# In DIR/prompt, a listener's callback is freed as soon as the listener is stopped, like in the
# native core. As it is, `listener.fn.is_valid()` leaves a copy on the stack of _run_if_dirty().
python3 - "$2/prompt/addons/xeno/reactive_runtime.gd" <<'P'
import sys
text = open(sys.argv[1]).read()
for old, new in [("if listener.active and not listener.fn.is_valid():", "if listener.active and not _can_call(listener):"),
                 ("func _execute(listener", "static func _can_call(listener: ReactiveListener) -> bool:\n\treturn listener.fn.is_valid()\n\n\nfunc _execute(listener")]:
    assert text.count(old) == 1
    text = text.replace(old, new)
open(sys.argv[1], "w").write(text)
P

# The first import with the native addon can end in a crash: see test.sh.
for name in native gdscript prompt; do
	for _ in 1 2; do "${GODOT:-godot}" --headless --path "$2/$name" --import > /dev/null 2>&1 || true; done
done

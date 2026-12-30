#!/usr/bin/env python3
"""Compare the native core, the GDScript addon and alien-signals on the same random programs.

  python3 fuzz/compare.py NATIVE GDSCRIPT --seeds 1-40
  python3 fuzz/compare.py NATIVE GDSCRIPT --seeds 41-60 --flat --values string

projects.sh makes NATIVE and GDSCRIPT: DIR/native and DIR/gdscript. GODOT_PATH as
for tools/fuzz/fuzz.py. Where the two addons agree with each other but not with
alien-signals, the difference is xeno's own and is listed apart. Exits with 1 if the native core differs from the
GDScript addon in anything, or leaks.
"""

import argparse
import importlib.util
import json
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import os


def load(project: str):
    """The fuzz.py of a project, which runs that project."""
    folder = Path(project).resolve() / "tools" / "fuzz"
    sys.path.insert(0, str(folder))
    spec = importlib.util.spec_from_file_location("fuzz_" + folder.parent.parent.name, folder / "fuzz.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    module.WORK.mkdir(exist_ok=True)
    (module.WORK / ".gdignore").touch()
    return module


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("native")
    parser.add_argument("gdscript")
    parser.add_argument("--seeds", default="1-4")
    parser.add_argument("--count", type=int, default=1000)
    parser.add_argument("--flat", action="store_true")
    parser.add_argument("--values", default="int", choices=["int", "string", "object"])
    parser.add_argument("--jobs", type=int, default=2)
    args = parser.parse_args()
    os.environ["XENO_FUZZ_VALUES"] = args.values
    native, gdscript = load(args.native), load(args.gdscript)
    library = native.upstream(patched=True)
    first, _, last = args.seeds.partition("-")
    seeds = range(int(first), int(last or first) + 1)

    def one(seed: int):
        programs = native.generate(seed, args.count, args.flat)
        name = f"seed{seed}"
        ours = native.execute(library, programs, name)
        theirs = gdscript.execute(library, programs, name)
        raw = [json.loads((m.WORK / f"{name}.gd.json").read_text()) for m in (native, gdscript)]
        for m in (native, gdscript):
            for file in m.WORK.glob(f"{name}.*.json"):
                file.unlink()
        return seed, ours, theirs, raw

    failures, shared, compared, waiting = [], [], 0, 0
    with ThreadPoolExecutor(args.jobs) as pool:
        for seed, ours, theirs, (a, b) in pool.map(one, seeds):
            for i in range(args.count):
                compared += 1
                waiting += a[i]["queued"] > 0
                if a[i] != b[i]:
                    failures.append(f"{seed}:{i}  native and GDScript differ; {a[i]['problems']} {b[i]['problems']}")
                elif ours[i]["problems"]:
                    (shared if ours[i]["problems"] == theirs[i]["problems"] == ["traces differ"] else failures).append(
                        f"{seed}:{i}  {'; '.join(ours[i]['problems'])}")
    for line in failures[:20]:
        print("  FAIL ", line)
    for line in shared:
        print("  both addons differ from alien-signals:", line)
    print(f"compare: {compared} programs (seeds {args.seeds}, flat={args.flat}, {args.values}), {len(failures)} failures, "
          f"{len(shared)} where both addons differ from alien-signals, {waiting} ended with a queued listener")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())

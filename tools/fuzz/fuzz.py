#!/usr/bin/env python3
"""Compare xeno with alien-signals on random programs.

  python3 tools/fuzz/fuzz.py                          # expect no differences
  python3 tools/fuzz/fuzz.py --seeds 100-139          # more, and different ones
  python3 tools/fuzz/fuzz.py --values object          # states that hold objects, or string
  python3 tools/fuzz/fuzz.py --shrink 103:57          # simplify program 57 of seed 103

By default alien-signals is patched with the deliberate differences in patches/.
With --unpatched it is not. Combined with --flat, which leaves out nested effects
and stopping from inside callbacks, about 8 programs in 100 differ, nearly all for
the reason under "No effect goes deaf" in README.md.

Needs Godot (GODOT_PATH, or `godot` on PATH), Node.js, npm and git, and the core that
native/build.sh makes. Exits with 1 if anything differs, crashes, leaks or is stale.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tarfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from generate import generate, shrunk

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
WORK = HERE / ".work"
UPSTREAM = "alien-signals@3.2.1"
RELEASE_PATCH, DIFFERENCES_PATCH = sorted((HERE / "patches").glob("*.patch"))


def tool(name: str, env: str = "") -> str:
    path = os.environ.get(env) or shutil.which(name)
    if not path:
        sys.exit(f"fuzz: {name} not found" + (f"; put it on PATH or set {env}" if env else ""))
    return path


def upstream(patched: bool) -> Path:
    """Download alien-signals and return its patched or unpatched entry point."""
    target = WORK / ("patched" if patched else "unpatched")
    shutil.rmtree(target, ignore_errors=True)
    archive = next(WORK.glob("alien-signals-*.tgz"), None)
    if archive is None:
        subprocess.run([tool("npm"), "pack", UPSTREAM, "--silent"], cwd=WORK, check=True,
                       stdout=subprocess.DEVNULL)
        archive = next(WORK.glob("alien-signals-*.tgz"))
    with tarfile.open(archive) as tar:
        tar.extractall(target, filter="data")
    source = target / "package" / "esm"
    for patch in [RELEASE_PATCH] + ([DIFFERENCES_PATCH] if patched else []):
        # Its own repository, or git would skip files that ours ignores.
        subprocess.run([tool("git"), "init", "-q"], cwd=source, check=True)
        subprocess.run([tool("git"), "apply", str(patch)], cwd=source, check=True)
    return source / "index.mjs"


def execute(library: Path, programs: list[dict], name: str) -> list[dict]:
    """Run programs on both sides and return one result per program."""
    files = {kind: WORK / f"{name}.{kind}.json" for kind in ("programs", "js", "gd")}
    files["programs"].write_text(json.dumps(programs))
    files["gd"].unlink(missing_ok=True)
    subprocess.run([tool("node"), str(HERE / "run.mjs"), str(library), str(files["programs"]),
                    str(files["js"])], check=True)
    godot = subprocess.run(
        [tool("godot", "GODOT_PATH"), "--headless", "--path", str(ROOT), "-s",
         "res://tools/fuzz/run.gd", "--", str(files["programs"]), str(files["gd"])],
        capture_output=True, text=True, timeout=300)
    if not files["gd"].exists():
        sys.exit(f"fuzz: Godot failed\n{godot.stdout}{godot.stderr}")
    results = []
    for theirs, ours in zip(json.loads(files["js"].read_text()),
                            json.loads(files["gd"].read_text()), strict=True):
        problems = list(ours["problems"])
        if "crash" in theirs:
            problems.append(f"alien-signals crashed: {theirs['crash']}")
        elif theirs["log"] != ours["log"]:
            problems.append("traces differ")
        results.append({"problems": problems, "js": theirs.get("log"), "gd": ours["log"]})
    return results


def shrink(library: Path, program: dict) -> None:
    """Greedily simplify a program for as long as it shows the same kind of problem."""
    def kinds(result: dict) -> set[str]:
        return {"".join(c for c in p if not c.isdigit()) for p in result["problems"]}

    result = execute(library, [program], "shrink")[0]
    wanted = kinds(result)
    if not wanted:
        sys.exit("fuzz: nothing wrong with this program")
    while candidates := shrunk(program)[:400]:
        results = execute(library, candidates, "shrink")
        better = next((i for i, r in enumerate(results) if wanted & kinds(r)), None)
        if better is None:
            break
        program, result = candidates[better], results[better]
    print(json.dumps(program, indent=1))
    print("\n".join(result["problems"]))
    print(f"alien-signals: {result['js']}\nthis port:     {result['gd']}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--seeds", default="1-4", help="a seed, or a range such as 1-4 (default)")
    parser.add_argument("--count", type=int, default=1000, help="programs per seed")
    parser.add_argument("--flat", action="store_true", help="only programs that never stop a running effect")
    parser.add_argument("--values", default="int", choices=["int", "string", "object"],
                        help="what the states hold: numbers, or things that the core has to copy and free")
    parser.add_argument("--unpatched", action="store_true", help="compare with alien-signals as it is")
    parser.add_argument("--shrink", metavar="SEED:INDEX", help="simplify one program that differs")
    args = parser.parse_args()
    os.environ["XENO_FUZZ_VALUES"] = args.values

    WORK.mkdir(exist_ok=True)
    (WORK / ".gdignore").touch()
    library = upstream(patched=not args.unpatched)
    if args.shrink:
        seed, index = map(int, args.shrink.split(":"))
        shrink(library, generate(seed, index + 1, args.flat)[index])
        return 0

    first, _, last = args.seeds.partition("-")
    seeds = range(int(first), int(last or first) + 1)
    with ThreadPoolExecutor(max(1, (os.cpu_count() or 2) - 1)) as pool:
        runs = pool.map(lambda s: execute(library, generate(s, args.count, args.flat), f"seed{s}"), seeds)
        failures = [(s, i, r) for s, results in zip(seeds, runs)
                    for i, r in enumerate(results) if r["problems"]]
    for seed, index, result in failures[:20]:
        print(f"  {seed}:{index}  {'; '.join(result['problems'])}")
    print(f"fuzz: {len(seeds) * args.count} programs, {len(failures)} with problems")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())

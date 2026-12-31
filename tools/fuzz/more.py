#!/usr/bin/env python3
"""Run random programs with what alien-signals does not have, and check that nothing leaks, crashes
or keeps running.

  python3 tools/fuzz/more.py                              # seeds 1-4, which also have to do what they did before
  python3 tools/fuzz/more.py --seeds 5-20 --values string
  python3 tools/fuzz/more.py --against ../before          # the same as a second checkout, with its core built
  python3 tools/fuzz/more.py --shrink 3:57 --against ../before
  python3 tools/fuzz/more.py --record                     # after changing what xeno does on purpose

more.json has fingerprints of what seeds 1-4 did. The first ones were made when a second xeno, in
GDScript, did exactly the same. The programs are those of generate.py with these actions mixed in:

  make C, made i, drop_made i     create, read and let go of a derived value; its getter may take
                                  no argument, an optional one, or too many
  hold i                          let the next callback capture a derived value, and nothing else
  drop_ref i k                    replace a ref by a new one
  drop_handle i                   let go of an effect or scope that has an owner
  run_scope i A                   run A in a scope that exists already
  open, close                     start_batch and end_batch, across steps
  active i [refs]                 read refs with another active sub
  mark i, mark_made i             mark_changed with a state or a derived value
  on_change S i n A C             with a callback that takes n arguments
  target A C, free_target i       an effect whose callback belongs to an object that gets freed
  owned i A C, free_owner i       effects that a node owns
  fail                            abort the running callback with a script error
  bad_effect n                    a callback that cannot be called
"""

import argparse
import hashlib
import json
import os
import resource
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from generate import HANDLES, Generator, shrunk

ROOT = Path(__file__).resolve().parents[2]
RECORDED = Path(__file__).with_name("more.json")
TIMEOUT = 60  # Seconds for one seed. A program that never ends also eats memory.


class More(Generator):
    def __init__(self, seed: int) -> None:
        super().__init__(seed, flat=False)

    def program(self) -> dict:
        self.count = 0
        return {**super().program(), "look": self.chance(0.5)}

    def definition(self, depth: int, computeds: int) -> dict:
        impure = self.chance(0.3)
        return {"previous": self.chance(0.3), "modulo": self.rnd.randint(1, 5),
                "shape": self.rnd.choices(["", "plain", "optional", "wrong"], [10, 5, 3, 1])[0],
                "body": self.body(depth, computeds, write=0.08 if impure else 0, nest=impure)}

    def handle(self) -> int:
        return self.rnd.randrange(HANDLES)

    def callback(self, depth: int, computeds: int) -> list:
        return self.effect(depth, computeds)[1:]

    def more(self, depth: int, computeds: int, effects: bool, **kw) -> list:
        kinds = {"made": 30, "drop_made": 5, "hold": 6, "drop_ref": 3, "active": 3, "mark": 3, "mark_made": 3, "fail": 2, "close": 4}
        if effects:
            kinds |= {"make": 12, "drop_handle": 6, "open": 3, "free_target": 3, "free_owner": 2, "run_scope": 8,
                      "on_change": 10, "target": 5, "owned": 5, "bad_effect": 1}
        kind = self.rnd.choices(list(kinds), list(kinds.values()))[0]
        inner = max(depth - 1, 0)
        if kind == "make":
            return [kind, self.definition(inner, computeds)]
        if kind == "drop_ref":
            return [kind, self.ref(), self.rnd.randrange(7)]
        if kind == "run_scope":
            return [kind, self.handle(), self.body(inner, computeds, **kw)]
        if kind == "active":
            return [kind, self.handle(), [self.ref() for _ in range(self.rnd.randint(0, 3))]]
        if kind == "mark":
            return [kind, self.ref()]
        if kind == "on_change":
            source = self.rnd.choice(["ref", "computed", "getter"])
            if source == "computed" and not computeds:
                source = "ref"
            what = {"ref": self.ref, "computed": lambda: self.rnd.randrange(computeds),
                    "getter": lambda: self.definition(0, computeds)}[source]()
            return [kind, source, what, self.rnd.randrange(3), *self.callback(inner, computeds)]
        if kind == "target":
            return [kind, *self.callback(inner, computeds)]
        if kind == "owned":
            return [kind, self.handle(), *self.callback(inner, computeds)]
        if kind == "bad_effect":
            return [kind, self.rnd.randrange(3)]
        if kind in ("open", "close", "fail"):
            return [kind]
        return [kind, self.handle()]

    def step(self, count: int) -> list:
        if self.chance(0.4):
            return self.more(3, count, True, write=0.1, nest=True, in_effect=True)
        return super().step(count)

    def action(self, depth: int, computeds: int, write: float = 0, nest: bool = False,
               in_effect: bool = False) -> list:
        kw = {"write": write, "nest": nest, "in_effect": in_effect}
        if self.chance(0.2):
            return self.more(depth, computeds, nest and depth > 0, **kw)
        return super().action(depth, computeds, **kw)


def programs(seed: int, count: int) -> list[dict]:
    generator = More(seed)
    return [generator.program() for _ in range(count)]


def execute(project: str, batch: list[dict], name: str) -> list[dict]:
    """Traces, with None for the program that crashed and those behind it."""
    work = Path(project).resolve() / "tools" / "fuzz" / ".work"
    work.mkdir(exist_ok=True)
    (work / ".gdignore").touch()
    source, target = work / f"{name}.programs.json", work / f"{name}.gd.json"
    source.write_text(json.dumps(batch))
    target.unlink(missing_ok=True)
    try:
        done = subprocess.run([os.environ.get("GODOT_PATH", "godot"), "--headless", "--path", project, "-s", "res://tools/fuzz/more.gd",
                               "--", str(source), str(target)], capture_output=True, text=True, timeout=TIMEOUT,
                              preexec_fn=lambda: resource.setrlimit(resource.RLIMIT_AS, (3 << 30, 3 << 30)))
        why = " ".join((done.stdout + done.stderr).split())[-300:]
    except subprocess.TimeoutExpired:
        why = "timeout"
    if not target.exists():
        return [{"log": "crash", "problems": [f"crash of all {len(batch)} programs: {why}"], "queued": 0}] * len(batch)
    result = json.loads(target.read_text())
    source.unlink()
    target.unlink()
    return result


def check(projects: list[str], batch: list[dict], name: str) -> tuple[list[str], str]:
    """What is wrong with each program: its own problems, and whether two projects differ. And a
    fingerprint of everything that happened."""
    runs = [execute(project, batch, name) for project in projects]
    out = []
    for results in zip(*runs, strict=True):
        found = [p for result in results for p in result["problems"]]
        if any((r["log"], r["queued"]) != (results[0]["log"], results[0]["queued"]) for r in results):
            found.append("traces differ")
        out.append("; ".join(found))
    return out, hashlib.sha256("\n".join(r["log"] for r in runs[0]).encode()).hexdigest()[:16]


def kind(problem: str) -> set[str]:
    return {"".join(c for c in part if not c.isdigit())[:40] for part in problem.split("; ") if part}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--against", metavar="PROJECT")
    parser.add_argument("--seeds", default="1-4")
    parser.add_argument("--count", type=int, default=1000)
    parser.add_argument("--values", default="int", choices=["int", "string", "object"])
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--shrink", metavar="SEED:INDEX")
    parser.add_argument("--record", action="store_true")
    args = parser.parse_args()
    os.environ["XENO_FUZZ_VALUES"] = args.values
    projects = [str(ROOT)] + ([args.against] if args.against else [])
    if args.shrink:
        seed, index = map(int, args.shrink.split(":"))
        program = programs(seed, index + 1)[index]
        problem = check(projects, [program], f"shrink{os.getpid()}")[0][0]
        wanted = kind(problem)
        while wanted and (candidates := shrunk(program)[:400]):
            results = check(projects, candidates, f"shrink{os.getpid()}")[0]
            better = next((i for i, r in enumerate(results) if wanted & kind(r)), None)
            if better is None:
                break
            program, problem = candidates[better], results[better]
        print(json.dumps(program), "\n" + problem)
        for project in projects:
            print(execute(project, [program], f"shrink{os.getpid()}")[0]["log"])
        return 0

    first, _, last = args.seeds.partition("-")
    seeds = range(int(first), int(last or first) + 1)
    recorded = json.loads(RECORDED.read_text()) if RECORDED.exists() else {}
    failures = []
    with ThreadPoolExecutor(args.jobs) as pool:
        runs = pool.map(lambda s: check(projects, programs(s, args.count), f"more{s}"), seeds)
        for seed, (results, mark) in zip(seeds, runs):
            failures += [f"{seed}:{i}  {r}" for i, r in enumerate(results) if r]
            key = f"{seed} {args.values} {args.count}"
            if args.record:
                recorded[key] = mark
            elif recorded.get(key, mark) != mark:
                failures.append(f"{seed}  does something else than before. To find out what, use --against")
    if args.record:
        RECORDED.write_text(json.dumps(recorded, indent=1, sort_keys=True) + "\n")
    for line in failures[:12]:
        print("  ", line[:400])
    print(f"more: {len(seeds) * args.count} programs (seeds {args.seeds}, {args.values}), {len(failures)} with problems")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())

"""Random reactive programs. Only the seed decides what comes out.

A program is {"refs": int, "computeds": [...], "steps": [action, ...]}. An action
is a list that starts with its name. Both runners give each callback a running
sum, `acc`, which reads add to and writes derive from, so that a wrong value
anywhere shows up in the trace.

  read i            acc += ref i
  computed i        acc += computed i
  if i A B          run A if ref i is odd, else B
  write i k         ref i = (acc + k) % 7
  effect A C        create an effect that runs A; its cleanup runs C (or null)
  scope A           create an effect scope that runs A
  batch A           run A in a batch
  untracked A       run A untracked
  trigger [i, j]    trigger refs i and j
  recurse           let the running effect be re-triggered by its own writes
  stop i            stop the i-th effect or scope created so far (modulo)
"""

from __future__ import annotations

import random

HANDLES = 50


class Generator:
    def __init__(self, seed: int, flat: bool) -> None:
        self.rnd = random.Random(seed)
        self.flat = flat  # No nested effects, no stopping from inside callbacks.

    def program(self) -> dict:
        self.refs = self.rnd.randint(1, 4)
        count = self.rnd.randint(0, 5)
        impure = self.chance(0.3)
        computeds = [{
            "previous": self.chance(0.15),
            "modulo": self.rnd.randint(1, 5),  # Low, so results often repeat.
            "body": self.body(2, computeds=i, write=0.08 if impure else 0, nest=impure),
        } for i in range(count)]
        steps = [self.effect(3, count) for _ in range(2)]
        steps += [self.step(count) for _ in range(self.rnd.randint(2, 15))]
        return {"refs": self.refs, "computeds": computeds, "steps": steps}

    def chance(self, p: float) -> bool:
        return self.rnd.random() < p

    def ref(self) -> int:
        return self.rnd.randrange(self.refs)

    def effect(self, depth: int, computeds: int, **kw) -> list:
        kw = {"write": 0.1, "nest": True, "in_effect": True, **kw}
        cleanup = None
        if self.chance(0.5):
            cleanup = [] if self.chance(0.6) else self.body(
                max(0, min(depth - 1, 1)), computeds, write=0.1, nest=kw["nest"] and self.chance(0.2))
        return ["effect", self.body(depth, computeds, **kw), cleanup]

    def step(self, count: int) -> list:
        kind = self.rnd.choices(
            ["effect", "write", "computed", "stop", "batch", "trigger", "scope"],
            [25, 40, 10, 7, 10, 4, 4])[0]
        if kind == "effect":
            return self.effect(3, count)
        if kind == "computed" and count:
            return ["computed", self.rnd.randrange(count)]
        if kind == "stop":
            return ["stop", self.rnd.randrange(HANDLES)]
        if kind == "batch":
            return ["batch", self.body(2, count, write=0.3, nest=True)]
        if kind == "trigger":
            return ["trigger", [self.ref(), self.ref()]]
        if kind == "scope":
            return ["scope", self.body(2, count, write=0.1, nest=True)]
        return ["write", self.ref(), self.rnd.randrange(7)]

    def body(self, depth: int, computeds: int, **kw) -> list:
        return [self.action(depth, computeds, **kw) for _ in range(self.rnd.randint(1, 4))]

    def action(self, depth: int, computeds: int, write: float = 0, nest: bool = False,
               in_effect: bool = False) -> list:
        kw = {"write": write, "nest": nest, "in_effect": in_effect}
        nest = nest and not self.flat
        p = self.rnd.random()
        if p < 0.33:
            return ["read", self.ref()]
        if p < 0.55 and computeds:
            return ["computed", self.rnd.randrange(computeds)]
        if p < 0.65 and depth:
            return ["if", self.ref(), self.body(depth - 1, computeds, **kw),
                    self.body(depth - 1, computeds, **kw)]
        if 0.65 <= p < 0.65 + write:
            return ["write", self.ref(), self.rnd.randrange(5)]
        if depth:
            q = self.rnd.random()
            if q < 0.40 and nest:
                return self.effect(depth - 1, computeds, **kw)
            if q < 0.50 and nest:
                return ["scope", self.body(depth - 1, computeds, **kw)]
            if q < 0.65:
                return ["batch", self.body(depth - 1, computeds, **kw)]
            if q < 0.80:
                return ["untracked", self.body(depth - 1, computeds, **kw)]
            if q < 0.88:
                return ["trigger", [self.ref(), self.ref()]]
            if q < 0.93 and in_effect:
                return ["recurse"]
            if not self.flat:
                return ["stop", self.rnd.randrange(HANDLES)]
        return ["read", self.ref()]


def generate(seed: int, count: int, flat: bool) -> list[dict]:
    generator = Generator(seed, flat)
    return [generator.program() for _ in range(count)]


def shrunk(program: dict) -> list[dict]:
    """Every program that is one simplification away, smallest first."""
    out: list[dict] = []

    def visit(actions: list, rebuild) -> None:
        for i, action in enumerate(actions):
            before, after = actions[:i], actions[i + 1:]
            out.append(rebuild(before + after))
            for k, part in enumerate(action):
                if not isinstance(part, list) or (part and not isinstance(part[0], list)):
                    continue
                out.append(rebuild(before + part + after))
                if action[0] == "effect" and k == 2:
                    out.append(rebuild(before + [[action[0], action[1], None]] + after))
                visit(part, lambda new, b=before, a=action, k=k, r=after, f=rebuild:
                      f(b + [a[:k] + [new] + a[k + 1:]] + r))

    visit(program["steps"], lambda new: {**program, "steps": new})
    for i, computed in enumerate(program["computeds"]):
        visit(computed["body"], lambda new, i=i, c=computed: {**program, "computeds": [
            {**c, "body": new} if j == i else other
            for j, other in enumerate(program["computeds"])]})
    return sorted(out, key=lambda p: len(str(p)))

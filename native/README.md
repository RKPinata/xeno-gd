# xeno native

The same xeno with a compiled core. You write the same GDScript; xeno's own work takes a fraction of the time.

**To install it,** replace the folder `addons/xeno` with the one from the `xeno-native` download, with the project closed. To go back, put the GDScript version in its place again. Never have both: they define the same classes.

| | GDScript version | Native version |
| --- | --- | --- |
| Runs on | Everything Godot runs on | 64-bit Windows and Linux, Linux on ARM, macOS 15 or later on Apple silicon |
| Godot | 4.5 or later | 4.5 or later |

Not on the web, phones or Macs with an Intel processor. Everything that works through `X` and the objects it returns behaves the same. Code that looks inside xeno does not: there is no `ReactiveLink` or `DerivedNode`, and links are numbers.

## Work on it

The core is written in [Blood](https://github.com/anomalyco/blood), an early language, so use the version in [`setup-blood`](../.github/actions/setup-blood/action.yml). You also need Clang 16 or newer.

```sh
native/build.sh native/build                       # makes native/build/addons/xeno for this machine
GODOT=/path/to/godot native/test.sh native/build   # runs xeno's own tests on it
```

| File | What it holds |
| --- | --- |
| `graph.blood` | The graph, and the parts of the algorithm that never run a script |
| `engine.blood` | The parts that do: getters, callbacks and cleanups |
| `system.blood` | `ReactiveSystem`, for primitives made by scripts |
| `godot.blood` | Calls into Godot |
| `classes.blood` | The classes that scripts see |
| `help.blood` | Their built-in help |
| `addon/` | The GDScript on top: `X`, and which node owns which listener |
| `examples/` | A tour of the API, and the example game's graph view for this version |

**How it stays safe:**

- While a script runs, the core has handed the graph back, so a callback can use xeno freely.
- After any call that may run a script, only indexes are kept, never what they pointed at. Slots are not reused until nothing runs.
- Values are let go of only after the graph was handed back, because that can run a script too.

# xeno native

The same xeno with a compiled core. You write the same GDScript; xeno's own work takes a fraction of the time.

**To install it,** replace the folder `addons/xeno` with the one from the `xeno-native` download, with the project closed. To go back, put the GDScript version in its place again. Never have both: they define the same classes.

| | GDScript version | Native version |
| --- | --- | --- |
| Runs on | Everything Godot runs on | 64-bit Windows and Linux, Linux on ARM, macOS 15 or later on Apple silicon |
| Godot | 4.5 or later | 4.5 or later |

Not on the web, phones or Macs with an Intel processor. Everything that works through `X` and the objects it returns behaves the same, except that the native version is stricter about the [type of a state](../docs/guide/state.md#give-the-value-a-type):

- Text written to a state that holds a number is an error. In the GDScript version, Godot has turned it into a number before xeno sees it.
- The editor completes `.value` for every state. In the GDScript version, it only does if you wrote the class down, as in `var health: ReactiveInt = X.state(100)`.

Code that looks inside xeno does not work the same: there is no `ReactiveLink` or `DerivedNode`, and links are numbers.

## Work on it

The core is written in [Blood](https://github.com/anomalyco/blood), an early language, so use exactly version [0.0.27](https://github.com/anomalyco/blood/releases/tag/v0.0.27). You also need Clang 16 or newer. CI only builds and tests the native version if you ask for it, see [below](#build-it-in-ci).

```sh
native/build.sh native/build                       # makes native/build/addons/xeno for this machine
GODOT=/path/to/godot native/test.sh native/build   # runs xeno's own tests on it
```

To check more than the tests do:

```sh
GODOT=/path/to/godot native/fuzz/projects.sh native/build /tmp/xeno     # three projects to compare
export GODOT_PATH=/path/to/godot                                       # and Node 22.18 or later
python3 native/fuzz/compare.py /tmp/xeno/native /tmp/xeno/gdscript     # random programs
python3 native/fuzz/more.py /tmp/xeno/native /tmp/xeno/prompt          # and with owners, errors and made values
GODOT=/path/to/godot native/checks/run.sh /tmp/xeno/native             # misuse, threads, long chains
```

| File | What it holds |
| --- | --- |
| `graph.blood` | The graph, and the parts of the algorithm that never run a script |
| `engine.blood` | The parts that do: getters, callbacks and cleanups |
| `system.blood` | `ReactiveSystem`, for primitives made by scripts |
| `godot.blood` | Calls into Godot |
| `classes.blood` | The classes that scripts see |
| `help.blood` | Their built-in help |
| `addon/` | The GDScript on top: `X`, and which node owns which listener. `reactive_each.gd`, for `X.sync_each`, is shared: `build.sh` copies it from `addons/xeno` |
| `fuzz/` | Runs random programs on both versions and compares everything that happens |
| `checks/` | Tries to break it |
| `examples/` | A tour of the API, and the example game's graph view for this version |

**How it stays safe:**

- While a script runs, the core has handed the graph back, so a callback can use xeno freely.
- After any call that may run a script, only indexes are kept, never what they pointed at. Slots are not reused until nothing runs.
- Values are let go of only after the graph was handed back, because that can run a script too.

## Build it in CI

CI skips the native version, so that small changes stay quick. To build and test it on every system:

- **In a pull request,** put `[native]` in the title, such as `[native] Faster writes`. It builds then, and again after each push. Take it out to stop that.
- **For any branch,** start the workflow by hand: `gh workflow run native.yml --ref my-branch`.
- **For a release,** push a tag such as `v0.1.0`. That also publishes the downloads.

The run has the finished addon as `xeno-native`, to try in a project. The Mac build can wait ten minutes or more for a free machine. You can merge without it.

# The core of xeno

The graph, and everything that runs on every read and write, is compiled. This page is for people who work on it. To use xeno, see the [Quick Start](../docs/guide/getting-started.md).

[How it works](../docs/guide/how-it-works.md) explains the algorithm, and the [fuzzer's notes](../tools/fuzz/README.md) say where it differs from alien-signals.

## Build it

The core is written in [Blood](https://github.com/anomalyco/blood), an early language, so use exactly version [0.0.27](https://github.com/anomalyco/blood/releases/tag/v0.0.27). You also need Clang 16 or newer.

```sh
native/build.sh   # makes the core for this machine, in addons/xeno
```

This takes about 5 seconds. Blood has to be on `PATH`, or pass it as `BLOOD=/path/to/blood`. What it makes is not committed.

## Check it

```sh
GODOT=/path/to/godot native/test.sh         # the tests
GODOT=/path/to/godot native/checks/run.sh   # tries to break the core: misuse, threads, long chains
export GODOT_PATH=/path/to/godot
python3 tools/fuzz/fuzz.py                  # random programs, compared with alien-signals
python3 tools/fuzz/more.py                  # and with owners, errors and made values
```

To run only some of the checks, add their names, such as `native/checks/run.sh threads deep`. The first comment in each says what it is about.

CI only runs [for a release](#release-it), so run these on your machine. To run the tests, both fuzzers and a few of the checks on Linux without a release, use `gh workflow run ci.yml --ref my-branch`. It runs those checks in the oldest Godot that xeno supports, because the tests need a newer one.

## Build it for macOS

A Mac builds its own core with `native/build.sh`. Linux can build it too, which a release does, because GitHub can take long to find a free Mac. This also needs LLD, of the same version as Clang:

```sh
native/build.sh macos
```

Linux has no part of macOS to link with, so [`macos/sdk`](macos/sdk/usr/lib/libSystem.tbd) lists what the core uses of it. If the linker misses a symbol, [`macos/macos-clang`](macos/macos-clang) says what to do.

## Build it for the web

This also needs LLD and LLVM's tools, of the same version as Clang.

```sh
native/build.sh web
```

To run the tests in a browser, build the core for your machine too, because Godot needs it for the export:

```sh
GODOT=/path/to/godot WEB_TEMPLATE=/path/to/web_dlink_nothreads_debug.zip native/web/test.sh
```

This needs Node.js, and Playwright with its Chromium. The template comes with Godot's export templates. It has to be the debug one, because the tests need `assert()`.

## Files

| File | What it holds |
| --- | --- |
| `graph.blood` | The graph, and the parts of the algorithm that never run a script |
| `engine.blood` | The parts that do: getters, callbacks and cleanups |
| `system.blood` | `ReactiveSystem`, for primitives made by scripts |
| `godot.blood` | Calls into Godot |
| `classes.blood` | The classes that scripts see |
| `help.blood` | Their built-in help |
| `web/` | What the web needs: `godot.c` and `link.sh` make the core use Godot's memory, and find the addresses of its functions. `test.sh` and `run.cjs` run the tests in a browser |
| `checks/` | Tries to break it |

The GDScript on top is in [`addons/xeno`](../addons/xeno): `x.gd` is the API, `reactive_runtime.gd` knows which node owns which effect, `reactive_each.gd` is `X.each`, and `update.gd` replaces the folder with a newer one.

**How it stays safe:**

- While a script runs, the core has handed the graph back, so a callback can use xeno freely.
- After any call that may run a script, only indexes are kept, never what they pointed at. Slots are not reused until nothing runs.
- Values are let go of only after the graph was handed back, because that can run a script too.
- If a check inside the core fails, xeno reports it and does nothing any more. On the web, the game stops.

## Release it

One machine cannot build the core for every system, so CI does. It builds, tests and packs all of them:

- **To publish,** put the new version and its date at the top of `CHANGELOG.md`, and the same version in `VERSION` in `x.gd`, in a pull request with `[release]` in its title, such as `[release] 0.3.0`. It builds then, and again after each push. Merging it builds once more, and makes the tag and the release.
- **Without `[release]`,** merging publishes nothing, so `main` can be ahead of the latest release.
- **To only try a branch,** start the workflow by hand, on GitHub under Actions, Release, "Run workflow", or with `gh workflow run release.yml --ref my-branch`.

The run has the finished addon as `xeno`, to try in a project. Only the test on a Mac, `macos`, can wait ten minutes or more for a free machine. Merging does not wait for it, so if the core changed, look at it first.

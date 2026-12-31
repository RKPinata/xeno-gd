# Contributing to xeno

Thank you for helping. Bug reports, documentation fixes and pull requests are all welcome. For a new feature, please open an issue first, so that we can agree on it before you spend time on it.

## Report a bug

Paste this into your coding agent, in the folder of your Godot project, and add what goes wrong:

```text
Report a problem with xeno, following skills/xeno-report/SKILL.md
in https://github.com/RKPinata/xeno-gd.
```

It finds out whether xeno or your code is the cause, and shows you the issue before it files one. The same works if nothing is broken, but xeno is awkward to use.

Or do it by hand: open an issue with the smallest script that shows the problem, what you expected, what happened, and your Godot version. Include any errors from the output panel.

## Set up

The repository root is a Godot project. It holds the addon, the example game, the tests and [GUT](https://github.com/bitwes/Gut), which runs them. The addon supports Godot 4.5 and later, but this version of GUT needs Godot 4.7.

The core of xeno is compiled, and the repository does not hold the result, so build it first. It is written in [Blood](https://github.com/anomalyco/blood), an early language, so use exactly version [0.0.27](https://github.com/anomalyco/blood/releases/tag/v0.0.27). You also need Clang 16 or newer. This puts the core for your machine in `addons/xeno`, and takes about 5 seconds:

```sh
native/build.sh
```

| Folder | What it holds |
| --- | --- |
| `addons/xeno/` | The addon, and all that users install |
| `native/` | The source of the core. Its [README](native/README.md) explains the files |
| `examples/` | The example game |
| `tests/` | The tests |
| `tools/` | The fuzzers, the benchmark, the test of the updater and the check for examples in the docs |
| `docs/` | The documentation website, built with [VitePress](https://vitepress.dev) |
| `experiments/` | Prototypes, and what we learned from them |

## Run the checks

```sh
# Imports the project and runs the tests
GODOT=/path/to/godot native/test.sh

# Compiles every GDScript example in the README and the docs
godot --headless --path . -s res://tools/docs/check_snippets.gd

# Updates xeno in a temporary project
GODOT=/path/to/godot python3 tools/update/test.py

# Compares xeno with a reference implementation on random programs. Needs Node.js, npm and git
python3 tools/fuzz/fuzz.py

# Random programs with owners, errors and made values. Checks that nothing leaks or keeps running
python3 tools/fuzz/more.py
```

CI does not run on every pull request, so run these yourself. It builds the core on Linux and runs the same checks [for a release](native/README.md#release-it), or when a maintainer starts it with `gh workflow run ci.yml --ref my-branch`. If you changed something in `native/`, also run [`native/checks/run.sh`](native/README.md#check-it) on your machine.

## Change the addon

- Before you change `graph.blood`, `engine.blood` or `reactive_runtime.gd`, read [How it works](docs/guide/how-it-works.md) and the [fuzzer's notes](tools/fuzz/README.md).
- Add a test that fails without your change. If the issue has a script that prints `FAIL`, turn that into the test. If you touched the algorithm, run the fuzzer with a few different `--seeds` too.
- Type everything. The project settings turn untyped declarations in `addons/` into errors.
- Document public functions with `##` comments, which Godot shows in the editor. For the classes of the core, the same text is in `native/help.blood`.

## Change the docs

```sh
cd docs
npm install
npm run dev     # a local site that reloads as you type
npm run build   # also fails on dead links
```

The Example page shows a recording of the example game. Run `npm run demo` before the build to make it playable, which needs Godot 4.7 with its web export templates, and the core for your machine and [for the web](native/README.md#build-it-for-the-web).

GDScript examples must compile. If one takes a name for granted, declare it in a comment above, which readers do not see:

````md
<!-- given: var health := X.state(100) -->
```gdscript
X.effect(
	func(): $Bar.value = health.value
)
```
````

As above, a one-line function in `X.effect` or `X.derived` gets a line of its own, so that it is easy to see what runs. Lines that are still too long wrap by themselves.

An example inside a list, as in the API reference, is indented with the list.

The logo, banner and icons are drawn by `docs/scripts/brand.mjs`. Change that and run `npm run brand`, rather than editing the images. `docs/brand/` holds every version as SVG and PNG, for use elsewhere.

### Write like the Vue docs

The website follows the style of the [Vue docs](https://vuejs.org/guide/introduction.html) and their [writing guide](https://github.com/vuejs/docs/blob/main/.github/contributing/writing-guide.md). A page walks the reader through a line of thought, rather than listing facts:

- **Start with the problem.** Show what the reader would do without the feature and where that falls short. Then bring in the feature.
- **Give a basic example early, and build on it.** Introduce one new thing at a time: "But what if the health changes before the tween is done?"
- **Say why.** Connect the facts with "because", "this means" and "however". If something goes wrong, show the wrong code first, then the code that works.
- **Use "we" to work through something together, and "you" for what the reader does.** Tell readers what they can skip.
- **Leave out filler,** and words such as "easy", "just" and "simply". What is simple to you may not be to them.
- **Use Title Case for headings, the Oxford comma, and a colon before a code block.** Keep to two `:::` boxes per page at most.

Guide pages are read from start to finish, so put corner cases late. The [API reference](docs/reference/api.md) is for looking things up: one sentence, then Type, Details, Example and See also.

Other pages link to headings. When you rename one, search for its old anchor, because the build checks links to pages but not to headings.

## Pull requests

Keep each one to a single change, and add a line to [CHANGELOG.md](CHANGELOG.md) if users will notice it. By contributing you agree that your work is released under the [MIT license](LICENSE).

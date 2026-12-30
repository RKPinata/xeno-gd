# Contributing to xeno

Thank you for helping. Bug reports, documentation fixes and pull requests are all welcome. For a new feature, please open an issue first, so that we can agree on it before you spend time on it.

## Report a bug

Open an issue with the smallest script that shows the problem, what you expected, what happened, and your Godot version. Include any errors from the output panel.

## Set up

The repository root is a Godot project. It holds the addon, the example game, the tests and [GUT](https://github.com/bitwes/Gut), which runs them. The addon supports Godot 4.5 and later, but this version of GUT needs Godot 4.7.

Import the project once:

```sh
godot --headless --path . --import
```

| Folder | What it holds |
| --- | --- |
| `addons/xeno/` | The addon, and all that users install |
| `examples/` | The example game |
| `tests/` | The tests |
| `tools/` | The fuzzer, the benchmark and the check for examples in the docs |
| `docs/` | The documentation website, built with [VitePress](https://vitepress.dev) |

## Run the checks

```sh
# The tests
godot --headless --path . -s res://addons/gut/gut_cmdln.gd -gexit

# Compiles every GDScript example in the README and the docs
godot --headless --path . -s res://tools/docs/check_snippets.gd

# Compares xeno with a reference implementation on random programs. Needs Node.js, npm and git
python3 tools/fuzz/fuzz.py
```

CI runs the same checks on every pull request. If you changed something in `native/`, put `[native]` in the title of the pull request to [build and test that too](native/README.md#build-it-in-ci).

## Change the addon

- Before you change `reactive_system.gd` or `reactive_runtime.gd`, read [How it works](docs/guide/how-it-works.md) and the [fuzzer's notes](tools/fuzz/README.md).
- Add a test that fails without your change. If you touched the algorithm, run the fuzzer with a few different `--seeds` too.
- Type everything. The project settings turn untyped declarations in `addons/` into errors.
- Document public functions with `##` comments, which Godot shows in the editor.

## Change the docs

```sh
cd docs
npm install
npm run dev     # a local site that reloads as you type
npm run build   # also fails on dead links
```

The Example page shows a recording of the example game. Run `npm run demo` before the build to make it playable, which needs Godot 4.7 with its web export templates.

GDScript examples must compile. If one takes a name for granted, declare it in a comment above, which readers do not see:

````md
<!-- given: var health := X.state(100) -->
```gdscript
X.sync(func(): $Bar.value = health.value)
```
````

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

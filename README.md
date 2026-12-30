<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/banner-dark.svg">
    <img src=".github/assets/banner.svg" alt="xeno: fine-grained reactivity for Godot 4" width="100%">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/RKPinata/xeno-gd/actions/workflows/ci.yml"><img src="https://github.com/RKPinata/xeno-gd/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/Godot-4.5%2B-10231f?logo=godotengine&logoColor=d7f04a" alt="Godot 4.5 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-10231f" alt="MIT license"></a>
</p>

<p align="center">
  <a href="https://xeno-gd.vercel.app/">Website</a> ·
  <a href="docs/guide/getting-started.md">Get started</a> ·
  <a href="docs/guide/introduction.md">Guide</a> ·
  <a href="docs/reference/api.md">API reference</a> ·
  <a href="docs/guide/recipes.md">Recipes</a> ·
  <a href="https://xeno-gd.vercel.app/examples.html">Play the example</a>
</p>

xeno keeps your scene in step with your game's state. You hold values in `X.state`, and the nodes that show them listen. When a value changes, what depends on it updates, and nothing else does.

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var is_dead := X.derived(func(): return health.value <= 0)

func take_damage(amount: int):
	health.value -= amount
```

The player does not know who shows its health. Each node that does listens for itself:

<!-- given: class Player extends Node: var health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	# Keeps the bar in sync with the health, starting now.
	X.sync(func(): value = player.health.value)
	# Runs only when the health changes.
	X.on_change(player.health, func(now, before): if now < before: $HurtSound.play())
```

You write GDScript. The core is native, with a pure GDScript version for everywhere else.

<p align="center">
  <a href="examples/"><img src=".github/assets/example.gif" alt="The example game: shooting X-shaped enemies on the left, while the reactive graph of the game lights up on the right" width="800"></a>
</p>
<p align="center"><em>The <a href="examples/">example game</a> draws its own reactive graph while you play.</em></p>

## Features

- **Automatic tracking.** A listener depends on whatever its latest run read. There is nothing to connect or disconnect.
- **Lazy, cached derived values.** They run when read, and only if a dependency changed. If the result is the same, nothing downstream runs.
- **Synchronous updates.** Listeners have run by the time a write returns. Group writes with `X.batch()`.
- **Cleanup with the scene tree.** Listeners stop when the node that owns them is freed.
- **Nothing to set up.** No autoload, no editor plugin, no dependencies.

## Install

Paste this into your coding agent, in the folder of your Godot project:

```text
Install xeno in this Godot project from https://github.com/RKPinata/xeno-gd, following its skills/xeno/SKILL.md.
```

Or do it by hand: download [`xeno-native.zip`](https://github.com/RKPinata/xeno-gd/releases/latest/download/xeno-native.zip) and unpack it in the folder of your project. The class `X` is then available in every script.

It needs Godot 4.5 or later. The [native version](native/README.md) runs on Windows, Linux and Macs with Apple silicon. For the web, phones and Intel Macs, use [`addons/xeno`](addons/xeno) from this repository instead: the same API, in pure GDScript.

## The basics

| | |
| --- | --- |
| [`X.state(value)`](docs/guide/state.md) | A value to read and write through `.value` |
| [`X.derived(getter)`](docs/guide/derived.md) | A value derived from others, read-only |
| [`X.sync(fn)`](docs/guide/sync.md) | Keeps something in sync: runs now, and again when something it read changes |
| [`X.on_change(source, callback)`](docs/guide/on-change.md) | Does something when a value changes, with the new and the old value |
| [`X.batch(fn)`](docs/guide/batching.md) | Holds listeners back until several writes are done |
| [`X.scope()`](docs/guide/scopes.md) | Groups listeners, to stop them together |

The [API reference](docs/reference/api.md) has the rest. It is also in the editor: press <kbd>F1</kbd> and search for `X`.

Two things to know before you start:

- **Listeners need an owner**, which stops them when it is freed. A listener finds its node by itself if its lambda uses `self`, a member or `$Path`. Otherwise pass one: `X.sync(fn, self)`. See [Lifetime and owners](docs/guide/lifetime.md).
- **Changes inside an array, dictionary or object go unnoticed.** Assign a new value, or call `X.mark_changed(state)`. See [State](docs/guide/state.md).

## When to use it

xeno suits UI and game state: HUDs, menus, inventories, settings. It runs on the main thread, and it is not meant for updating hundreds of entities every frame. [Performance](docs/guide/performance.md) has measurements, and [Errors and limits](docs/guide/errors-and-limits.md) lists what it cannot do.

## Documentation

The [website](https://xeno-gd.vercel.app/) has everything, with interactive diagrams. The same pages are in [`docs/`](docs/), readable here on GitHub. To run the website yourself:

```sh
cd docs
npm install
npm run dev
```

If you know Vue, [Coming from Vue](docs/guide/from-vue.md) maps the names. To see how it works inside, read [How it works](docs/guide/how-it-works.md).

## Contributing

Bug reports and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to run the tests and the fuzzer.

## License

[MIT](LICENSE).

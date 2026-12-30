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
  <a href="https://rkpinata.github.io/xeno-gd/">Website</a> ·
  <a href="docs/guide/getting-started.md">Get started</a> ·
  <a href="docs/guide/introduction.md">Guide</a> ·
  <a href="docs/reference/api.md">API reference</a> ·
  <a href="docs/guide/recipes.md">Recipes</a> ·
  <a href="https://rkpinata.github.io/xeno-gd/examples.html">Play the example</a>
</p>

xeno keeps your scene in step with your game's state. You hold values in **refs**, derive others with **computed**, and describe what follows from them in **effects**. When a value changes, the effects that read it run again, and nothing else does.

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.ref(100)
var is_dead := X.computed(func(): return health.value <= 0)

func take_damage(amount: int):
	health.value -= amount
```

The player does not know who shows its health. Each node that does listens for itself:

<!-- given: class Player extends Node: var health := X.ref(100); var is_dead := X.ref(false) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	# Runs now, and again whenever something it read changes.
	X.effect(func(): value = player.health.value)
	# Runs only when is_dead changes.
	X.watch(player.is_dead, func(dead): visible = not dead)
```

It is pure GDScript, with an API that Vue users will recognise.

<p align="center">
  <a href="examples/"><img src=".github/assets/example.gif" alt="The example game: shooting X-shaped enemies on the left, while the reactive graph of the game lights up on the right" width="800"></a>
</p>
<p align="center"><em>The <a href="examples/">example game</a> draws its own reactive graph while you play.</em></p>

## Features

- **Automatic tracking.** An effect depends on whatever its latest run read. There is nothing to connect or disconnect.
- **Lazy, cached computed values.** They run when read, and only if a dependency changed. If the result is the same, nothing downstream runs.
- **Synchronous updates.** Effects have run by the time a write returns. Group writes with `X.batch()`.
- **Cleanup with the scene tree.** Effects stop when the node that owns them is freed.
- **Nothing to set up.** No autoload, no editor plugin, no dependencies.

## Install

Copy [`addons/xeno`](addons/xeno) into your project's `addons/` folder. The class `X` is then available in every script.

Requires Godot 4.5 or later.

## The basics

| | |
| --- | --- |
| [`X.ref(value)`](docs/guide/refs.md) | A value to read and write through `.value` |
| [`X.computed(getter)`](docs/guide/computed.md) | A value derived from others, read-only |
| [`X.effect(fn)`](docs/guide/effects.md) | Runs now, and again when something it read changes |
| [`X.watch(source, callback)`](docs/guide/watchers.md) | Calls back with the new and the old value |
| [`X.batch(fn)`](docs/guide/batching.md) | Holds effects back until several writes are done |
| [`X.effect_scope()`](docs/guide/scopes.md) | Groups effects, to stop them together |

The [API reference](docs/reference/api.md) has the rest. It is also in the editor: press <kbd>F1</kbd> and search for `X`.

Two things to know before you start:

- **Effects need an owner**, which stops them when it is freed. An effect finds its node by itself if its lambda uses `self`, a member or `$Path`. Otherwise pass one: `X.effect(fn, self)`. See [Lifetime and owners](docs/guide/lifetime.md).
- **Changes inside an array, dictionary or object go unnoticed.** Assign a new value, or call `X.trigger(ref)`. See [Refs](docs/guide/refs.md).

## When to use it

xeno suits UI and game state: HUDs, menus, inventories, settings. It runs in GDScript on the main thread, so it is not meant for updating hundreds of entities every frame. [Performance](docs/guide/performance.md) has measurements, and [Errors and limits](docs/guide/errors-and-limits.md) lists what it cannot do.

## Documentation

The [website](https://rkpinata.github.io/xeno-gd/) has everything, with interactive diagrams. The same pages are in [`docs/`](docs/), readable here on GitHub. To run the website yourself:

```sh
cd docs
npm install
npm run dev
```

If you know Vue, start with [Coming from Vue](docs/guide/from-vue.md). To see how it works inside, read [How it works](docs/guide/how-it-works.md).

## Contributing

Bug reports and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to run the tests and the fuzzer.

## License

[MIT](LICENSE).

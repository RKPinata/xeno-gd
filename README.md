<a href="https://xeno-gd.vercel.app/">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/banner-dark.svg">
    <img src=".github/assets/banner.svg" alt="xeno" width="100%">
  </picture>
</a>

xeno is an addon for Godot 4. You write once what a health bar, a label or a menu shows, and it follows your game from then on, without a setter and a signal for every value. You write GDScript, and the core is native.

<p align="center">
  <a href="https://xeno-gd.vercel.app/"><b>Website</b></a> ·
  <a href="docs/guide/getting-started.md">Get started</a> ·
  <a href="docs/guide/introduction.md">Guide</a> ·
  <a href="docs/reference/api.md">API</a> ·
  <a href="docs/guide/recipes.md">Recipes</a> ·
  <a href="https://xeno-gd.vercel.app/examples.html">Play the example</a>
</p>

<p align="center">
  <a href="https://github.com/RKPinata/xeno-gd/actions/workflows/ci.yml"><img src="https://github.com/RKPinata/xeno-gd/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/Godot-4.5%2B-10231f?logo=godotengine&logoColor=d7f04a" alt="Godot 4.5 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-10231f" alt="MIT license"></a>
</p>

## Install

Paste this into your coding agent, in the folder of your Godot project:

```text
Install xeno in this Godot project from https://github.com/RKPinata/xeno-gd,
following its skills/xeno/SKILL.md.
```

Or do it by hand: download [`xeno.zip`](https://github.com/RKPinata/xeno-gd/releases/latest/download/xeno.zip) and unpack it in the folder of your project. The class `X` is then available in every script. There is no autoload and no editor plugin.

To update it later, run `godot --headless --path . -s addons/xeno/update.gd` there. [Update](docs/guide/getting-started.md#update) has the details.

It needs Godot 4.5 or later, and runs on Windows, Linux, Macs with Apple silicon and the web. For the web, [turn on one export option](docs/guide/getting-started.md#export-to-the-web). It does not run on phones or Intel Macs yet.

## What you stop writing

An enemy and its health bar, by hand:

```gdscript
# enemy.gd
class_name Enemy
extends Node2D

signal health_changed
signal max_health_changed

var health := 100:
	set(new_health):
		health = new_health
		health_changed.emit()
var max_health := 100:
	set(new_max):
		max_health = new_max
		max_health_changed.emit()
```

<!-- given: class Enemy extends Node: signal health_changed; signal max_health_changed; var health := 100; var max_health := 100 -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var enemy: Enemy

func _ready():
	enemy.health_changed.connect(_update)
	enemy.max_health_changed.connect(_update)
	_update()

func _update():
	value = 100.0 * enemy.health / enemy.max_health
```

The same enemy and the same bar with xeno:

```gdscript
# enemy.gd
class_name Enemy
extends Node2D

var health := X.state(100)
var max_health := X.state(100)
```

<!-- given: class Enemy extends Node: var health := X.state(100); var max_health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var enemy: Enemy

func _ready():
	X.effect(func(): value = 100.0 * enemy.health.value / enemy.max_health.value)
```

Reading a value is the connection. `X.effect` runs now, and again when something it read changes. When the bar is freed, it stops.

## The basics

| | |
| --- | --- |
| [`X.state(value)`](docs/guide/state.md) | A value to read and write through `.value` |
| [`X.derived(getter)`](docs/guide/derived.md) | A value derived from others, read-only |
| [`X.from(who, read, fallback)`](docs/guide/from.md) | A value from another node, which may come and go |
| [`X.effect(fn)`](docs/guide/effect.md) | Runs a function now, and again when something it read changes |
| [`X.each(list, parent, make)`](docs/guide/lists.md) | Keeps one node for each item of a list |
| [`X.batch(fn)`](docs/guide/batching.md) | Holds effects back until several writes are done |
| [`X.scope()`](docs/guide/scopes.md) | Groups effects, to stop them together |

A state that starts as a number, a boolean, text, a vector or a color keeps that type. Write its class down, as in `var place: ReactiveVector2 = X.state(Vector2.ZERO)`, and the editor [finds mistakes before the game runs](docs/guide/state.md#give-the-value-a-type).

The [API reference](docs/reference/api.md) has the rest. It is also in the editor: press <kbd>F1</kbd> and search for `X`.

Three things to know before you start:

- **Effects need an owner**, which stops them when it is freed. An effect finds its node by itself if its lambda uses `self`, a member or `$Path`. Otherwise pass one: `X.effect(fn, self)`. See [Lifetime and Owners](docs/guide/lifetime.md).
- **Effects are for values, not events.** What happens once, such as a sound or a drop, is a Godot signal from the function that causes it. See [Values and Events](docs/guide/events.md).
- **Changes inside an array, dictionary or object go unnoticed.** Assign a new value, or call `X.mark_changed(state)`. See [State](docs/guide/state.md).

## Speed

A HUD shows 100 values, and one of them changes. How long until its label is right?

| | Time | You write |
| --- | --- | --- |
| **xeno** | **0.7 µs** | one `X.effect` for each label |
| A signal for each value | 0.7 µs | a setter, a signal and a connection for each label |
| One signal that refreshes the HUD | 18 µs | one signal, and a function that writes all 100 labels |

It is as fast as wiring every label by hand, and 25 times faster than refreshing all of them. [Performance](docs/guide/performance.md) has the other measurements, and how to run them yourself.

xeno suits UI and game state: HUDs, menus, inventories, settings. A value that changes on every frame, such as a position, gains nothing from it, so keep that in a plain variable. [Errors and limits](docs/guide/errors-and-limits.md) lists what xeno cannot do.

## The example game

<p align="center">
  <a href="https://xeno-gd.vercel.app/examples.html"><img src=".github/assets/example.gif" alt="The example game: shooting X-shaped enemies on the left, while the graph of the game's values lights up on the right" width="800"></a>
</p>

It draws its own values, and what depends on them, while you play. [Play it in the browser](https://xeno-gd.vercel.app/examples.html), or read [its code](examples/).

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

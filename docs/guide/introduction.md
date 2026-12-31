# Introduction

## What is xeno?

xeno is a Godot 4 addon that updates your nodes when your values change. You put a value in `X.state` and use it in `X.effect`. When the value changes, xeno runs that code again.

Attach this to a `Button`:

```gdscript
extends Button

var count := X.state(0)

func _ready():
	X.effect(
		func(): text = "Pressed %d times" % count.value
	)
	pressed.connect(func(): count.value += 1)
```

Each press adds 1 to `count`, and the button's text updates. You never write code that refreshes the button. xeno saw the function read `count.value`, so it runs the function again when `count` changes.

When the button is freed, the function stops running. [Lifetime and Owners](./lifetime.md) has the details.

::: tip Before you start
You should know the basics of Godot: scenes, nodes, and GDScript, including [lambda functions](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html#lambda-functions). If you know Vue, [Coming from Vue](./from-vue.md) lists what each function is called here.
:::

## Why xeno?

If one node shows one value, a setter that updates the node is fine. Often a node shows more than one. Take a health bar that shows `health` as a percentage of `max_health`.

In plain Godot, the usual way is a signal. The player emits it when a value changes, and the bar connects to it:

```gdscript
# player.gd
class_name Player
extends Node2D

signal health_changed

var health := 100:
	set(value):
		health = value
		health_changed.emit()

var max_health := 100:
	set(value):
		max_health = value
		health_changed.emit()
```

<!-- given: class Player extends Node: signal health_changed; var health := 100; var max_health := 100 -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	player.health_changed.connect(_update)
	_update()

func _update():
	value = 100.0 * player.health / player.max_health
```

This is good code. The player doesn't know about the bar, and other nodes can use the same signal. But every value needs a setter that emits, and every node that shows it has to connect and do its own first update. If the bar later uses a third value and you forget the setter, you get no error, only a bar that shows an old number.

With xeno, the player only has its values:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var max_health := X.state(100)
```

The bar says what it shows:

<!-- given: class Player extends Node: var health := X.state(100); var max_health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.effect(
		func(): value = 100.0 * player.health.value / player.max_health.value
	)
```

`X.effect` runs the function right away, so the bar is correct from the start. xeno sees that it read `health` and `max_health`, and runs it again when you change either one:

<!-- given: class Player extends Node: var health := X.state(100); var max_health := X.state(100) -->
<!-- given: var player := Player.new() -->
```gdscript
player.health.value -= 30     # the bar shows 70
player.max_health.value = 140 # the bar shows 50
```

If the bar later uses a third value, make it a state and read it in the function. There is nothing to emit or connect. It does have to be a state, because xeno can't see changes to a plain variable.

## The Main Functions

Most code only needs these five:

- [`X.state`](./state.md) holds a value. You read and write it with `.value`.
- [`X.derived`](./derived.md) works out a value from other values. It remembers the result until one of them changes.
- [`X.from`](./from.md) gets a value from another node that may not be there yet, such as the player. You give it a fallback to use when there is no node.
- [`X.effect`](./effect.md) runs a function now, and again when a value it read changes. Use it to update nodes.
- [`X.each`](./lists.md) keeps one node for each item in a list.

The docs call the thing that `X.effect` creates an **effect**.

Here is the player with a derived value that says if it is dead:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var max_health := X.state(100)
var is_dead := X.derived(
	func(): return health.value <= 0
)
```

The health bar doesn't change. This corpse shows up when the player dies:

<!-- given: class Player extends Node: var is_dead := X.state(false) -->
```gdscript
# corpse.gd
extends Sprite2D

@export var player: Player

func _ready():
	X.effect(
		func(): visible = player.is_dead.value
	)
```

The corpse is hidden at the start, because `X.effect` runs right away and `is_dead` is `false`. It shows when `is_dead` turns `true`.

Don't play a death sound this way. The sound should play once, when the player dies, so use a Godot signal for it. [Values and Events](./events.md) shows how.

The diagram below runs a small copy of xeno in your browser. Take damage until the health is 0, and watch what runs. The bar updates on every hit. The corpse only updates when `is_dead` changes:

<ReactiveGraph scenario="health"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

You don't set up the lines in the diagram. They show what each function read the last time it ran.

## When to Use xeno

Use xeno for values that are shown or used in several places:

- HUDs, menus, inventories, and settings screens
- Values worked out from other values, such as total armor, or if the player can afford an item
- Game state that several nodes show or react to

There is no plugin to turn on, no autoload, and nothing else to install. You can use xeno in one scene and leave the rest of your project alone.

Updates happen right away. When you change a value, every effect that uses it runs before your next line of code. To change several values and update once, use [`X.batch`](./batching.md).

## When Not to Use xeno

Plain Godot is better for:

- **Values that change every frame**, such as positions. xeno only adds a cost here. Set the property in `_process()` instead. See [Performance](./performance.md).
- **Things that happen once**, such as a footstep or an explosion. Use a Godot signal. You can [use both together](./events.md).
- **A value that rarely changes and is used in one place.** A setter is enough.
- **Games for phones or Intel Macs.** xeno does [not run there](./getting-started.md#where-it-runs) yet.

Some limits to know about:

- The editor only knows the type of a state's value if you [write its class down](./state.md#give-the-value-a-type). The value of a derived value is always a `Variant`.
- xeno doesn't see changes inside an array, dictionary, or object [until you tell it](./state.md#change-arrays-and-dictionaries).
- The functions you give to xeno [can't use `await`](./errors-and-limits.md#callbacks-cannot-await).
- Effects run on the main thread. [Other threads](./errors-and-limits.md#threads) have to defer their writes.

## Next

- [Quick Start](./getting-started.md): install xeno and build a small scene.
- [State](./state.md): the first page on how each function works. Read on from there in order.
- [Example Game](../examples.md): play a small game that draws its own values while it runs.

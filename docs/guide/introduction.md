# Introduction

## What is xeno?

xeno is an addon for Godot 4 that keeps your scene in sync with your game's state. You write GDScript as usual, and describe what a node should show for the current state. When the state changes, xeno updates the node for you.

Here is a minimal example. Attach it to a `Button`:

```gdscript
extends Button

var count := X.state(0)

func _ready():
	X.effect(func(): text = "Pressed %d times" % count.value)
	pressed.connect(func(): count.value += 1)
```

Each press adds one to `count`, and the text of the button follows. Two things make this work:

- **One description.** We say what the text should be for any `count`, in one place. Nothing in the script tells the button to refresh.

- **Automatic tracking.** xeno remembers that the function read `count.value`, and runs the function again whenever `count` changes.

What happens when the button is freed? The function stops running, and [Lifetime and Owners](./lifetime.md) explains why. But first, let's look at the problem that xeno solves, and at the few functions it consists of.

::: tip Prerequisites
The guide assumes that you know the basics of Godot: scenes, nodes, and GDScript, including [lambda functions](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html#lambda-functions). You don't need to have used a library like this before. If you know Vue, [Coming from Vue](./from-vue.md) maps the names.
:::

## Why xeno?

You might be wondering why we need an addon for this, when a setter can update a node too. For a single value it can. To see where it becomes a problem, let's build a health bar that shows `health` as a percentage of `max_health`.

Without xeno, every value that affects the bar needs a setter that updates it. The bar also needs a first update when the scene starts:

```gdscript
# player.gd
extends Node2D

var health := 100:
	set(value):
		health = value
		_update_bar()

var max_health := 100:
	set(value):
		max_health = value
		_update_bar()

func _ready():
	_update_bar()

func _update_bar():
	$Bar.value = 100.0 * health / max_health
```

This works, but the player now has to know everything that shows its health. If we want to add a label or a low-health warning, we have to change `player.gd` again. And if the bar later depends on a third value, that value needs a setter as well. When we forget it, there is no error: the bar shows a stale number until something else happens to update it.

Godot signals turn this around: the player emits, and the bar connects. However, we still have to declare and emit a signal for each value, connect to each one, and make the first update ourselves.

With xeno, the player only holds its state:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var max_health := X.state(100)
```

And the bar describes what it shows:

<!-- given: class Player extends Node: var health := X.state(100); var max_health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.effect(func(): value = 100.0 * player.health.value / player.max_health.value)
```

`X.effect` runs the function immediately, so the bar is correct from the start. While the function runs, xeno records that it read `health` and `max_health`. From then on, writing to either one runs it again:

<!-- given: class Player extends Node: var health := X.state(100); var max_health := X.state(100) -->
<!-- given: var player := Player.new() -->
```gdscript
player.health.value -= 30     # the bar shows 70
player.max_health.value = 140 # the bar shows 50
```

We never listed what the bar depends on, so there is no list to forget something in. And a label that shows the same health is one more script with its own `X.effect`, while `player.gd` stays exactly as it is.

## The Building Blocks

Most code needs only five functions:

- **`X.state`** holds a value. We read and write it through `.value`. See [State](./state.md).

- **`X.derived`** computes a value from states and other derived values. It is computed when it is first read, then cached until something it read changes. See [Derived Values](./derived.md).

- **`X.effect`** keeps a node in sync with the state. It runs a function now, and again whenever something the function read changes. See [Effects](./effect.md).

- **`X.sync_each`** does the same for a list, by keeping one node for each item. See [Lists](./lists.md).

- **`X.on_change`** does something at the moment a value changes, such as playing a sound. It does nothing until then. See [On Change](./on-change.md).

What `X.effect` and `X.on_change` create is called an **effect**.

Let's give our player a derived value that tells whether it is dead:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var max_health := X.state(100)
var is_dead := X.derived(func(): return health.value <= 0)
```

The health bar stays as it is. A corpse appears when the player dies, together with a sound:

<!-- given: class Player extends Node: var is_dead := X.state(false) -->
```gdscript
# corpse.gd
extends Sprite2D

@export var player: Player

func _ready():
	X.effect(func(): visible = player.is_dead.value)
	X.on_change(player.is_dead, func(dead): if dead: $DeathSound.play())
```

Both lines in `_ready()` follow `is_dead`, but they behave differently when the scene starts. `X.effect` runs immediately, so the corpse is hidden right away. `X.on_change` waits for a change, so there is no sound until the player actually dies.

The diagram below runs a small model of xeno in your browser. Take damage until the health runs out, and watch which parts run. The bar updates on every hit, but the corpse only when `is_dead` changes:

<ReactiveGraph scenario="health"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

We did not declare the lines between them. They come from what each function read the last time it ran.

## When to Use xeno

xeno is a good fit for state that several things depend on, and that changes in response to events:

- HUDs, menus, inventories, and settings screens
- Values computed from other values, such as total armor or whether an item is affordable
- Game state that several nodes display or react to

There is no plugin to enable, no autoload, and no dependency, so you can adopt xeno gradually: use it in one scene, and leave the rest of your project as it is.

Updates are also immediate. By the time a write to a state returns, every effect that depends on it has run, so the next line of your code sees an updated scene. When you write several values at once, you can group them into one update with [batching](./batching.md).

## When Not to Use xeno

There are cases where plain Godot serves you better:

- **Values that change on every frame**, such as positions. Tracking them adds a cost and saves nothing, so set the property in `_process()` instead. This is discussed in more detail in [Performance](./performance.md).

- **Events.** A state holds the current value. For something that happens at a moment and leaves nothing behind, such as a footstep or an explosion, use a Godot signal. The two [work well together](./recipes.md#use-state-for-values-and-signals-for-events).

- **A value with one reader that rarely changes.** A setter is enough.

- **Games for phones, or for Macs with an Intel processor.** xeno does [not run there](./getting-started.md#where-it-runs) yet.

It also helps to know about a few limits:

- A class cannot be told which type it will hold, so the editor only knows what a state holds if you [write its class down](./state.md#give-the-value-a-type). The value of a derived value is always a `Variant`.

- Changes made inside an array, dictionary, or object [go unnoticed](./state.md#change-arrays-and-dictionaries) unless you announce them.

- Callbacks [cannot use `await`](./errors-and-limits.md#callbacks-cannot-await).

- Effects run on the main thread. [Another thread](./errors-and-limits.md#threads) has to defer what it writes for them.

## Where to Go Next

There are three ways to continue:

- **[Quick Start](./getting-started.md)**: If you prefer to learn by doing, install xeno and build a small scene step by step.

- **[Read the guide](./state.md)**: If you want to understand each function in detail, start with State and follow the pages in order.

- **[Play the example](../examples.md)**: If you want to see it at work first, try a small game that draws its own state while you play.

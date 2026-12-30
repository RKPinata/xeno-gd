# Introduction

xeno keeps your scene in step with your game state. You hold state in values that xeno tracks and write functions that use them. When a value changes, the functions that read it run again.

## Replace setters with sync

Take a health bar that shows `health` as a percentage of `max_health`. Kept in sync by hand, every value that affects the bar needs a setter that updates it, and the bar needs a first update when the scene starts:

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

The player has to know everything that shows its health. A label or a low-health warning means another change to `player.gd`. If the bar later depends on a third value, that value needs a setter too, and if you forget it, the bar shows a stale number until something else updates it.

Godot signals turn this around: the player emits, and the bar connects. You still declare and emit a signal for each value, connect to each one, and make the first update yourself.

With xeno, the player only holds its state:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var max_health := X.state(100)
```

The bar listens, and you write the assignment once:

<!-- given: class Player extends Node: var health := X.state(100); var max_health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.sync(func(): value = 100.0 * player.health.value / player.max_health.value)
```

`X.sync` runs the function immediately, which sets the bar. While it runs, xeno records that it read `health` and `max_health`. Writing to either one runs it again:

<!-- given: class Player extends Node: var health := X.state(100); var max_health := X.state(100) -->
<!-- given: var player := Player.new() -->
```gdscript
player.health.value -= 30     # the bar shows 70
player.max_health.value = 140 # the bar shows 50
```

A label that shows the same health is one more script with its own `X.sync`. `player.gd` stays as it is.

## State, derived, sync and on_change

**`X.state`** holds a value. You read and write it through `.value`. See [State](./state.md).

**`X.derived`** works out a value from states and other derived values. It is calculated when first read, then cached until something it read changes. See [Derived values](./derived.md).

**`X.sync`** keeps a node in sync with the state. It runs a function now, and again whenever something it read changes. See [Sync](./sync.md).

**`X.sync_each`** does the same for a list. It keeps one node for each item. See [Lists](./lists.md).

**`X.on_change`** does something when a value changes, such as playing a sound. It does nothing until then. See [On change](./on-change.md).

What `X.sync` and `X.on_change` create is called a **listener**.

Together they look like this:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var is_dead := X.derived(func(): return health.value <= 0)

func take_damage(amount: int):
	health.value -= amount
```

<!-- given: class Player extends Node: var health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.sync(func(): value = player.health.value)
```

<!-- given: class Player extends Node: var is_dead := X.state(false) -->
```gdscript
# corpse.gd
extends Sprite2D

@export var player: Player

func _ready():
	X.sync(func(): visible = player.is_dead.value)
	X.on_change(player.is_dead, func(dead): if dead: $DeathSound.play())
```

The corpse is hidden from the start, because `X.sync` runs immediately. The sound is not played at the start, because `X.on_change` waits for a change.

The diagram is a small model of the same algorithm that runs in your browser. Take damage until health runs out, and watch which parts run: the bar updates on every hit, the corpse only when `is_dead` changes.

<ReactiveGraph scenario="health"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

You do not declare the arrows. They come from what each function read the last time it ran.

## When to use xeno

xeno suits state that several things depend on and that changes in response to events:

- HUDs, menus, inventories and settings screens
- values calculated from other values, such as total armor or whether an item is affordable
- game state that several nodes display or react to

All listeners that depend on a value have run by the time the write to it returns, so the next line of your code sees an updated scene. [Batching](./batching.md) groups several writes into one update.

## When not to use xeno

- **Values that change on every frame**, such as positions. Set the property in `_process()`. Tracking adds cost and saves nothing. See [Performance](./performance.md).
- **Events.** A state holds the current value. For something that happens at a moment and leaves no state behind, such as a footstep or an explosion, use a Godot signal. The two [work together](./recipes.md#use-state-for-values-and-signals-for-events).
- **A value with one reader that rarely changes.** A setter is enough.
- **Threads.** xeno works on the [main thread only](./errors-and-limits.md#main-thread-only).

GDScript itself adds some limits:

- There are no generics, so the editor knows what a state holds only if you [write its class down](./state.md#give-the-value-a-type). The value of a derived value is always a `Variant`.
- Changes made inside an array, dictionary or object [go unnoticed](./state.md#change-arrays-and-dictionaries) unless you announce them.
- Callbacks [cannot use `await`](./errors-and-limits.md#callbacks-cannot-await).

xeno has no plugin to enable, no autoload and no dependencies. You can use it in one scene and leave the rest of the project as it is.

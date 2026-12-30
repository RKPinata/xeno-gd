# Sync

`X.sync` keeps something in sync with your state. You give it a function, which runs now, and again whenever something it read has changed.

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var max_health := X.state(100)
```

<!-- given: class Player extends Node: var health := X.state(100); var max_health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.sync(func():
		max_value = player.max_health.value
		value = player.health.value)
```

You do not list the dependencies. Every `.value` that the function reads while it runs is one, including reads in functions that it calls. You can also pass a method: `X.sync(update_bar)`.

The first run happens for two reasons. It shows the right value from the start, and it is how xeno finds out what the function reads.

It works in one direction, from the state to the node. If other code sets the bar's `value`, the health does not change, and the bar stays wrong until the health changes. To also follow a control, see [Bind a slider or checkbox](./recipes.md#bind-a-slider-or-checkbox-to-a-setting).

## Choose between sync and on_change

Both create a **listener**, and both stop when their node is freed. Ask yourself: should this happen when the scene starts?

- **Yes:** use `X.sync`. A bar, a label, a color or a visibility should always match the state.
- **No:** use [`X.on_change`](./on-change.md). A sound, a save or a new enemy belongs to the moment something changes.

To keep one node for each item of a list, such as the rows of an inventory, use [`X.sync_each`](./lists.md).

## Let the node listen

The bar above listens to the player. The player does not update the bar, and does not know that there is one. This has two advantages:

- **New listeners do not change the player.** A label or a low-health warning listens in its own script.
- **The listener stops at the right time.** It belongs to the bar, so it stops when the bar is freed, even if the player lives on.

A script can also keep the child nodes of its own scene in sync, such as `$Score` in a HUD. They come and go together.

## Choose between sync and derived

`X.derived` works out a value. `X.sync` does something with it, such as changing a node.

A bar that shows health as a percentage uses both. The percentage is a value, so it is a [derived value](./derived.md). Showing it changes a node, so that takes `X.sync`:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var max_health := X.state(150)
var percent := X.derived(func(): return 100.0 * health.value / max_health.value)
```

<!-- given: class Player extends Node: var percent := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.sync(func(): value = player.percent.value)
```

A derived value cannot do the second part. It runs only when something reads it, and nodes do not read it:

<!-- given: class Player extends Node: var percent := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

# Wrong: nothing reads shown, so the bar never changes.
var shown := X.derived(func(): value = player.percent.value)
```

In the first example on this page there is nothing to work out, so `X.sync` is enough. It can also do a calculation itself, as in the [introduction](./introduction.md#replace-setters-with-sync). Use a derived value when more than one place needs the result.

## When listeners run

Listeners are synchronous. A write runs the listeners that depend on it before the next line of your code:

<!-- given: class Player extends Node: var health := X.state(100) -->
<!-- given: var player := Player.new() -->
<!-- given: var health_bar := ProgressBar.new() -->
```gdscript
player.health.value = 50
print(health_bar.value)  # Prints 50.
```

Two writes therefore run a listener twice, even if they are on consecutive lines. Use [`X.batch()`](./batching.md#group-writes) to make several writes and run each listener once.

## Dependencies follow the latest run

The dependencies are collected again on every run. A state that the latest run did not read cannot cause another run.

<!-- given: var show_ammo := X.state(false) -->
<!-- given: var ammo := X.state(30) -->
```gdscript
X.sync(func():
	if show_ammo.value:
		$Ammo.text = str(ammo.value)
	else:
		$Ammo.text = "")
```

Turn `show_ammo` off below and fire: `ammo` no longer has a connection to the listener.

<ReactiveGraph scenario="branches"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

To read something without depending on it, use [`X.untracked()`](./batching.md#read-without-tracking).

## Clean up

The function may return a `Callable`. It runs before the listener's next run and when the listener stops, including when its owner is freed. Use it to undo what the run set up:

<!-- given: var is_poisoned := X.state(false) -->
```gdscript
X.sync(func():
	if not is_poisoned.value:
		$Sprite.modulate = Color.WHITE
		return
	var tween := create_tween().set_loops()
	tween.tween_property($Sprite, "modulate", Color.GREEN, 0.5)
	tween.tween_property($Sprite, "modulate", Color.WHITE, 0.5)
	return tween.kill)
```

When the cleanup runs before a new run, the states already hold their new values. Copy what you need into a local variable first; a lambda keeps the value that the local had when the lambda was created:

<!-- given: var weapon := X.state("sword") -->
<!-- given: func equip(_name): pass -->
<!-- given: func unequip(_name): pass -->
```gdscript
X.sync(func():
	var equipped: String = weapon.value
	equip(equipped)
	return func(): unequip(equipped))
```

What a cleanup reads is not tracked.

A method such as `buff.undo` does not keep `buff` alive. If `buff` is a `RefCounted` object that only a local variable of the function holds, it is gone when the function ends, and the cleanup does nothing. Return a lambda instead, which does keep it: `return func(): buff.undo()`. A node is fine, because it stays until it is freed. So is the tween above, because Godot holds a tween while it runs.

## Stop a listener

Normally you do not have to. A listener stops when its owner is freed, and the owner is usually the node whose script created it. [Lifetime and owners](./lifetime.md) has the exact rules, including when you need to pass `self` as the last argument.

To stop one earlier, keep the object that `X.sync()` returns:

<!-- given: class Player extends Node: var health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

var follow_health: ReactiveListener

func _ready():
	follow_health = X.sync(func(): value = player.health.value)

func freeze():
	follow_health.stop()
```

`stop()` runs the pending cleanup. It is final, and calling it twice is safe. `active` tells whether the listener is still going. Dropping the returned object does not stop the listener.

To stop several listeners together, create them in a [scope](./scopes.md).

## Create listeners inside listeners

A listener created while another one runs belongs to it. When the outer listener runs again or stops, the inner one is stopped first.

<!-- given: var is_open := X.state(false) -->
<!-- given: var gold := X.state(0) -->
```gdscript
X.sync(func():
	$Shop.visible = is_open.value
	if is_open.value:
		X.sync(func(): $Shop/Gold.text = str(gold.value)))
```

While the shop is open, a change of `gold` runs only the inner listener. Closing the shop runs the outer listener, which stops the inner one.

When both have cleanups, those of the inner listeners run first, newest first, then the outer one's. If the outer listener is running again, its function runs after that.

::: warning
Adding a node to the tree inside a listener runs the node's `_ready` there, so listeners that it creates belong to the running listener. Before you spawn nodes from a listener, see [Nodes spawned inside listeners](./lifetime.md#nodes-spawned-inside-listeners).
:::

## Write to a state from a listener

If a value can be worked out from other values, make it a [derived value](./derived.md). It is always up to date and needs no write.

When a listener does need to write, three rules apply:

- **A listener does not loop on its own writes, but it may run again later.** An `X.sync` that does `count.value += 1` runs once at first. But once other code has read `count.value`, a later update can run the listener again and add 1 more, even an update of an unrelated state. To change a state without this, read it with [`X.untracked()`](./batching.md#read-without-tracking).
- **The same holds for writes made by other listeners that it sets off.** If two listeners write to states that the other one reads, they stop without an endless loop, but one of them may have acted on an old value.
- **Other listeners run at the point of the write**, in the middle of the listener that writes. Wrap several writes in `X.batch()` to let the others run once, after the last write.

Local variables are different from states: a GDScript lambda has its own copy of them. A function that does `runs += 1` on a local variable starts from the same number each time, and the variable outside never changes. Keep such state in a member variable or a state.

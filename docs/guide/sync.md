# Sync

## Basic Example

States and derived values describe what is going on in your game, but they don't show anything by themselves. For that, we have to change a node: set the text of a label, or the value of a bar. And we have to do it again every time the state changes.

This is what `X.sync` is for: it keeps something in sync with your state. If the player has two states, `health` and `max_health`, a health bar can describe what it should show for them:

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

`X.sync` expects a function. It runs the function immediately, and again whenever something the function read has changed. What it creates is called a **listener**.

We didn't have to list the dependencies. Every `.value` that the function reads while it runs is one, including reads in functions that it calls. The function can also be a method instead of a lambda: `X.sync(update_bar)`.

Why does the function run before anything has changed? There are two reasons. The bar shows the right value from the start, and the first run is how xeno finds out what the function reads.

`X.sync` works in one direction, **from the state to the node**. If other code sets the bar's `value`, the health does not change, and the bar stays wrong until the health changes. To also follow a control, such as a slider, see [Bind a Slider or Checkbox to a Setting](./recipes.md#bind-a-slider-or-checkbox-to-a-setting).

## Let the Node Listen

In the example above, the bar listens to the player. The player does not update the bar, and does not know that there is one. We could also have called `X.sync` in `player.gd` and changed the bar from there. However, listening in the bar has two advantages:

- **New listeners do not change the player.** A label or a low-health warning listens in its own script.

- **The listener stops at the right time.** It belongs to the bar, which is its **owner**, so it stops when the bar is freed, even if the player lives on.

This doesn't mean that every node needs its own script. A script can also keep the child nodes of its own scene in sync, such as `$Score` in a HUD, because they come and go together.

## Sync vs. Derived

`X.derived` and `X.sync` both take a function and track what it reads. Their main difference is what the function is for:

- `X.derived` computes a value. The function runs only when something reads that value.

- `X.sync`, on the other hand, does something with a value, such as changing a node. Nothing has to ask for it: the function runs right away, and again after a change.

A bar that shows health as a percentage uses both. The percentage is a value, so it is a [derived value](./derived.md):

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var max_health := X.state(150)
var percent := X.derived(func(): return 100.0 * health.value / max_health.value)
```

Showing the percentage changes a node, so that takes `X.sync`:

<!-- given: class Player extends Node: var percent := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.sync(func(): value = player.percent.value)
```

A derived value cannot do this second part. It runs only when something reads it, and nodes do not read it:

<!-- given: class Player extends Node: var percent := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

# Wrong: nothing reads shown, so the bar never changes.
var shown := X.derived(func(): value = player.percent.value)
```

You don't need a derived value for every listener, though. In the first example on this page there is nothing to compute, so `X.sync` is enough. It can also do a calculation itself, as in the [introduction](./introduction.md#why-xeno). Use a derived value when more than one place needs the result.

## Sync vs. On Change

[`X.on_change`](./on-change.md) creates a listener too, but it waits for a change before it runs. To choose between them, ask yourself: should this happen when the scene starts?

- **Yes:** use `X.sync`. A bar, a label, a color, or a visibility should always match the state.

- **No:** use `X.on_change`. A sound, a save, or a new enemy belongs to the moment something changes.

To keep one node for each item of a list, such as the rows of an inventory, use [`X.sync_each`](./lists.md).

## When Listeners Run

Listeners are **synchronous**. A write runs the listeners that depend on it before the next line of your code:

<!-- given: class Player extends Node: var health := X.state(100) -->
<!-- given: var player := Player.new() -->
<!-- given: var health_bar := ProgressBar.new() -->
```gdscript
player.health.value = 50
print(health_bar.value)  # Prints 50.
```

As a result, two writes run a listener twice, even if they are on consecutive lines. To make several writes and run each listener once, group them with [`X.batch()`](./batching.md#group-writes).

## Dependencies Follow the Latest Run

What if a function doesn't read the same states every time? In the example below, the ammo is shown only while `show_ammo` is on:

<!-- given: var show_ammo := X.state(false) -->
<!-- given: var ammo := X.state(30) -->
```gdscript
X.sync(func():
	if show_ammo.value:
		$Ammo.text = str(ammo.value)
	else:
		$Ammo.text = "")
```

The dependencies are collected again on every run, and a state that the latest run did not read cannot cause another run. So while `show_ammo` is off, the listener does not depend on `ammo`, and firing a shot does not run it.

To see this, turn `show_ammo` off in the diagram below and fire: the line between `ammo` and the listener is gone.

<ReactiveGraph scenario="branches"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

To read something without depending on it at all, use [`X.untracked()`](./batching.md#read-without-tracking).

## Clean Up

Sometimes a listener starts something that has to be stopped later. Let's use a looping tween to make a sprite pulse green while the player is poisoned. When `is_poisoned` becomes `false`, the function runs again and can set the sprite back to white. But the tween from the previous run would still be looping, and turn the sprite green again.

To undo what a run has set up, the function may return a `Callable`, the **cleanup**. Here, that is the tween's `kill` method:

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

The cleanup runs before the listener's next run and when the listener stops, including when its owner is freed. What it reads is not tracked.

When it runs before a new run, the states already hold their new values. A cleanup like this one therefore undoes the wrong thing:

<!-- given: var weapon := X.state("sword") -->
<!-- given: func equip(_name): pass -->
<!-- given: func unequip(_name): pass -->
```gdscript
X.sync(func():
	equip(weapon.value)
	# Wrong: this unequips the new weapon, not the old one.
	return func(): unequip(weapon.value))
```

Instead, copy what you need into a local variable first. A lambda keeps the value that the local had when the lambda was created:

<!-- given: var weapon := X.state("sword") -->
<!-- given: func equip(_name): pass -->
<!-- given: func unequip(_name): pass -->
```gdscript
X.sync(func():
	var equipped: String = weapon.value
	equip(equipped)
	return func(): unequip(equipped))
```

A lambda also keeps the objects that it uses. A method such as `buff.undo` does not. If only a local variable of the function holds `buff`, and it is a `RefCounted` object, it is gone when the function ends, and `return buff.undo` does nothing. In that case, write `return func(): buff.undo()`. The tween above is fine, because Godot holds a tween while it runs, and so is a node, which stays until it is freed.

## Stop a Listener

In most cases, you don't need to stop a listener yourself. It stops when its owner is freed, and the owner is usually the node whose script created it. [Lifetime and Owners](./lifetime.md) has the exact rules, including when you need to pass `self` as the last argument.

To stop one earlier, keep the object that `X.sync()` returns and call `stop()` on it:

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

`stop()` runs the pending cleanup. It is final, and calling it twice is safe. To find out whether a listener is still going, read its `active` property. You don't have to keep the object otherwise: dropping it does **not** stop the listener.

To stop several listeners together, create them in a [scope](./scopes.md).

## Create Listeners Inside Listeners

The function in `X.sync` can create listeners too. This is useful for something that has to be kept in sync only part of the time, such as the gold in a shop that is not always open:

<!-- given: var is_open := X.state(false) -->
<!-- given: var gold := X.state(0) -->
```gdscript
X.sync(func():
	$Shop.visible = is_open.value
	if is_open.value:
		X.sync(func(): $Shop/Gold.text = str(gold.value)))
```

A listener that a node creates while another one of its listeners runs **belongs to that one**. When the outer listener runs again or stops, the inner one is stopped first. Otherwise, every time the shop opens there would be one more listener for the gold.

While the shop is open, a change of `gold` runs only the inner listener. Closing the shop runs the outer listener, which stops the inner one.

When both have cleanups, those of the inner listeners run first, newest first, then the outer one's. If the outer listener is running again, its function runs after that.

This does not hold for another node. If a listener spawns an enemy, the listeners in the enemy's `_ready` belong to the enemy, and go on when the outer listener runs again. See [Nodes Spawned Inside Listeners](./lifetime.md#nodes-spawned-inside-listeners).

## Remember Something Between Runs

A listener may need to remember something from one run to the next, such as how often it has run. A local variable outside the function does not work for this:

<!-- given: var score := X.state(0) -->
```gdscript
func _ready():
	var runs := 0
	X.sync(func():
		runs += 1  # Wrong: this is 1 on every run.
		$Score.text = "%d points, update %d" % [score.value, runs])
```

A GDScript lambda has its own copy of local variables. The function starts from the same number each time, and the variable outside never changes. Instead, keep such a value in a member variable or a state.

## Write to a State from a Listener

If a value can be computed from other values, don't write it from a listener. Make it a [derived value](./derived.md) instead: it is always up to date and needs no write.

Some values cannot be computed, such as how often the score has changed. A listener can count that, but this version may count too much:

<!-- given: var score := X.state(0) -->
<!-- given: var changes := X.state(0) -->
```gdscript
X.sync(func():
	$Score.text = str(score.value)
	changes.value += 1)  # Wrong: this also reads changes.
```

`+=` reads the state before it writes to it, so the listener depends on the state that it changes. **A listener does not loop on its own writes, but it may run again later.** Here, it runs once at first. But once other code has read `changes.value`, a later update can run the listener again and add 1 more, even an update of an unrelated state.

To avoid this, read the state with [`X.untracked()`](./batching.md#read-without-tracking):

<!-- given: var score := X.state(0) -->
<!-- given: var changes := X.state(0) -->
```gdscript
X.sync(func():
	$Score.text = str(score.value)
	changes.value = X.untracked(func(): return changes.value) + 1)
```

There are two more things to know when a listener writes:

- **The same holds for writes made by other listeners that it sets off.** If two listeners write to states that the other one reads, they stop without an endless loop, but one of them may have acted on an old value.

- **Other listeners run at the point of the write**, in the middle of the listener that writes. Wrap several writes in `X.batch()` to let the others run once, after the last write.

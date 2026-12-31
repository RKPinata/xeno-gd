# Effects

## Basic Example

`X.effect` creates an **effect**: a function that runs right away, and again when a value it read changes. Use it to update nodes, such as a label or a bar. This health bar shows two states of the player, `health` and `max_health`:

<!-- given: class Player extends Node: var health := X.state(100); var max_health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.effect(func():
		max_value = player.max_health.value
		value = player.health.value)
```

You don't have to list what the effect depends on. xeno tracks every `.value` that the function reads while it runs, including in functions that it calls. You can pass a method instead of a lambda: `X.effect(update_bar)`.

The first run makes the bar correct from the start. It is also how xeno finds out what the function reads.

An effect works in one direction, from the state to the node. If other code sets the bar's `value`, the player's health doesn't change, and the bar stays wrong until the health changes. For a slider, which also has to change the state, see [Bind a Slider or Checkbox to a Setting](./recipes.md#bind-a-slider-or-checkbox-to-a-setting).

## Let the Node Follow

In the example above, the effect is in the script of the bar. You could also create it in `player.gd` and change the bar from there. It is better to create it in the bar:

- You can add more effects without changing the player. A label or a low-health warning creates its effect in its own script.
- The effect stops at the right time. It belongs to the bar, which is its **owner**, so it stops when the bar is freed, even if the player is still there.

Not every node needs its own script. A script can also update the child nodes of its own scene, such as `$Score` in a HUD, because they come and go together.

## Effect vs. Derived

`X.derived` and `X.effect` both take a function and track what it reads. You use them for different things:

- `X.derived` works out a value. The function only runs when something reads that value.
- `X.effect` does something with a value, such as changing a node. The function runs right away, and again after a change.

Say a warning shows up and the health bar turns red when the player's health is low. Both need to know if it is low. That is a value, so make it a [derived value](./derived.md):

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var max_health := X.state(150)
var is_low := X.derived(
	func(): return health.value < 0.3 * max_health.value
)
```

Showing the warning changes a node, so use `X.effect`:

<!-- given: class Player extends Node: var is_low := X.state(false) -->
```gdscript
# low_health_warning.gd
extends Label

@export var player: Player

func _ready():
	X.effect(
		func(): visible = player.is_low.value
	)
```

A derived value can't do that. Its function only runs when something reads it, and here nothing does:

<!-- given: class Player extends Node: var is_low := X.state(false) -->
```gdscript
# low_health_warning.gd
extends Label

@export var player: Player

# Wrong: nothing reads shown, so the label never changes.
var shown := X.derived(
	func(): visible = player.is_low.value
)
```

You don't need a derived value for every effect. The health bar at the top has nothing to work out, so `X.effect` is enough. An effect can also do a calculation itself, as in the [introduction](./introduction.md#why-xeno). Use a derived value when more than one place needs the result.

## Effect vs. Signal

An effect runs right away, and it doesn't know why a value changed. So don't use it for something that happens once, such as a sound.

To decide, think of loading a save where it has already happened, such as a save with a dead player:

- If you want it after loading too, use `X.effect`. The body should be on the ground, and the health bar should be empty. Things like these always match the state.
- If you don't, use a Godot signal. The death sound belongs to the moment when the player dies. A "Level up!" message is the same.

[Values and Events](./events.md) shows how to use both together.

To keep one node for each item of a list, such as the rows of an inventory, use [`X.each`](./lists.md).

## When Effects Run

When you write to a state, the effects that depend on it run before your next line of code:

<!-- given: class Player extends Node: var health := X.state(100) -->
<!-- given: var player := Player.new() -->
<!-- given: var health_bar := ProgressBar.new() -->
```gdscript
player.health.value = 50
print(health_bar.value)  # Prints 50.
```

So two writes in a row run an effect twice. To make several writes and run each effect once, group them with [`X.batch`](./batching.md#group-writes).

## Dependencies Follow the Latest Run

A function may not read the same states every time. In this example, the ammo only shows while `show_ammo` is on:

<!-- given: var show_ammo := X.state(false) -->
<!-- given: var ammo := X.state(30) -->
```gdscript
X.effect(func():
	$Ammo.visible = show_ammo.value
	if show_ammo.value:
		$Ammo.text = str(ammo.value))
```

An effect only depends on what its latest run read. While `show_ammo` is off, the effect doesn't read `ammo`, so firing a shot doesn't run it.

Turn `show_ammo` off in the diagram below, then fire. The line between `ammo` and the effect is gone:

<ReactiveGraph scenario="branches"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

To read something without depending on it at all, use [`X.untracked`](./batching.md#read-without-tracking).

## Clean Up

Some effects start something that has to be stopped later. Say a looping tween makes a sprite pulse green while the player is poisoned. When `is_poisoned` becomes `false`, the function runs again and sets the sprite back to white. But the old tween is still looping, and turns the sprite green again.

To undo what a run did, return a `Callable` from the function. This is the **cleanup**. Here it is the tween's `kill` method:

<!-- given: var is_poisoned := X.state(false) -->
```gdscript
X.effect(func():
	if not is_poisoned.value:
		$Sprite.modulate = Color.WHITE
		return
	var tween := create_tween().set_loops()
	tween.tween_property($Sprite, "modulate", Color.GREEN, 0.5)
	tween.tween_property($Sprite, "modulate", Color.WHITE, 0.5)
	return tween.kill)
```

The cleanup runs before the effect's next run, and when the effect stops. That includes when its owner is freed. What the cleanup reads isn't tracked.

If the effect runs again because a state changed, that state already has its new value when the cleanup runs. So this cleanup undoes the wrong thing:

<!-- given: var weapon := X.state("sword") -->
<!-- given: func equip(_name): pass -->
<!-- given: func unequip(_name): pass -->
```gdscript
X.effect(func():
	equip(weapon.value)
	# Wrong: this unequips the new weapon, not the old one.
	return func(): unequip(weapon.value))
```

Copy what you need into a local variable first. A lambda keeps the value that the variable had when the lambda was created:

<!-- given: var weapon := X.state("sword") -->
<!-- given: func equip(_name): pass -->
<!-- given: func unequip(_name): pass -->
```gdscript
X.effect(func():
	var equipped: String = weapon.value
	equip(equipped)
	return func(): unequip(equipped))
```

A lambda also keeps the objects that it uses alive. A method such as `buff.undo` doesn't. Say `buff` is a `RefCounted` object, and only a local variable of the function holds it. The object is gone when the function ends, so `return buff.undo` does nothing. Write `return func(): buff.undo()` instead.

The tween above is fine, because Godot keeps a tween while it runs. A method of a node is fine too, because a node stays until it is freed.

## Stop an Effect

Most of the time, you don't have to stop an effect yourself. It stops when its owner is freed, and the owner is usually the node whose script created it. [Lifetime and Owners](./lifetime.md) has the exact rules, including when you need to pass `self` as the last argument.

To stop an effect earlier, keep the object that `X.effect` returns and call `stop()` on it:

<!-- given: class Player extends Node: var health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

var follow_health: ReactiveEffect

func _ready():
	follow_health = X.effect(
		func(): value = player.health.value
	)

func freeze():
	follow_health.stop()
```

`stop()` runs the cleanup if there is one. You can call it twice, but you can't start the effect again. The effect's `active` property says if it is still going.

You only have to keep the object to use `stop()` or `active`. Losing it doesn't stop the effect.

To stop several effects together, create them in a [scope](./scopes.md).

## Create Effects Inside Effects

The function in `X.effect` can create effects too. Use this for something that only needs updates part of the time, such as the gold in a shop that isn't always open:

<!-- given: var is_open := X.state(false) -->
<!-- given: var gold := X.state(0) -->
```gdscript
X.effect(func():
	$Shop.visible = is_open.value
	if is_open.value:
		X.effect(
			func(): $Shop/Gold.text = str(gold.value)
		)
)
```

If a node creates an effect while another of its effects is running, the new effect belongs to the running one. When the outer effect runs again or stops, the inner one is stopped first. Otherwise, you would get one more effect for the gold each time the shop opens.

While the shop is open, a change of `gold` only runs the inner effect. Closing the shop runs the outer effect, which stops the inner one.

If both have cleanups, the inner ones run first, starting with the newest, and then the outer one. If the outer effect is running again, its function runs after that.

This is different for effects that belong to another node. If an effect spawns an enemy, the effects in the enemy's `_ready()` belong to the enemy, and go on when the outer effect runs again. See [Nodes Spawned Inside Effects](./lifetime.md#nodes-spawned-inside-effects).

## Remember Something Between Runs

An effect may need to remember something from one run to the next, such as how many times it has run. A local variable outside the function doesn't work:

<!-- given: var score := X.state(0) -->
```gdscript
func _ready():
	var runs := 0
	X.effect(func():
		runs += 1  # Wrong: this is 1 on every run.
		$Score.text = "%d points, update %d" % [score.value, runs])
```

A GDScript lambda has its own copy of local variables. `runs` is 0 again at the start of each run, and the variable outside never changes. Use a member variable or a state instead.

## Write to a State from an Effect

If you can work out a value from other values, don't write it from an effect. Make it a [derived value](./derived.md). It is always up to date, and you never have to write it.

Some values can't be worked out, such as how many times the score has changed. An effect can count that, but this one may count too much:

<!-- given: var score := X.state(0) -->
<!-- given: var changes := X.state(0) -->
```gdscript
X.effect(func():
	$Score.text = str(score.value)
	changes.value += 1)  # Wrong: this also reads changes.
```

`+=` reads the state before it writes to it, so the effect depends on the state that it changes. **An effect doesn't loop on its own writes, but it may run again later.** Here, it runs once at first. After other code has read `changes.value`, a later write can run the effect again and add 1 more, even a write to an unrelated state.

To avoid this, read the state with [`X.untracked`](./batching.md#read-without-tracking):

<!-- given: var score := X.state(0) -->
<!-- given: var changes := X.state(0) -->
```gdscript
X.effect(func():
	$Score.text = str(score.value)
	changes.value = X.untracked(func(): return changes.value) + 1)
```

If an effect writes to a state, other effects that read this state run right after the write, before the first effect is done. To write several states and run the others once, after the last write, use `X.batch`.

Two effects can also write to states that the other one reads. They don't loop forever, but one of them may have used an old value.

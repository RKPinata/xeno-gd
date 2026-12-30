# Effects

An effect is a function that runs once when you create it, and again whenever something it read has changed. Use effects to keep nodes in line with your state.

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.ref(100)
var max_health := X.ref(100)
```

<!-- given: class Player extends Node: var health := X.ref(100); var max_health := X.ref(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.effect(func():
		max_value = player.max_health.value
		value = player.health.value)
```

You do not list the dependencies. Every `.value` that the function reads while it runs is one, including reads in functions that it calls. You can also pass a method: `X.effect(update_bar)`.

## Put the effect in the node that listens

The bar above listens to the player. The player does not update the bar, and does not know that there is one. This has two advantages:

- **New listeners do not change the player.** A label or a low-health warning gets an effect in its own script.
- **The effect stops at the right time.** It belongs to the bar, so it stops when the bar is freed, even if the player lives on.

A script can also have effects for the child nodes of its own scene, such as `$Score` in a HUD. They come and go together.

## Choose between a computed and an effect

A computed works out a value. An effect does something, such as changing a node.

A bar that shows health as a percentage uses both. The percentage is a value, so it is a [computed](./computed.md). Showing it changes a node, so that takes an effect:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.ref(100)
var max_health := X.ref(150)
var percent := X.computed(func(): return 100.0 * health.value / max_health.value)
```

<!-- given: class Player extends Node: var percent := X.ref(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.effect(func(): value = player.percent.value)
```

A computed cannot do the effect's part. It runs only when something reads it, and nodes do not read it:

<!-- given: class Player extends Node: var percent := X.ref(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

# Wrong: nothing reads shown, so the bar never changes.
var shown := X.computed(func(): value = player.percent.value)
```

In the first example on this page there is nothing to work out, so an effect is enough. An effect can also do a calculation itself, as in the [introduction](./introduction.md#replace-setters-with-an-effect). Use a computed when more than one place needs the result.

## When effects run

Effects are synchronous. A write runs the effects that depend on it before the next line of your code:

<!-- given: class Player extends Node: var health := X.ref(100) -->
<!-- given: var player := Player.new() -->
<!-- given: var health_bar := ProgressBar.new() -->
```gdscript
player.health.value = 50
print(health_bar.value)  # Prints 50.
```

Two writes therefore run an effect twice, even if they are on consecutive lines. Use [`X.batch()`](./batching.md#group-writes) to make several writes and run each effect once.

## Dependencies follow the latest run

The dependencies are collected again on every run. A ref that the latest run did not read cannot cause another run.

<!-- given: var show_ammo := X.ref(false) -->
<!-- given: var ammo := X.ref(30) -->
```gdscript
X.effect(func():
	if show_ammo.value:
		$Ammo.text = str(ammo.value)
	else:
		$Ammo.text = "")
```

Turn `show_ammo` off below and fire: `ammo` no longer has a connection to the effect.

<ReactiveGraph scenario="branches"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

To read something without depending on it, use [`X.untracked()`](./batching.md#read-without-tracking).

## Clean up

An effect may return a `Callable`. It runs before the effect's next run and when the effect stops, including when its owner is freed. Use it to undo what the run set up:

<!-- given: var is_poisoned := X.ref(false) -->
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

When the cleanup runs before a new run, the refs already hold their new values. Copy what you need into a local variable first; a lambda keeps the value that the local had when the lambda was created:

<!-- given: var weapon := X.ref("sword") -->
<!-- given: func equip(_name): pass -->
<!-- given: func unequip(_name): pass -->
```gdscript
X.effect(func():
	var equipped: String = weapon.value
	equip(equipped)
	return func(): unequip(equipped))
```

What a cleanup reads is not tracked.

## Stop an effect

Normally you do not have to. An effect stops when its owner is freed, and the owner is usually the node whose script created it. [Lifetime and owners](./lifetime.md) has the exact rules, including when you need to pass `self` as the last argument.

To stop one earlier, keep the object that `X.effect()` returns:

<!-- given: class Player extends Node: var health := X.ref(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

var follow_health: ReactiveEffect

func _ready():
	follow_health = X.effect(func(): value = player.health.value)

func freeze():
	follow_health.stop()
```

`stop()` runs the pending cleanup. It is final, and calling it twice is safe. `active` tells whether the effect is still going. Dropping the returned object does not stop the effect.

To stop several effects together, create them in a [scope](./scopes.md).

## Create effects inside effects

An effect created while another one runs belongs to it. When the outer effect runs again or stops, the inner one is stopped first.

<!-- given: var is_open := X.ref(false) -->
<!-- given: var gold := X.ref(0) -->
```gdscript
X.effect(func():
	$Shop.visible = is_open.value
	if is_open.value:
		X.effect(func(): $Shop/Gold.text = str(gold.value)))
```

While the shop is open, a change of `gold` runs only the inner effect. Closing the shop runs the outer effect, which stops the inner one.

When both have cleanups, those of the inner effects run first, newest first, then the outer one's. If the outer effect is running again, its function runs after that.

::: warning
Adding a node to the tree inside an effect runs the node's `_ready` there, so effects that it creates belong to the running effect. Before you spawn nodes from an effect, see [Nodes spawned inside effects](./lifetime.md#nodes-spawned-inside-effects).
:::

## Write to refs from an effect

If a value can be worked out from other values, make it a [computed](./computed.md). It is always up to date and needs no write.

When an effect does need to write, three rules apply:

- **An effect does not loop on its own writes, but it may run again later.** An effect that does `count.value += 1` runs once at first. But once other code has read `count.value`, a later update can run the effect again and add 1 more, even an update of an unrelated ref. To change a ref without this, read it with [`X.untracked()`](./batching.md#read-without-tracking).
- **The same holds for writes made by other effects that it sets off.** If two effects write to refs that the other one reads, they stop without an endless loop, but one of them may have acted on an old value.
- **Other effects run at the point of the write**, in the middle of the effect that writes. Wrap several writes in `X.batch()` to let the others run once, after the last write.

Local variables are different from refs: a GDScript lambda has its own copy of them. An effect that does `runs += 1` on a local variable starts from the same number each time, and the variable outside never changes. Keep such state in a member variable or a ref.

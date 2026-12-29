# Recipes

Complete examples for common jobs in a game. All but the last are whole scripts that you can copy and adapt.

## Share game state between scenes

Put refs and computeds on an [autoload](https://docs.godotengine.org/en/stable/tutorials/scripting/singletons_autoload.html), and any scene can read and write them. This one is registered as `GameState`:

```gdscript
# game_state.gd
extends Node

var health := X.ref(100)
var max_health := X.ref(100)
var score := X.ref(0)
var is_dead := X.computed(func(): return health.value <= 0)

func new_game():
	X.batch(func():
		health.value = max_health.value
		score.value = 0)
```

A HUD then describes what each of its nodes shows:

<!-- given: var GameState -->
```gdscript
# hud.gd
extends CanvasLayer

func _ready():
	X.effect(func():
		$Health.max_value = GameState.max_health.value
		$Health.value = GameState.health.value)
	X.effect(func(): $Score.text = "Score: %d" % GameState.score.value)
	X.watch(GameState.is_dead, func(dead): $GameOver.visible = dead, true)
```

When the HUD is freed, for example by a scene change, its effects stop and the state stays.

An autoload is a global name, so using one does not tie a lambda to a node. An effect that touches only `GameState` needs `self` as its [owner](./lifetime.md): `X.effect(func(): print(GameState.score.value), self)`.

## Build a list of rows from an array

Watch the array and rebuild the rows when it changes. What changes within a row, here the count, is a ref of its own, so using an item updates one label and leaves the other rows alone.

```gdscript
extends VBoxContainer

var items := X.ref([])

func _ready():
	X.watch(items, rebuild, true)

func add_item(title, count):
	items.value = items.value + [{title = title, count = X.ref(count)}]

func use_item(index):
	items.value[index].count.value -= 1

func rebuild(new_items):
	for row in get_children():
		remove_child(row)
		row.queue_free()
	for item in new_items:
		var row := Label.new()
		X.effect(func(): row.text = "%s: %d" % [item.title, item.count.value], row)
		add_child(row)
```

The last argument of `X.effect` makes the row the owner, so the effect stops when the row is freed. The lambda uses only local variables, and without that argument the effect would have no owner.

Use `watch` here, not `effect`. Rows that create effects in their own `_ready` then own them. See [Nodes spawned inside effects](./lifetime.md#nodes-spawned-inside-effects).

## Bind a slider or checkbox to a setting

Bind both directions: an effect writes the ref to the control, and the control's signal writes back to the ref.

```gdscript
extends Control

var volume := X.ref(0.8)
var fullscreen := X.ref(false)

func _ready():
	X.effect(func(): $Volume.value = volume.value)
	$Volume.value_changed.connect(func(new_value): volume.value = new_value)

	X.effect(func(): $Fullscreen.button_pressed = fullscreen.value)
	$Fullscreen.toggled.connect(func(on): fullscreen.value = on)
```

This does not loop, because neither side reports a change when it is given the value it already has.

A slider rounds to its `step` and clamps to its range. When you later set `volume` to a value that the slider adjusts, the adjusted value is written back to the ref. Set `max_value` and `step` in the scene to suit the setting: a new `HSlider` goes from 0 to 100 in steps of 1, and would show 0.8 as 1.

## Use refs for state and signals for events

Health is state: at any moment it has a value. A hit is an event: it happens and is over. Keep state in refs, and announce events with Godot signals. xeno has no events of its own.

```gdscript
# player.gd
extends Node

signal hit(damage)

var health := X.ref(100)

func take_damage(damage: int):
	health.value -= damage
	hit.emit(damage)
```

The HUD follows the state with an effect and connects to the event:

```gdscript
# hud.gd
extends CanvasLayer

@export var player: Node

func _ready():
	X.effect(func(): $Health.value = player.health.value)
	player.hit.connect(func(damage):
		$Damage.text = "-%d" % damage
		$HitSound.play())
```

Each would do the other's job badly:

- **A ref misses events that look the same.** Setting a ref to the value it already has [is not a change](./refs.md#what-counts-as-a-change), so a `last_damage` ref would play no sound for the second of two hits of 10.
- **A signal says nothing about the present.** A HUD that is added in the middle of a fight shows the right health at once, because its effect runs when it is created. With only a signal that reports each new health, it would be wrong until the next hit.

If the event is a change of the state itself, you do not need a signal: a [watcher](./watchers.md) on `health` can play the sound and work out the damage from the new and the old value. Use a signal when the event can happen without a change, such as a hit that a shield absorbs, or when other code should [connect to it as usual](#emit-a-godot-signal-when-a-value-changes).

## Turn a Godot signal or property into a ref

Reading an ordinary property such as `size` is not tracked. Copy it into a ref whenever its signal fires, and computeds and effects can follow it.

```gdscript
extends GridContainer

var width := X.ref(0.0)
var column_count := X.computed(func(): return maxi(1, int(width.value / 120)))

func _ready():
	resized.connect(update_width)
	update_width()
	X.effect(func(): columns = column_count.value)

func update_width():
	width.value = size.x
```

Call the update once yourself, as `_ready` does here, because the signal reports only later changes. `resized` fires for every pixel, but the effect runs only when the number of columns changes.

## Emit a Godot signal when a value changes

Watch the value and emit from the callback. Code that knows nothing about refs can then connect as usual.

```gdscript
extends Node

signal health_changed(new_health, old_health)
signal died

var health := X.ref(100)
var is_dead := X.computed(func(): return health.value <= 0)

func _ready():
	X.watch(health, func(now, before): health_changed.emit(now, before))
	X.watch(is_dead, func(dead): if dead: died.emit())
```

Do not pass `health_changed.emit` itself as the callback: it would be [called without arguments](./watchers.md#callback-parameters).

## Tween to a new value

Start the tween in a watcher and return its `kill` method as the [cleanup](./effects.md#clean-up). It runs before the next change and when the node is freed, so two tweens never compete for the bar.

```gdscript
extends ProgressBar

var health := X.ref(100)

func _ready():
	value = health.value
	X.watch(health, func(new_health):
		var tween := create_tween()
		tween.tween_property(self, "value", new_health, 0.3)
		return tween.kill)
```

Set the starting value directly, as the first line of `_ready` does. With an effect in place of the watcher, the bar would animate up from zero when the scene opens.

## Compute the total weight of an inventory

State does not need a node. This inventory is a `RefCounted` object, and the same code works in a `Resource`.

```gdscript
class_name Inventory
extends RefCounted

var capacity := X.ref(50.0)
var items := X.ref([])
var total_weight := X.computed(_sum_weight)
var is_overloaded := X.computed(_check_overloaded)

func add(title, weight):
	items.value.append({title = title, weight = weight})
	X.trigger(items)

func _sum_weight():
	return items.value.reduce(func(sum, item): return sum + item.weight, 0.0)

func _check_overloaded():
	return total_weight.value > capacity.value
```

`append` changes the array in place, so `add` announces it with [`X.trigger`](./refs.md#change-arrays-and-dictionaries).

The computeds are given methods, because a lambda that uses a member would [keep the object from being freed](./computed.md#how-long-a-computed-lives).

## Pause updates while a panel is hidden

Read a visibility ref first and return early. An effect [depends only on what its latest run read](./effects.md#dependencies-follow-the-latest-run), so while the panel is hidden, changes to the score do not run it.

<!-- given: var GameState -->
```gdscript
extends Control

var shown := X.ref(false)

func _ready():
	visibility_changed.connect(update_shown)
	update_shown()
	X.effect(func():
		if not shown.value:
			return
		$Score.text = "Score: %d" % GameState.score.value)

func update_shown():
	shown.value = is_visible_in_tree()
```

When the panel is shown again, the effect runs once and catches up. Keep the check above every other read: whatever is read before it still runs the effect.

## Test reactive code

Create the effects of a test in a [scope](./scopes.md) and stop it at the end. No node is needed, and nothing carries over to the next test.

<!-- given: class Inventory: var is_overloaded := X.ref(false); func add(_title, _weight): pass -->
```gdscript
func test_overloaded_is_reported_once():
	var inventory := Inventory.new()
	var reports := []
	var scope := X.effect_scope()
	scope.run(func():
		X.watch(inventory.is_overloaded, func(now): reports.append(now)))

	inventory.add("Anvil", 40.0)
	assert(reports == [])
	inventory.add("Shield", 15.0)
	inventory.add("Helmet", 5.0)
	assert(reports == [true])

	scope.stop()
```

Effects run before the write returns, so there is no frame to wait for. Collect results in an array: a lambda gets a copy of a local number or boolean, and assigning to it does not change the original.

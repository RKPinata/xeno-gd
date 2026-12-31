# Recipes

This page has complete examples for common jobs in a game. All but the last are whole scripts that you can copy and adapt. You don't need to read them in order.

## Share Game State Between Scenes

The player's health is needed in more than one scene: an enemy changes it, the HUD shows it, and it has to survive a scene change. To make this possible, put state and derived values on an [autoload](https://docs.godotengine.org/en/stable/tutorials/scripting/singletons_autoload.html), and any scene can read and write them. This one is registered as `GameState`:

```gdscript
# game_state.gd
extends Node

var health := X.state(100)
var max_health := X.state(100)
var score := X.state(0)
var is_dead := X.derived(func(): return health.value <= 0)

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
	X.sync(func():
		$Health.max_value = GameState.max_health.value
		$Health.value = GameState.health.value)
	X.sync(func(): $Score.text = "Score: %d" % GameState.score.value)
	X.sync(func(): $GameOver.visible = GameState.is_dead.value)
```

When the HUD is freed, for example by a scene change, its listeners stop and the state stays.

An autoload is a global name, so using one does not tie a lambda to a node. A listener that touches only `GameState` needs `self` as its [owner](./lifetime.md): `X.sync(func(): print(GameState.score.value), self)`.

## Save, Load, and Reset

When the player quits and comes back later, the game should continue where it was. When they start a new game, nothing of the old one should be left. We could write a function for each that goes through the states one by one. However, every value is then listed in three functions, and if we forget one, nothing tells us. Instead, list the states that belong in a save once, in a dictionary, and let all three functions use it:

```gdscript
# game_state.gd
extends Node

const PATH := "user://save.dat"

var health := X.state(100)
var items := X.state([])
var is_menu_open := X.state(false)

# What belongs in a save, under its name in the file.
var _saved := {
	"health": health,
	"items": items,
}
var _first_values := get_values()

func new_game():
	set_values({})

func save_game():
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_var(get_values())

func load_game():
	if FileAccess.file_exists(PATH):
		var file := FileAccess.open(PATH, FileAccess.READ)
		set_values(file.get_var())

func get_values() -> Dictionary:
	var values := {}
	for key in _saved:
		values[key] = _saved[key].value
	return values.duplicate(true)

# A value that is missing gets its first value.
func set_values(values: Dictionary):
	var all := values.merged(_first_values).duplicate(true)
	X.batch(func():
		for key in _saved:
			_saved[key].value = all[key])
```

`is_menu_open` is not in the dictionary, so it is not saved, and loading leaves it alone. A new game is a load without any values: each state gets its first value. The same happens to a value that is missing in a save from an older version of the game. The batch updates the screen once, when everything is set.

Why do both functions call `duplicate(true)`? The game may [change an array in place](./state.md#change-arrays-and-dictionaries). Without the copies, `items` and `_first_values` would share one array. An item that the player finds would then also be in the next new game.

There are two things to remember when you add a state:

- **Add it to `_saved`.** Nothing warns you if you forget, and the value then stays the same in a new game.
- **Declare it above `_saved`.** Godot sets up member variables from top to bottom, so a state that comes later is still `null` there, which is an error when the game starts.

You can rename a variable later. As long as its name in the file stays the same, old saves still load.

### Save as JSON

If you want a save as text, for example to send it to a server, use `JSON.stringify(JSON.from_native(get_values()))` and load it with `set_values(JSON.to_native(JSON.parse_string(text)))`. This writes the type next to each value, so all of them stay as they were.

Plain JSON, such as `{"health": 90}`, has no whole numbers, so Godot reads `90` as `90.0`. A state that [started as a whole number](./state.md#when-another-type-is-written) turns it back into `90`. But a number **inside** an array or dictionary stays `90.0`, because the state converts only the value that it holds itself. Use `int()` on such numbers before you pass them on.

Vectors and colors come back as text such as `"(1.0, 0.0, 0.0, 1.0)"`. A state that started as a vector or a color does not take that: the write is an error, and `set_values` stops there, before the values that follow. So save a color as `tint.value.to_html()`, which its state turns back into a color. Save a vector as an array of its numbers, and make a vector of them again when you load.

If a file comes from a server or can be edited by players, also read each value into a typed variable first. Text where a number should be is then an error at that line, before anything is loaded:

<!-- given: var data := {"health": 90.0, "items": []} -->
<!-- given: func set_values(_values: Dictionary): pass -->
```gdscript
func load_data():
	var loaded_health: int = data.health
	var loaded_items: Array = data.items
	set_values({"health": loaded_health, "items": loaded_items})
```

## Show the Items of an Inventory

The player finds items, uses them, and runs out of them, and the inventory panel has to follow all of it. Give each item a row with [`X.sync_each`](./lists.md), and let the item hold its count in a state:

```gdscript
# item.gd
class_name Item
extends RefCounted

var title := ""
var count := X.state(1)
```

The row shows one item and follows its count:

<!-- given: class Item: var title := ""; var count := X.state(1) -->
```gdscript
# item_row.gd
class_name ItemRow
extends Button

var item: Item

func _ready():
	X.sync(func(): text = "%s: %d" % [item.title, item.count.value])
```

The panel has two children: an empty `VBoxContainer` called `Rows`, and next to it a label called `Empty`:

<!-- given: class Item: var title := ""; var count := X.state(1) -->
<!-- given: class ItemRow extends Button: var item -->
```gdscript
# inventory_panel.gd
extends VBoxContainer

var items := X.state([])

func _ready():
	X.sync_each(items, $Rows, make_row, func(item): return item.title)
	X.sync(func(): $Empty.visible = items.value.is_empty())

func make_row(item):
	var row := ItemRow.new()
	row.item = item
	row.pressed.connect(use_item.bind(item))
	return row

func add_item(title, count):
	var item := Item.new()
	item.title = title
	item.count.value = count
	items.value += [item]

func use_item(item):
	item.count.value -= 1
	if item.count.value == 0:
		items.value = items.value.filter(func(other): return other != item)
```

Here, the rows are sorted by title. Using an item writes one text and leaves the other rows alone. The button stays the same node, so it keeps the keyboard focus, and the player can press it again. When an item is used up, `use_item` takes it out of the list, and xeno frees its row.

## Bind a Slider or Checkbox to a Setting

In a settings screen, a slider shows the volume, but the player can also change the volume with it. `X.sync` covers only the first half, because it works in one direction. To bind both directions, let `X.sync` write the state to the control, and let the control's signal write back to the state:

```gdscript
extends Control

var volume := X.state(0.8)
var fullscreen := X.state(false)

func _ready():
	X.sync(func(): $Volume.value = volume.value)
	$Volume.value_changed.connect(func(new_value): volume.value = new_value)

	X.sync(func(): $Fullscreen.button_pressed = fullscreen.value)
	$Fullscreen.toggled.connect(func(on): fullscreen.value = on)
```

This does not loop, even though each side writes to the other, because neither side reports a change when it is given the value it already has.

A slider rounds to its `step` and clamps to its range. When you later set `volume` to a value that the slider adjusts, the adjusted value is written back to the state. Set `max_value` and `step` in the scene to suit the setting: a new `HSlider` goes from 0 to 100 in steps of 1, and would show 0.8 as 1.

## Use State for Values and Signals for Events

When an enemy hits the player, the health bar should go down, and a sound should play. This looks like one thing, but it is two. Health is state: at any moment it has a value. A hit is an event: it happens and is over. Keep state in `X.state`, and announce events with Godot signals, because xeno has no events of its own:

```gdscript
# player.gd
extends Node

signal hit(damage)

var health := X.state(100)

func take_damage(damage: int):
	health.value -= damage
	hit.emit(damage)
```

The HUD follows the health with `X.sync` and connects to the event:

```gdscript
# hud.gd
extends CanvasLayer

@export var player: Node

func _ready():
	X.sync(func(): $Health.value = player.health.value)
	player.hit.connect(func(damage):
		$Damage.text = "-%d" % damage
		$HitSound.play())
```

Could we use only a state, or only a signal? Each would do the other's job badly:

- **A state misses events that look the same.** Setting a state to the value it already has [is not a change](./state.md#what-counts-as-a-change), so a `last_damage` state would play no sound for the second of two hits of 10.

- **A signal says nothing about the present.** A HUD that is added in the middle of a fight shows the right health at once, because its listener runs when it is created. With only a signal that reports each new health, it would be wrong until the next hit.

If the event is a change of the state itself, you do not need a signal: [`X.on_change`](./on-change.md) on `health` can play the sound and compute the damage from the new and the old value. Use a signal when the event can happen without a change, such as a hit that a shield absorbs, or when other code should [connect to it as usual](#emit-a-godot-signal-when-a-value-changes).

## Turn a Godot Signal or Property into a State

A grid should have as many columns as fit its width. However, reading an ordinary property such as `size` is not tracked, so nothing would update when the grid is resized. To fix this, copy the property into a state whenever its signal fires, and derived values and listeners can follow it:

```gdscript
extends GridContainer

var width := X.state(0.0)
var column_count := X.derived(func(): return maxi(1, int(width.value / 120)))

func _ready():
	resized.connect(update_width)
	update_width()
	X.sync(func(): columns = column_count.value)

func update_width():
	width.value = size.x
```

Call the update once yourself, as `_ready` does here, because the signal reports only later changes. `resized` fires for every pixel, but the listener runs only when the number of columns changes.

## Emit a Godot Signal When a Value Changes

Another addon or an older script may know nothing about xeno, and expect a signal. To support such code, follow the value with `X.on_change` and emit from the callback. It can then connect as usual:

```gdscript
extends Node

signal health_changed(new_health, old_health)
signal died

var health := X.state(100)
var is_dead := X.derived(func(): return health.value <= 0)

func _ready():
	X.on_change(health, func(now, before): health_changed.emit(now, before))
	X.on_change(is_dead, func(dead): if dead: died.emit())
```

Do not pass `health_changed.emit` itself as the callback: it would be [called without arguments](./on-change.md#callback-parameters).

## Tween to a New Value

When the player takes damage, the bar should slide to the new health instead of jumping there. But the next hit may come before the tween is done. So start the tween in `X.on_change` and return its `kill` method as the [cleanup](./sync.md#clean-up). It runs before the next change and when the node is freed, so two tweens never compete for the bar:

```gdscript
extends ProgressBar

var health := X.state(100)

func _ready():
	value = health.value
	X.on_change(health, func(new_health):
		var tween := create_tween()
		tween.tween_property(self, "value", new_health, 0.3)
		return tween.kill)
```

Set the starting value directly, as the first line of `_ready` does. With `X.sync` in place of `X.on_change`, the bar would animate up from zero when the scene opens.

## Compute the Total Weight of an Inventory

A player who carries too much should slow down. That is a rule of the game, and it should hold whether or not an inventory panel is open. State does not need a node, so we can keep it in a `RefCounted` object, and the same code works in a `Resource`:

```gdscript
class_name Inventory
extends RefCounted

var capacity := X.state(50.0)
var items := X.state([])
var total_weight := X.derived(_sum_weight)
var is_overloaded := X.derived(_check_overloaded)

func add(title, weight):
	items.value.append({title = title, weight = weight})
	X.mark_changed(items)

func _sum_weight():
	return items.value.reduce(func(sum, item): return sum + item.weight, 0.0)

func _check_overloaded():
	return total_weight.value > capacity.value
```

`append` changes the array in place, so `add` announces it with [`X.mark_changed`](./state.md#change-arrays-and-dictionaries).

The derived values are given methods, because a lambda that uses a member would [keep the object from being freed](./derived.md#how-long-a-derived-value-lives).

## Pause Updates While a Panel Is Hidden

The listeners of a hidden panel still run, although nobody sees the result. To avoid that work, read a visibility state first and return early. A listener [depends only on what its latest run read](./sync.md#dependencies-follow-the-latest-run), so while the panel is hidden, changes to the score do not run it:

<!-- given: var GameState -->
```gdscript
extends Control

var shown := X.state(false)

func _ready():
	visibility_changed.connect(update_shown)
	update_shown()
	X.sync(func():
		if not shown.value:
			return
		$Score.text = "Score: %d" % GameState.score.value)

func update_shown():
	shown.value = is_visible_in_tree()
```

When the panel is shown again, the listener runs once and catches up. Keep the check above every other read: whatever is read before it still runs the listener.

## Test Code That Uses xeno

A listener normally stops when its node is freed, but in a test there may not be one. Instead, create the listeners in a [scope](./scopes.md) and stop it at the end. No node is needed, and nothing carries over to the next test. The example below tests the `Inventory` from [Compute the Total Weight of an Inventory](#compute-the-total-weight-of-an-inventory):

<!-- given: class Inventory: var is_overloaded := X.state(false); func add(_title, _weight): pass -->
```gdscript
func test_overloaded_is_reported_once():
	var inventory := Inventory.new()
	var reports := []
	var scope := X.scope()
	scope.run(func():
		X.on_change(inventory.is_overloaded, func(now): reports.append(now)))

	inventory.add("Anvil", 40.0)
	assert(reports == [])
	inventory.add("Shield", 15.0)
	inventory.add("Helmet", 5.0)
	assert(reports == [true])

	scope.stop()
```

Listeners run before the write returns, so there is no frame to wait for. Collect results in an array: a lambda gets a copy of a local number or boolean, and assigning to it does not change the original.

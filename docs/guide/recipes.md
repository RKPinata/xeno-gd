# Recipes

Copy these scripts into your game and change them to fit. You can read them in any order.

## Share Game State Between Scenes

Say an enemy changes the player's health, the HUD shows it, and it has to survive a scene change. Put such states and derived values on an [autoload](https://docs.godotengine.org/en/stable/tutorials/scripting/singletons_autoload.html), and any scene can use them. This one is registered as `GameState`:

```gdscript
# game_state.gd
extends Node

var health := X.state(100)
var max_health := X.state(100)
var score := X.state(0)
var is_dead := X.derived(
	func(): return health.value <= 0
)

func new_game():
	X.batch(func():
		health.value = max_health.value
		score.value = 0)
```

The HUD says what each of its nodes shows:

<!-- given: var GameState -->
```gdscript
# hud.gd
extends CanvasLayer

func _ready():
	X.effect(func():
		$Health.max_value = GameState.max_health.value
		$Health.value = GameState.health.value)
	X.effect(
		func(): $Score.text = "Score: %d" % GameState.score.value
	)
	X.effect(
		func(): $GameOver.visible = GameState.is_dead.value
	)
```

When the HUD is freed, for example by a scene change, its effects stop. The states stay, because they belong to the autoload.

An autoload is a global name, so a lambda that only uses `GameState` doesn't belong to a node. Pass `self` as the [owner](./lifetime.md) of such an effect: `X.effect(func(): print(GameState.score.value), self)`.

## Save, Load, and Reset

Saving, loading, and starting a new game all need the same list of states. List these states once, in a dictionary, and use it for all three:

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

`is_menu_open` isn't in the dictionary, so it isn't saved, and loading leaves it alone. A new game is a load without any values: each state gets its first value. If a save from an older version of the game is missing a value, that state gets its first value too. The batch updates the screen once, when everything is set.

`get_values` and `set_values` call `duplicate(true)` because the game may [change what is inside an array](./state.md#change-arrays-and-dictionaries). Without the copies, `items` and `_first_values` would share one array. An item that the player finds would then also be in the next new game.

`store_var` doesn't save objects, and you get no error. If `items` holds objects, such as the `Item` in [Show the Items of an Inventory](#show-the-items-of-an-inventory), save a dictionary with the title and the count of each item, and create the items again when you load.

When you add a state:

- Add it to `_saved`. Nothing warns you if you forget. The state is then not saved, and a new game doesn't reset it.
- Declare it above `_saved`. Godot sets up member variables from top to bottom, so a state further down is still `null` there, and you get an error when the game starts.

You can rename a variable later. Old saves still load, as long as you don't change its name in the dictionary.

### Save as JSON

If you want a save as text, for example to send it to a server, use `JSON.stringify(JSON.from_native(get_values()))` and load it with `set_values(JSON.to_native(JSON.parse_string(text)))`. This writes the type next to each value, so all of them come back as they were.

Plain JSON, such as `{"health": 90}`, has no whole numbers, so Godot reads `90` as `90.0`. A state that [started as a whole number](./state.md#when-another-type-is-written) turns it back into `90`. A number inside an array or dictionary stays `90.0`, because the state only converts the value that it holds itself. Use `int()` on such numbers before you pass them on.

Vectors and colors come back as text such as `"(1.0, 0.0, 0.0, 1.0)"`. A state that started as a vector or a color doesn't take this text. The write is an error, and `set_values` stops there, so the values after it aren't loaded. Save a color as `tint.value.to_html()`, which its state turns back into a color. Save a vector as an array of its numbers, and make a vector from them when you load.

If the file comes from a server, or players can edit it, read each value into a typed variable first. If there is text where a number should be, you get an error at that line, before anything is loaded:

<!-- given: var data := {"health": 90.0, "items": []} -->
<!-- given: func set_values(_values: Dictionary): pass -->
```gdscript
func load_data():
	var loaded_health: int = data.health
	var loaded_items: Array = data.items
	set_values({"health": loaded_health, "items": loaded_items})
```

## Show the Items of an Inventory

The player finds items and uses them up, and the inventory panel shows what is left. Each item keeps its count in a state:

```gdscript
# item.gd
class_name Item
extends RefCounted

var title := ""
var count := X.state(1)
```

The player owns the items:

<!-- given: class Item: var title := ""; var count := X.state(1) -->
```gdscript
# player.gd
class_name Player
extends Node2D

var items := X.state([])

func add_item(title: String, count: int):
	var item := Item.new()
	item.title = title
	item.count.value = count
	items.value += [item]

func use_item(item: Item):
	item.count.value -= 1
	if item.count.value == 0:
		items.value = items.value.filter(func(other): return other != item)
```

A row shows one item and its count:

<!-- given: class Item: var title := ""; var count := X.state(1) -->
```gdscript
# item_row.gd
class_name ItemRow
extends Button

var item: Item

func _ready():
	X.effect(
		func(): text = "%s: %d" % [item.title, item.count.value]
	)
```

The panel makes a row for each item with [`X.each`](./lists.md). It has two children: an empty `VBoxContainer` named `Rows`, and next to it a label named `Empty`:

<!-- given: class Item: var title := ""; var count := X.state(1) -->
<!-- given: class Player extends Node: var items := X.state([]); func use_item(_item): pass -->
<!-- given: class ItemRow extends Button: var item -->
```gdscript
# inventory_panel.gd
extends VBoxContainer

@export var player: Player

func _ready():
	X.each(by_title, $Rows, make_row)
	X.effect(
		func(): $Empty.visible = player.items.value.is_empty()
	)

func by_title():
	var sorted: Array = player.items.value.duplicate()
	sorted.sort_custom(func(a, b): return a.title < b.title)
	return sorted

func make_row(item: Item):
	var row := ItemRow.new()
	row.item = item
	row.pressed.connect(player.use_item.bind(item))
	return row
```

The panel sorts its rows by title. The player's array keeps its order, because `by_title` sorts a copy.

When the player uses an item, only the text of its row changes. The button is still the same node, so it keeps the keyboard focus, and the player can press it again. When an item is used up, `use_item` takes it out of the list, and xeno frees its row.

You can free the panel and open it again later. The player still has the items.

## Bind a Slider or Checkbox to a Setting

A slider in a settings screen shows the volume, and the player also changes the volume with it. `X.effect` only works in one direction, from the state to the control. For the other direction, connect the control's signal and write to the state:

```gdscript
extends Control

var volume := X.state(0.8)
var fullscreen := X.state(false)

func _ready():
	X.effect(
		func(): $Volume.value = volume.value
	)
	$Volume.value_changed.connect(func(new_value): volume.value = new_value)

	X.effect(
		func(): $Fullscreen.button_pressed = fullscreen.value
	)
	$Fullscreen.toggled.connect(func(on): fullscreen.value = on)
```

This doesn't loop, because nothing runs when you give a control or a state the value it already has.

A slider rounds to its `step` and stays inside its range. If you later set `volume` to a value that the slider has to adjust, the adjusted value is written back to the state. Set `max_value` and `step` in the scene to fit the setting. A new `HSlider` goes from 0 to 100 in steps of 1, and would show 0.8 as 1.

## Turn a Godot Signal or Property into a State

Say a side panel should hide when the window is narrow. xeno doesn't track properties of nodes, such as `size`. Copy the property into a state each time its signal fires, and derived values and effects can use it. This script is on a `Control` that fills the window:

```gdscript
extends Control

var width := X.state(0.0)
var is_narrow := X.derived(
	func(): return width.value < 600
)

func _ready():
	resized.connect(update_width)
	update_width()
	X.effect(
		func(): $Sidebar.visible = not is_narrow.value
	)

func update_width():
	width.value = size.x
```

Do the first update yourself, as `_ready` does here, because the signal only fires for later changes. `resized` fires again and again while the player drags the edge of the window. The effect only runs when `is_narrow` changes.

## Emit a Godot Signal When a Value Changes

Another addon or an older script may expect a signal for each new value. Use an effect that reads the value and emits the signal:

```gdscript
extends Node

signal health_changed(new_health, old_health)

var health := X.state(100)
var _last_health: int = health.value

func _ready():
	X.effect(_report_health)

func _report_health():
	var now: int = health.value
	var before := _last_health
	_last_health = now
	if now != before:
		X.untracked(func(): health_changed.emit(now, before))
```

An effect also runs once at the start, so this one [compares with the last value](./events.md#compare-with-the-last-value) and only reports changes.

Emitting a signal calls the connected functions right away, while the effect is still running. `X.untracked` keeps the effect from tracking what those functions read. Without it, the effect would also run again when a state that they read changes.

Only do this for signals that report a value. For an event, such as `died` or `hit`, emit the signal in [the function that causes it](./events.md).

## Tween to a New Value

When the player takes damage, the bar should slide to the new health. The next hit may come before the tween is done, so the old tween has to stop first. Start the tween in an effect and return its `kill` method as the [cleanup](./effect.md#clean-up). The cleanup runs before the effect runs again and when the node is freed, so two tweens never move the bar at the same time:

```gdscript
extends ProgressBar

var health := X.state(100)

func _ready():
	value = health.value
	X.effect(func():
		var tween := create_tween()
		tween.tween_property(self, "value", health.value, 0.3)
		return tween.kill)
```

Set the bar's value before you create the effect, as `_ready` does here. Without that line, the bar would slide up from zero when the scene opens.

## Compute the Total Weight of an Inventory

A player who carries too much should slow down, even when no inventory panel is open. States don't need a node, so you can keep them in a `RefCounted` object. The same code works in a `Resource`:

```gdscript
class_name Inventory
extends RefCounted

var capacity := X.state(50.0)
var items := X.state([])
var total_weight := X.derived(_sum_weight)
var is_overloaded := X.derived(_check_overloaded)

func add(title: String, weight: float):
	items.value.append({title = title, weight = weight})
	X.mark_changed(items)

func _sum_weight():
	return items.value.reduce(func(sum, item): return sum + item.weight, 0.0)

func _check_overloaded():
	return total_weight.value > capacity.value
```

`append` changes what is inside the array, so `add` calls [`X.mark_changed`](./state.md#change-arrays-and-dictionaries) to tell xeno about it.

Give `X.derived` a method here. A lambda that uses a member would [keep the object from being freed](./derived.md#how-long-a-derived-value-lives).

## Pause Updates While a Panel Is Hidden

The effects of a hidden panel still run, even though nobody sees the result. To skip that work, put the visibility in a state, read it first, and return early. An effect [only depends on what its latest run read](./effect.md#dependencies-follow-the-latest-run), so while the panel is hidden, changes to the score don't run it:

<!-- given: var GameState -->
```gdscript
extends Control

var shown := X.state(false)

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

When the panel is shown again, the effect runs once and catches up. Keep the check above every other read. If the effect reads a value before the check, changes to that value still run it.

## Test Code That Uses xeno

An effect normally stops when its node is freed, but a test may not have a node. Create the effects in a [scope](./scopes.md) and stop it at the end. Then nothing carries over to the next test. This one tests the `Inventory` from [Compute the Total Weight of an Inventory](#compute-the-total-weight-of-an-inventory):

<!-- given: class Inventory: var is_overloaded := X.state(false); func add(_title, _weight): pass -->
```gdscript
func test_overloaded_is_reported_once():
	var inventory := Inventory.new()
	var reports := []
	var scope := X.scope()
	scope.run(func():
		X.effect(
			func(): reports.append(inventory.is_overloaded.value)
		)
	)

	inventory.add("Anvil", 40.0)
	assert(reports == [false])
	inventory.add("Shield", 15.0)
	inventory.add("Helmet", 5.0)
	assert(reports == [false, true])

	scope.stop()
```

The first `false` is from the run at the start. Effects run before the write returns, so you don't have to wait for a frame. Collect the results in an array. A local number or boolean doesn't work, because the lambda gets a copy of it, and assigning to the copy doesn't change the original.

# Lists

## Basic Example

Some panels need a node for each item in a list. Say you want a row for each tower that the player owns. With an array, you can write a loop:

<!-- no-check: only the idea -->
```gdscript
for tower in towers:
	$Rows.add_child(make_row(tower))
```

`X.each` does the same for a state that holds an array, and keeps the rows up to date:

<!-- no-check: only the idea -->
```gdscript
X.each(towers, $Rows, make_row)
```

When the player buys a tower, xeno adds a row. When they sell one, xeno frees its row. The other rows aren't touched, so they keep their focus, their selection, and their running tweens.

Here is the whole example. A tower is an object. Its level can change, so the level is a state:

```gdscript
# tower.gd
class_name Tower
extends RefCounted

var title := "Archer"
var level := X.state(1)
```

The player owns the towers. The list can change too, so it is also a state:

```gdscript
# player.gd
class_name Player
extends Node2D

var towers := X.state([])
```

A row shows one tower. It is a scene of its own, here a `Button` with this script:

<!-- given: class Tower: var title := ""; var level := X.state(1) -->
```gdscript
# tower_row.gd
extends Button

var tower: Tower

func _ready():
	X.effect(
		func(): text = "%s, level %d" % [tower.title, tower.level.value]
	)
	pressed.connect(func(): tower.level.value += 1)
```

The panel shows the rows. It has an empty `VBoxContainer` named `Rows`, and `row_scene` is the scene of the row:

<!-- given: class Tower: var title := ""; var level := X.state(1) -->
<!-- given: class Player extends Node: var towers := X.state([]) -->
```gdscript
# tower_panel.gd
extends PanelContainer

@export var player: Player
@export var row_scene: PackedScene

func _ready():
	X.each(player.towers, $Rows, make_row)

func make_row(tower: Tower):
	var row := row_scene.instantiate()
	row.tower = tower
	return row
```

`X.each` takes a list, a parent, and a function:

- The list is a state that holds an array. It can also be a [derived value](#sort-and-filter) or a function that returns an array. Don't pass `player.towers.value`. It is a plain array, and xeno can't see when it changes.
- The parent is the node that the rows go into. It can be any node, such as a `Node2D` that holds an enemy for each item, or `self` if the script is on the container.
- The function gets one item and returns a new node for it. xeno adds the node to the parent, keeps it in order, and frees it later.

In `make_row`, give the row its tower. The row does the rest in its `_ready()`, which runs when xeno adds it to the parent. The row's `@onready` variables are `null` until then.

Call `X.each` once, in `_ready()`. The rows follow the list from then on.

## Two Kinds of Change

The list can change, or something about one of its items can:

| What changes | Example | What updates |
| --- | --- | --- |
| Which items are in the list | `towers.value += [tower]` | `X.each` adds, moves, or frees a row |
| Something about an item | `tower.level.value += 1` | The `X.effect` in that tower's row |

When you press a button in the example, xeno only writes the text of that button. The list hasn't changed, so nothing else runs.

**If you show something that can change, put it in a state**, and read it in an effect. `make_row` runs once for each item. It doesn't run again when a state that it reads changes:

<!-- given: class Tower: var title := ""; var level := X.state(1) -->
```gdscript
# Wrong: the text never changes.
func make_row(tower: Tower):
	var row := Label.new()
	row.text = "%s, level %d" % [tower.title, tower.level.value]
	return row
```

You can create the effect in `make_row` too. Then the row doesn't need a script:

<!-- given: class Tower: var title := ""; var level := X.state(1) -->
```gdscript
func make_row(tower: Tower):
	var row := Label.new()
	X.effect(
		func(): row.text = "%s, level %d" % [tower.title, tower.level.value]
	)
	return row
```

You don't have to pass an owner here. xeno stops the effect when the tower leaves the list.

## Change the List

To add or remove an item, write a new array. The towers belong to the player, so these functions go in `player.gd`:

<!-- given: class Tower: var title := ""; var level := X.state(1) -->
<!-- given: var towers := X.state([]) -->
```gdscript
# player.gd
func add_tower(title: String):
	var tower := Tower.new()
	tower.title = title
	towers.value += [tower]

func sell(tower: Tower):
	towers.value = towers.value.filter(func(other): return other != tower)
```

`towers.value.append(tower)` only changes what is inside the array. xeno doesn't see that, [as with any state](./state.md#change-arrays-and-dictionaries). When you run the game from the editor, you get [a warning](./errors-and-limits.md#messages-from-xeno) about it.

To move an item, change a copy of the array and write that:

<!-- given: class Tower: var title := ""; var level := X.state(1) -->
<!-- given: var towers := X.state([]) -->
```gdscript
# player.gd
func move_up(tower: Tower):
	var next: Array = towers.value.duplicate()
	var place := next.find(tower)
	if place > 0:
		next.remove_at(place)
		next.insert(place - 1, tower)
		towers.value = next
```

Each write copies the array and updates the rows. To add many towers, put them in an array first and write once. If you write several times in a [batch](./batching.md#group-writes), the rows update once, at the end.

## What Keeps a Row

When you write a new array, xeno compares its items with the old ones. An item that is still there keeps its row:

| What happens | The row |
| --- | --- |
| Its item moves to another place in the list | Stays, and moves |
| Its item is replaced by another object, even one with the same content | Is made again |
| Its item leaves the list | Its effects stop right away, and it is freed at the end of the frame |

Items are compared with `is_same()`, [like the values of a state](./state.md#what-counts-as-a-change). If you load a saved game and create all objects again, all rows are made again too.

If a list holds equal items, such as two equal strings, each of them has a row. When you remove one of them, you can't be sure which of these rows is freed. If a row has something of its own, such as the progress of a unit that is being built, use an object for each item.

## Sort and Filter

The rows are in the order of the list. To sort them, or to show only some of them, use a [derived value](./derived.md) as the list. This goes in the panel:

<!-- given: class Player: var towers := X.state([]) -->
<!-- given: var player := Player.new() -->
<!-- given: func make_row(_tower): return Node.new() -->
```gdscript
var min_level := X.state(1)
var shown := X.derived(get_shown)

func _ready():
	X.each(shown, $Rows, make_row)

func get_shown():
	var result: Array = player.towers.value.filter(
		func(tower): return tower.level.value >= min_level.value
	)
	result.sort_custom(func(a, b): return a.level.value > b.level.value)
	return result
```

`get_shown` runs again when something it read changes. If you upgrade a tower, its row moves to the new place. If a tower reaches `min_level`, it gets a row right away.

Sort a copy, never `player.towers.value` itself. `filter()` already returns a new array. If you don't filter, start with `player.towers.value.duplicate()`.

A row that is filtered out is freed, and a new one is made when its item is back. To keep the row, with what the player typed into it, set `visible` in an `X.effect` of the row instead. A `VBoxContainer` leaves no gap for a hidden row.

`sort_custom` reads the levels many times. If you sort hundreds of rows, read each level only once. With 500 rows, upgrading a tower then took [2.1 ms instead of 4.1 ms](./performance.md#lists). For each tower, make a small array that starts with its level, and let Godot sort these arrays:

<!-- given: class Player: var towers := X.state([]) -->
<!-- given: var player := Player.new() -->
```gdscript
func by_level():
	var keyed: Array = player.towers.value.map(
		func(tower): return [-tower.level.value, tower.title, tower]
	)
	keyed.sort()
	return keyed.map(func(entry): return entry[2])
```

The minus sign puts the highest level first. Towers of the same level are sorted by their title.

## Switch Between Lists

Say the player selects a city, and the panel shows the towers of that city. Don't call `X.each` again for each city. Keep the city in a state, and pass a function that returns the list to show now:

<!-- given: class City: var towers := X.state([]) -->
<!-- given: func make_row(_tower): return Node.new() -->
```gdscript
var city := X.state()

func _ready():
	X.each(get_towers, $Rows, make_row)

func get_towers():
	return city.value.towers.value if city.value else []

func show_city(new_city: City):
	city.value = new_city
```

The rows only follow the towers of the selected city.

## Show That the List Is Empty

You can show a label when there are no rows. Put the label next to the parent of the rows, not in it, and give it its own `X.effect`:

<!-- given: var shown := X.derived(func(): return []) -->
<!-- given: func make_row(_tower): return Node.new() -->
```gdscript
func _ready():
	X.each(shown, $Rows, make_row)
	X.effect(
		func(): $Empty.visible = shown.value.is_empty()
	)
```

## Put a List Inside a Row

An item can have a list too, and its row can call `X.each` for it. Here, each tower has a state `gems` that holds an array of strings:

<!-- given: class Tower: var title := ""; var gems := X.state([]) -->
```gdscript
# tower_row.gd
extends HBoxContainer

var tower: Tower

func _ready():
	$Title.text = tower.title
	X.each(tower.gems, $Gems, make_gem)

func make_gem(gem: String):
	var label := Label.new()
	label.text = gem
	return label
```

A new gem adds one label to one row. When a tower leaves the list, its row is freed, and the list inside it stops.

## When It Stops

A list stops when its parent is freed. If the object that `make_row` belongs to is freed first, the list stops at its next change, because nothing can make rows any more.

To stop it earlier, keep the [scope](./scopes.md) that `X.each` returns and call `stop()` on it. This frees the rows too. After that, the parent can show another list.

## When Not to Use It

- **Nodes that are always there**, such as four counters for four resources. They are already in the scene, so give each one its own effect.
- **A list that never changes.** A `for` loop is enough.
- **Enemies and bullets that come and go on their own.** Add them as usual, and let them call `queue_free()`.

## Limits

- **One parent shows one list.** A second `X.each` for the same parent is [an error](./errors-and-limits.md#messages-from-xeno). Give each list its own parent.
- **Give the rows their own parent.** Other nodes in front of the rows stay there. But when the list is empty, the next row goes behind all other nodes, so a footer ends up above the rows.
- **Don't free a row yourself.** Remove its item from the list. If the player drags a row to another parent, it stays there, and it is still freed when its item leaves the list.
- **xeno doesn't see changes inside a dictionary.** If an item is a plain dictionary, `X.mark_changed` on the list doesn't help, because the item is still the same one. Put a state in the dictionary, or replace the item.
- **Don't call `X.each` in the `_ready()` of a node inside the parent.** The parent isn't ready yet, and [Godot refuses new children](./errors-and-limits.md#messages-from-godot) for it. Call `X.each` from the parent itself or from a node above it.
- **A removed row can't fade out yet.** It is freed at the end of the frame.

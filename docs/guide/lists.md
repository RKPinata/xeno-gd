# Lists

`X.sync_each` keeps one node for each item of a list. You give it the list, a container, and a function that makes the row for one item. xeno adds the row, keeps it in order, and frees it when its item leaves the list.

This panel shows a row for each tower. A tower is an object that holds its own state:

```gdscript
# tower.gd
class_name Tower
extends RefCounted

var title := "Archer"
var level := X.state(1)
```

The row is a scene of its own, here a button, and keeps itself in sync:

<!-- given: class Tower: var title := ""; var level := X.state(1) -->
```gdscript
# tower_row.gd
extends Button

var tower: Tower

func _ready():
	X.sync(func(): text = "%s, level %d" % [tower.title, tower.level.value])
	pressed.connect(func(): tower.level.value += 1)
```

The panel makes the rows. `Rows` is an empty `VBoxContainer` in its scene, and `row_scene` is the scene of the row:

```gdscript
# tower_panel.gd
extends VBoxContainer

@export var row_scene: PackedScene

var towers := X.state([])

func _ready():
	X.sync_each(towers, $Rows, make_row)

func make_row(tower):
	var row := row_scene.instantiate()
	row.tower = tower
	return row
```

`make_row` returns a new row and does not add it. It gives the row its tower first, because the row's `_ready` runs when xeno adds it. If you forget the `return`, there are no rows and no message.

Call `X.sync_each` once, in `_ready`. It follows the list from then on, and a second call adds all rows a second time. The container can be any node, for example a `Node2D` that holds one enemy for each item.

## Let each row look after itself

`X.sync_each` makes the rows, and each row looks after itself with `X.sync` in its own `_ready`. Press a button above, and one text is written. The list has not changed, so nothing else runs.

If the function that makes the row reads a state itself, a change of that state builds the whole row again:

```gdscript
# Works, but each new level replaces the label.
func make_row(tower):
	var row := Label.new()
	row.text = "%s, level %d" % [tower.title, tower.level.value]
	return row
```

This is never wrong, but it is slower, and the row loses its focus and selection.

A row without a scene can have its `X.sync` in the function. It belongs to the row, so you do not pass an owner:

```gdscript
func make_row(tower):
	var row := Label.new()
	X.sync(func(): row.text = "%s, level %d" % [tower.title, tower.level.value])
	return row
```

## Change the list

Write a new array to add or remove an item:

<!-- given: class Tower: var title := ""; var level := X.state(1) -->
<!-- given: var towers := X.state([]) -->
```gdscript
func add_tower(title):
	var tower := Tower.new()
	tower.title = title
	towers.value += [tower]

func sell(tower):
	towers.value = towers.value.filter(func(other): return other != tower)
```

`append` goes unnoticed, [as for any state](./state.md#change-arrays-and-dictionaries), unless you call `X.mark_changed(towers)` after it.

Each `+=` copies the array and updates the rows. To add many towers, collect them in an array and add that. In a [batch](./batching.md#group-writes), the rows are updated once, at the end.

## What keeps a row

An item that stays in the list keeps its row, also when it moves. It is the same node, so its focus, its selection and its running tweens survive.

| What happens | The row |
| --- | --- |
| A state that the row reads in its own `X.sync` changes | stays, and only that `X.sync` runs |
| Its item moves to another place in the list | stays, and moves |
| A state that `make_row` reads changes | is built again |
| Its item is replaced by another object, even one with the same content | is built again |
| Its item leaves the list | is freed |

Items are told apart as `is_same()` does, [like the values of a state](./state.md#what-counts-as-a-change). If a list holds equal items, such as two equal strings, each of them has a row. When one of them leaves, do not count on which of these rows goes.

If you load a saved game and create all objects again, all rows are built again too.

## Sort the rows

Pass a function that returns what to sort an item by. This puts the highest level first:

<!-- given: var towers := X.state([]) -->
<!-- given: func make_row(_tower): pass -->
```gdscript
func _ready():
	X.sync_each(towers, $Rows, make_row, by_level)

func by_level(tower):
	return -tower.level.value
```

It returns a number, a string, or an array of several. The lowest comes first, so negate a number to put the highest first. `null` comes before everything else. An object is [an error](./errors-and-limits.md#messages-from-xeno), for example a state without `.value`.

Towers of the same level keep the order of the list. To sort those by name, return `[-tower.level.value, tower.title]`. In strings, capitals come before small letters. To ignore the difference, use `tower.title.to_lower()`.

When a tower is upgraded, only its row moves. The list in `towers` stays as it is.

The function can read other states too. To let the player choose the order, put the choice in a state and return `tower.title if by_title.value else -tower.level.value`. When `by_title` changes, the rows move and none is built again.

## Filter the list

The list can be a state, a derived value, or a function that returns an array. A filter is such a function:

<!-- given: var towers := X.state([]) -->
<!-- given: func make_row(_tower): pass -->
```gdscript
var min_level := X.state(1)

func _ready():
	X.sync_each(get_shown, $Rows, make_row)

func get_shown():
	return towers.value.filter(is_shown)

func is_shown(tower):
	return tower.level.value >= min_level.value
```

It runs again when something it read changes. A tower that reaches `min_level` gets its row at once.

A row that is filtered out is freed, and a new one is made when its item is back. There are two other ways to leave out a row:

- **Set `visible` in the row's own `X.sync`.** Pass the state `min_level` to the row, as `make_row` passes the tower. The row keeps its node, and what the player typed into it. A `VBoxContainer` leaves no gap for it.
- **Return `null` in `make_row`.** It means no row for now. When a state that `make_row` read changes, it is called again, and the row it returns goes in the right place.

## Show that the list is empty

Put a label next to the container, not in it, and give it an `X.sync` of its own. The filtered list now has two readers, so make it a [derived value](./sync.md#choose-between-sync-and-derived):

<!-- given: var towers := X.state([]) -->
<!-- given: func is_shown(_tower): return true -->
<!-- given: func make_row(_tower): pass -->
```gdscript
var shown := X.derived(func(): return towers.value.filter(is_shown))

func _ready():
	X.sync_each(shown, $Rows, make_row)
	X.sync(func(): $Empty.visible = shown.value.is_empty())
```

## Put a list inside a row

A row can call `X.sync_each` for a list of its own. Here each tower has a state `gems` that holds an array of strings:

<!-- given: class Tower: var title := ""; var gems := X.state([]) -->
```gdscript
# tower_row.gd
extends HBoxContainer

var tower: Tower

func _ready():
	$Title.text = tower.title
	X.sync_each(tower.gems, $Gems, make_gem)

func make_gem(gem):
	var label := Label.new()
	label.text = gem
	return label
```

A new gem adds one label to one row. The inner list stops when its row is freed.

## When it stops

The list stops, and its rows are freed, when the container is freed. It also stops when an `X.sync` in the same place would, which is usually when the node that calls it is freed. [Lifetime and owners](./lifetime.md#lists) has the exact rule.

To stop it earlier, keep the [scope](./scopes.md) that `X.sync_each` returns and call `stop()` on it. That frees the rows too.

## Limits

- **The rows need a container of their own.** Other children in front of the rows stay there. But once the list has been empty, new rows land behind any other child.
- **Do not free a row yourself.** Remove its item from the list. A row that the player drags to another container stays there, and is still freed when its item leaves the list.
- **Changes inside a dictionary go unnoticed.** If an item is a plain dictionary, `X.mark_changed` on the list does not help, because the item is still the same one. Put a state in the dictionary, or replace the item.
- **Do not change the list from a new row.** `make_row` and the row's `_ready` run while xeno goes through the list, so the rows can miss what they write to it. Defer the write: `add_tower.call_deferred("Mage")`.
- **The container cannot be filled from inside.** In `_ready` of a node inside the container, [Godot refuses new children](./errors-and-limits.md#messages-from-godot). Call `X.sync_each` from the container itself or from a node above it.
- **A removed row cannot fade out yet.** It is freed at the end of the frame.

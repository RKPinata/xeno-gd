# Lists

## Basic Example

So far, each effect has kept a node in sync that was already in the scene. But sometimes the number of nodes depends on the state too. A panel may show a row for each tower that the player owns, and the player buys and sells towers. A tower is an object that holds its own state:

```gdscript
# tower.gd
class_name Tower
extends RefCounted

var title := "Archer"
var level := X.state(1)
```

With `X.effect`, we could loop over the towers and make all the rows again on each change. `Rows` is an empty `VBoxContainer` in the scene of the panel:

```gdscript
# tower_panel.gd
extends VBoxContainer

var towers := X.state([])

func _ready():
	X.effect(func():
		for old_row in $Rows.get_children():
			old_row.queue_free()
		for tower in towers.value:
			var row := Button.new()
			row.text = "%s, level %d" % [tower.title, tower.level.value]
			row.pressed.connect(func(): tower.level.value += 1)
			$Rows.add_child(row))
```

The texts are always right. However, the effect has read the level of every tower, so pressing one button frees all the rows and makes new ones. The button that was pressed is gone, and the keyboard focus with it. The same happens to a text selection, or to a tween that was running on a row.

To avoid this, use `X.sync_each`, which **keeps one node for each item of a list**. This time, the row is a scene of its own, here a button, and keeps itself in sync:

<!-- given: class Tower: var title := ""; var level := X.state(1) -->
```gdscript
# tower_row.gd
extends Button

var tower: Tower

func _ready():
	X.effect(func(): text = "%s, level %d" % [tower.title, tower.level.value])
	pressed.connect(func(): tower.level.value += 1)
```

The panel only says how to make a row for one tower. `row_scene` is the scene of the row:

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

`X.sync_each` expects the list, a container, and a function that makes the row for one item. xeno adds the row to the container, keeps it in order, and frees it when its item leaves the list.

Notice that `make_row` returns a new row and does not add it. It gives the row its tower first, because the row's `_ready` runs when xeno adds it. If you forget the `return`, there are no rows and no message.

Call `X.sync_each` once, in `_ready`. It follows the list from then on, and a second call adds all rows a second time. The container can be any node, for example a `Node2D` that holds one enemy for each item.

## Let Each Row Look After Itself

In the example above, the work is divided: `X.sync_each` makes the rows, and each row looks after itself with `X.effect` in its own `_ready`. When you press a button, one text is written. The list has not changed, so nothing else runs.

What if the function that makes the row reads a state itself? Then a change of that state builds the whole row again:

```gdscript
# Works, but each new level replaces the label.
func make_row(tower):
	var row := Label.new()
	row.text = "%s, level %d" % [tower.title, tower.level.value]
	return row
```

This is never wrong, and the other rows stay as they are. But it is slower than writing one text, and the row loses its focus and selection.

You don't need a scene to avoid this. A row without a scene can have its `X.effect` in the function:

```gdscript
func make_row(tower):
	var row := Label.new()
	X.effect(func(): row.text = "%s, level %d" % [tower.title, tower.level.value])
	return row
```

You do not pass an owner here. xeno stops the effect when the tower leaves the list, or when its row is built again.

## Change the List

To add or remove an item, write a new array:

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

`append`, on the other hand, changes the array in place. This goes unnoticed, [as for any state](./state.md#change-arrays-and-dictionaries), unless you call `X.mark_changed(towers)` after it.

Each `+=` copies the array and updates the rows. So to add many towers, collect them in an array first and add that. In a [batch](./batching.md#group-writes), the rows are updated once, at the end.

## What Keeps a Row

You might expect that writing a new array replaces all the rows. It doesn't, because xeno compares the items and not the arrays. An item that stays in the list keeps its row, even when it moves. It is the same node, so its focus, its selection, and its running tweens survive.

| What happens | The row |
| --- | --- |
| A state that the row reads in its own `X.effect` changes | stays, and only that `X.effect` runs |
| Its item moves to another place in the list | stays, and moves |
| A state that `make_row` reads changes | is built again |
| Its item is replaced by another object, even one with the same content | is built again |
| Its item leaves the list | is freed |

Items are told apart as `is_same()` does, [like the values of a state](./state.md#what-counts-as-a-change). So if you load a saved game and create all objects again, all rows are built again too.

If a list holds equal items, such as two equal strings, each of them has a row. When one of them leaves, do not count on which of these rows goes.

## Sort the Rows

The rows are in the order of the list. But what if we want to show the highest level first, and leave the list as it is? For this, pass a function that returns what to sort an item by:

<!-- given: var towers := X.state([]) -->
<!-- given: func make_row(_tower): pass -->
```gdscript
func _ready():
	X.sync_each(towers, $Rows, make_row, by_level)

func by_level(tower):
	return -tower.level.value
```

When a tower is upgraded, only its row moves. The list in `towers` does not change.

The function returns a number, a string, or an array of several. The lowest comes first, which is why we negate the level to put the highest first. `null` comes before everything else. An object is [an error](./errors-and-limits.md#messages-from-xeno), for example a state without `.value`.

Towers of the same level keep the order of the list. To sort those by name, return `[-tower.level.value, tower.title]`. In strings, capitals come before small letters. To ignore the difference, use `tower.title.to_lower()`.

The function can read other states too. To let the player choose the order, put the choice in a state and return `tower.title if by_title.value else -tower.level.value`. When `by_title` changes, the rows move and none is built again.

## Filter the List

To show only some of the towers, we can give `X.sync_each` a filtered list. The list does not have to be a state: it can also be a derived value, or a function that returns an array. Here we use a function to show the towers that have reached a certain level:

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

`get_shown` runs again when something it read changes. As a result, a tower that reaches `min_level` gets its row at once.

A row that is filtered out is freed, and a new one is made when its item is back. There are two other ways to leave out a row:

- **Set `visible` in the row's own `X.effect`.** Pass the state `min_level` to the row, as `make_row` passes the tower. The row keeps its node, and what the player typed into it. A `VBoxContainer` leaves no gap for it.

- **Return `null` in `make_row`.** It means no row for now. When a state that `make_row` read changes, it is called again, and the row it returns goes in the right place.

## Show That the List Is Empty

When the filter leaves nothing to show, the container is empty, and the player may wonder why. To show a label instead, put it next to the container, not in it, and give it an `X.effect` of its own.

The filtered list now has two readers, the rows and the label, so make it a [derived value](./effect.md#effect-vs-derived):

<!-- given: var towers := X.state([]) -->
<!-- given: func is_shown(_tower): return true -->
<!-- given: func make_row(_tower): pass -->
```gdscript
var shown := X.derived(func(): return towers.value.filter(is_shown))

func _ready():
	X.sync_each(shown, $Rows, make_row)
	X.effect(func(): $Empty.visible = shown.value.is_empty())
```

## Put a List Inside a Row

An item can hold a list as well, and its row can call `X.sync_each` for it. Here each tower has a state `gems` that holds an array of strings:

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

## When It Stops

A list stops, and its rows are freed, when the container is freed. It also stops when an `X.effect` in the same place would, which is usually when the node that calls it is freed. [Lifetime and Owners](./lifetime.md#lists) has the exact rule.

To stop it earlier, keep the [scope](./scopes.md) that `X.sync_each` returns and call `stop()` on it. That frees the rows too.

## Limits

- **The rows need a container of their own.** Other children in front of the rows stay there. But once the list has been empty, new rows land behind any other child.

- **Do not free a row yourself.** Remove its item from the list instead. A row that the player drags to another container stays there, and is still freed when its item leaves the list.

- **Changes inside a dictionary go unnoticed.** If an item is a plain dictionary, `X.mark_changed` on the list does not help, because the item is still the same one. Put a state in the dictionary, or replace the item.

- **Do not change the list from a new row.** `make_row` and the row's `_ready` run while xeno goes through the list, so the rows can miss what they write to it. Defer the write: `add_tower.call_deferred("Mage")`.

- **The container cannot be filled from inside.** In `_ready` of a node inside the container, [Godot refuses new children](./errors-and-limits.md#messages-from-godot). Call `X.sync_each` from the container itself or from a node above it.

- **A removed row cannot fade out yet.** It is freed at the end of the frame.

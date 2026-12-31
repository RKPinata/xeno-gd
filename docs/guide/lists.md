# Lists

## Basic Example

So far, each effect has kept a node in sync that was already in the scene. But sometimes the number of nodes depends on the state too. A panel may show a row for each tower that the player owns, and the player buys and sells towers.

In plain Godot, you would write a loop:

<!-- no-check: only the idea -->
```gdscript
for tower in towers:
	$Rows.add_child(make_row(tower))
```

`X.each` is that loop, but it **stays up to date**:

<!-- no-check: only the idea -->
```gdscript
X.each(towers, $Rows, make_row)
```

When the player buys a tower, its row appears. When they sell one, its row is freed. The other rows are not touched, so they keep their focus, their selection, and their running tweens.

Here is the whole example. A tower is an object, and what changes about it is a state of its own:

```gdscript
# tower.gd
class_name Tower
extends RefCounted

var title := "Archer"
var level := X.state(1)
```

The row is a scene of its own, here a button, and shows one tower:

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

The panel decides which rows there are. `Rows` is an empty `VBoxContainer` in its scene, and `row_scene` is the scene of the row:

```gdscript
# tower_panel.gd
extends PanelContainer

@export var row_scene: PackedScene

var towers := X.state([])

func _ready():
	X.each(towers, $Rows, make_row)

func make_row(tower):
	var row := row_scene.instantiate()
	row.tower = tower
	return row
```

Read the call like a sentence: for each of the `towers`, in `$Rows`, `make_row`.

- **The list** is a state that holds an array. It can also be a [derived value](#sort-and-filter) or a function that returns an array. Pass `towers` and not `towers.value`, which is a plain array that cannot say when it changes.
- **The parent** is the node that the rows go into. It can be any node, for example a `Node2D` that holds an enemy for each item, or `self` if the script is on the container.
- **The function** gets one item and returns a new node for it. xeno adds the node, keeps it in order, and frees it later. Give the row its tower, and let the row do the rest in its `_ready()`. That runs when xeno adds it, so in `make_row` the row has no `@onready` variables yet.

Call `X.each` once, in `_ready()`. It follows the list from then on.

## Two Kinds of Change

There are two things that can change, and each has its own answer:

| What changes | Example | Who reacts |
| --- | --- | --- |
| **Which** items there are | `towers.value += [tower]` | `X.each` adds, moves, or frees a row |
| Something **about** an item | `tower.level.value += 1` | the `X.effect` in that tower's row |

So when you press a button in the example, one text is written. The list has not changed, so nothing else runs.

The rule for items is short: **if it changes and you show it, make it a state**, and read it in an effect of the row. `make_row` itself runs once for each item, whatever it reads:

```gdscript
# Wrong: the text never changes.
func make_row(tower):
	var row := Label.new()
	row.text = "%s, level %d" % [tower.title, tower.level.value]
	return row
```

A row does not need a scene of its own for this. The effect can also be in the function:

```gdscript
func make_row(tower):
	var row := Label.new()
	X.effect(
		func(): row.text = "%s, level %d" % [tower.title, tower.level.value]
	)
	return row
```

You do not pass an owner here. xeno stops the effect when the tower leaves the list.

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

`towers.value.append(tower)`, on the other hand, changes the array in place. This goes unnoticed, [as for any state](./state.md#change-arrays-and-dictionaries). When you run the game from the editor, xeno [warns you](./errors-and-limits.md#messages-from-xeno) about it.

To move an item, change a copy and write that:

<!-- given: var towers := X.state([]) -->
```gdscript
func move_up(tower):
	var next: Array = towers.value.duplicate()
	var place := next.find(tower)
	if place > 0:
		next.remove_at(place)
		next.insert(place - 1, tower)
		towers.value = next
```

Each write copies the array and updates the rows. So to add many towers, collect them in an array first and add that. In a [batch](./batching.md#group-writes), the rows are updated once, at the end.

## What Keeps a Row

You might expect that writing a new array replaces all the rows. It doesn't, because xeno compares the items and not the arrays. An item that stays in the list keeps its row, even when it moves.

| What happens | The row |
| --- | --- |
| A state that the row reads in an `X.effect` changes | stays, and only that `X.effect` runs |
| Its item moves to another place in the list | stays, and moves |
| Its item is replaced by another object, even one with the same content | is made again |
| Its item leaves the list | stops following states at once, and is freed at the end of the frame |

Items are told apart as `is_same()` does, [like the values of a state](./state.md#what-counts-as-a-change). So if you load a saved game and create all objects again, all rows are made again too.

If a list holds equal items, such as two equal strings, each of them has a row. When one of them leaves, do not count on which of these rows goes. If a row has something of its own, such as the progress of a unit that is being built, use an object for each item.

## Sort and Filter

The rows are in the order of the list. To show them in another order, or only some of them, put that in a [derived value](./derived.md), and pass it as the list:

<!-- given: var towers := X.state([]) -->
<!-- given: func make_row(_tower): return Node.new() -->
```gdscript
var min_level := X.state(1)
var shown := X.derived(get_shown)

func _ready():
	X.each(shown, $Rows, make_row)

func get_shown():
	var some: Array = towers.value.filter(func(tower): return tower.level.value >= min_level.value)
	some.sort_custom(func(a, b): return a.level.value > b.level.value)
	return some
```

`get_shown` runs again when something it read changes. As a result, a tower that is upgraded moves to its new place, and one that reaches `min_level` gets its row at once.

Sort a copy, and never `towers.value` itself. `filter()` returns a new array, so here that is given. Without it, begin with `towers.value.duplicate()`.

A row that is filtered out is freed, and a new one is made when its item is back. To keep the row, with what the player typed into it, set `visible` in an `X.effect` of the row instead. A `VBoxContainer` leaves no gap for it.

`sort_custom` reads the levels many times. If you sort hundreds of rows, read each one once, and let Godot sort arrays that begin with it. For 500 rows, this took [less than half the time](./performance.md#lists):

<!-- given: var towers := X.state([]) -->
```gdscript
func by_level():
	var keyed: Array = towers.value.map(func(tower): return [-tower.level.value, tower.title, tower])
	keyed.sort()
	return keyed.map(func(entry): return entry[2])
```

This also sorts towers of the same level by their title.

## Switch Between Lists

A panel may show the towers of whichever city is selected. Do not call `X.each` again for each city. Keep the city in a state, and pass a function that returns the list to show now:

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

The panel follows the towers of the selected city, and no other.

## Show That the List Is Empty

When there is nothing to show, the player may wonder why. To show a label instead, put it next to the parent of the rows, not in it, and give it an `X.effect` of its own:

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

An item can hold a list as well, and its row can call `X.each` for it. Here each tower has a state `gems` that holds an array of strings:

<!-- given: class Tower: var title := ""; var gems := X.state([]) -->
```gdscript
# tower_row.gd
extends HBoxContainer

var tower: Tower

func _ready():
	$Title.text = tower.title
	X.each(tower.gems, $Gems, make_gem)

func make_gem(gem):
	var label := Label.new()
	label.text = gem
	return label
```

A new gem adds one label to one row. When a tower leaves, its row is freed, and the inner list goes with it.

## When It Stops

A list lives as long as its parent. It stops when that is freed. It also stops when the object that `make_row` belongs to is gone, at the next change of the list, because nobody can make rows any more.

To stop it earlier, keep the [scope](./scopes.md) that `X.each` returns and call `stop()` on it. That frees the rows too. After that, the parent can show another list.

## When Not to Use It

- **For nodes that are always there**, such as four counters for four resources. They are in the scene already, so give each its own effect.
- **For a list that never changes.** A `for` loop is enough.
- **For enemies and bullets that come and go on their own.** Add them as usual, and let them call `queue_free()`.

## Limits

- **One parent shows one list.** A second `X.each` for the same parent is [an error](./errors-and-limits.md#messages-from-xeno). Give each list a parent of its own.

- **Give the rows a parent of their own.** Other children in front of the rows stay there. But once the list has been empty, new rows land behind any other child, such as a footer.

- **Do not free a row yourself.** Remove its item from the list instead. A row that the player drags to another parent stays there, and is still freed when its item leaves the list.

- **Changes inside a dictionary go unnoticed.** If an item is a plain dictionary, `X.mark_changed` on the list does not help, because the item is still the same one. Put a state in the dictionary, or replace the item.

- **The parent cannot be filled from inside.** In `_ready()` of a node inside the parent, [Godot refuses new children](./errors-and-limits.md#messages-from-godot). Call `X.each` from the parent itself or from a node above it.

- **A removed row cannot fade out yet.** It is freed at the end of the frame.

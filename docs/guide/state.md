# State

## Basic Example

`X.state` creates a **state**: an object that holds one value. Use it for a value that other code shows or reacts to, such as the player's health:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)

func take_damage(amount: int):
	health.value -= amount
```

Give `X.state` the first value. After that, you read and write it with `.value`, and operators such as `-=` work too. `X.state()` with no first value starts as `null`.

A health bar can now show the health, and update when it changes:

<!-- given: class Player extends Node: var health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.effect(
		func(): value = player.health.value
	)
```

The effect reads `player.health.value`, so it **depends on** that state. It runs again when you write a different value. A [derived value](./derived.md) that reads a state depends on it too.

You can read and write a state anywhere. Outside an effect or derived value, reading `.value` only gives you the current value.

## Why `.value`?

xeno can't see when a script reads or changes a plain variable. It needs a property with a getter and a setter, which are functions that run when you read or write it.

`.value` is a property like that. Its getter remembers which effects and derived values read it, and its setter updates them. It works roughly like this:

<!-- given: func remember_reader(): pass -->
<!-- given: func update_readers(): pass -->
```gdscript
# A sketch of the idea, not the real code.
extends RefCounted

var value:
	get:
		remember_reader()
		return value
	set(new_value):
		value = new_value
		update_readers()
```

[How It Works](./how-it-works.md) has the details.

## Name and Declare It

It's easy to forget `.value`, and `health` is not the same as `health.value`. These habits help:

- **Declare it with `:=` or [its class](#give-the-value-a-type)**, as in `var health := X.state(100)`. The editor then knows it is a state, and shows an error for `health -= 10` before you run the game.
- **Name it after what it holds**, such as `health` or `is_open`. You don't need a prefix, because `.value` already shows that it is a state.
- **Use the type when you pass it on**, as in `func bind_to(health: ReactiveState)`.

The editor doesn't find these mistakes:

| Without `.value` | What happens |
| --- | --- |
| `str(health)` or `"%d HP" % health` | The text is not the number: `str(health)` gives `<ReactiveState: 100>`. With `%d`, Godot reports an error when the line runs. |
| `if health:` | Always true, even at 0. Write `if health.value:`. |

## Pass the State to Share the Value

Say you want a health bar that works for the player and for enemies. Give it a function that takes the health to show. Passing the value doesn't work:

```gdscript
# health_bar.gd
extends ProgressBar

# Wrong: health is only a number here, so the bar never changes.
func bind_to(health: int):
	X.effect(
		func(): value = health
	)
```

`player.health.value` is a plain number, so the bar gets a copy that never updates. Pass the state itself, as in `bar.bind_to(player.health)`:

```gdscript
# health_bar.gd
extends ProgressBar

func bind_to(health: ReactiveState):
	X.effect(
		func(): value = health.value
	)
```

## Limit a Value

Health should stay between 0 and 100. Put the state behind a property that clamps it, so that no script can set it too low or too high:

```gdscript
extends CharacterBody2D

var _health := X.state(100)

var health: int:
	get: return _health.value
	set(new_health): _health.value = clampi(new_health, 0, 100)
```

Other code now uses `health` without `.value`. Reads and writes still go through the state, so an effect that reads `health` still depends on it.

## What Counts as a Change

If a player at full health drinks a potion, your script may write 100 to a state that already holds 100. Nothing has changed, so nothing runs.

xeno compares the old and new value with [`is_same()`](https://docs.godotengine.org/en/stable/classes/class_@globalscope.html#class-globalscope-method-is-same). If they are the same, the write does nothing:

| Old value | Written value | Change? |
| --- | --- | --- |
| `1` | `1` | No |
| `1` | `1.0` | No in `X.state(1)`, which [converts it](#when-another-type-is-written). Yes in `X.state()`, because the type is different |
| `"a"` | `"a"` | No |
| `Vector2(1, 1)` | `Vector2(1, 1)` | No |
| `NAN` | `NAN` | No |
| `[1]` | the same array | No, even if its contents changed |
| `[1]` | another array `[1]` | Yes |

Dictionaries, packed arrays, and objects work like arrays. They only count as changed when you replace them.

## Change Arrays and Dictionaries

xeno sees when you **replace** the value of a state. It doesn't see when you change something inside an array, dictionary, or object:

<!-- given: var items := X.state([]) -->
```gdscript
items.value.append("potion")  # Nothing updates.
items.value[0] = "elixir"     # Nothing updates.
```

Both lines read the array and then change it. Neither one writes to `.value`, so xeno doesn't see the change.

You can write a new array:

<!-- given: var items := X.state([]) -->
```gdscript
items.value += ["potion"]
```

`+=` makes a new array and writes it to `.value`, so it counts as a change. This copies the array each time.

Or change the array, then call `X.mark_changed` with the state:

<!-- given: var items := X.state([]) -->
```gdscript
items.value.append("potion")
items.value.sort()
X.mark_changed(items)
```

This copies nothing, and each effect that depends on the state runs once. If you changed several states, you can [mark them all at once](./batching.md#mark-several-changes-at-once).

`X.mark_changed` doesn't get past a derived value or an [`X.from`](./from.md) that returns the array itself. The result is still the same array, so [nothing that depends on it runs](./derived.md#an-unchanged-result-stops-the-update). Return a copy there instead, such as `items.value.duplicate()`.

Vectors, colors, and other types that Godot copies don't have this problem. When you set one part, Godot writes the whole value back:

<!-- given: var target := X.state(Vector2.ZERO) -->
```gdscript
target.value.x = 5  # Counts as a change.
```

This only works when the state holds the vector directly. If the vector is inside an array, dictionary, or object in the state, use one of the two ways above.

## Put States Inside Objects

Say each item in an inventory has a title and a count. If the inventory is one state, you have to call `X.mark_changed` each time a count changes, and everything that reads the inventory runs.

Give each item its own state for the count instead:

```gdscript
class_name Item
extends RefCounted

var title := ""
var count := X.state(1)
```

The title of an item stays the same, so it's a plain variable. The count changes, so it's a state.

A label that shows `item.count.value` now updates when that count changes, and ignores the other items. You don't need `X.mark_changed`.

The list can be a state too, with an array of `Item` in it. An effect that reads the array and the counts runs when either changes. To show a row for each item, use [`X.each`](./lists.md).

A state doesn't look inside what it holds. If `selected` is a state that holds an `Item`, nothing runs when you change `selected.value.title`. If a state holds a node and the node is freed, the state keeps the invalid object until you write something else.

## Give the Value a Type

With `:=`, the editor knows that a variable is a state, but not what is in it. `.value` is then a `Variant`, so write the type when you store it in a variable. With Godot's default settings, `:=` is a parse error here:

<!-- given: var health := X.state(100) -->
<!-- no-check: the second line is the error being shown -->
```gdscript
var hp: int = health.value  # Works.
var hp := health.value      # Parse error: the type is inferred from a Variant.
```

If you write down the class of the state, the editor knows the type of its value and finds mistakes before you run the game:

<!-- no-check: the last lines are the errors being shown -->
```gdscript
var health: ReactiveInt = X.state(100)

var hp := health.value  # Known to be an int.
health.value = "full"   # Parse error.
health -= 10            # Parse error: .value is missing.
```

**A state that starts as one of the types below keeps that type.** `X.state` picks the class from the first value:

| First value | Class | `.value` |
| --- | --- | --- |
| `X.state(100)` | `ReactiveInt` | `int` |
| `X.state(1.5)` | `ReactiveFloat` | `float` |
| `X.state(false)` | `ReactiveBool` | `bool` |
| `X.state("")` | `ReactiveString` | `String` |
| `X.state(Vector2.ZERO)` | `ReactiveVector2` | `Vector2` |
| `X.state(Vector2i.ZERO)` | `ReactiveVector2i` | `Vector2i` |
| `X.state(Vector3.ZERO)` | `ReactiveVector3` | `Vector3` |
| `X.state(Vector3i.ZERO)` | `ReactiveVector3i` | `Vector3i` |
| `X.state(Color.WHITE)` | `ReactiveColor` | `Color` |
| `X.state(&"idle")` | `ReactiveStringName` | `StringName` |
| `X.state(^"Player")` | `ReactiveNodePath` | `NodePath` |
| `X.state()` and every other type | `ReactiveAny` | `Variant`: it can hold anything |

With `:=`, you get the same state, and it keeps its type too. The editor just doesn't know its class.

### When Another Type Is Written

`X.state(100)` always holds an `int`. If you write another number or a boolean to it, it is converted, as in any typed variable. Anything else is an error, and the state keeps its old value:

| Written to `X.state(100)` | Result |
| --- | --- |
| `90.0`, which is how JSON reads `90` | `90` |
| `62.5` | `62` |
| `true` | `1` |
| `null`, text such as `"80"`, an array, an object | An error |

So be careful with the first value:

- **Start with `100.0` if the value can have a fraction.** With `X.state(100)`, `health.value *= 0.5` drops the fraction.
- **Start with `X.state()` if the value can be missing.** It is `null` until you write to it, and takes any type.

The other types work the same way. If Godot can convert the value, the state takes it. Anything else is an error:

| State | Also takes |
| --- | --- |
| `String`, `StringName`, `NodePath` | Each other, as the same text |
| `Vector2`, `Vector3` | `Vector2i`, `Vector3i` |
| `Vector2i`, `Vector3i` | `Vector2`, `Vector3`, without the fraction: `(-2.7, 2.7)` becomes `(-2, 2)` |
| `Color` | The name or code of a color, such as `"red"` or `"#ff0000"`, and a number such as `0xff0000ff` |

Text that isn't a color is an error too, and the state keeps its old color.

### A Type of Your Own

`X.state(enemy)` can hold anything, because xeno can't know which class you mean. For a class that you use a lot, extend `ReactiveState` and declare `value` with that type:

<!-- given: class Enemy extends Node: var title := "" -->
```gdscript
extends CanvasLayer

class EnemyState extends ReactiveState:
	var value: Enemy:
		get: return read()
		set(new_value): write(new_value)

var target := EnemyState.new()

func _ready():
	X.effect(
		func(): $Target.text = target.value.title if target.value else ""
	)
```

`read()` returns the value and remembers what read it. `write()` changes it and updates everything that depends on it. An `EnemyState` starts as `null`, and you can use it anywhere you can use a state. The editor autocompletes `target.value.` and knows the types.

A typed array or an enum can't be `null`, so give it a first value in `_init`:

```gdscript
class NamesState extends ReactiveState:
	var value: Array[String]:
		get: return read()
		set(new_value): write(new_value)

	func _init():
		value = []
```

If a function takes any kind of state, use `ReactiveState` as the type of its parameter.

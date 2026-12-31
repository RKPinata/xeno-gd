# State

## Basic Example

In a Godot script, the health of a player is usually a plain variable:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := 100
```

A health bar can read `player.health` at any time, but it cannot follow it. When the player takes damage, nothing tells the bar, so the bar keeps showing the old number.

For a value that others should follow, use a **state** instead. A state is an object that holds one value:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)

func take_damage(amount: int):
	health.value -= amount
```

`X.state` takes the first value. After that, `.value` reads and writes what the state holds, and the usual operators such as `-=` work on it. Without an argument, `X.state()` starts as `null`.

Now the bar can follow the health:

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

Here, `X.effect` creates an effect. The effect reads `player.health.value`, so it **depends on** that state, and is updated when you write a different value. The same goes for a [derived value](./derived.md) that reads a state.

You can read and write a state anywhere. Outside an effect or derived value, reading `.value` only returns the current value.

## Why `.value`?

Why does a state need `.value`, instead of letting others follow the variable itself? When a script reads or assigns a plain variable, other code has no way to notice.

A property, on the other hand, can have a getter and a setter: functions that run when the property is read and written. `.value` is such a property. Its getter remembers who is reading, and its setter updates everything that depends on it. You can think of a state like this:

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

What really happens is explained in [How It Works](./how-it-works.md).

## Name and Declare It

The downside of `.value` is that you can forget it, and `health` is not the same thing as `health.value`. Three habits prevent most mistakes:

- **Declare it with `:=` or [its class](#give-the-value-a-type)**, as in `var health := X.state(100)`. The editor then knows that it is a state, and reports `health -= 10` before the game runs.

- **Name it after what it holds**, such as `health` or `is_open`. You don't need a prefix, because `.value` already shows that it is a state.

- **Use the type when you pass it on**, as in `func bind_to(health: ReactiveState)`.

However, two mistakes get past the editor:

| Without `.value` | What happens |
| --- | --- |
| `str(health)` or `"%d HP" % health` | The text is not the number: `str(health)` gives `<ReactiveState: 100>`. With `%d`, Godot reports an error when the line runs. |
| `if health:` | Always true, even at 0. Write `if health.value:`. |

## Pass the State to Share the Value

A health bar that works for enemies too should not have to know the player. Instead, it can receive the health to show through a function. We could try to pass the value:

```gdscript
# health_bar.gd
extends ProgressBar

# Wrong: health is only a number here, so the bar never changes.
func bind_to(health: int):
	X.effect(
		func(): value = health
	)
```

`player.health.value` is a plain number, so the function receives a copy that never updates. When the receiver should follow later changes, pass the state itself:

```gdscript
# health_bar.gd
extends ProgressBar

func bind_to(health: ReactiveState):
	X.effect(
		func(): value = health.value
	)
```

## Limit a Value

Health should stay between 0 and 100. Instead of clamping it in every script that changes it, wrap the state in a property, and put the limits in its setter:

```gdscript
extends CharacterBody2D

var _health := X.state(100)

var health: int:
	get: return _health.value
	set(new_health): _health.value = clampi(new_health, 0, 100)
```

Other code now uses `health` without `.value`. The property still goes through the state, so reads and writes are tracked like any other.

## What Counts as a Change

Not every write updates something. For example, if a player at full health drinks a potion, the script may write 100 to a state that already holds 100, and there is nothing to update.

A write counts as a change only if [`is_same()`](https://docs.godotengine.org/en/stable/classes/class_@globalscope.html#class-globalscope-method-is-same) says that the new value differs from the old one. Other writes do nothing:

| Old value | Written value | Change? |
| --- | --- | --- |
| `1` | `1` | No |
| `1` | `1.0` | No in `X.state(1)`, which [converts it](#when-another-type-is-written). Yes in `X.state()`, where the type differs |
| `"a"` | `"a"` | No |
| `Vector2(1, 1)` | `Vector2(1, 1)` | No |
| `NAN` | `NAN` | No |
| `[1]` | the same array | No, even if its contents changed |
| `[1]` | another array `[1]` | Yes |

Dictionaries, packed arrays, and objects behave like arrays: only replacing them counts as a change.

## Change Arrays and Dictionaries

As the last rows show, a state notices when its value is **replaced**. It does not notice when you change an array, dictionary, or object in place:

<!-- given: var items := X.state([]) -->
```gdscript
items.value.append("potion")  # Nothing updates.
items.value[0] = "elixir"     # Nothing updates.
```

Both lines read the array through `.value` and then change it. Nothing is assigned to `.value`, so its setter does not run.

There are two ways to make such a change count. The first is to write a new array:

<!-- given: var items := X.state([]) -->
```gdscript
items.value += ["potion"]
```

For arrays, `+=` on `.value` creates a new array and writes it, so this counts as a change. It copies the array each time.

The second is to change the array in place, and then call `X.mark_changed()` with the state:

<!-- given: var items := X.state([]) -->
```gdscript
items.value.append("potion")
items.value.sort()
X.mark_changed(items)
```

This copies nothing, and each effect that depends on the state runs once. To announce changes in several states together, see [Batching and Tracking](./batching.md#announce-several-in-place-changes).

Watch out for one case, though: a derived value or an [`X.from`](./from.md) that returns the array itself has the same result as before, so [what depends on it does not run](./derived.md#an-unchanged-result-stops-the-update).

Vectors, colors, and other types that Godot copies on assignment do not have this problem. Setting a component writes the whole value back:

<!-- given: var target := X.state(Vector2.ZERO) -->
```gdscript
target.value.x = 5  # Counts as a change.
```

This only applies when the state holds the vector directly. A vector inside a dictionary or object in a state is part of an in-place change.

## Put States Inside Objects

Each item in an inventory has a title and a count. With one state around the whole inventory, every change of a count has to be announced, and updates everything that reads the inventory.

Instead, give each field a state of its own:

```gdscript
class_name Item
extends Resource

var title := X.state("")
var count := X.state(1)
```

Effects then depend on single fields, and no `mark_changed` is needed. A label that shows `item.count.value` updates when that count changes, and ignores the other items.

The list itself can be a state that holds an array of `Item`. An effect that reads both the array and the counts follows both. To show a row for each item, use [`X.each`](./lists.md).

A state does not look inside what it holds. If `selected` is a state that holds a `Resource`, changing an ordinary property of that resource notifies nobody. The same goes for a state that holds a node that is later freed: the state keeps the invalid object until you write something else.

## Give the Value a Type

When you declare a state with `:=`, the editor knows that it is a state, but not what it holds. `.value` is then a `Variant`, so name the type when you read it into a variable. Under Godot's default settings, inferring it is a parse error:

<!-- given: var health := X.state(100) -->
<!-- no-check: the second line is the error being shown -->
```gdscript
var hp: int = health.value  # Works.
var hp := health.value      # Parse error: the type is inferred from a Variant.
```

If you write down the class of the state instead, the editor knows the type of the value, and finds mistakes before the game runs:

<!-- no-check: the last lines are the errors being shown -->
```gdscript
var health: ReactiveInt = X.state(100)

var hp := health.value  # Known to be an int.
health.value = "full"   # Parse error.
health -= 10            # Parse error: .value is missing.
```

This is possible because **a state that starts as one of the types below keeps that type**. `X.state` picks the class from the first value:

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

With `:=`, the state is the same, and it keeps its type as well. Only the editor does not know its class.

### When Another Type Is Written

What happens when you write another type to `X.state(100)`? Numbers and booleans are converted, as in any typed variable. Other values are an error, and the state keeps what it had:

| Written to `X.state(100)` | Result |
| --- | --- |
| `90.0`, which is how JSON reads `90` | `90` |
| `62.5` | `62` |
| `true` | `1` |
| `null`, text such as `"80"`, an array, an object | An error |

So the first value matters:

- **Start with `100.0` if the value can have a fraction.** With `X.state(100)`, `health.value *= 0.5` loses it.

- **Start with `X.state()` if the value can be missing.** It holds `null` until you write to it, and takes any type.

The other types work the same way. A state converts what Godot can turn into its type, and anything else is an error:

| State | Also takes |
| --- | --- |
| `String`, `StringName`, `NodePath` | Each other, as the same text |
| `Vector2`, `Vector3` | `Vector2i`, `Vector3i` |
| `Vector2i`, `Vector3i` | `Vector2`, `Vector3`, without the fraction: `(-2.7, 2.7)` becomes `(-2, 2)` |
| `Color` | The name or code of a color, such as `"red"` or `"#ff0000"`, and a number such as `0xff0000ff` |

Text that is not a color is an error too, and the state keeps the color it had.

### A Type of Your Own

`X.state(enemy)` can hold anything, because it cannot know which class you mean. For a class that you use in many places, extend `ReactiveState` and declare `value` with that type:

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

Here, `read()` returns the value and tracks the read, and `write()` changes it and updates everything that depends on it. An `EnemyState` starts as `null` and works wherever a state does. The editor completes `target.value.` and knows what it returns.

A typed array or an enum cannot be `null`, so give it a first value in `_init`:

```gdscript
class NamesState extends ReactiveState:
	var value: Array[String]:
		get: return read()
		set(new_value): write(new_value)

	func _init():
		value = []
```

If a function takes any kind of state, give its parameter the type `ReactiveState`.

# State

A state is an object that holds one value. A listener or a [derived value](./derived.md) that reads the value depends on it, and is updated when you write a different value.

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)

func take_damage(amount: int):
	health.value -= amount
```

<!-- given: class Player extends Node: var health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.sync(func(): value = player.health.value)
```

`X.state(value)` creates it. `.value` reads and writes what it holds, and the usual operators such as `-=` work on it. Without an argument, `X.state()` starts as `null`.

You can read and write a state anywhere. Outside a listener or derived value, reading `.value` only returns the current value.

## Name and declare it

Three habits prevent most mistakes:

- **Declare it with `:=` or [its class](#give-the-value-a-type)**, as in `var health := X.state(100)`. The editor then knows that it is a state, and reports `health -= 10` before the game runs.
- **Name it after what it holds**, such as `health` or `is_open`. A prefix is not needed, because `.value` already shows that it is a state.
- **Use the type when you pass it on**, as in `func bind_to(health: ReactiveState)`.

Two mistakes get past the editor:

| Without `.value` | What happens |
| --- | --- |
| `str(health)` or `"%d HP" % health` | The text is not the number. `str(health)` gives `<ReactiveState: 100>`. |
| `if health:` | Always true, even at 0. Write `if health.value:`. |

## Pass the state to share the value

`health.value` is a plain number. A function that receives it gets a copy that never updates. Pass the state itself when the receiver should follow later changes:

```gdscript
# health_bar.gd
extends ProgressBar

func bind_to(health: ReactiveState):
	X.sync(func(): value = health.value)
```

## Give the value a type

A state that starts as a number, a boolean or text keeps that type. Write its class down, and the editor finds mistakes before the game runs:

<!-- no-check: the last lines are the errors being shown -->
```gdscript
var health: ReactiveInt = X.state(100)

var hp := health.value  # Known to be an int.
health.value = "full"   # Parse error.
health -= 10            # Parse error: .value is missing.
```

`X.state` picks the class from the first value:

| First value | Class | `.value` |
| --- | --- | --- |
| `X.state(100)` | `ReactiveInt` | `int` |
| `X.state(1.5)` | `ReactiveFloat` | `float` |
| `X.state(false)` | `ReactiveBool` | `bool` |
| `X.state("")` | `ReactiveString` | `String` |
| `X.state()` and every other type | `ReactiveAny` | `Variant`: it can hold anything |

With `:=`, the state is the same but the editor does not know its class. `.value` is then a `Variant`, so name the type when you read it. Under Godot's default settings, inferring it is a parse error:

<!-- given: var health := X.state(100) -->
<!-- no-check: the second line is the error being shown -->
```gdscript
var hp: int = health.value  # Works.
var hp := health.value      # Parse error: the type is inferred from a Variant.
```

### When another type is written

Numbers and booleans are converted, as in any typed variable. Other values are an error, and the state keeps what it had:

| Written to `X.state(100)` | Result |
| --- | --- |
| `90.0`, which is how JSON reads `90` | `90` |
| `62.5` | `62` |
| `true` | `1` |
| `null`, an array, an object | An error |
| `"80"` | An error. The GDScript version of xeno gets `80` from Godot, and `0` for text that is not a number |

- **Start with `100.0` if the value can have a fraction.** With `X.state(100)`, `health.value *= 0.5` loses it.
- **Start with `X.state()` if the value can be missing.** It holds `null` until you write to it, and takes any type.

### A type of your own

`X.state(enemy)` can hold anything, because it cannot know which class you mean. For a class that you use in many places, extend `ReactiveState`:

<!-- given: class Enemy extends Node: var title := "" -->
```gdscript
extends CanvasLayer

class EnemyState extends ReactiveState:
	var value: Enemy:
		get: return read()
		set(new_value): write(new_value)

var target := EnemyState.new()

func _ready():
	X.sync(func(): $Target.text = target.value.title if target.value else "")
```

It starts as `null` and works wherever a state does. The editor completes `target.value.` and knows what it returns.

A typed array or an enum cannot be `null`, so give it a first value in `_init`:

```gdscript
class NamesState extends ReactiveState:
	var value: Array[String]:
		get: return read()
		set(new_value): write(new_value)

	func _init():
		value = []
```

A function that takes any kind of state has a parameter of type `ReactiveState`.

## Limit a value

Wrap the state in a property, and put the limits in its setter. Reads and writes through the property are tracked like any other:

```gdscript
extends CharacterBody2D

var _health := X.state(100)

var health: int:
	get: return _health.value
	set(new_health): _health.value = clampi(new_health, 0, 100)
```

## What counts as a change

A write counts as a change only if [`is_same()`](https://docs.godotengine.org/en/stable/classes/class_@globalscope.html#class-globalscope-method-is-same) says that the new value differs from the old one. Other writes do nothing.

| Old value | Written value | Change? |
| --- | --- | --- |
| `1` | `1` | No |
| `1` | `1.0` | No in `X.state(1)`, which [converts it](#when-another-type-is-written). Yes in `X.state()`, where the type differs |
| `"a"` | `"a"` | No |
| `Vector2(1, 1)` | `Vector2(1, 1)` | No |
| `NAN` | `NAN` | No |
| `[1]` | the same array | No, even if its contents changed |
| `[1]` | another array `[1]` | Yes |

Dictionaries, packed arrays and objects behave like arrays: only replacing them counts as a change.

## Change arrays and dictionaries

A state notices when its value is replaced. It does not notice when you change an array, dictionary or object in place.

<!-- given: var items := X.state([]) -->
```gdscript
items.value.append("potion")  # Nothing updates.
items.value[0] = "elixir"     # Nothing updates.
```

There are two ways to make such a change count. The first is to write a new array:

<!-- given: var items := X.state([]) -->
```gdscript
items.value += ["potion"]
```

For arrays, `+=` on `.value` creates a new array and writes it, so this counts as a change. It copies the array each time.

The second is to change the array in place and then call `X.mark_changed()` with the state:

<!-- given: var items := X.state([]) -->
```gdscript
items.value.append("potion")
items.value.sort()
X.mark_changed(items)
```

This copies nothing, and each listener that depends on the state runs once. A derived value that returns the array itself has the same result as before, so [what depends on that derived value does not run](./derived.md#an-unchanged-result-stops-the-update). To announce changes in several states together, see [Batching and tracking](./batching.md#announce-several-in-place-changes).

Vectors, colors and other types that Godot copies on assignment do not have this problem. Setting a component writes the whole value back:

<!-- given: var target := X.state(Vector2.ZERO) -->
```gdscript
target.value.x = 5  # Counts as a change.
```

This applies when the state holds the vector directly. A vector inside a dictionary or object in a state is part of an in-place change.

## Put states inside objects

One state per field is often easier to work with than one state around a large structure. Listeners then depend on single fields, and no `mark_changed` is needed:

```gdscript
class_name Item
extends Resource

var title := X.state("")
var count := X.state(1)
```

A label that shows `item.count.value` updates when that count changes and ignores the other items. The list itself can be a state that holds an array of `Item`. A listener that reads both the array and the counts follows both. To show a row for each item, use [`X.sync_each`](./lists.md).

A state does not look inside what it holds. If `selected` is a state that holds a `Resource`, changing an ordinary property of that resource notifies nobody. The same goes for a state that holds a node that is later freed: the state keeps the invalid object until you write something else.

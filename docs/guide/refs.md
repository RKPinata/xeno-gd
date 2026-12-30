# Refs

A ref is an object that holds one value. An effect or a [computed](./computed.md) that reads the value depends on it, and is updated when you write a different value.

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.ref(100)

func take_damage(amount: int):
	health.value -= amount
```

<!-- given: class Player extends Node: var health := X.ref(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.effect(func(): value = player.health.value)
```

`X.ref(value)` creates the ref. `.value` reads and writes what it holds, and the usual operators such as `-=` work on it. Without an argument, `X.ref()` starts as `null`.

You can read and write a ref anywhere. Outside an effect or computed, reading `.value` only returns the current value.

## Pass the ref to share the value

`health.value` is a plain number. A function that receives it gets a copy that never updates. Pass the ref itself when the receiver should follow later changes:

```gdscript
# health_bar.gd
extends ProgressBar

func bind_to(health: ReactiveRef):
	X.effect(func(): value = health.value)
```

## Give the value a type

A ref can hold any type, so `.value` is a `Variant`. Under Godot's default settings, inferring a variable's type from it is a parse error. Name the type instead:

<!-- given: var health := X.ref(100) -->
<!-- no-check: the second line is the error being shown -->
```gdscript
var hp: int = health.value  # Works.
var hp := health.value      # Parse error: the type is inferred from a Variant.
```

To give the rest of your code a typed value, wrap the ref in a property. Reads and writes through the property are tracked like any other, and the setter is a good place for limits:

```gdscript
extends CharacterBody2D

var _health := X.ref(100)

var health: int:
	get: return _health.value
	set(new_health): _health.value = clampi(new_health, 0, 100)
```

## What counts as a change

A write counts as a change only if [`is_same()`](https://docs.godotengine.org/en/stable/classes/class_@globalscope.html#class-globalscope-method-is-same) says that the new value differs from the old one. Other writes do nothing.

| Old value | Written value | Change? |
| --- | --- | --- |
| `1` | `1` | No |
| `1` | `1.0` | Yes, the type differs |
| `"a"` | `"a"` | No |
| `Vector2(1, 1)` | `Vector2(1, 1)` | No |
| `NAN` | `NAN` | No |
| `[1]` | the same array | No, even if its contents changed |
| `[1]` | another array `[1]` | Yes |

Dictionaries, packed arrays and objects behave like arrays: only replacing them counts as a change.

## Change arrays and dictionaries

A ref notices when its value is replaced. It does not notice when you change an array, dictionary or object in place.

<!-- given: var items := X.ref([]) -->
```gdscript
items.value.append("potion")  # Nothing updates.
items.value[0] = "elixir"     # Nothing updates.
```

There are two ways to make such a change count. The first is to write a new array:

<!-- given: var items := X.ref([]) -->
```gdscript
items.value += ["potion"]
```

For arrays, `+=` on `.value` creates a new array and writes it, so this counts as a change. It copies the array each time.

The second is to change the array in place and then call `X.trigger()` with the ref:

<!-- given: var items := X.ref([]) -->
```gdscript
items.value.append("potion")
items.value.sort()
X.trigger(items)
```

This copies nothing, and each effect that depends on the ref runs once. A computed that returns the array itself has the same result as before, so [what depends on that computed does not run](./computed.md#an-unchanged-result-stops-the-update). To announce changes in several refs together, see [Batching and tracking](./batching.md#announce-several-in-place-changes).

Vectors, colors and other types that Godot copies on assignment do not have this problem. Setting a component writes the whole value back:

<!-- given: var target := X.ref(Vector2.ZERO) -->
```gdscript
target.value.x = 5  # Counts as a change.
```

This applies when the ref holds the vector directly. A vector inside a dictionary or object in a ref is part of an in-place change.

## Put refs inside objects

One ref per field is often easier to work with than one ref around a large structure. Effects then depend on single fields, and no `trigger` is needed:

```gdscript
class_name Item
extends Resource

var title := X.ref("")
var count := X.ref(1)
```

A label that shows `item.count.value` updates when that count changes and ignores the other items. The list itself can be a ref that holds an array of `Item`. An effect that reads both the array and the counts follows both.

A ref does not look inside what it holds. If `selected` is a ref to a `Resource`, changing an ordinary property of that resource notifies nobody. The same goes for a ref to a node that is later freed: the ref keeps the invalid object until you write something else.

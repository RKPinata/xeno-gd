# Derived values

A derived value is worked out from states and other derived values. It keeps its result and works it out again only after something it read has changed.

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var is_dead := X.derived(func(): return health.value <= 0)
```

<!-- given: class Player extends Node: var is_dead := X.state(false) -->
```gdscript
# corpse.gd
extends Sprite2D

@export var player: Player

func _ready():
	X.sync(func(): visible = player.is_dead.value)
```

The function you pass is the getter. Whatever it reads becomes a dependency, including reads in functions that it calls. Read the result with `.value`, which is a `Variant` as it is for a [state](./state.md#give-the-value-a-type). Assigning to it reports an error and changes nothing.

## When the getter runs

A derived value is lazy. The getter runs on the first read, and later only on a read that follows a change:

```gdscript
var score := X.state(0)
var rank := X.derived(func():
	print("computing")
	return score.value / 100)

func _ready():
	print(rank.value)  # Prints "computing", then 0.
	print(rank.value)  # Prints 0.
	score.value = 250  # Prints nothing: no listener reads rank.
	print(rank.value)  # Prints "computing", then 2.
```

When a listener reads the derived value, the listener needs the value after each change, so the getter runs then.

The result is kept between reads whether or not a listener uses it. One exception: when the last listener or derived value that was reading it stops doing so, the derived value lets go of its dependencies, and its next read runs the getter again.

## An unchanged result stops the update

If the getter returns the same value as before, nothing that depends on the derived value runs. Add 10 points at a time below: the rank is recomputed each time, but the label updates only when the rank goes up.

<ReactiveGraph scenario="equality"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

Results are compared [the same way as the values of states](./state.md#what-counts-as-a-change). A getter that builds a new array or dictionary therefore returns a changed value every time it runs, even if the contents are equal.

## Only work out a value

You do not control when a getter runs, or whether it does. Use it only to work out a value. Put anything that acts on the game, such as changing a node, playing a sound or writing to a state, in [`X.sync`](./sync.md) or [`X.on_change`](./on-change.md).

A derived value also sees changes only in state and derived values. Ordinary variables, node properties and the clock are not tracked:

```gdscript
var is_offscreen := X.derived(func(): return $Player.position.x < 0)
```

This getter runs once, and the result never updates. Either store the position in a state, or use an ordinary function.

## Use the previous result

A getter that takes a parameter receives its previous result, or `null` the first time. Leave the parameter untyped, because `null` does not fit types such as `int`.

This one keeps some slack, so that a warning does not flicker while health hovers around one value. It turns on below 20 and off above 30:

```gdscript
var health := X.state(100)
var is_critical := X.derived(func(was_critical):
	if was_critical:
		return health.value <= 30
	return health.value < 20)
```

An optional parameter counts too. If you pass a method such as `func get_rank(detailed = false)`, `detailed` receives the previous result.

::: warning
The previous result is the one from the last time the getter ran, and changes between two reads are not seen. A "highest score so far" written this way misses any peak that nobody read. Use a state and [`X.on_change`](./on-change.md) to record something on every change.
:::

If the getter changes the previous array in place and returns it, the result is the same array, so nothing downstream updates. Return a new one.

## How long a derived value lives

A derived value needs no owner and has no `stop()`. Keep it in a variable, like any other object. When the last reference to it is dropped, it detaches from what it reads. If a listener or another derived value still depends on it, it keeps working for them until they are done with it.

In a node, any getter will do. In a class that is itself reference counted, such as a `RefCounted` or a `Resource`, pass a method:

```gdscript
class_name Stats
extends RefCounted

var health := X.state(100)
var is_dead := X.derived(_get_is_dead)

func _get_is_dead():
	return health.value <= 0
```

A lambda that uses `self` or a member keeps its object alive. Here the object would hold the derived value, the derived value would hold the lambda, and the lambda would hold the object, so none of them would ever be freed. A `Callable` made from a method does not keep its object alive.

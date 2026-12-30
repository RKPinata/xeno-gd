# Computed values

A computed is a value derived from refs and other computeds. It keeps its result and works it out again only after something it read has changed.

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.ref(100)
var is_dead := X.computed(func(): return health.value <= 0)
```

<!-- given: class Player extends Node: var is_dead := X.ref(false) -->
```gdscript
# corpse.gd
extends Sprite2D

@export var player: Player

func _ready():
	X.effect(func(): visible = player.is_dead.value)
```

The function you pass is the getter. Whatever it reads becomes a dependency, including reads in functions that it calls. Read the result with `.value`, which is a `Variant` as it is for [refs](./refs.md#give-the-value-a-type). Assigning to it reports an error and changes nothing.

## When the getter runs

A computed is lazy. The getter runs on the first read, and later only on a read that follows a change:

```gdscript
var score := X.ref(0)
var rank := X.computed(func():
	print("computing")
	return score.value / 100)

func _ready():
	print(rank.value)  # Prints "computing", then 0.
	print(rank.value)  # Prints 0.
	score.value = 250  # Prints nothing: no effect reads rank.
	print(rank.value)  # Prints "computing", then 2.
```

When an effect reads the computed, the effect needs the value after each change, so the getter runs then.

The result is kept between reads whether or not an effect uses it. One exception: when the last effect or computed that was reading it stops doing so, the computed lets go of its dependencies, and its next read runs the getter again.

## An unchanged result stops the update

If the getter returns the same value as before, nothing that depends on the computed runs. Add 10 points at a time below: the rank is recomputed each time, but the label effect runs only when the rank goes up.

<ReactiveGraph scenario="equality"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

Results are compared [the same way as ref values](./refs.md#what-counts-as-a-change). A getter that builds a new array or dictionary therefore returns a changed value every time it runs, even if the contents are equal.

## Keep getters free of side effects

You do not control when a getter runs, or whether it does. Use it only to work out a value. Put anything that acts on the game, such as changing a node, playing a sound or writing to a ref, in an [effect](./effects.md#choose-between-a-computed-and-an-effect) or a [watcher](./watchers.md).

A computed also sees changes only in refs and computeds. Ordinary variables, node properties and the clock are not tracked:

```gdscript
var is_offscreen := X.computed(func(): return $Player.position.x < 0)
```

This getter runs once, and the result never updates. Either store the position in a ref, or use an ordinary function.

## Use the previous result

A getter that takes a parameter receives its previous result, or `null` the first time. Leave the parameter untyped, because `null` does not fit types such as `int`.

This computed keeps some slack, so that a warning does not flicker while health hovers around one value. It turns on below 20 and off above 30:

```gdscript
var health := X.ref(100)
var is_critical := X.computed(func(was_critical):
	if was_critical:
		return health.value <= 30
	return health.value < 20)
```

An optional parameter counts too. If you pass a method such as `func get_rank(detailed = false)`, `detailed` receives the previous result.

::: warning
The previous result is the one from the last time the getter ran, and changes between two reads are not seen. A "highest score so far" written this way misses any peak that nobody read. Use a ref and a watcher to record something on every change.
:::

If the getter changes the previous array in place and returns it, the result is the same array, so nothing downstream updates. Return a new one.

## How long a computed lives

A computed needs no owner and has no `stop()`. Keep it in a variable, like any other object. When the last reference to it is dropped, it detaches from what it reads. If an effect or another computed still depends on it, it keeps working for them until they are done with it.

In a node, any getter will do. In a class that is itself reference counted, such as a `RefCounted` or a `Resource`, pass a method:

```gdscript
class_name Stats
extends RefCounted

var health := X.ref(100)
var is_dead := X.computed(_get_is_dead)

func _get_is_dead():
	return health.value <= 0
```

A lambda that uses `self` or a member keeps its object alive. Here the object would hold the computed, the computed would hold the lambda, and the lambda would hold the object, so none of them would ever be freed. A `Callable` made from a method does not keep its object alive.

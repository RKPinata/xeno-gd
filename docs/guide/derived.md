# Derived Values

## Basic Example

A function in `X.effect` can compute what it shows. That is convenient for something small, but the same computation is often needed in more than one place. A player is dead when its health runs out, and a corpse, a game over screen, and a disabled button may all want to know.

If each of them checks `player.health.value <= 0`, the rule is repeated in three scripts, and all three run on every hit, even though the answer is almost always the same. Instead, we can write the rule once, as a **derived value**, which is a value that is computed from states and other derived values:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var is_dead := X.derived(
	func(): return health.value <= 0
)
```

The corpse only needs the result:

<!-- given: class Player extends Node: var is_dead := X.state(false) -->
```gdscript
# corpse.gd
extends Sprite2D

@export var player: Player

func _ready():
	X.effect(
		func(): visible = player.is_dead.value
	)
```

`X.derived` takes a function, which we call the **getter**, and returns an object whose `.value` is what the getter returned. The getter is not the `get` of a property, but it has a similar job: to provide the value when it is read.

This getter reads `health.value`, so `is_dead` depends on `health`, in the same way as an effect would. Reads in functions that the getter calls count too. When the result changes, everything that depends on `is_dead` is updated.

Because a getter can return anything, `.value` is a `Variant`. To store it in a variable, name the type:

<!-- given: var is_dead := X.derived(func(): return false) -->
```gdscript
var dead: bool = is_dead.value
```

A derived value is read-only. If you assign to its `.value`, xeno reports an error and nothing changes. To change the result, change the state that it is derived from.

## When the Getter Runs

Could an ordinary function do the same job?

<!-- given: var health := X.state(100) -->
```gdscript
func get_is_dead():
	return health.value <= 0
```

It could. Reads are tracked inside functions too, so this also works in `X.effect`. The difference is that **a derived value is cached**. An ordinary function does its work on every call. A derived value runs its getter on the first read, and after that only on a read that follows a change:

```gdscript
var score := X.state(0)
var rank := X.derived(func():
	print("computing")
	return score.value / 100)

func _ready():
	print(rank.value)  # Prints "computing", then 0.
	print(rank.value)  # Prints 0.
	score.value = 250  # Prints nothing: no effect reads rank.
	print(rank.value)  # Prints "computing", then 2.
```

Writing to `score` did not run the getter, because nobody had asked for the new rank yet. If an effect reads `rank`, the effect needs the new value after each change, so the getter runs then.

The cache does not need an effect to work: the result is kept between reads either way. There is one exception. When the last effect or derived value that was reading it stops doing so, the derived value lets go of its dependencies, and its next read runs the getter again.

## An Unchanged Result Stops the Update

Caching has another benefit. If the getter returns the same value as before, nothing that depends on the derived value runs. In the diagram below, add 10 points at a time. The rank is computed each time, but the label updates only when the rank goes up:

<ReactiveGraph scenario="equality"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

This also means that the corpse in our first example does nothing while the player only takes damage. Its effect runs once at the start, and again when `is_dead` becomes `true`.

Results are compared in [the same way as the values of states](./state.md#what-counts-as-a-change). A getter that builds a new array or dictionary therefore returns a changed value every time it runs, even if the contents are equal.

## Getters Should Only Compute

You don't control when a getter runs, or whether it runs at all: it waits until something reads the value. So **do not change a node, play a sound, or write to a state in a getter.** A getter is like a formula in a spreadsheet: it describes how to get one value from others, and does nothing else.

To act on the game when a value changes, use [`X.effect`](./effect.md).

A formula also has to know its inputs. Only states and other derived values are tracked. Ordinary variables, node properties, and the clock are not, so the following derived value never updates:

```gdscript
var is_offscreen := X.derived(
	func(): return $Player.position.x < 0
)
```

The getter runs once, finds nothing to track, and keeps its first result. To fix this, store the position in a state. If you don't need caching, an ordinary function works as well.

## Getting the Previous Result

Sometimes the new result depends on the old one. Let's say we want a warning that turns on below 20 health, but turns off only above 30, so that it doesn't flicker while health hovers around a single number.

If the getter takes a parameter, it receives its previous result:

```gdscript
var health := X.state(100)
var is_critical := X.derived(func(was_critical):
	if was_critical:
		return health.value <= 30
	return health.value < 20)
```

The first time there is no previous result, so `was_critical` is `null`. This is why we leave the parameter untyped: `null` does not fit types such as `int`.

An optional parameter counts too. If you pass a method such as `func get_rank(detailed = false)`, `detailed` receives the previous result.

::: warning
The previous result is the one from the last time the getter ran, and changes between two reads are not seen. A "highest score so far" written this way misses any peak that nobody read. To record something on every change, use a state instead, and [write it from an effect](./effect.md#write-to-a-state-from-an-effect).
:::

If the previous result is an array, do not change it in place and return it. The result is then the same array as before, so nothing that depends on it updates. Return a new array instead.

## How Long a Derived Value Lives

You never have to stop or free a derived value. Keep it in a variable, like any other object. When the last reference to it is dropped, it detaches from what it reads. If an effect or another derived value still depends on it at that point, it keeps working for them until they are done with it.

In a script that extends a node, you don't need to think about this. There is one case to watch out for: a class that is itself reference counted, such as a `RefCounted` or a `Resource`. If its getter is a lambda that uses `self` or a member, the object holds the derived value, the derived value holds the lambda, and the lambda holds the object. As a result, none of them is ever freed.

To avoid this, pass a method instead. A `Callable` made from a method does not keep its object alive:

```gdscript
class_name Stats
extends RefCounted

var health := X.state(100)
var is_dead := X.derived(_get_is_dead)

func _get_is_dead():
	return health.value <= 0
```

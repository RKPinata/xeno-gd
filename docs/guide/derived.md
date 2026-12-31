# Derived Values

## Basic Example

`X.derived` creates a **derived value**: a value worked out from other values. Here, the player is dead when the health runs out:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.state(100)
var is_dead := X.derived(
	func(): return health.value <= 0
)
```

A corpse, a game over screen, and a disabled button can all read `is_dead`, and you only write the check once. This corpse shows up when the player dies:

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

The function you give to `X.derived` is the **getter**. It isn't the `get` of a property. You read what it returned with `.value`.

The getter reads `health.value`, so `is_dead` depends on `health`. This also works if the getter calls another function that does the reading. When the result changes, everything that depends on `is_dead` updates.

A getter can return anything, so `.value` is a `Variant`. To store it in a variable, write the type:

<!-- given: var is_dead := X.derived(func(): return false) -->
```gdscript
var dead: bool = is_dead.value
```

You can't write to a derived value. If you try, xeno reports an error and nothing changes. Change the state that it reads instead.

## When the Getter Runs

A normal function can do the same check. An effect that calls it depends on `health` too:

<!-- given: var health := X.state(100) -->
```gdscript
func is_dead() -> bool:
	return health.value <= 0
```

The difference is that a derived value is **cached**. A normal function does the work on every call. A getter runs the first time you read the value. After that, reading the value only runs it again if something it read has changed:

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

Writing to `score` doesn't run the getter, because nothing has asked for the new rank yet. If an effect reads `rank`, the getter runs after each change, because the effect needs the new value.

The result is cached even if no effect reads it. But when the last effect or derived value stops reading it, the next read runs the getter again.

## An Unchanged Result Stops the Update

If the getter returns the same value as before, nothing that depends on the derived value runs. In the diagram below, add 10 points at a time. The rank is worked out each time, but the label only updates when the rank goes up:

<ReactiveGraph scenario="equality"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

The corpse in the first example works like this too. Its effect runs once at the start, and again when `is_dead` turns `true`. Normal hits don't run it.

Results are compared in [the same way as the values of states](./state.md#what-counts-as-a-change). A new array or dictionary counts as a change every time, even if the contents are the same.

## Getters Should Only Compute

A getter waits until something reads the value, so you can't control when it runs, or if it runs at all. **Don't change a node, play a sound, or write to a state in a getter.** It should work like a formula in a spreadsheet, which works out a value and does nothing else.

To do something when a value changes, use [`X.effect`](./effect.md).

xeno only tracks states and other derived values. It doesn't track plain variables, node properties, or the clock. This derived value never updates, because `$Volume` is a slider and its `value` is a node property:

```gdscript
var is_muted := X.derived(
	func(): return $Volume.value == 0
)
```

The getter runs once and keeps its first result. To fix it, [copy the property into a state](./recipes.md#turn-a-godot-signal-or-property-into-a-state) when its signal fires. If you only need the answer when you ask for it, a normal function is enough.

## Getting the Previous Result

Sometimes the new result depends on the old one. Say you want a warning that turns on below 20 health, but only turns off above 30. That way it doesn't flicker when the health goes up and down around one number.

If the getter has a parameter, it gets the previous result:

```gdscript
var health := X.state(100)
var is_critical := X.derived(func(was_critical):
	if was_critical:
		return health.value <= 30
	return health.value < 20)
```

The first time, there is no previous result, so `was_critical` is `null`. Leave the parameter untyped, because `null` doesn't fit types such as `int`.

An optional parameter counts too. If you pass a method such as `func get_rank(detailed = false)`, `detailed` gets the previous result.

::: warning
The previous result is from the last time the getter ran. It misses changes between two reads. A "highest score so far" written this way misses any high score that nothing read. To record every change, use a state and [write to it from an effect](./effect.md#write-to-a-state-from-an-effect).
:::

If the previous result is an array, return a new array. If you change the old one and return it, it's still the same array, so nothing that depends on it updates.

## How Long a Derived Value Lives

You never have to stop or free a derived value. Keep it in a variable, like any other object. It goes away when no variable holds it any more. If an effect or another derived value still reads it then, it keeps working until they are done with it.

In a script that extends a node, you don't have to think about this. Be careful in a class that is reference counted, such as a `RefCounted` or a `Resource`. If the getter there is a lambda that uses `self` or a member, the object holds the derived value, the derived value holds the lambda, and the lambda holds the object. None of them is ever freed.

To avoid this, pass a method instead of a lambda. A method doesn't keep its object alive:

```gdscript
class_name Stats
extends RefCounted

var health := X.state(100)
var is_dead := X.derived(_get_is_dead)

func _get_is_dead():
	return health.value <= 0
```

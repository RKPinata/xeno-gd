# Errors and Limits

If you got an error message, search for it in the two tables below.

## Messages from xeno

These errors point to a place inside the addon. To find the line in your own code, look at the backtrace that comes with the message. It's the first line that isn't in `addons/xeno`.

| Message | Cause and fix |
| --- | --- |
| `This effect has no owner, so nothing stops it automatically. Pass a node as its owner, or create it in a scope.` | The effect runs, but nothing will ever stop it. See [Lifetime and Owners](./lifetime.md#this-effect-has-no-owner). |
| `A derived value is read-only.` | You wrote to the `.value` of a derived value. The write does nothing. Write to the states that it reads instead. |
| `Cannot run in a stopped scope.` | A warning. `scope.run` did nothing, because the scope was already stopped. [Stopping is final](./scopes.md#stopping-is-final). |
| `Derived values read each other in a circle. One of them gets the previous value of another.` | A derived value reads another one that depends on it, directly or through others. Change one of them so that it doesn't read the others. |
| `Assertion failed: Expected a ReactiveState, a ReactiveDerived or a Callable.` | You passed something else to `X.mark_changed`, for example `items.value` instead of `items`. Release builds don't check this: you get no error, and nothing updates. |
| `A state that has effects was changed on another thread. They will not run until the next change on the main thread. Use set_deferred("value", ...) instead.` | The state has its new value, but the effects that depend on it haven't run yet. Defer the write. See [Threads](#threads). |
| `X.from needs a node, or the name of a group, and was given null. A variable that uses an exported node or a child has to be @onready.` | The node wasn't there yet when the variable was set up. Until you add `@onready`, the value is always the fallback. See [Values from Other Nodes](./from.md#take-a-value-from-one-specific-node). |
| `X.each: This is a plain array, which does not say when it changes.` | You passed `cities.value` instead of `cities`, or a variable that isn't a state. No rows are made. |
| `X.each: The parent is null.` | The path to the node is wrong, or you called `X.each` before `_ready()`. No rows are made. |
| `X.each: Rows shows a list already.` | You called `X.each` twice for the same parent, for example after a change. Call it once. The rows [follow the list](./lists.md#two-kinds-of-change) by themselves. To show another list there later, [switch between them](./lists.md#switch-between-lists). |
| `X.each: The function that makes a node has to take the item, as in func make_row(city).` | Your function has no parameter. No rows are made. |
| `X.each: The list of Rows is not an array, but a value of type Dictionary.` | Pass a function that returns an array, such as `func(): return items.value.keys()`. |
| `X.each: Hud(hud.gd)::make_row returned <null>. It has to return the new node.` | You forgot the `return`, or the function stopped at a script error, which is above this message. That item has no row. To leave out some items on purpose, [filter the list](./lists.md#sort-and-filter). |
| `X.each: Hud(hud.gd)::make_row returned a node that it has returned before.` | Your function keeps its nodes and returns them again. xeno frees a row when its item leaves the list, so make a new one each time. To keep a row while it doesn't show, [hide it](./lists.md#sort-and-filter). |
| `X.each: The list of Rows changes each time that a node is made for it, so this has stopped after 100 rounds.` | Each new row adds another item to its own list, so this would never end. |
| `The list that /root/.../Rows shows was changed in place, so nothing on screen followed.` | A warning, only in debug builds. Something like `cities.value.append(city)` changed an array that the list comes from. [Write a new array](./lists.md#change-the-list) instead. You also get this when a derived value sorts the array of a state instead of [a copy](./lists.md#sort-and-filter). |
| `xeno itself has failed and does nothing any more. Please report it.` | A bug in xeno, not in your code. On the web, the game stops instead. Please [open an issue](https://github.com/RKPinata/xeno-gd/issues). |

## Messages from Godot

These messages come from Godot. If Godot can't call a function that you gave to xeno, the mistake is in your function, but the error points to xeno. It says `at: call (xeno:0)`, or names `reactive_each.gd` for a function that you gave to `X.each`. The backtrace below it shows the line in your script that created the effect, or that wrote to the state.

| Message | Cause and fix |
| --- | --- |
| `Invalid call to function '<anonymous lambda>(lambda) (Callable)'. Expected 1 argument(s).` | Your function has the wrong number of parameters. The function for `X.effect` takes none, and neither does a function that returns the list for `X.each`. The function that makes a row takes the item. |
| `Invalid assignment of property or key 'value' with value of type 'Nil' on a base object of type 'ReactiveInt'.` | The state started as a number and [keeps that type](./state.md#when-another-type-is-written). It ignores the write, and the function that wrote to it stops there. If the value can be missing, start with `X.state()`. Other types and classes give the same message with other names, such as `'String'` and `'ReactiveColor'` for text that isn't a color. |
| `Invalid color name: rde.` | A script writes text that isn't a color to a state whose class is written down, as in `tint.value = "rde"`. Godot turns the text into a color when it loads the script, so the state gets black. Fix the name, or use a constant such as `Color.RED`, which the editor checks. |
| `Invalid type in function '<anonymous lambda>(lambda) (Callable)'. Cannot convert argument 1.` | A typed parameter got a value that doesn't fit, usually `null`. The number says which parameter. If a getter [gets its previous result](./derived.md#getting-the-previous-result), that is `null` the first time, so leave the parameter untyped. |
| `Lambda capture at index 0 was freed. Passed "null" instead.` | The function uses a node that has been freed, but the effect has another owner, so it still runs. Make the node that it uses [the owner](./lifetime.md#_3-the-node-of-the-callback). |
| `Trying to call an async function without "await".` | The function uses `await`. See [below](#callbacks-cannot-await). |
| ``Parent node is busy setting up children, `add_child()` failed.`` | You called `X.each` in the `_ready()` of a node inside the parent. Call it from the parent itself, or from a [node above it](./lists.md#limits). |
| `Stack overflow. Check for infinite recursion in your script.`, or `RangeError: Maximum call stack size exceeded` in the console of a browser | A [chain of derived values](#long-chains-of-derived-values) is too long. |

## Script Errors in Callbacks

A callback is a function that you give to xeno. GDScript has no exceptions: when a line fails, the function stops there, and the code that called it goes on. So one error doesn't stop xeno. What happens next depends on where the error is:

- An effect stops at the line that failed. It is still active and depends on what it read before that line. It runs again when one of those values changes.
- Other effects still run, and so does the code after the write that ran them.
- A derived value gets the default value of the getter's return type: `0` for `-> int`, and `null` if there is no return type. It keeps that value until something it read changes.
- If a cleanup fails, the effect still runs again.
- A list made with `X.each` leaves out the row that failed.
- A batch ends, and runs the effects that were waiting. The writes after the failed line didn't happen.

This getter fails while there is no weapon:

```gdscript
var weapon := X.state(null)
var damage := X.derived(
	func() -> int: return weapon.value.damage
)

func _ready():
	print(damage.value) # An error, then 0.
```

To avoid the error, handle the empty case in the getter:

<!-- given: var weapon := X.state(null) -->
```gdscript
var damage := X.derived(func() -> int:
	return weapon.value.damage if weapon.value else 0)
```

## Callbacks Cannot Await

Don't use `await` in a function that you give to xeno. The function returns at the `await`, before it is done, and Godot reports `Trying to call an async function without "await".` The code before the `await` works as usual. The code after it still runs, but xeno doesn't track what it reads and doesn't batch its writes. It can't return a cleanup either.

Put the `await` in a method of its own, and call that. When the result is there, write it to a state:

```gdscript
var level := X.state(1)
var title := X.state("")

func _ready():
	X.effect(
		func(): _load_title(level.value)
	)

func _load_title(id: int):
	await get_tree().create_timer(0.5).timeout
	if id == level.value:
		title.value = "Level %d" % id
```

`level` may change again during the `await`. The title is then for an old level, and the `if` skips it.

The lambda has to be there. If you pass `X.effect` a method that uses `await`, you get the error. An `await` in the lambda itself gives it too.

## Threads

You can create, read, and write states and derived values on any thread. A scene that loads in the background can have states of its own, for example. An effect on the main thread doesn't depend on what another thread reads.

Effects only run again on the main thread, because they may change the scene tree. If another thread writes to a state that has effects, the value changes, but **the effects wait for the next change on the main thread**. Until then, the screen shows the old value, and xeno reports an error.

If a thread works out something for a state, defer the write. It then happens on the main thread, and the effects run:

```gdscript
var map := X.state(null)

func _build_map(): # Runs on another thread.
	var tiles := range(1000)
	map.set_deferred("value", tiles)
```

## Long Chains of Derived Values

Derived values form a chain when each one reads the one before it. The first read has to go down the whole chain, one getter inside the other, and GDScript limits how deep that can go. A chain of 400 is fine. After that:

- From a little over 1,000 derived values, the first read prints `Stack underflow! (Engine Bug)` many times. The value is still correct.
- At a few thousand, the first read fails with `Stack overflow`.

The limit is lower on the web, because a browser gives the game a smaller stack. A chain of 200 works, but one of 400 ends the game.

Only the first read has this limit. Later updates don't, and neither does freeing the chain. Any number of derived values can read the same state.

You can get a chain this long if you create derived values in a loop, and each one reads the one before. Keep the values in one array instead, and work out the result in one getter.

## Static Variables

A `static var` can hold a state or a derived value. Be careful if the getter is a lambda from another script. If a static variable still holds such a lambda when the game quits, Godot 4.7.2 crashes, with or without xeno. This includes a derived value, because it holds its getter:

<!-- given: var Totals -->
<!-- given: var helmet := X.state(2) -->
```gdscript
func _ready():
	# Wrong: the lambda is from this script, and the variable is in another one.
	Totals.armor = X.derived(
		func(): return helmet.value + 1
	)
```

Create the derived value in the script that has the variable, or pass a method instead of a lambda. You can also set the variable to `null` before the game quits.

If a `static var` holds a scope, call `stop()` on it before the game quits. If its effects are still active then, Godot warns about leaked `ObjectDB` instances.

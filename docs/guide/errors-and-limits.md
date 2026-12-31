# Errors and Limits

This page is for looking things up. If you came here because of a message, search for it in the two tables below. The sections after them explain what happens after an error in a callback, and what xeno does not support.

## Messages from xeno

xeno reports a mistake where it notices it, which is inside the addon. To find the place in your own code, look in the backtrace that comes with each message for the first line that is not in `addons/xeno`.

| Message | Cause and fix |
| --- | --- |
| `This listener has no owner, so nothing stops it automatically. Pass a node as its owner, or create it in a scope.` | Nothing would ever stop the listener. It still runs. See [Lifetime and Owners](./lifetime.md#this-listener-has-no-owner). |
| `A derived value is read-only.` | You assigned to the `.value` of a derived value. The assignment is ignored. Write to the states it reads instead. |
| `Cannot run in a stopped scope.` | A warning. `scope.run` did nothing, because [stopping is final](./scopes.md#stopping-is-final). |
| `Derived values read each other in a circle. One of them gets the previous value of another.` | The getter of a derived value reads a derived value that depends on it, directly or through others. Compute one of them without reading the others. |
| `Assertion failed: Expected a ReactiveState, a ReactiveDerived or a Callable.` | You passed something else to `X.on_change`, `X.sync_each`, or `X.mark_changed`, for example `health.value` instead of `health`. Release builds skip the check, so changes go unnoticed and a list stays empty. |
| `A state that has listeners was changed on another thread. They will not run until the next change on the main thread. Use set_deferred("value", ...) instead.` | The state has its new value, but what follows it is out of date. Defer the write. See [Threads](#threads). |
| `X.sync_each needs a node to put the rows in, and functions that it can call.` | The container is `null`, for example because of a wrong path, or a function does not exist. No rows are made. |
| `The function given to X.sync_each has to return the row, not add it.` | The function called `add_child` and returned nothing. Leave out the `add_child` and return the node. |
| `The function given to X.sync_each has to return a node, or null for no row.` | The function returned something else, for example the item. |
| `X.sync_each cannot sort by <ReactiveState: 3>.` | The sort key is an object, here a state without `.value`. It can be a number, a string, or an [array of several](./lists.md#sort-the-rows). |
| `xeno itself has failed and does nothing any more. Please report it.` | A bug in xeno, not in your code. On the web, the game stops instead. Please [open an issue](https://github.com/RKPinata/xeno-gd/issues). |

## Messages from Godot

The messages below are Godot's own. When a function that you passed to xeno cannot be called, the cause is your callback, although the error points to xeno. It says `at: call (xeno:0)`, or names `reactive_each.gd` for a function given to `X.sync_each`. The backtrace below it shows the line in your script that created the listener, or that wrote to the state.

| Message | Cause and fix |
| --- | --- |
| `Invalid call to function '<anonymous lambda>(lambda) (Callable)'. Expected 1 argument(s).` | The callback has the wrong number of parameters. A listener takes none, and neither does a function that returns the list for `X.sync_each`. The function that makes a row and the sort key take the item. |
| `Invalid assignment of property or key 'value' with value of type 'Nil' on a base object of type 'ReactiveInt'.` | The state started as a number and [keeps that type](./state.md#when-another-type-is-written). It ignores the write, and the function that made it stops. If the value can be missing, start with `X.state()`. The message names other types and classes in the same way, such as `'String'` and `'ReactiveColor'` for text that is not a color. |
| `Invalid color name: rde.` | A script writes text that is not a color to a state whose class is written down, as in `tint.value = "rde"`. Godot turns such text into a color when it loads the script, so the state receives black. Correct the name, or use a constant such as `Color.RED`, which the editor checks. |
| `Invalid type in function '<anonymous lambda>(lambda) (Callable)'. Cannot convert argument 1.` | A typed parameter received a value that does not fit, usually `null`. The number says which parameter. If the state can hold `null`, leave the parameters of an [`X.on_change`](./on-change.md) callback untyped. |
| `Lambda capture at index 0 was freed. Passed "null" instead.` | The callback uses a node that has been freed, but the listener belongs to another owner. [Pass the node](./lifetime.md#_3-the-node-of-the-callback) it uses as the owner. |
| `Trying to call an async function without "await".` | The callback contains `await`. See [below](#callbacks-cannot-await). |
| ``Parent node is busy setting up children, `add_child()` failed.`` | `X.sync_each` was called in `_ready` of a node inside the container. Call it from the container itself or from a [node above it](./lists.md#limits). |
| `Trying to assign value of type 'Dictionary' to a variable of type 'Array'.` | In `reactive_each.gd`: the list given to `X.sync_each` is a dictionary. Pass a function that returns an array, such as `func(): return items.value.keys()`. |
| `Stack overflow. Check for infinite recursion in your script.`, or `RangeError: Maximum call stack size exceeded` in the console of a browser | A [chain of derived values](#long-chains-of-derived-values) is too long. |

## Script Errors in Callbacks

GDScript has no exceptions. A script error aborts the function it happens in, and the code that called it continues. So xeno goes on after an error in one of your callbacks. What exactly happens depends on where the error is:

- **A listener** stops at the line that failed. It stays active, depends on what it read before that line, and runs again when one of those values changes.

- **Other listeners** still run, and so does the code after the write that caused them.

- **A derived value** takes the default value of the getter's return type: `0` for `-> int`, `null` if there is no return type. It keeps that value until something it read changes.

- **A cleanup** that fails does not prevent the next run.

- **A list** made with `X.sync_each` leaves out the row that failed. A sort key that fails counts as `null`, so its row comes first.

- **A batch** ends and runs the waiting listeners. Writes after the failed line did not happen.

For example, this getter fails as long as there is no weapon:

```gdscript
var weapon := X.state(null)
var damage := X.derived(func() -> int: return weapon.value.damage)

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

Do not use `await` in a callback that you pass to xeno. The callback then returns at the `await`, before it is done, and Godot reports `Trying to call an async function without "await".` The code before the `await` works as usual. The code after it still runs, but it is not tracked or batched, and it cannot return a cleanup.

Instead, put the `await` in a method of its own and call that from the callback. When the result is there, write it to a state:

```gdscript
var level := X.state(1)
var title := X.state("")

func _ready():
	_load_title(level.value)
	X.on_change(level, func(id): _load_title(id))

func _load_title(id):
	await get_tree().create_timer(0.5).timeout
	if id == level.value:
		title.value = "Level %d" % id
```

But what if `level` changes again before the title is there? In that case, the check after the `await` drops the result, because it belongs to an earlier level.

The callback is a lambda that calls `_load_title`. Passing `_load_title` itself to `X.on_change` would report the error, because it contains the `await`.

## Threads

You can create, read, and write states and derived values on any thread. For example, a scene that loads in the background can have states of its own. What a thread reads does not count for a listener on the main thread.

Listeners, on the other hand, run again only on the main thread, because they may change the scene tree. If another thread writes to a state that has listeners, the value changes, but **the listeners wait for the next change on the main thread**. Until then, the screen shows the old value, and xeno reports an error.

So if a thread computes something for a state, defer the write. It then happens on the main thread, and the listeners run:

```gdscript
var map := X.state(null)

func _build_map(): # Runs on another thread.
	var tiles := range(1000)
	map.set_deferred("value", tiles)
```

## Long Chains of Derived Values

Derived values form a chain when each one reads the one before it. The first read has to go down the whole chain, one getter inside the other, and GDScript limits how deep that can go. A chain of 400 is fine. After that:

- **From a little over 1,000 derived values,** the first read prints `Stack underflow! (Engine Bug)` many times. The value is still correct.

- **At a few thousand,** the first read fails with `Stack overflow`.

**On the web, the limit is lower,** because a browser gives the game a smaller stack. A chain of 200 works, but one of 400 ends the game.

Later updates have no such limit, and neither does dropping the chain. There is also no limit on how many derived values read the same state.

Chains this long can come from creating derived values in a loop, each reading the one before. Instead, keep the values in one array and compute the result in one getter.

## Static Variables

States and derived values can be in a `static var`. However, be careful with a lambda from another script. Godot 4.7.2 crashes when the game quits if a static variable still holds one, even without xeno, and a derived value holds its getter:

<!-- given: var Totals -->
<!-- given: var helmet := X.state(2) -->
```gdscript
func _ready():
	# Wrong: the lambda is from this script, and the variable is in another one.
	Totals.armor = X.derived(func(): return helmet.value + 1)
```

To avoid this, create the derived value in the script that has the variable, or pass a method instead of a lambda. You can also set the variable to `null` before the game quits.

For a scope in a `static var`, call `stop()` before the game quits. If listeners in it are still active then, Godot warns about leaked `ObjectDB` instances.

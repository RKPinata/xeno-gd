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
| `X.sync_each needs a node to put the rows in, and functions that it can call.` | The container is `null`, for example because of a wrong path, or a function does not exist. No rows are made. |
| `The function given to X.sync_each has to return the row, not add it.` | The function called `add_child` and returned nothing. Leave out the `add_child` and return the node. |
| `The function given to X.sync_each has to return a node, or null for no row.` | The function returned something else, for example the item. |
| `X.sync_each cannot sort by <ReactiveState: 3>.` | The sort key is an object, here a state without `.value`. It can be a number, a string, or an [array of several](./lists.md#sort-the-rows). |

## Messages from Godot

The messages below come from Godot itself. When Godot cannot call a function that you passed to xeno, the cause is your callback, although the error may point inside the addon. In the GDScript version, it is reported at one of these places:

- `invoke` in `reactive_runtime.gd`
- `evaluate` in `reactive_derived.gd`, for the getter of a derived value
- `reactive_each.gd`, for a function given to `X.sync_each`

| Message | Cause and fix |
| --- | --- |
| `Invalid call to function '<anonymous lambda>(lambda) (Callable)'. Expected 1 argument(s).` | The callback has the wrong number of parameters. A listener takes none, and neither does a function that returns the list for `X.sync_each`. The function that makes a row and the sort key take the item. |
| `Invalid assignment of property or key 'value' with value of type 'Nil' on a base object of type 'ReactiveInt'.` | The state started as a number and [keeps that type](./state.md#when-another-type-is-written). It ignores the write, and the function that made it stops. If the value can be missing, start with `X.state()`. |
| `Invalid type in function '<anonymous lambda>(lambda) (Callable)'. Cannot convert argument 2 from Nil to int.` | A typed parameter received `null`. If the state can hold `null`, leave the parameters of an [`X.on_change`](./on-change.md) callback untyped. |
| `Lambda capture at index 0 was freed. Passed "null" instead.` | The callback uses a node that has been freed, but the listener belongs to another owner. [Pass the node](./lifetime.md#_3-the-node-of-the-callback) it uses as the owner. |
| `Trying to call an async function without "await".` | The callback contains `await`. See [below](#callbacks-cannot-await). |
| ``Parent node is busy setting up children, `add_child()` failed.`` | `X.sync_each` was called in `_ready` of a node inside the container. Call it from the container itself or from a [node above it](./lists.md#limits). |
| `Trying to assign value of type 'Dictionary' to a variable of type 'Array'.` | In `reactive_each.gd`: the list given to `X.sync_each` is a dictionary. Pass a function that returns an array, such as `func(): return items.value.keys()`. |
| `Stack overflow. Check for infinite recursion in your script.` | A [chain of derived values](#long-chains-of-derived-values) is too long. |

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

## Main Thread Only

Use xeno from the main thread only. **Nothing checks this.** A write from another thread runs the listeners on that thread, where they must not touch the scene tree. It can also corrupt the state that all of xeno shares.

If a thread computes something for a state, defer the write. It then happens on the main thread:

```gdscript
var map := X.state(null)

func _build_map(): # Runs on another thread.
	var tiles := range(1000)
	map.set_deferred("value", tiles)
```

## Long Chains of Derived Values

Derived values form a chain when each one reads the one before it. There is a limit on how long such a chain can be. There is no limit on how many derived values read the same state.

Two operations go through a chain recursively, and GDScript limits how deep that can go. From about 250 derived values, both can print `Stack underflow! (Engine Bug)` many times. The values are still correct up to these limits:

- **The first read** fails with `Stack overflow` when a little over 500 derived values are read through each other for the first time.

- **Dropping the chain**, when the last reference to it goes away, fails with the same error from about 700 derived values.

Updates, on the other hand, do not recurse.

Chains this long can come from creating derived values in a loop, each reading the one before. Instead, keep the values in one array and compute the result in one getter.

## Static Variables

A state in a `static var` is fine, but do not keep a derived value there. Godot clears static variables after parts of xeno are already gone. As a result, you can get a warning about leaked `ObjectDB` instances or a crash when the game quits.

Keep the derived value on a node or an autoload instead. If it has to be static, set the variable to `null` before the game quits.

A scope in a `static var` also causes the leak warning if listeners in it are still active when the game quits. To avoid this, call `stop()` on it first.

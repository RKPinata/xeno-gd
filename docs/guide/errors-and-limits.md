# Errors and limits

This page lists the messages you may see when using xeno, what happens after an error in a callback, and what xeno does not support.

## Messages from xeno

Each message comes with a backtrace. The first line in it that is not in `addons/xeno` is the place in your code.

| Message | Cause and fix |
| --- | --- |
| `This effect has no owner, so nothing stops it automatically. Pass a node as its owner, or create it in an effect scope.` | Nothing would ever stop the effect. It still runs. See [Lifetime and owners](./lifetime.md#this-effect-has-no-owner). |
| `A computed value is read-only.` | You assigned to the `.value` of a computed. The assignment is ignored. Write to the refs it reads instead. |
| `Cannot run in a stopped effect scope.` | A warning. `scope.run` did nothing, because [stopping is final](./scopes.md#stopping-is-final). |
| `Assertion failed: Expected a ReactiveRef, a ReactiveComputed or a Callable.` | You passed something else to `X.watch` or `X.trigger`, for example `health.value` instead of `health`. Release builds skip the check, so changes go unnoticed. |

## Messages from Godot

Godot reports a callback that it cannot call as an error in `invoke` in `reactive_runtime.gd`, or in `evaluate` in `reactive_computed.gd` for the getter of a computed. The cause is the callback you passed.

| Message | Cause and fix |
| --- | --- |
| `Invalid call to function '<anonymous lambda>(lambda) (Callable)'. Expected 1 argument(s).` | The callback has the wrong number of parameters. An effect takes none. |
| `Invalid type in function '<anonymous lambda>(lambda) (Callable)'. Cannot convert argument 2 from Nil to int.` | A typed parameter received `null`. With `immediate`, the old value of a [watcher](./watchers.md#call-the-callback-right-away) is `null` at first, so leave that parameter untyped. |
| `Lambda capture at index 0 was freed. Passed "null" instead.` | The callback uses a node that has been freed, but the effect belongs to another owner. [Pass the node](./lifetime.md#_3-the-node-of-the-callback) it uses as the owner. |
| `Trying to call an async function without "await".` | The callback contains `await`. See [below](#callbacks-cannot-await). |
| `Stack overflow. Check for infinite recursion in your script.` | A [chain of computeds](#long-chains-of-computeds) is too long. |

## Script errors in callbacks

GDScript has no exceptions. A script error aborts the function it happens in, and the code that called it continues. For your callbacks this means:

- **An effect** stops at the line that failed. It stays active, depends on what it read before that line, and runs again when one of those values changes.
- **Other effects** still run, and so does the code after the write that caused them.
- **A computed** takes the default value of the getter's return type: `0` for `-> int`, `null` if there is no return type. It keeps that value until something it read changes.
- **A cleanup** that fails does not prevent the next run.
- **A batch** ends and runs the waiting effects. Writes after the failed line did not happen.

```gdscript
var weapon := X.ref(null)
var damage := X.computed(func() -> int: return weapon.value.damage)

func _ready():
	print(damage.value) # An error, then 0.
```

Handle the empty case in the getter to avoid the error:

<!-- given: var weapon := X.ref(null) -->
```gdscript
var damage := X.computed(func() -> int:
	return weapon.value.damage if weapon.value else 0)
```

## Callbacks cannot await

Do not use `await` in a callback that you pass to xeno. Godot reports `Trying to call an async function without "await".` The code before the `await` works as usual. The code after it still runs, but it is not tracked or batched, and it cannot return a cleanup.

Put the `await` in a method of its own and call that from the callback. Write the result to a ref when it is there:

```gdscript
var level := X.ref(1)
var title := X.ref("")

func _ready():
	X.watch(level, func(id): _load_title(id), true)

func _load_title(id):
	await get_tree().create_timer(0.5).timeout
	if id == level.value:
		title.value = "Level %d" % id
```

The check after the `await` drops the result if `level` has changed in the meantime. Passing `_load_title` itself to `X.watch` would report the error, because it contains the `await`.

## Main thread only

Use xeno from the main thread only. Nothing checks this. A write from another thread runs the effects on that thread, where they must not touch the scene tree, and can corrupt the state that all of xeno shares.

To pass a result from a thread, defer the write. It then happens on the main thread:

```gdscript
var map := X.ref(null)

func _build_map(): # Runs on another thread.
	var tiles := range(1000)
	map.set_deferred("value", tiles)
```

## Long chains of computeds

A computed that reads a computed that reads another forms a chain. Two operations go through a chain recursively, and GDScript limits how deep that can go. From about 250 computeds, both can print `Stack underflow! (Engine Bug)` many times. The values are still correct up to these limits:

- **The first read** fails with `Stack overflow` when a little over 500 computeds are read through each other for the first time.
- **Dropping the chain**, when the last reference to it goes away, fails with the same error from about 700 computeds.

Updates do not recurse. The limit is on depth: any number of computeds can read the same ref. Chains this long can come from creating computeds in a loop, each reading the one before. Keep the values in one array and compute the result in one getter instead.

## Static variables

A ref in a `static var` is fine. Do not keep a computed there. Godot clears static variables after parts of xeno are already gone, so when the game quits you can get a warning about leaked `ObjectDB` instances or a crash.

Keep the computed on a node or an autoload. If it has to be static, set the variable to `null` before the game quits.

A scope in a `static var` also causes the leak warning if effects in it are still active when the game quits. Call `stop()` on it first.

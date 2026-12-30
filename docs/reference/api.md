# API reference

`X` is the whole public API: a class of static functions that create states, derived values, listeners and scopes. This page lists every function, in the order of `x.gd`, followed by the members of the objects they return.

A shorter version is available in the editor: press F1 and search for `X`.

## Values

### state

<!-- no-check: signature -->
```gdscript
static func state(initial_value: Variant = null) -> ReactiveState
```

Creates state that listeners can follow. Read and write it through [`.value`](#state-value).

```gdscript
var health := X.state(100)

func hit(damage: int):
	health.value -= damage
```

A state that starts as an `int`, `float`, `bool` or `String` [keeps that type](../guide/state.md#give-the-value-a-type). It is a `ReactiveInt`, `ReactiveFloat`, `ReactiveBool` or `ReactiveString`, which you can write down for the editor to check:

```gdscript
var health: ReactiveInt = X.state(100)
```

Every other state is a `ReactiveAny`, which can hold anything. Without an argument it holds `null`.

Guide: [State](../guide/state.md)

### derived

<!-- no-check: signature -->
```gdscript
static func derived(getter: Callable) -> ReactiveDerived
```

Creates a value derived by `getter`. The getter runs on the first read of [`.value`](#derived-value), and after that only when something it read has changed.

```gdscript
var health := X.state(100)
var is_dead := X.derived(func(): return health.value <= 0)
```

A getter with a parameter, even an optional one, receives its previous result. The first time it receives `null`, not the parameter's default value.

A derived value needs no owner.

Guide: [Derived values](../guide/derived.md)

### mark_changed

<!-- no-check: signature -->
```gdscript
static func mark_changed(source: Variant) -> void
```

Announces a change made inside a value, such as appending to an array held by a state. Such changes go unnoticed otherwise, because the state still holds the same array.

- `source`: the changed `ReactiveState`, or a `Callable` that reads every changed state.

<!-- given: var items := X.state([]) -->
```gdscript
items.value.append("sword")
X.mark_changed(items)
```

With a `Callable`, a listener that depends on several of the states runs once.

A derived value that returns the changed array itself still returns the same array, so what depends on that derived value does not run. Passing a derived value as `source` runs its dependents but does not recompute it. Pass the state that changed instead.

Guide: [State](../guide/state.md#change-arrays-and-dictionaries) for one state, [Batching and tracking](../guide/batching.md#announce-several-in-place-changes) for several

## Listeners

### sync

<!-- no-check: signature -->
```gdscript
static func sync(fn: Callable, owner: Node = null) -> ReactiveListener
```

Keeps something in sync with the state that `fn` reads: runs `fn` now, and again whenever something it read changes.

- `fn`: called without arguments. If it returns a `Callable`, that is the cleanup: it runs before the next run and when the listener stops.
- `owner`: the node that stops the listener when it is freed.

Without `owner`, the listener belongs to the listener, scope or derived value that is running when it is created, else to the node `fn` belongs to. If there is none of these, `sync` pushes an error. The listener still runs, but nothing stops it automatically.

You do not need to keep the returned [`ReactiveListener`](#reactivelistener) unless you want to stop the listener yourself.

<!-- given: class Player extends Node: var health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.sync(func(): value = player.health.value)
```

Guide: [Listeners](../guide/sync.md), [Lifetime and owners](../guide/lifetime.md)

### sync_each

<!-- no-check: signature -->
```gdscript
static func sync_each(source: Variant, parent: Node, build: Callable, sort_key: Callable = Callable()) -> ReactiveScope
```

Keeps one node in `parent` for each item of a list, in the order of the list. It adds the node of a new item, and frees the node of an item that has left the list.

- `source`: a `ReactiveState` or `ReactiveDerived` that holds an array, or a getter `Callable` that returns one. `null` counts as an empty list.
- `parent`: the container for the nodes. It should hold nothing else.
- `build`: receives an item and returns a new node for it, without adding it, or `null` for no node. If it reads a state, a change of that state builds this one node again.
- `sort_key`: receives an item and returns what to sort its node by, lowest first: a number, a string, or an array of several. Equal keys keep the order of the list. A key that reads a state moves the node when that state changes.

<!-- given: var towers := X.state([]) -->
<!-- given: var row_scene: PackedScene -->
```gdscript
func _ready():
	X.sync_each(towers, $Rows, make_row, func(tower): return -tower.level.value)

func make_row(tower):
	var row := row_scene.instantiate()
	row.tower = tower
	return row
```

Items are matched with `is_same()`. An item that stays keeps its node, also when it moves.

It stops, and frees its nodes, when `parent` is freed, or when a [`sync`](#sync) that is called in the same place with `build` as its `fn` would stop, whichever comes first. To stop it yourself, call [`stop`](#scope-stop) on the returned [`ReactiveScope`](#reactivescope).

Guide: [Lists](../guide/lists.md)

### on_change

<!-- no-check: signature -->
```gdscript
static func on_change(source: Variant, callback: Callable, owner: Node = null) -> ReactiveListener
```

Calls `callback` with the new and the old value each time `source` changes, and not before. What the callback itself reads is not tracked.

- `source`: a `ReactiveState`, a `ReactiveDerived`, or a getter `Callable`. With a getter, the callback is called only when the getter's result changes.
- `callback`: takes the new value and the old value, or only the new value, or nothing. If it returns a `Callable`, that is a cleanup, as in [`sync`](#sync).
- `owner`: as in [`sync`](#sync). Without it, and with nothing running, the listener belongs to the node of `callback`. The node of a getter passed as `source` does not count.

```gdscript
var health := X.state(100)

func _ready():
	X.on_change(health, func(now, before): if now < before: $HurtSound.play())
```

Special cases:

- Vararg callables such as `some_signal.emit` get no arguments. Wrap them in a lambda.
- After [`mark_changed`](#mark-changed) on the source, the new and the old value are the same, for example the same array.
- A batch that puts a state back to its earlier value does not call the callback, unless the state was [read in between](../guide/batching.md#group-writes).

Guide: [On change](../guide/on-change.md)

### scope

<!-- no-check: signature -->
```gdscript
static func scope(fn: Callable = Callable(), owner: Node = null) -> ReactiveScope
```

Creates a scope: an object that owns the listeners created while `fn`, or a later [`run`](#scope-run), is running, and stops them together.

- `fn`: called once, right away. Its return value is discarded. Leave it out to create an empty scope.
- `owner`: as in [`sync`](#sync).

A scope may go without an owner. It then lives until you call [`stop`](#scope-stop).

<!-- given: var health := X.state(100) -->
```gdscript
var scope := X.scope()
scope.run(func(): X.sync(func(): print(health.value)))
scope.stop()
```

Guide: [Scopes](../guide/scopes.md)

## Control

### batch

<!-- no-check: signature -->
```gdscript
static func batch(fn: Callable) -> Variant
```

Calls `fn`, holding back listeners until it is done, and returns its result. In nested batches, listeners wait for the outermost one.

<!-- given: var health := X.state(100) -->
<!-- given: var shield := X.state(50) -->
```gdscript
X.batch(func():
	health.value = 100
	shield.value = 50)
```

State and derived values read inside the batch already give their new values. A script error in `fn` does not leave the batch open.

Guide: [Batching and tracking](../guide/batching.md)

### untracked

<!-- no-check: signature -->
```gdscript
static func untracked(fn: Callable) -> Variant
```

Calls `fn` without tracking what it reads, and returns its result.

Listeners created inside do not belong to the running listener either. They need an `owner`, a callback that belongs to a node, or a scope.

Guide: [Batching and tracking](../guide/batching.md)

### start_batch

<!-- no-check: signature -->
```gdscript
static func start_batch() -> void
```

Starts a batch that lasts until the matching [`end_batch`](#end-batch). Prefer [`batch`](#batch), which always closes what it opens.

### end_batch

<!-- no-check: signature -->
```gdscript
static func end_batch() -> void
```

Ends a batch started with [`start_batch`](#start-batch). If it was the outermost one, the waiting listeners run before `end_batch` returns.

::: warning
Pair every `start_batch` with exactly one `end_batch`. Otherwise writes [no longer run listeners](../guide/batching.md#low-level-functions) anywhere in the game.
:::

### get_batch_depth

<!-- no-check: signature -->
```gdscript
static func get_batch_depth() -> int
```

Returns how many batches are open, 0 outside a batch.

### get_active_sub

<!-- no-check: signature -->
```gdscript
static func get_active_sub() -> ReactiveNode
```

Returns the listener, scope or derived value that is currently tracking reads, or `null` if there is none. It is `null` inside `untracked`, an `on_change` callback and a cleanup.

Inside a derived value's getter this is an internal node, not the `ReactiveDerived` that `X.derived` returned, so `X.is_derived(X.get_active_sub())` is `false`.

### set_active_sub

<!-- no-check: signature -->
```gdscript
static func set_active_sub(sub: ReactiveNode = null) -> ReactiveNode
```

Changes what tracks reads, and returns what did before. Pass `null` to pause tracking, then pass the returned value to resume it. Prefer [`untracked`](#untracked), which does both.

<!-- given: var health := X.state(100) -->
```gdscript
var previous := X.set_active_sub(null)
print(health.value)  # Not tracked.
X.set_active_sub(previous)
```

Guide: [Batching and tracking](../guide/batching.md)

## Type checks

Each of these accepts any value, including `null`.

### is_state

<!-- no-check: signature -->
```gdscript
static func is_state(value: Variant) -> bool
```

Whether `value` is a `ReactiveState`, including one of a class of your own. A derived value is not.

### is_derived

<!-- no-check: signature -->
```gdscript
static func is_derived(value: Variant) -> bool
```

Whether `value` is a `ReactiveDerived`.

### is_listener

<!-- no-check: signature -->
```gdscript
static func is_listener(value: Variant) -> bool
```

Whether `value` is a `ReactiveListener`. That is what [`sync`](#sync) and [`on_change`](#on-change) return.

### is_scope

<!-- no-check: signature -->
```gdscript
static func is_scope(value: Variant) -> bool
```

Whether `value` is a `ReactiveScope`.

## ReactiveState

Returned by [`X.state`](#state). This is the base class of all states:

| Class | Type of `value` |
| --- | --- |
| `ReactiveInt` | `int` |
| `ReactiveFloat` | `float` |
| `ReactiveBool` | `bool` |
| `ReactiveString` | `String` |
| `ReactiveAny` | `Variant` |
| [One of your own](../guide/state.md#a-type-of-your-own) | Any |

### value {#state-value}

```gdscript
var value: Variant
```

The current value. Reading it tracks the state in the running listener or derived value. Writing a different value updates everything that depends on it. Outside a batch, listeners run before the write returns.

Printing a state without `.value` shows `<ReactiveState: 100>`, and does not count as reading it.

Values are compared with `is_same()`. Writing the same value does nothing, and arrays, dictionaries and objects count as changed only when replaced.

If the editor does not know the class of the state, `value` is a `Variant`. Give a variable you read it into an explicit type:

<!-- given: var health := X.state(100) -->
```gdscript
var hp: int = health.value
```

Guide: [State](../guide/state.md)

### read and write {#state-read}

<!-- no-check: signature -->
```gdscript
func read() -> Variant
func write(value: Variant) -> void
```

What `value` does when you read it and write to it, for the getter and setter of [a class of your own](../guide/state.md#a-type-of-your-own). Elsewhere, use `value`.

## ReactiveDerived

Returned by [`X.derived`](#derived).

### value {#derived-value}

```gdscript
var value: Variant
```

The derived value. Reading it runs the getter if a dependency changed since the last read, and tracks the derived value in the running listener or derived value.

It is read-only. Writing to it pushes the error "A derived value is read-only." and changes nothing.

Guide: [Derived values](../guide/derived.md)

## ReactiveListener

Returned by [`X.sync`](#sync) and [`X.on_change`](#on-change). The listener lives until it is stopped, whether or not you keep this object.

### active {#listener-active}

```gdscript
var active: bool = true
```

`false` once the listener has been stopped. Read it, but do not write to it: use [`stop`](#listener-stop).

### stop {#listener-stop}

<!-- no-check: signature -->
```gdscript
func stop() -> void
```

Unsubscribes from everything, stops nested listeners and runs the pending cleanup. Nested listeners are stopped first, newest first.

Stopping is final. You can call `stop` twice, and from within the listener's own run, which then continues to its end.

Guide: [Listeners](../guide/sync.md)

## ReactiveScope

Returned by [`X.scope`](#scope) and [`X.sync_each`](#sync-each).

### active {#scope-active}

```gdscript
var active: bool = true
```

`false` once the scope has been stopped. Read it, but do not write to it: use [`stop`](#scope-stop).

### run {#scope-run}

<!-- no-check: signature -->
```gdscript
func run(fn: Callable) -> Variant
```

Runs `fn` so that the listeners it creates belong to this scope, and returns its result. A listener that is given an `owner` belongs to that node instead. You can call `run` any number of times.

On a stopped scope, `run` pushes a warning and returns `null` without calling `fn`.

### stop {#scope-stop}

<!-- no-check: signature -->
```gdscript
func stop() -> void
```

Stops every listener in this scope, newest first. On the scope of a [`sync_each`](#sync-each), it also frees the nodes. Stopping is final, and you can call `stop` twice.

Guide: [Scopes](../guide/scopes.md)

## Internal classes

`ReactiveNode`, `ReactiveLink`, `ReactiveSystem`, `ReactiveRuntime` and `ReactiveEach` are internal. They have global class names, so they show up in autocompletion and in the editor help. The same goes for `X.runtime` and for any member of the classes above that this page does not list. Do not rely on them in a game.

[How it works](../guide/how-it-works.md) explains what they do.

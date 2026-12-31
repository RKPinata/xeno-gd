# API Reference

`X` is the whole public API of xeno: a class of static functions that create states, derived values, listeners, and scopes. This page lists every function, in the order of `x.gd`, followed by the members of the objects that they return. If you want to learn the concepts first, start with the [Introduction](../guide/introduction.md).

A shorter version is available in the editor: press F1 and search for `X`.

## Values

### state()

Takes an initial value and returns a state: an object with a [`value`](#state-value) that you can read and write, and that listeners can follow.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func state(initial_value: Variant = null) -> ReactiveAny
  ```

- **Details**

  A state that starts as an `int`, `float`, `bool`, `String`, `Vector2`, `Vector2i`, `Vector3`, `Vector3i`, `Color`, `StringName`, or `NodePath` [keeps that type](../guide/state.md#give-the-value-a-type). Its class is [named after the type](#reactivestate), such as `ReactiveInt` or `ReactiveVector2`.

  These classes extend `ReactiveAny`. Every other state is a plain `ReactiveAny`, which can hold anything. Without an argument, the state holds `null`.

- **Example**

  ```gdscript
  var health := X.state(100)

  func hit(damage: int):
  	health.value -= damage
  ```

  Writing down the class, so that the editor can check the type of the value:

  ```gdscript
  var health: ReactiveInt = X.state(100)
  ```

- **See also**
  - [Guide: State](../guide/state.md)

### derived()

Takes a getter and returns a derived value, whose [`value`](#derived-value) is the cached result of the getter.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func derived(getter: Callable) -> ReactiveDerived
  ```

- **Details**

  The getter runs on the first read of `value`, and after that only when something it read has changed.

  A getter with a parameter, even an optional one, receives its previous result. The first time, it receives `null`, not the parameter's default value.

  A derived value needs no owner.

- **Example**

  ```gdscript
  var health := X.state(100)
  var is_dead := X.derived(func(): return health.value <= 0)
  ```

- **See also**
  - [Guide: Derived Values](../guide/derived.md)

### mark_changed()

Announces a change that was made inside a value, such as appending to an array held by a state.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func mark_changed(source: Variant) -> void
  ```

- **Details**

  Without this call, such a change goes unnoticed, because the state still holds the same array.

  - `source`: the changed `ReactiveState`, or a `Callable` that reads every changed state. With a `Callable`, a listener that depends on several of the states runs once.

  Pass the state that changed, **not** a derived value. Passing a derived value as `source` runs its dependents, but does not recompute it.

  A derived value that returns the changed array itself still returns the same array. Therefore, what depends on that derived value does not run.

- **Example**

  Announcing a change in one state:

  <!-- given: var items := X.state([]) -->
  ```gdscript
  items.value.append("sword")
  X.mark_changed(items)
  ```

  Announcing changes in several states together:

  <!-- given: var items := X.state([]) -->
  <!-- given: var equipped := X.state({}) -->
  ```gdscript
  items.value.erase("sword")
  equipped.value["hand"] = "sword"
  X.mark_changed(func(): return [items.value, equipped.value])
  ```

- **See also**
  - [Guide: State, Change Arrays and Dictionaries](../guide/state.md#change-arrays-and-dictionaries)
  - [Guide: Batching and Tracking, Announce Several In-Place Changes](../guide/batching.md#announce-several-in-place-changes)

## Listeners

### sync()

Keeps something in sync with the state that a function reads: runs the function immediately, and again whenever something it read changes.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func sync(fn: Callable, owner: Node = null) -> ReactiveListener
  ```

- **Details**

  - `fn`: called without arguments. If it returns a `Callable`, that is the cleanup: it runs before the next run and when the listener stops.
  - `owner`: the node that stops the listener when it is freed.

  Without `owner`, the listener belongs to the listener, scope, or derived value that is running when it is created. If nothing is running, it belongs to the node that `fn` belongs to. If there is no such node either, `sync()` pushes an error. The listener still runs, but nothing stops it automatically.

  You don't need to keep the returned [`ReactiveListener`](#reactivelistener) unless you want to stop the listener yourself.

- **Example**

  <!-- given: class Player extends Node: var health := X.state(100) -->
  ```gdscript
  # health_bar.gd
  extends ProgressBar

  @export var player: Player

  func _ready():
  	X.sync(func(): value = player.health.value)
  ```

- **See also**
  - [Guide: Sync](../guide/sync.md)
  - [Guide: Lifetime and Owners](../guide/lifetime.md)

### sync_each()

Keeps one node in a container for each item of a list, in the order of the list. It adds the node of a new item, and frees the node of an item that has left the list.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func sync_each(source: Variant, parent: Node, build: Callable, sort_key: Callable = Callable()) -> ReactiveScope
  ```

- **Details**

  - `source`: a `ReactiveState` or `ReactiveDerived` that holds an array, or a getter `Callable` that returns one. `null` counts as an empty list.
  - `parent`: the container for the nodes. It should hold nothing else.
  - `build`: receives an item and returns a new node for it, without adding it, or `null` for no node. If it reads a state, a change of that state builds this one node again.
  - `sort_key`: receives an item and returns what to sort its node by, lowest first: a number, a string, or an array of several. Equal keys keep the order of the list. If it reads a state, a change of that state moves the node.

  Items are matched with `is_same()`. An item that stays in the list keeps its node, also when it moves.

  The list stops, and its nodes are freed, when `parent` is freed, or when a [`sync()`](#sync) that is called in the same place with `build` as its `fn` would stop, whichever comes first. To stop it yourself, call [`stop()`](#scope-stop) on the returned [`ReactiveScope`](#reactivescope).

- **Example**

  Showing a row for each tower, highest level first:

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

- **See also**
  - [Guide: Lists](../guide/lists.md)

### on_change()

Calls a function with the new and the old value each time a source changes, and not before.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func on_change(source: Variant, callback: Callable, owner: Node = null) -> ReactiveListener
  ```

- **Details**

  - `source`: a `ReactiveState`, a `ReactiveDerived`, or a getter `Callable`. With a getter, the callback is called only when the getter's result changes.
  - `callback`: takes the new value and the old value, or only the new value, or nothing. If it returns a `Callable`, that is a cleanup, as in [`sync()`](#sync). What the callback itself reads is not tracked.
  - `owner`: as in [`sync()`](#sync). Without it, and with nothing running, the listener belongs to the node of `callback`. The node of a getter passed as `source` does not count.

  There are a few special cases:

  - Vararg callables such as `some_signal.emit` get no arguments. To pass the value on, wrap them in a lambda.
  - After [`mark_changed()`](#mark-changed) on the source, the new and the old value are the same, for example the same array.
  - A batch that puts a state back to its earlier value does not call the callback, unless the state was [read in between](../guide/batching.md#group-writes).

- **Example**

  ```gdscript
  var health := X.state(100)

  func _ready():
  	X.on_change(health, func(now, before): if now < before: $HurtSound.play())
  ```

- **See also**
  - [Guide: On Change](../guide/on-change.md)

### scope()

Creates a scope: an object that owns the listeners created inside it, and stops them together.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func scope(fn: Callable = Callable(), owner: Node = null) -> ReactiveScope
  ```

- **Details**

  A listener belongs to the scope if it is created while `fn`, or a later [`run()`](#scope-run), is running.

  - `fn`: called once, right away. Its return value is discarded. Leave it out to create an empty scope.
  - `owner`: as in [`sync()`](#sync).

  Unlike a listener, a scope may go without an owner. It then lives until you call [`stop()`](#scope-stop).

- **Example**

  <!-- given: var health := X.state(100) -->
  ```gdscript
  var scope := X.scope()
  scope.run(func(): X.sync(func(): print(health.value)))
  scope.stop()
  ```

- **See also**
  - [Guide: Scopes](../guide/scopes.md)

## Control

### batch()

Calls a function, holding back listeners until it is done, and returns its result.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func batch(fn: Callable) -> Variant
  ```

- **Details**

  Only listeners wait. States and derived values that are read inside the batch already give their new values.

  In nested batches, listeners wait for the outermost one.

  A script error in `fn` does not leave the batch open.

- **Example**

  <!-- given: var health := X.state(100) -->
  <!-- given: var shield := X.state(50) -->
  ```gdscript
  X.batch(func():
  	health.value = 100
  	shield.value = 50)
  ```

- **See also**
  - [Guide: Batching and Tracking](../guide/batching.md)

### untracked()

Calls a function without tracking what it reads, and returns its result.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func untracked(fn: Callable) -> Variant
  ```

- **Details**

  Listeners created inside do not belong to the running listener either, so they need an `owner`, a callback that belongs to a node, or a scope.

- **Example**

  Running again when `score` changes, but not when `player_name` does:

  <!-- given: var score := X.state(0) -->
  <!-- given: var player_name := X.state("Ada") -->
  ```gdscript
  X.sync(func():
  	var who: String = X.untracked(func(): return player_name.value)
  	print(who, " scored ", score.value))
  ```

- **See also**
  - [Guide: Batching and Tracking](../guide/batching.md)

### start_batch()

Starts a batch that lasts until the matching [`end_batch()`](#end-batch).

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func start_batch() -> void
  ```

- **Details**

  Prefer [`batch()`](#batch), which always closes what it opens.

### end_batch()

Ends a batch that was started with [`start_batch()`](#start-batch).

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func end_batch() -> void
  ```

- **Details**

  If the batch was the outermost one, the waiting listeners run before `end_batch()` returns.

  Pair every `start_batch()` with **exactly one** `end_batch()`. Otherwise, writes [no longer run listeners](../guide/batching.md#low-level-functions) anywhere in the game.

### get_batch_depth()

Returns how many batches are open, or 0 outside a batch.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func get_batch_depth() -> int
  ```

### get_active_sub()

Returns the listener, scope, or derived value that is currently tracking reads, or `null` if there is none.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func get_active_sub() -> ReactiveNode
  ```

- **Details**

  The result is `null` inside `untracked()`, an `on_change()` callback, and a cleanup.

  Inside the getter of a derived value, the result is an internal node, not the `ReactiveDerived` that `X.derived()` returned. Therefore, `X.is_derived(X.get_active_sub())` is `false`.

### set_active_sub()

Changes what tracks reads, and returns what did before.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func set_active_sub(sub: ReactiveNode = null) -> ReactiveNode
  ```

- **Details**

  Pass `null` to pause tracking, then pass the returned value to resume it. Prefer [`untracked()`](#untracked), which does both.

- **Example**

  <!-- given: var health := X.state(100) -->
  ```gdscript
  var previous := X.set_active_sub(null)
  print(health.value)  # Not tracked.
  X.set_active_sub(previous)
  ```

- **See also**
  - [Guide: Batching and Tracking](../guide/batching.md)

## Type Checks

Each of these functions accepts any value, including `null`.

### is_state()

Checks whether a value is a `ReactiveState`, including one of a class of your own. A derived value does not count.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func is_state(value: Variant) -> bool
  ```

### is_derived()

Checks whether a value is a `ReactiveDerived`.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func is_derived(value: Variant) -> bool
  ```

### is_listener()

Checks whether a value is a `ReactiveListener`, which is what [`sync()`](#sync) and [`on_change()`](#on-change) return.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func is_listener(value: Variant) -> bool
  ```

### is_scope()

Checks whether a value is a `ReactiveScope`.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func is_scope(value: Variant) -> bool
  ```

## ReactiveState

The object returned by [`X.state()`](#state). `ReactiveState` is the base class of all states:

| Class | Type of `value` |
| --- | --- |
| `ReactiveInt` | `int` |
| `ReactiveFloat` | `float` |
| `ReactiveBool` | `bool` |
| `ReactiveString` | `String` |
| `ReactiveVector2` | `Vector2` |
| `ReactiveVector2i` | `Vector2i` |
| `ReactiveVector3` | `Vector3` |
| `ReactiveVector3i` | `Vector3i` |
| `ReactiveColor` | `Color` |
| `ReactiveStringName` | `StringName` |
| `ReactiveNodePath` | `NodePath` |
| `ReactiveAny` | `Variant` |
| [One of your own](../guide/state.md#a-type-of-your-own) | Any |

### value {#state-value}

The current value. Reading it tracks the state in the running listener or derived value. Writing a different value updates everything that depends on the state.

- **Type**

  ```gdscript
  var value: Variant
  ```

- **Details**

  Outside a batch, listeners run before the write returns.

  Values are compared with `is_same()`. Writing the same value does nothing, and arrays, dictionaries, and objects count as changed only when they are replaced.

  If the editor does not know the class of the state, `value` is a `Variant`. In that case, give a variable that you read it into an explicit type.

  Printing a state without `.value` shows `<ReactiveState: 100>`, and does not count as reading it.

- **Example**

  <!-- given: var health := X.state(100) -->
  ```gdscript
  var hp: int = health.value
  ```

- **See also**
  - [Guide: State](../guide/state.md)

### read() and write() {#state-read}

Read and change the value, in the same way as [`value`](#state-value) does.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  func read() -> Variant
  func write(value: Variant) -> void
  ```

- **Details**

  These are meant for the getter and setter of `value` in [a class of your own](../guide/state.md#a-type-of-your-own). Elsewhere, use `value`.

## ReactiveDerived

The object returned by [`X.derived()`](#derived).

### value {#derived-value}

The derived value. Reading it runs the getter if a dependency has changed since the last read, and tracks the derived value in the running listener or derived value.

- **Type**

  ```gdscript
  var value: Variant
  ```

- **Details**

  `value` is read-only. Writing to it pushes the error "A derived value is read-only." and changes nothing.

- **See also**
  - [Guide: Derived Values](../guide/derived.md)

## ReactiveListener

The object returned by [`X.sync()`](#sync) and [`X.on_change()`](#on-change). The listener lives until it is stopped, whether or not you keep this object.

### active {#listener-active}

`true` until the listener is stopped, and `false` from then on.

- **Type**

  ```gdscript
  var active: bool = true
  ```

- **Details**

  You can read `active`, but do not write to it. To stop the listener, use [`stop()`](#listener-stop).

### stop() {#listener-stop}

Stops the listener: unsubscribes it from everything, stops its nested listeners, and runs the pending cleanup.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  func stop() -> void
  ```

- **Details**

  Nested listeners are stopped first, newest first.

  Stopping is final. You can call `stop()` twice. You can also call it from within the listener's own run, which then continues to its end.

- **See also**
  - [Guide: Sync](../guide/sync.md)

## ReactiveScope

The object returned by [`X.scope()`](#scope) and [`X.sync_each()`](#sync-each).

### active {#scope-active}

`true` until the scope is stopped, and `false` from then on.

- **Type**

  ```gdscript
  var active: bool = true
  ```

- **Details**

  You can read `active`, but do not write to it. To stop the scope, use [`stop()`](#scope-stop).

### run() {#scope-run}

Runs a function so that the listeners it creates belong to this scope, and returns its result.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  func run(fn: Callable) -> Variant
  ```

- **Details**

  You can call `run()` any number of times.

  A listener that is given an `owner` belongs to that node instead of the scope.

  On a stopped scope, `run()` pushes a warning and returns `null` without calling `fn`.

### stop() {#scope-stop}

Stops every listener in this scope, newest first.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  func stop() -> void
  ```

- **Details**

  On the scope of a [`sync_each()`](#sync-each), it also frees the nodes.

  Stopping is final, and you can call `stop()` twice.

- **See also**
  - [Guide: Scopes](../guide/scopes.md)

## Internal Classes

`ReactiveNode`, `ReactiveDerivedNode`, `ReactiveCore`, `ReactiveSystem`, `ReactiveRuntime`, and `ReactiveEach` are internal. Scripts can see them, so they show up in autocompletion and in the editor help. The same goes for `X.runtime`, and for any member of the classes above that this page does not list. Do not rely on them in a game.

If you are curious about what they do, see [How It Works](../guide/how-it-works.md).

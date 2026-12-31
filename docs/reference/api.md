# API Reference

`X` is the whole public API of xeno: a class of static functions that create states, derived values, effects, and scopes. This page lists every function, in the order of `x.gd`, followed by the members of the objects that they return. If you want to learn the concepts first, start with the [Introduction](../guide/introduction.md).

A shorter version is available in the editor: press F1 and search for `X`.

## Values

### state()

Takes an initial value and returns a state: an object with a [`value`](#state-value) that you can read and write, and that effects can follow.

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
  var is_dead := X.derived(
  	func(): return health.value <= 0
  )
  ```

- **See also**
  - [Guide: Derived Values](../guide/derived.md)

### from()

Takes a value from another node, which may come and go, and returns it as a derived value. While there is no node, its [`value`](#derived-value) is the fallback.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func from(who: Variant, read: Callable, fallback: Variant) -> ReactiveDerived
  ```

- **Details**

  - `who`: the name of a group, or a node. With a node, the variable has to be `@onready` if the node is exported or a child. For `null`, `from()` pushes an error, and the value is always the fallback.
  - `read`: receives the node and returns the value to take from it. It is not called while there is no node.
  - `fallback`: the value while there is no node.

  The value follows what `read` reads, and whether the node is there. A node is there from the moment it enters the tree, before its `_ready()`, until it leaves the tree.

  If a group has several nodes, it takes the one that joined first, and moves on to the next when that one leaves the tree. Nodes that wait for `queue_free()` are passed over. A name that no node uses is not an error.

- **Example**

  Taking the health of the player, wherever it is:

  ```gdscript
  var player_health := X.from("player", func(p): return p.health.value, 100)
  ```

  Taking the health of one specific node:

  <!-- given: class Monster extends Node: var health := X.state(100) -->
  ```gdscript
  extends ProgressBar

  @export var monster: Monster
  @onready var health := X.from(monster, func(m): return m.health.value, 0)
  ```

- **See also**
  - [Guide: Values from Other Nodes](../guide/from.md)

### mark_changed()

Announces a change that was made inside a value, such as appending to an array held by a state.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func mark_changed(source: Variant) -> void
  ```

- **Details**

  Without this call, such a change goes unnoticed, because the state still holds the same array.

  - `source`: the changed `ReactiveState`, or a `Callable` that reads every changed state. With a `Callable`, an effect that depends on several of the states runs once.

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

## Effects

### effect()

Runs a function immediately, and again whenever a value that it read changes. Use it to keep a node matching the state.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func effect(fn: Callable, owner: Node = null) -> ReactiveEffect
  ```

- **Details**

  - `fn`: called without arguments. If it returns a `Callable`, that is the cleanup: it runs before the next run and when the effect stops.
  - `owner`: the node that stops the effect when it is freed.

  Without `owner`, the effect belongs to the scope or derived value that is running when it is created, or else to the node that `fn` belongs to. If `fn` belongs to no node, or to the same node as an effect that is running, it belongs to that effect. If none of these exists, `effect()` pushes an error. The effect still runs, but nothing stops it automatically.

  You don't need to keep the returned [`ReactiveEffect`](#reactiveeffect) unless you want to stop the effect yourself.

- **Example**

  <!-- given: class Player extends Node: var health := X.state(100) -->
  ```gdscript
  # health_bar.gd
  extends ProgressBar

  @export var player: Player

  func _ready():
  	X.effect(
  		func(): value = player.health.value
  	)
  ```

- **See also**
  - [Guide: Effects](../guide/effect.md)
  - [Guide: Values and Events](../guide/events.md)
  - [Guide: Lifetime and Owners](../guide/lifetime.md)

### each()

Keeps one node in a parent for each item of a list, in the order of the list. It adds the node of a new item, and frees the node of an item that has left the list.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func each(list: Variant, parent: Node, make: Callable) -> ReactiveScope
  ```

- **Details**

  - `list`: a `ReactiveState` or `ReactiveDerived` that holds an array, or a `Callable` that returns one. A plain array is an error. `null` counts as an empty list.
  - `parent`: the node to put the new nodes in. It should hold nothing else, and it shows one list at a time: a second one is an error.
  - `make`: receives an item and returns a new node for it, which is not in the tree yet. It runs once for each item, also if it reads a state that changes later. Effects that it creates stop when the item leaves the list.

  Items are matched with `is_same()`. An item that stays in the list keeps its node, also when it moves.

  The list lives as long as `parent`, whatever is running when you call `each()`. To stop it earlier and free its nodes, call [`stop()`](#scope-stop) on the returned [`ReactiveScope`](#reactivescope).

  In a debug build, xeno warns when the array was changed in place, for example with `append()`. It also looks at the arrays in states that a sorted or filtered list comes from.

- **Example**

  Showing a row for each tower, highest level first:

  <!-- given: var towers := X.state([]) -->
  <!-- given: var row_scene: PackedScene -->
  ```gdscript
  func _ready():
  	X.each(by_level, $Rows, make_row)

  func by_level():
  	var sorted: Array = towers.value.duplicate()
  	sorted.sort_custom(func(a, b): return a.level.value > b.level.value)
  	return sorted

  func make_row(tower):
  	var row := row_scene.instantiate()
  	row.tower = tower
  	return row
  ```

- **See also**
  - [Guide: Lists](../guide/lists.md)

### scope()

Creates a scope: an object that owns the effects created inside it, and stops them together.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func scope(fn: Callable = Callable(), owner: Node = null) -> ReactiveScope
  ```

- **Details**

  An effect belongs to the scope if it is created while `fn`, or a later [`run()`](#scope-run), is running.

  - `fn`: called once, right away. Its return value is discarded. Leave it out to create an empty scope.
  - `owner`: as in [`effect()`](#effect).

  Unlike an effect, a scope may go without an owner. It then lives until you call [`stop()`](#scope-stop).

- **Example**

  <!-- given: var health := X.state(100) -->
  ```gdscript
  var scope := X.scope()
  scope.run(func():
  	X.effect(
  		func(): print(health.value)
  	)
  )
  scope.stop()
  ```

- **See also**
  - [Guide: Scopes](../guide/scopes.md)

## Control

### batch()

Calls a function, holding back effects until it is done, and returns its result.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func batch(fn: Callable) -> Variant
  ```

- **Details**

  Only effects wait. States and derived values that are read inside the batch already give their new values.

  In nested batches, effects wait for the outermost one.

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

  Effects created inside do not belong to the running effect either, so they need an `owner`, a callback that belongs to a node, or a scope.

- **Example**

  Running again when `score` changes, but not when `player_name` does:

  <!-- given: var score := X.state(0) -->
  <!-- given: var player_name := X.state("Ada") -->
  ```gdscript
  X.effect(func():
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

  If the batch was the outermost one, the waiting effects run before `end_batch()` returns.

  Pair every `start_batch()` with **exactly one** `end_batch()`. Otherwise, writes [no longer run effects](../guide/batching.md#low-level-functions) anywhere in the game.

### get_batch_depth()

Returns how many batches are open, or 0 outside a batch.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func get_batch_depth() -> int
  ```

### get_active_sub()

Returns the effect, scope, or derived value that is currently tracking reads, or `null` if there is none.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func get_active_sub() -> ReactiveNode
  ```

- **Details**

  The result is `null` inside `untracked()` and a cleanup.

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

### is_effect()

Checks whether a value is a `ReactiveEffect`, which is what [`effect()`](#effect) returns.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func is_effect(value: Variant) -> bool
  ```

### is_scope()

Checks whether a value is a `ReactiveScope`.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func is_scope(value: Variant) -> bool
  ```

## Version

### VERSION

The version of xeno in your project, such as `"0.3.0"`.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  const VERSION: String
  ```

- **See also**
  - [Quick Start: Update](../guide/getting-started.md#update)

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

The current value. Reading it tracks the state in the running effect or derived value. Writing a different value updates everything that depends on the state.

- **Type**

  ```gdscript
  var value: Variant
  ```

- **Details**

  Outside a batch, effects run before the write returns.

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

The derived value. Reading it runs the getter if a dependency has changed since the last read, and tracks the derived value in the running effect or derived value.

- **Type**

  ```gdscript
  var value: Variant
  ```

- **Details**

  `value` is read-only. Writing to it pushes the error "A derived value is read-only." and changes nothing.

- **See also**
  - [Guide: Derived Values](../guide/derived.md)

## ReactiveEffect

The object returned by [`X.effect()`](#effect). The effect lives until it is stopped, whether or not you keep this object.

### active {#effect-active}

`true` until the effect is stopped, and `false` from then on.

- **Type**

  ```gdscript
  var active: bool = true
  ```

- **Details**

  You can read `active`, but do not write to it. To stop the effect, use [`stop()`](#effect-stop).

### stop() {#effect-stop}

Stops the effect: unsubscribes it from everything, stops its nested effects, and runs the pending cleanup.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  func stop() -> void
  ```

- **Details**

  Nested effects are stopped first, newest first.

  Stopping is final. You can call `stop()` twice. You can also call it from within the effect's own run, which then continues to its end.

- **See also**
  - [Guide: Effects](../guide/effect.md)

## ReactiveScope

The object returned by [`X.scope()`](#scope) and [`X.each()`](#each).

### active {#scope-active}

`true` until the scope is stopped, and `false` from then on.

- **Type**

  ```gdscript
  var active: bool = true
  ```

- **Details**

  You can read `active`, but do not write to it. To stop the scope, use [`stop()`](#scope-stop).

### run() {#scope-run}

Runs a function so that the effects it creates belong to this scope, and returns its result.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  func run(fn: Callable) -> Variant
  ```

- **Details**

  You can call `run()` any number of times.

  An effect that is given an `owner` belongs to that node instead of the scope.

  On a stopped scope, `run()` pushes a warning and returns `null` without calling `fn`.

### stop() {#scope-stop}

Stops every effect in this scope, newest first.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  func stop() -> void
  ```

- **Details**

  On the scope of an [`each()`](#each), it also frees the nodes.

  Stopping is final, and you can call `stop()` twice.

- **See also**
  - [Guide: Scopes](../guide/scopes.md)

## Internal Classes

`ReactiveNode`, `ReactiveDerivedNode`, `ReactiveCore`, `ReactiveSystem`, `ReactiveRuntime`, and `ReactiveEach` are internal. Scripts can see them, so they show up in autocompletion and in the editor help. The same goes for `X.runtime`, and for any member of the classes above that this page does not list. Do not rely on them in a game.

If you are curious about what they do, see [How It Works](../guide/how-it-works.md).

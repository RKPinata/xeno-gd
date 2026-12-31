# API Reference

`X` is the whole public API of xeno. It is a class of static functions that create states, derived values, effects, and scopes. To learn how to use them, start with the [Introduction](../guide/introduction.md).

For a shorter version in the editor, press F1 and search for `X`.

## Values

### state()

Takes the first value and returns a state: an object with a [`value`](#state-value) that you can read and write, and that effects can depend on.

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

  With the class written down, so the editor can check the type of the value:

  ```gdscript
  var health: ReactiveInt = X.state(100)
  ```

- **See also**
  - [Guide: State](../guide/state.md)

### derived()

Takes a getter and returns a derived value. Its [`value`](#derived-value) is the cached result of the getter.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func derived(getter: Callable) -> ReactiveDerived
  ```

- **Details**

  The getter runs the first time you read `value`. After that, it only runs again if something it read has changed.

  A getter with a parameter, even an optional one, gets its previous result. The first time, it gets `null`, not the parameter's default value.

  A derived value doesn't need an owner.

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

Gets a value from another node that may not be there, and returns it as a derived value. While there is no node, its [`value`](#derived-value) is the fallback.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func from(who: Variant, read: Callable, fallback: Variant) -> ReactiveDerived
  ```

- **Details**

  - `who`: the name of a group, or a node. If it is an exported node or a child, the variable that holds the result has to be `@onready`. With `null`, `from()` pushes an error, and the value is always the fallback.
  - `read`: gets the node and returns the value to take from it. It isn't called while there is no node.
  - `fallback`: the value while there is no node.

  The value depends on what `read` reads, and on whether the node is there. A node is there from the moment it enters the tree, before its `_ready()`, until it leaves the tree.

  If a group has several nodes, `from()` uses the one that joined first. When that one leaves the tree, it picks the next. It never picks a node that is waiting for `queue_free()`. A name that no node uses is not an error.

- **Example**

  The health of the player, wherever it is:

  ```gdscript
  var player_health := X.from("player", func(p): return p.health.value, 100)
  ```

  The health of one specific node:

  <!-- given: class Monster extends Node: var health := X.state(100) -->
  ```gdscript
  extends ProgressBar

  @export var monster: Monster
  @onready var health := X.from(monster, func(m): return m.health.value, 0)
  ```

- **See also**
  - [Guide: Values from Other Nodes](../guide/from.md)

### mark_changed()

Tells xeno about a change inside a value, such as a new item in an array.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func mark_changed(source: Variant) -> void
  ```

- **Details**

  Without this call, xeno doesn't see the change, because the state still holds the same array.

  - `source`: the changed `ReactiveState`, or a `Callable` that reads every changed state. With a `Callable`, an effect that depends on several of the states runs once.

  Pass the state that changed, **not** a derived value. If you pass a derived value, everything that depends on it runs, but its getter doesn't.

  If a derived value returns the changed array itself, its result is still the same array, so nothing that depends on that derived value runs.

- **Example**

  A change in one state:

  <!-- given: var items := X.state([]) -->
  ```gdscript
  items.value.append("sword")
  X.mark_changed(items)
  ```

  Changes in several states:

  <!-- given: var items := X.state([]) -->
  <!-- given: var equipped := X.state({}) -->
  ```gdscript
  items.value.erase("sword")
  equipped.value["hand"] = "sword"
  X.mark_changed(func(): return [items.value, equipped.value])
  ```

- **See also**
  - [Guide: State, Change Arrays and Dictionaries](../guide/state.md#change-arrays-and-dictionaries)
  - [Guide: Batching and Tracking, Mark Several Changes at Once](../guide/batching.md#mark-several-changes-at-once)

## Effects

### effect()

Creates an effect: a function that runs right away, and again when a value it read changes. Use it to update nodes.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func effect(fn: Callable, owner: Node = null) -> ReactiveEffect
  ```

- **Details**

  - `fn`: called without arguments. If it returns a `Callable`, that is the cleanup: it runs before the next run and when the effect stops.
  - `owner`: the node that stops the effect when it is freed.

  The effect belongs to the first of these that exists:

  1. `owner`
  2. The scope or derived value that is running when you create the effect
  3. The node that `fn` belongs to, unless another effect of that same node is running
  4. The effect that is running

  If there is none, `effect()` pushes an error. The effect still runs, but nothing stops it automatically.

  You only need to keep the returned [`ReactiveEffect`](#reactiveeffect) if you want to stop the effect yourself.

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

Keeps one node in a parent for each item of a list, in the order of the list. It adds a node for each new item, and frees the node when its item leaves the list.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func each(list: Variant, parent: Node, make: Callable) -> ReactiveScope
  ```

- **Details**

  - `list`: a `ReactiveState` or `ReactiveDerived` that holds an array, or a `Callable` that returns one. A plain array is an error. `null` counts as an empty list.
  - `parent`: the node to put the new nodes in. It should have no other children. It can only show one list at a time: a second one is an error.
  - `make`: gets an item and returns a new node for it. xeno adds the node to the tree after that. `make` runs once for each item, even if it reads a state that changes later. Effects that it creates stop when the item leaves the list.

  Items are compared with `is_same()`. An item that stays in the list keeps its node, even when it moves.

  The list always belongs to `parent`, and stops when `parent` is freed. To stop it earlier and free its nodes, call [`stop()`](#scope-stop) on the returned [`ReactiveScope`](#reactivescope).

  In a debug build, xeno warns if you change something inside the array, for example with `append()`, and don't call [`mark_changed()`](#mark-changed). It also checks the arrays in states that a sorted or filtered list is made from.

- **Example**

  A row for each tower, highest level first:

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

  An effect belongs to the scope if you create it while `fn`, or a later [`run()`](#scope-run), is running.

  - `fn`: called once, right away. What it returns is ignored. Leave it out to create an empty scope.
  - `owner`: works as in [`effect()`](#effect).

  Unlike an effect, a scope can have no owner. It then lives until you call [`stop()`](#scope-stop).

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

Calls a function and returns its result. Effects wait until the function is done.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func batch(fn: Callable) -> Variant
  ```

- **Details**

  Only effects wait. Inside the batch, states and derived values already have their new values.

  In nested batches, effects wait until the outermost one ends.

  If `fn` stops with a script error, the batch still ends.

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

  Effects that you create inside it don't belong to the running effect. They need an `owner`, a callback that belongs to a node, or a scope.

- **Example**

  This runs again when `score` changes, but not when `player_name` does:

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

  Prefer [`batch()`](#batch), which always ends the batch.

### end_batch()

Ends a batch that was started with [`start_batch()`](#start-batch).

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func end_batch() -> void
  ```

- **Details**

  If it was the outermost batch, the waiting effects run before `end_batch()` returns.

  Every `start_batch()` needs **exactly one** `end_batch()`. Otherwise, writes [no longer run effects](../guide/batching.md#low-level-functions) anywhere in the game.

### get_batch_depth()

Returns how many batches are open, or 0 outside a batch.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func get_batch_depth() -> int
  ```

### get_active_sub()

Returns the effect, scope, or derived value that is tracking reads right now, or `null` if there is none.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func get_active_sub() -> ReactiveNode
  ```

- **Details**

  The result is `null` inside `untracked()` and inside a cleanup.

  Inside the getter of a derived value, the result is an internal node, not the `ReactiveDerived` that `X.derived()` returned. So `X.is_derived(X.get_active_sub())` is `false`.

### set_active_sub()

Sets what tracks reads, and returns what was set before.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func set_active_sub(sub: ReactiveNode = null) -> ReactiveNode
  ```

- **Details**

  Pass `null` to turn tracking off, then pass the returned value to turn it back on. Prefer [`untracked()`](#untracked), which does both.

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

These functions take any value, including `null`.

### is_state()

Checks if a value is a `ReactiveState`. This includes a state of [your own class](../guide/state.md#a-type-of-your-own), but not a derived value.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func is_state(value: Variant) -> bool
  ```

### is_derived()

Checks if a value is a `ReactiveDerived`.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func is_derived(value: Variant) -> bool
  ```

### is_effect()

Checks if a value is a `ReactiveEffect`, which is what [`effect()`](#effect) returns.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  static func is_effect(value: Variant) -> bool
  ```

### is_scope()

Checks if a value is a `ReactiveScope`.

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

The current value. An effect or derived value that reads it depends on the state. Writing a different value updates everything that depends on the state.

- **Type**

  ```gdscript
  var value: Variant
  ```

- **Details**

  Outside a batch, effects run before the next line of your code.

  Values are compared with `is_same()`. Writing the same value does nothing. Arrays, dictionaries, and objects only count as changed when you replace them.

  If the editor doesn't know the class of the state, `value` is a `Variant`. Write the type when you read it into a variable.

  Printing a state without `.value` shows `<ReactiveState: 100>`, and doesn't count as reading it.

- **Example**

  <!-- given: var health := X.state(100) -->
  ```gdscript
  var hp: int = health.value
  ```

- **See also**
  - [Guide: State](../guide/state.md)

### read() and write() {#state-read}

Read and write the value, in the same way as [`value`](#state-value).

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  func read() -> Variant
  func write(value: Variant) -> void
  ```

- **Details**

  Use these in the getter and setter of `value` in [a class of your own](../guide/state.md#a-type-of-your-own). Elsewhere, use `value`.

## ReactiveDerived

The object returned by [`X.derived()`](#derived) and [`X.from()`](#from).

### value {#derived-value}

The result of the getter. When you read it, the getter runs if something it read has changed since the last time. An effect or derived value that reads `value` depends on this derived value.

- **Type**

  ```gdscript
  var value: Variant
  ```

- **Details**

  `value` is read-only. Writing to it pushes the error "A derived value is read-only." and changes nothing.

- **See also**
  - [Guide: Derived Values](../guide/derived.md)

## ReactiveEffect

The object returned by [`X.effect()`](#effect). The effect lives until it is stopped, even if you don't keep this object.

### active {#effect-active}

`true` until the effect is stopped, then `false`.

- **Type**

  ```gdscript
  var active: bool = true
  ```

- **Details**

  You can read `active`, but don't write to it. To stop the effect, use [`stop()`](#effect-stop).

### stop() {#effect-stop}

Stops the effect and the effects that belong to it, and runs its cleanup.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  func stop() -> void
  ```

- **Details**

  The effects that belong to it stop first, newest first.

  Stopping is final. Calling `stop()` twice is safe. You can also call it inside the effect's own function, which then still runs to its end.

- **See also**
  - [Guide: Effects](../guide/effect.md)

## ReactiveScope

The object returned by [`X.scope()`](#scope) and [`X.each()`](#each).

### active {#scope-active}

`true` until the scope is stopped, then `false`.

- **Type**

  ```gdscript
  var active: bool = true
  ```

- **Details**

  You can read `active`, but don't write to it. To stop the scope, use [`stop()`](#scope-stop).

### run() {#scope-run}

Runs a function and returns its result. Effects that the function creates belong to this scope.

- **Type**

  <!-- no-check: signature -->
  ```gdscript
  func run(fn: Callable) -> Variant
  ```

- **Details**

  You can call `run()` as often as you like.

  If you give an effect an `owner`, it belongs to that node instead of the scope.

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

  Stopping is final. Calling `stop()` twice is safe.

- **See also**
  - [Guide: Scopes](../guide/scopes.md)

## Internal Classes

`ReactiveNode`, `ReactiveDerivedNode`, `ReactiveCore`, `ReactiveSystem`, `ReactiveRuntime`, and `ReactiveEach` are internal. They show up in autocompletion and in the editor help, but don't use them in your game. This is also true for `X.runtime`, and for any member of the classes above that isn't listed here.

[How It Works](../guide/how-it-works.md) explains what they do.

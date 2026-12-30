# API reference

`X` is the whole public API: a class of static functions that create refs, computeds, effects and scopes. This page lists every function, in the order of `x.gd`, followed by the members of the objects they return.

A shorter version is available in the editor: press F1 and search for `X`.

## Values

### ref

<!-- no-check: signature -->
```gdscript
static func ref(initial_value: Variant = null) -> ReactiveRef
```

Creates a reactive value. Read and write it through [`.value`](#ref-value).

```gdscript
var health := X.ref(100)

func hit(damage: int):
	health.value -= damage
```

A ref can hold any type, and later values may have a different type than the first. Without an argument it holds `null`.

Guide: [Refs](../guide/refs.md)

### computed

<!-- no-check: signature -->
```gdscript
static func computed(getter: Callable) -> ReactiveComputed
```

Creates a value derived by `getter`. The getter runs on the first read of [`.value`](#computed-value), and after that only when something it read has changed.

```gdscript
var health := X.ref(100)
var is_dead := X.computed(func(): return health.value <= 0)
```

A getter with a parameter, even an optional one, receives its previous result. The first time it receives `null`, not the parameter's default value.

A computed needs no owner.

Guide: [Computed values](../guide/computed.md)

### trigger

<!-- no-check: signature -->
```gdscript
static func trigger(source: Variant) -> void
```

Announces a change made inside a value, such as appending to an array held by a ref. Such changes go unnoticed otherwise, because the ref still holds the same array.

- `source`: the changed `ReactiveRef`, or a `Callable` that reads every changed ref.

<!-- given: var items := X.ref([]) -->
```gdscript
items.value.append("sword")
X.trigger(items)
```

With a `Callable`, an effect that depends on several of the refs runs once.

A computed that returns the changed array itself still returns the same array, so what depends on that computed does not run. Passing a computed as `source` runs its dependents but does not recompute it. Pass the ref that changed instead.

Guide: [Refs](../guide/refs.md#change-arrays-and-dictionaries) for one ref, [Batching and tracking](../guide/batching.md#announce-several-in-place-changes) for several

## Effects

### effect

<!-- no-check: signature -->
```gdscript
static func effect(fn: Callable, owner: Node = null) -> ReactiveEffect
```

Runs `fn` now, and again whenever something it read changes.

- `fn`: called without arguments. If it returns a `Callable`, that is the cleanup: it runs before the next run and when the effect stops.
- `owner`: the node that stops the effect when it is freed.

Without `owner`, the effect belongs to the effect, scope or computed that is running when it is created, else to the node `fn` belongs to. If there is none of these, `effect` pushes an error. The effect still runs, but nothing stops it automatically.

You do not need to keep the returned [`ReactiveEffect`](#reactiveeffect) unless you want to stop the effect yourself.

<!-- given: class Player extends Node: var health := X.ref(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.effect(func(): value = player.health.value)
```

Guide: [Effects](../guide/effects.md), [Lifetime and owners](../guide/lifetime.md)

### watch

<!-- no-check: signature -->
```gdscript
static func watch(
	source: Variant, callback: Callable, immediate: bool = false, owner: Node = null
) -> ReactiveEffect
```

Calls `callback` with the new and the old value when `source` changes. What the callback itself reads is not tracked.

- `source`: a `ReactiveRef`, a `ReactiveComputed`, or a getter `Callable`. With a getter, the callback is called only when the getter's result changes.
- `callback`: takes the new value and the old value, or only the new value, or nothing. If it returns a `Callable`, that is a cleanup, as in [`effect`](#effect).
- `immediate`: also call the callback right away, with `null` as the old value.
- `owner`: as in [`effect`](#effect). Without it, and with nothing running, the watcher belongs to the node of `callback`. The node of a getter passed as `source` does not count.

```gdscript
var health := X.ref(100)

func _ready():
	X.watch(health, func(now, before): $Hurt.visible = now < before)
```

Special cases:

- With `immediate`, do not give the old value's parameter a type such as `int`. It cannot hold `null`, so the first call fails.
- Vararg callables such as `some_signal.emit` get no arguments. Wrap them in a lambda.
- After [`trigger`](#trigger) on a watched ref, the new and the old value are the same, for example the same array.
- A batch that puts a ref back to its earlier value does not call the callback, unless the ref was [read in between](../guide/batching.md#group-writes).

Guide: [Watchers](../guide/watchers.md)

### effect_scope

<!-- no-check: signature -->
```gdscript
static func effect_scope(fn: Callable = Callable(), owner: Node = null) -> ReactiveEffectScope
```

Creates a scope: an object that owns the effects created while `fn`, or a later [`run`](#scope-run), is running, and stops them together.

- `fn`: called once, right away. Its return value is discarded. Leave it out to create an empty scope.
- `owner`: as in [`effect`](#effect).

A scope may go without an owner. It then lives until you call [`stop`](#scope-stop).

<!-- given: var health := X.ref(100) -->
```gdscript
var scope := X.effect_scope()
scope.run(func(): X.effect(func(): print(health.value)))
scope.stop()
```

Guide: [Effect scopes](../guide/scopes.md)

## Control

### batch

<!-- no-check: signature -->
```gdscript
static func batch(fn: Callable) -> Variant
```

Calls `fn`, holding back effects until it is done, and returns its result. In nested batches, effects wait for the outermost one.

<!-- given: var health := X.ref(100) -->
<!-- given: var shield := X.ref(50) -->
```gdscript
X.batch(func():
	health.value = 100
	shield.value = 50)
```

Refs and computeds read inside the batch already give their new values. A script error in `fn` does not leave the batch open.

Guide: [Batching and tracking](../guide/batching.md)

### untracked

<!-- no-check: signature -->
```gdscript
static func untracked(fn: Callable) -> Variant
```

Calls `fn` without tracking what it reads, and returns its result.

Effects created inside do not belong to the running effect either. They need an `owner`, a callback that belongs to a node, or a scope.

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

Ends a batch started with [`start_batch`](#start-batch). If it was the outermost one, the waiting effects run before `end_batch` returns.

::: warning
Pair every `start_batch` with exactly one `end_batch`. Otherwise writes [no longer run effects](../guide/batching.md#low-level-functions) anywhere in the game.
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

Returns the effect, scope or computed that is currently tracking reads, or `null` if there is none. It is `null` inside `untracked`, a `watch` callback and a cleanup.

Inside a computed's getter this is an internal node, not the `ReactiveComputed` that `X.computed` returned, so `X.is_computed(X.get_active_sub())` is `false`.

### set_active_sub

<!-- no-check: signature -->
```gdscript
static func set_active_sub(sub: ReactiveNode = null) -> ReactiveNode
```

Changes what tracks reads, and returns what did before. Pass `null` to pause tracking, then pass the returned value to resume it. Prefer [`untracked`](#untracked), which does both.

<!-- given: var health := X.ref(100) -->
```gdscript
var previous := X.set_active_sub(null)
print(health.value)  # Not tracked.
X.set_active_sub(previous)
```

Guide: [Batching and tracking](../guide/batching.md)

## Type checks

Each of these accepts any value, including `null`.

### is_ref

<!-- no-check: signature -->
```gdscript
static func is_ref(value: Variant) -> bool
```

Whether `value` is a `ReactiveRef`. A computed is not a ref, unlike in Vue.

### is_computed

<!-- no-check: signature -->
```gdscript
static func is_computed(value: Variant) -> bool
```

Whether `value` is a `ReactiveComputed`.

### is_effect

<!-- no-check: signature -->
```gdscript
static func is_effect(value: Variant) -> bool
```

Whether `value` is a `ReactiveEffect`. This includes what [`watch`](#watch) returns.

### is_effect_scope

<!-- no-check: signature -->
```gdscript
static func is_effect_scope(value: Variant) -> bool
```

Whether `value` is a `ReactiveEffectScope`.

## ReactiveRef

Returned by [`X.ref`](#ref).

### value {#ref-value}

```gdscript
var value: Variant
```

The current value. Reading it tracks the ref in the running effect or computed. Writing a different value updates everything that depends on it. Outside a batch, effects run before the write returns.

Values are compared with `is_same()`. Writing the same value does nothing, and arrays, dictionaries and objects count as changed only when replaced.

`value` is a `Variant`, so give a variable you read it into an explicit type:

<!-- given: var health := X.ref(100) -->
```gdscript
var hp: int = health.value
```

Guide: [Refs](../guide/refs.md)

## ReactiveComputed

Returned by [`X.computed`](#computed).

### value {#computed-value}

```gdscript
var value: Variant
```

The derived value. Reading it runs the getter if a dependency changed since the last read, and tracks the computed in the running effect or computed.

It is read-only. Writing to it pushes the error "A computed value is read-only." and changes nothing.

Guide: [Computed values](../guide/computed.md)

## ReactiveEffect

Returned by [`X.effect`](#effect) and [`X.watch`](#watch). The effect lives until it is stopped, whether or not you keep this object.

### active {#effect-active}

```gdscript
var active: bool = true
```

`false` once the effect has been stopped. Read it, but do not write to it: use [`stop`](#effect-stop).

### stop {#effect-stop}

<!-- no-check: signature -->
```gdscript
func stop() -> void
```

Unsubscribes from everything, stops nested effects and runs the pending cleanup. Nested effects are stopped first, newest first.

Stopping is final. You can call `stop` twice, and from within the effect's own run, which then continues to its end.

Guide: [Effects](../guide/effects.md)

## ReactiveEffectScope

Returned by [`X.effect_scope`](#effect-scope).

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

Runs `fn` so that the effects it creates belong to this scope, and returns its result. An effect that is given an `owner` belongs to that node instead. You can call `run` any number of times.

On a stopped scope, `run` pushes a warning and returns `null` without calling `fn`.

### stop {#scope-stop}

<!-- no-check: signature -->
```gdscript
func stop() -> void
```

Stops every effect in this scope, newest first. Stopping is final, and you can call `stop` twice.

Guide: [Effect scopes](../guide/scopes.md)

## Internal classes

`ReactiveNode`, `ReactiveLink`, `ReactiveSystem` and `ReactiveRuntime` are internal. They have global class names, so they show up in autocompletion and in the editor help. The same goes for `X.runtime` and for any member of the classes above that this page does not list. Do not rely on them in a game.

[How it works](../guide/how-it-works.md) explains what they do.

# Effect scopes

An effect scope owns the effects created inside it and stops them together. Use one when a group of effects should end at a moment you choose, rather than when a node is freed.

```gdscript
var score := X.ref(0)
var scope := X.effect_scope()

func start_round():
	scope.run(func():
		X.effect(func(): $Score.text = str(score.value))
		X.watch(score, func(): $ScoreSound.play()))

func end_round():
	scope.stop()
```

`scope.stop()` stops the effect and the watcher, and runs their cleanups, newest first. Refs and computeds are not affected by a scope.

## Create and fill a scope

`X.effect_scope()` creates an empty scope. Every effect, watcher and scope created while `scope.run(fn)` runs belongs to it. You can call `run` as often as you like, and it returns what `fn` returns:

<!-- given: var score := X.ref(0) -->
<!-- given: var scope := X.effect_scope() -->
```gdscript
var effect: ReactiveEffect = scope.run(func():
	return X.effect(func(): print(score.value)))
```

To create and fill a scope in one step, pass the function to `X.effect_scope`:

<!-- given: var score := X.ref(0) -->
```gdscript
var scope := X.effect_scope(func():
	X.effect(func(): $Score.text = str(score.value)))
```

The function runs once. A scope is not an effect, so reading a ref directly in the function does not make it run again.

## The owner of a scope

A scope gets its owner by the same [three rules](./lifetime.md#the-three-owner-rules) as an effect. The difference is that a scope may have none. It then lives until you call `stop()`, even if you no longer keep a reference to it.

An empty scope has no callback, so rule 3 finds no node. To have a node stop it, pass the node:

```gdscript
var scope: ReactiveEffectScope

func _ready():
	scope = X.effect_scope(Callable(), self)
```

::: warning
`var scope := X.effect_scope()` in a node's script is not stopped when the node is freed. Pass the node as above, or call `scope.stop()` yourself.
:::

## Run effects only while a node is in the tree

A node's effects keep running while it is outside the tree. To avoid that, create a scope each time the node enters and stop it when the node leaves:

```gdscript
var ammo := X.ref(30)
var _scope: ReactiveEffectScope

func _enter_tree():
	_scope = X.effect_scope(func():
		X.effect(func(): $Ammo.text = str(ammo.value)), self)

func _exit_tree():
	_scope.stop()
```

The effect runs when it is created, so the label is up to date as soon as the node is back.

## Stopping is final

A stopped scope cannot be used again. `run` then does not call the function, returns `null` and prints a warning:

```text
Cannot run in a stopped effect scope.
```

To start over, create a new scope. `scope.active` tells whether a scope has been stopped. Calling `stop()` twice is safe.

## Nested scopes

A scope created while another scope or an effect is running belongs to it, and stops with it:

```gdscript
var match_scope := X.effect_scope()
var round_scope: ReactiveEffectScope

func start_round():
	match_scope.run(func(): round_scope = X.effect_scope())

func end_round():
	round_scope.stop() # The rest of the match goes on.

func end_match():
	match_scope.stop() # Also stops a round in progress.
```

Reads directly in the function of such a nested scope count for the effect around it, if there is one: the effect runs again when they change.

To create a scope that does not belong to what is running, create it inside [`X.untracked`](./batching.md#read-without-tracking).

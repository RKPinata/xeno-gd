# Scopes

A scope owns the listeners created inside it and stops them together. Use one when a group of listeners should end at a moment you choose, rather than when a node is freed.

```gdscript
var score := X.state(0)
var scope := X.scope()

func start_round():
	scope.run(func():
		X.sync(func(): $Score.text = str(score.value))
		X.on_change(score, func(): $ScoreSound.play()))

func end_round():
	scope.stop()
```

`scope.stop()` stops both listeners and runs their cleanups, newest first. State and derived values are not affected by a scope.

## Create and fill a scope

`X.scope()` creates an empty scope. Every listener and scope created while `scope.run(fn)` runs belongs to it. You can call `run` as often as you like, and it returns what `fn` returns:

<!-- given: var score := X.state(0) -->
<!-- given: var scope := X.scope() -->
```gdscript
var listener: ReactiveListener = scope.run(func():
	return X.sync(func(): print(score.value)))
```

To create and fill a scope in one step, pass the function to `X.scope`:

<!-- given: var score := X.state(0) -->
```gdscript
var scope := X.scope(func():
	X.sync(func(): $Score.text = str(score.value)))
```

The function runs once. A scope is not a listener, so reading a state directly in the function does not make it run again.

## The owner of a scope

A scope gets its owner by the same [three rules](./lifetime.md#the-three-owner-rules) as a listener. The difference is that a scope may have none. As long as something is in it, it then lives until you call `stop()`, even if you no longer keep a reference to it.

An empty scope has no callback, so rule 3 finds no node. To have a node stop it, pass the node:

```gdscript
var scope: ReactiveScope

func _ready():
	scope = X.scope(Callable(), self)
```

::: warning
`var scope := X.scope()` in a node's script is not stopped when the node is freed. Pass the node as above, or call `scope.stop()` yourself.
:::

## Run listeners only while a node is in the tree

A node's listeners keep running while it is outside the tree. To avoid that, create a scope each time the node enters and stop it when the node leaves:

```gdscript
var ammo := X.state(30)
var _scope: ReactiveScope

func _enter_tree():
	_scope = X.scope(func():
		X.sync(func(): $Ammo.text = str(ammo.value)), self)

func _exit_tree():
	_scope.stop()
```

The listener runs when it is created, so the label is up to date as soon as the node is back.

## Stopping is final

A stopped scope cannot be used again. `run` then does not call the function, returns `null` and prints a warning:

```text
Cannot run in a stopped scope.
```

To start over, create a new scope. `scope.active` tells whether a scope has been stopped. Calling `stop()` twice is safe.

## Nested scopes

A scope created while another scope or a listener is running belongs to it, and stops with it:

```gdscript
var match_scope := X.scope()
var round_scope: ReactiveScope

func start_round():
	match_scope.run(func(): round_scope = X.scope())

func end_round():
	round_scope.stop() # The rest of the match goes on.

func end_match():
	match_scope.stop() # Also stops a round in progress.
```

Reads directly in the function of such a nested scope count for the listener around it, if there is one: the listener runs again when they change.

To create a scope that does not belong to what is running, create it inside [`X.untracked`](./batching.md#read-without-tracking).

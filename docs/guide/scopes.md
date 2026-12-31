# Scopes

## Basic Example

Effects normally stop when a node is freed, as described in [Lifetime and Owners](./lifetime.md). Sometimes you want to stop a group of them earlier. Say a HUD stays on the screen between rounds, but should only update the score during a round.

You could keep each effect in a variable, and stop them one by one in `end_round()`. But if you forget one, it keeps running after the round, and you get no error.

A **scope** owns the effects that you create inside it, and stops them together:

```gdscript
var score := X.state(0)
var scope: ReactiveScope

func start_round():
	scope = X.scope(func():
		X.effect(
			func(): $Score.text = str(score.value)
		)
		X.effect(
			func(): $Goal.visible = score.value >= 100
		)
	)

func end_round():
	scope.stop()
```

`X.scope` runs the function once. Both effects are created while it runs, so they belong to the scope. `scope.stop()` stops them and runs their cleanups, newest first. States and derived values keep working.

A scope is not an effect. If you read a state directly in its function, the function doesn't run again when the state changes.

## Create and Fill a Scope

You don't have to create all the effects at once. `X.scope()` without a function creates an empty scope, and you can fill it later with `scope.run(fn)`. Every effect or scope that you create while `fn` runs belongs to this scope, unless you pass an owner. You can call `run()` as often as you like. It returns what `fn` returns:

<!-- given: var score := X.state(0) -->
```gdscript
var scope := X.scope()
var effect: ReactiveEffect = scope.run(func():
	return X.effect(
		func(): print(score.value)
	)
)
```

## The Owner of a Scope

A scope gets its owner by the same [rules](./lifetime.md#the-four-owner-rules) as an effect. In the first example, the function uses `score` and `$Score`, so by rule 3 the scope also stops when the node is freed.

A scope without an owner isn't an error. As long as something is in it, it lives until you call `stop()`, even if you don't keep it in a variable.

An empty scope has no function, so rule 3 finds no node. If you write `var scope := X.scope()` in a node's script, the scope does **not** stop when the node is freed. Call `scope.stop()` yourself, or pass the node as the owner:

```gdscript
var scope: ReactiveScope

func _ready():
	scope = X.scope(Callable(), self) # An empty Callable: nothing to run yet.
```

## Run Effects Only While a Node Is in the Tree

A node's effects [keep running while it is outside the tree](./lifetime.md#when-the-owner-goes-away). To avoid that, create a scope each time the node enters the tree, and stop it when the node leaves:

```gdscript
var ammo := X.state(30)
var _scope: ReactiveScope

func _enter_tree():
	_scope = X.scope(func():
		X.effect(
			func(): $Ammo.text = str(ammo.value)
		), self)

func _exit_tree():
	_scope.stop()
```

The effect runs when it is created, so the label is correct as soon as the node is back.

Pass `self`, because another scope may be running when Godot calls `_enter_tree()`, such as one that adds this node to the tree. By [rule 2](./lifetime.md#_2-the-scope-that-is-running), the new scope would then belong to that one.

## Stopping Is Final

You can't use a scope again after you stop it. That is why the first example creates a new scope for each round. This code only creates one:

<!-- given: var score := X.state(0) -->
```gdscript
# Wrong: this works for one round only.
var scope := X.scope()

func start_round():
	scope.run(func():
		X.effect(
			func(): $Score.text = str(score.value)
		)
	)

func end_round():
	scope.stop()
```

In the second round, `run()` doesn't call the function. It returns `null` and prints a warning:

```text
Cannot run in a stopped scope.
```

To start over, create a new scope.

`scope.active` is `true` until the scope is stopped. Calling `stop()` twice is safe.

## Nested Scopes

Say a round is part of a match. If the match ends early, the round has to end too. A scope that you create while another scope is running belongs to it, and stops with it:

```gdscript
var match_scope: ReactiveScope
var round_scope: ReactiveScope

func start_match():
	match_scope = X.scope(Callable(), self)

func start_round():
	match_scope.run(func(): round_scope = X.scope())

func end_round():
	round_scope.stop() # The rest of the match goes on.

func end_match():
	match_scope.stop() # Also stops a round in progress.
```

A scope can belong to an effect in the same way. If you read a state directly in the function of that scope, the effect depends on the state, and runs again when it changes.

To create a scope that doesn't belong to what is running, create it inside [`X.untracked`](./batching.md#read-without-tracking).

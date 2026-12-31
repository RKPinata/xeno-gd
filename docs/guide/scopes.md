# Scopes

## Basic Example

Effects normally stop when a node is freed, as described in [Lifetime and Owners](./lifetime.md). However, sometimes a group of them should end at a moment that you choose. A HUD may stay on screen between the rounds of a game, but follow the score only during a round.

We could keep each effect in a variable, and stop them one by one in `end_round()`. But if we then add an effect and forget to stop it, there is no error: it keeps running after the round.

A **scope** solves this. It owns the effects created inside it, and stops them together:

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

`X.scope` runs the function once. Both effects are created while it runs, so they belong to the scope. `scope.stop()` stops them and runs their cleanups, newest first. State and derived values are not affected by a scope.

A scope is not an effect, so reading a state directly in the function does not make it run again.

## Create and Fill a Scope

You don't have to create all the effects at once. Without a function, `X.scope()` creates an empty scope, which you can fill later. Every effect and scope created while `scope.run(fn)` runs belongs to it. You can call `run()` as often as you like, and it returns what `fn` returns:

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

A scope gets its owner by the same [rules](./lifetime.md#the-four-owner-rules) as an effect. The scope in our first example has a function that uses `score` and `$Score`, so by rule 3 it also stops when the node is freed.

The difference is that a scope may have no owner, which is not an error. As long as something is in it, it then lives until you call `stop()`, even if you no longer keep a reference to it.

This is what happens to an empty scope. It has no callback, so rule 3 finds no node, and `var scope := X.scope()` in a node's script is **not** stopped when the node is freed. Either call `scope.stop()` yourself, or pass the node as the owner:

```gdscript
var scope: ReactiveScope

func _ready():
	scope = X.scope(Callable(), self) # An empty Callable: nothing to run yet.
```

## Run Effects Only While a Node Is in the Tree

A node's effects [keep running while it is outside the tree](./lifetime.md#when-the-owner-goes-away). To avoid that, create a scope each time the node enters, and stop it when the node leaves:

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

The effect runs when it is created, so the label is up to date as soon as the node is back. We pass `self` because `_enter_tree()` may be called while another scope is running, for example one that adds this node to the tree. By [rule 2](./lifetime.md#_2-the-scope-that-is-running), our scope would then belong to that one.

## Stopping Is Final

Our first example creates a new scope for each round. What if we create one scope and fill it again instead?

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

A stopped scope cannot be used again. In the second round, `run()` does not call the function, returns `null`, and prints a warning:

```text
Cannot run in a stopped scope.
```

To start over, create a new scope.

`scope.active` tells whether a scope has been stopped. Calling `stop()` twice is safe.

## Nested Scopes

A round can be part of something longer, such as a match. If the match ends early, the round has to end too. Nested scopes do this for you. A scope created while another scope or an effect is running belongs to it, and stops with it:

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

Reads directly in the function of such a nested scope count for the effect around it, if there is one: the effect runs again when they change.

To create a scope that does not belong to what is running, create it inside [`X.untracked`](./batching.md#read-without-tracking).

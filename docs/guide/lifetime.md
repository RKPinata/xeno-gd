# Lifetime and Owners

When a health bar is freed, its effect has to stop too. That is what the **owner** of an effect is for: when the owner is freed or stopped, the effect stops and its cleanup runs.

The owner is usually the node whose script creates the effect, and you don't have to do anything:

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

The lambda uses `value` and `player`, which are members of the bar, so xeno knows that the effect belongs to the bar. When the bar is freed, the effect stops. Nothing happens to the player and its `health`.

If your effects look like this one, you can skip the rest of this page. Come back when:

- xeno reports that [an effect has no owner](#this-effect-has-no-owner).
- An effect uses a node that may be freed [before the node whose script creates the effect](#_3-the-node-of-the-callback).
- An effect [runs more times than it should](#effects-that-pile-up).
- You create effects in a class that [isn't a node](#objects-that-are-not-nodes).

States and derived values don't need an owner. [Derived Values](./derived.md#how-long-a-derived-value-lives) explains when a derived value is freed.

## The Four Owner Rules

A function that you give to xeno, such as the one for `X.effect`, is a **callback**. To find the owner of an effect, xeno takes the first of these that exists:

1. The `owner` node that you pass as the last argument
2. The scope or derived value that is running when you create the effect
3. The node that the callback belongs to, unless another effect of that same node is running
4. The effect that is running

A [scope](./scopes.md) is an object that owns several effects, so you can stop them together. You don't need one yet.

The owner is set once, when you create the effect. It never changes.

The health bar got its owner from rule 3, because you didn't pass a node, and nothing else was running when Godot called its `_ready()`.

### 1. The Node You Pass

Pass a node when the effect should live as long as that node. This is useful in a helper function that you can call from anywhere. This effect stops when the label is freed, because the last argument is `label`:

```gdscript
func bind_text(label: Label, source: ReactiveState):
	X.effect(
		func(): label.text = str(source.value),
		label
	)
```

`X.scope(fn, owner)` takes the owner last too.

### 2. The Scope That Is Running

An effect that you create in the function of `X.scope` or [`scope.run()`](./scopes.md) belongs to the scope, unless you pass a node to `X.effect`. It doesn't matter which node the callback belongs to.

The getter of a derived value works the same way, but you will rarely create an effect there.

### 3. The Node of the Callback

Most effects get their owner from the callback:

| Callback | Belongs to |
| --- | --- |
| `update_bar`, a method of a node | that node |
| `func(): $Bar.value = 1` | the node whose script contains the lambda |
| `func(): print(health.value)`, where `health` is a member | the node whose script contains the lambda |
| `func(): print(hp.value)`, where `hp` is a local variable | no node |
| a method of a `RefCounted` or `Resource` | no node |

A lambda belongs to a node only if it uses `self`, a member, or `$Node`. For any other lambda, Godot doesn't store where it came from. That is why the two lambdas that print are different.

The node that contains the lambda may not be the node that the lambda changes. Say a hand of cards creates one effect for each card:

<!-- given: var energy := X.state(3) -->
```gdscript
func add_card(card: Control, cost: int):
	add_child(card)
	# Wrong: the effect belongs to the hand, not to the card.
	X.effect(
		func(): card.modulate.a = 1.0 if energy.value >= cost else 0.5
	)
```

`energy` is a member of the hand, so the effects belong to the hand. When a card is freed, its effect keeps running. The next time `energy` changes, the effect uses a card that no longer exists, and Godot [reports an error](./errors-and-limits.md#messages-from-godot). Pass the card as the owner instead:

<!-- given: var energy := X.state(3) -->
```gdscript
func add_card(card: Control, cost: int):
	add_child(card)
	X.effect(
		func(): card.modulate.a = 1.0 if energy.value >= cost else 0.5,
		card
	)
```

### 4. The Effect That Is Running

An effect can create other effects. If both callbacks belong to the same node, the inner effect belongs to the outer one. It stops when the outer one [runs again or stops](./effect.md#create-effects-inside-effects). Without this rule, every run would leave one more effect behind. It works the same way if the inner callback belongs to no node.

If the inner callback belongs to **another** node, that node is the owner, because rule 3 comes first. This is what you want when an effect [adds a node](#nodes-spawned-inside-effects).

Nothing counts as running in these places, so an effect that you create there needs an owner from rule 1 or 3:

- inside `X.untracked`
- inside a cleanup
- in the `_ready()` of a node that [an effect adds to the tree](#nodes-spawned-inside-effects)

### Lists

A list made with [`X.each`](./lists.md) doesn't use these rules. It always belongs to the parent of its rows, and stops when that parent is freed.

An effect or scope that you create in the function that makes a row belongs to that row. It stops when the item leaves the list.

## "This Effect Has No Owner"

If none of the rules finds an owner, xeno reports an error:

```text
This effect has no owner, so nothing stops it automatically. Pass a node as its owner, or create it in a scope.
```

The effect still works, but it stays in memory until you call `stop()` on it or the game quits.

This usually happens because a lambda only uses local variables, such as the parameter `score` in this function:

```gdscript
func show_score(score: ReactiveState):
	X.effect( # Error: no owner.
		func(): print("Score: ", score.value)
	)
```

To find the effect, look at the backtrace below the error. The first line that isn't in `addons/xeno` is where you create it. Then decide how long the effect should live:

- **As long as a node:** pass that node. It is often `self`.
- **Until you stop it yourself:** create it in a [scope](./scopes.md). You can also call `stop()` on the effect, but you still get the error.

In this example, you can pass `self`:

```gdscript
func show_score(score: ReactiveState):
	X.effect(
		func(): print("Score: ", score.value),
		self
	)
```

## Nodes Spawned Inside Effects

Spawning an enemy is usually [an event](./events.md), so it belongs in the function that starts the wave. An effect can add nodes too. This one adds an enemy at the start, and another one each time `wave` changes:

<!-- given: var wave := X.state(1) -->
<!-- given: var enemy_scene: PackedScene -->
```gdscript
func _ready():
	X.effect(func():
		print("Wave ", wave.value)
		add_child(enemy_scene.instantiate()))
```

`add_child()` runs the `_ready()` of the enemy and its children right away, while the outer effect is still running. The outer effect doesn't own or track what happens in `_ready()`:

- What the enemy creates there belongs to the enemy. The enemies of the last wave keep their effects when the next wave starts.
- What the enemy reads there doesn't run the outer effect again. It can store `health.value` as its maximum, and hitting it doesn't spawn another enemy.

This is also true if `_ready()` waits with `await owner.ready`.

What the enemy reads outside `_ready()` does count. If it reads a state in `_init()` or `_enter_tree()`, or in a method that the outer effect calls, such as `setup()`, the outer effect depends on that state too, and adds another enemy when it changes. Move that code to `_ready()`, or put the call that runs it in [`X.untracked`](./batching.md#read-without-tracking).

To add one node for each item of a list, use [`X.each`](./lists.md).

## Effects That Pile Up

Rule 3 can leave old effects running. Here, an effect in `game.gd` calls a method of a panel, and that method creates another effect:

<!-- given: class Unit: var title := ""; var health := X.state(100) -->
<!-- given: class UnitPanel extends Node: func show_unit(_unit: Unit): pass -->
<!-- given: var selected := X.state() -->
<!-- given: var panel: UnitPanel -->
```gdscript
# game.gd
func _ready():
	X.effect(
		func(): if selected.value: panel.show_unit(selected.value)
	)
```

<!-- given: class Unit: var title := ""; var health := X.state(100) -->
```gdscript
# unit_panel.gd
func show_unit(unit: Unit):
	$Title.text = unit.title
	X.effect(  # Wrong: one more for every unit.
		func(): $Health.text = str(unit.health.value)
	)
```

The new effect belongs to the panel, so it doesn't stop when the game's effect runs again. Select the knight and then the mage, and two effects write to the same label. When the knight is hit, the panel shows the mage's name with the knight's health, and you get no error.

To avoid this, **create effects in `_ready()`**, which runs once per node. Keep the unit in a state, so the panel has one effect that always shows the current unit:

<!-- given: class Unit: var title := ""; var health := X.state(100) -->
```gdscript
# unit_panel.gd
var unit := X.state()

func _ready():
	X.effect(func():
		if unit.value:
			$Title.text = unit.value.title
			$Health.text = str(unit.value.health.value))

func show_unit(new_unit: Unit):
	unit.value = new_unit
```

Effects also pile up if you pass an owner to an effect inside another effect, because rule 1 comes first.

## When the Owner Goes Away

The effects of a node stop when it is freed. They don't stop when you take it out of the tree:

| What happens to the node | Its effects |
| --- | --- |
| `free()` | stop right away |
| `queue_free()` | keep running until Godot frees the node at the end of the frame |
| its parent is freed, or the scene is changed | stop when the node is freed |
| `remove_child()` | keep running |
| `reparent()` | keep running |

So a node outside the tree still updates, and it shows the right values when you add it back. Its effects can't use the tree during that time: `get_tree()` reports an error and returns `null`.

`_ready()` runs once per node, but `_enter_tree()` runs every time the node is added to the tree. If you create an effect there, you get one more each time, and the old ones keep running. To run effects only while the node is in the tree, [stop a scope in `_exit_tree()`](./scopes.md#run-effects-only-while-a-node-is-in-the-tree).

To stop an effect before its owner goes away, [call `stop()` on it](./effect.md#stop-an-effect).

## Order of Cleanup

When an owner is freed, its effects stop in reverse order: the newest first, and inner effects before the effect around them. This node creates an effect for its dialogue, and inside that, one for a hint. Then it creates one for its music:

```gdscript
func _ready():
	X.effect(func():
		X.effect(
			func(): return func(): print("hint")
		)
		return func(): print("dialogue"), self)
	X.effect(
		func(): return func(): print("music"),
		self
	)
```

When the node is freed, this prints `music`, `hint`, `dialogue`.

These cleanups run after the node has left the tree. They can still use its members and the child nodes from its scene. They can't use:

- `get_tree()`, or anything else that needs the tree
- children that were added after the node's first effect was created, because Godot may have freed them already

::: details How xeno knows that a node is freed
Godot has no signal for this: it also emits `tree_exiting` when you reparent a node. So xeno adds a hidden internal child to each owner. Godot frees it along with the owner, and it stops the effects when that happens. `get_children()` and `get_child_count()` don't include it, unless you ask for internal children.
:::

## Objects That Are Not Nodes

Rule 3 only finds nodes. A quest that extends `RefCounted` or `Resource` can't own its effects, even if the callback is one of its methods. In a class like that, pass a node as the owner, or keep a scope and stop it when you are done:

```gdscript
class_name Quest
extends RefCounted

var kills := X.state(0)
var _scope := X.scope()

func start():
	_scope.run(func(): X.effect(_show_kills))

func finish():
	_scope.stop()

func _show_kills():
	print(kills.value, " of 10 wolves")
```

`start()` creates the effect inside the scope, so by rule 2 it belongs to the scope. `finish()` stops it.

If the object that a callback belongs to is freed while the effect is active, the effect stops at the next change, and the callback isn't called.

Next, play the [example game](../examples.md) and look at how it is built, or pick one of the [Recipes](./recipes.md), which are complete examples for common jobs in a game.

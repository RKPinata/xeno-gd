# Lifetime and Owners

An effect keeps running until something stops it. When a health bar is freed, for example, there is nothing left to update, so its effect has to stop as well. This is the job of the **owner**: when the owner goes away, the effect stops and its cleanup runs.

Most of the time, the owner is the node whose script creates the effect, and you don't need to do anything. Let's look at the health bar again:

<!-- given: class Player extends Node: var health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.effect(func(): value = player.health.value)
```

The lambda uses `value` and `player`, which are members of the bar. This is how xeno knows that the effect belongs to the bar. When the bar is freed, the effect stops. The player and its `health` are not affected.

If your effects look like this one, feel free to skip the rest of this page, and come back when you run into one of these situations:

- xeno reports that [an effect has no owner](#this-effect-has-no-owner).
- An effect uses a node that may be freed [before the node whose script creates it](#_3-the-node-of-the-callback).
- An effect [runs more often each time](#effects-that-pile-up).
- You create effects in a class that [is not a node](#objects-that-are-not-nodes).

State and derived values need no owner. [Derived Values](./derived.md#how-long-a-derived-value-lives) explains how a derived value is freed.

## The Four Owner Rules

To find the owner of an effect, xeno takes the first of these that exists:

1. The `owner` node that you pass as the last argument
2. The scope or derived value that is running when the new effect is created
3. The node that the callback belongs to, unless another effect of that same node is running
4. The effect that is running

A [scope](./scopes.md) is an object that owns several effects, so that you can stop them together. You don't need one yet. It is in the list because it can be an owner.

The owner is decided once, when the effect is created, and never changes.

The health bar got its owner from rule 3: we passed no node, and no other effect was running when its `_ready()` was called. Let's go through the rules one by one.

### 1. The Node You Pass

Pass a node when the effect should live as long as that node. This is useful in a helper function that can be called from anywhere, such as the one below. The label is the last argument, so the effect stops when the label is freed:

```gdscript
func bind_text(label: Label, source: ReactiveState):
	X.effect(func(): label.text = str(source.value), label)
```

`X.scope(fn, owner)` takes the owner last as well.

### 2. The Scope That Is Running

Inside [`scope.run()`](./scopes.md), every effect belongs to the scope, whichever node its callback comes from. The same holds inside the getter of a derived value, although effects are rarely created there.

### 3. The Node of the Callback

Most effects get their owner from the callback:

| Callback | Belongs to |
| --- | --- |
| `update_bar`, a method of a node | that node |
| `func(): $Bar.value = 1` | the node whose script contains the lambda |
| `func(): print(health.value)`, where `health` is a member | the node whose script contains the lambda |
| `func(): print(hp.value)`, where `hp` is a local variable | no node |
| a method of a `RefCounted` or `Resource` | no node |

The two lambdas that print differ only in where their variable comes from. A lambda belongs to a node only if it uses `self`, a member, or `$Node`. Godot does not record where any other lambda came from.

Rule 3 picks the node that contains the lambda, which can differ from the node that the lambda changes. For example, a hand of cards may create one effect per card:

<!-- given: var energy := X.state(3) -->
```gdscript
func add_card(card: Control, cost: int):
	add_child(card)
	# Wrong: the effect belongs to the hand, not to the card.
	X.effect(func(): card.modulate.a = 1.0 if energy.value >= cost else 0.5)
```

Here `energy` is a member of the hand, so the effects belong to the hand. When a card is freed, its effect keeps running, and the next change of `energy` makes it use a card that no longer exists. Godot [reports this as an error](./errors-and-limits.md#messages-from-godot). Instead, pass the card as the owner:

<!-- given: var energy := X.state(3) -->
```gdscript
func add_card(card: Control, cost: int):
	add_child(card)
	X.effect(func(): card.modulate.a = 1.0 if energy.value >= cost else 0.5, card)
```

### 4. The Effect That Is Running

An effect can create other effects. If both are made by the same node, the inner one belongs to the outer one, and stops when the outer one [runs again or stops](./effect.md#create-effects-inside-effects). Otherwise, every run would leave another one behind. The same goes for an inner callback that belongs to no node, such as a lambda that only uses local variables.

If the inner callback belongs to **another** node, rule 3 comes first, and that node is the owner. This is what you want for a node that is [spawned inside an effect](#nodes-spawned-inside-effects).

Nothing counts as running inside `X.untracked` or a cleanup, or in the `_ready()` of a node that [an effect adds to the tree](#nodes-spawned-inside-effects). An effect created there needs an owner by rule 1 or 3.

### Lists

[`X.sync_each`](./lists.md) takes no owner. A list has two instead, and it stops, and frees its rows, as soon as one of them goes away:

- the container
- the effect, scope, or derived value that is running, or else the node of the function that makes the rows

For example, a panel can fill a container elsewhere in the scene, with a method of its own that makes the rows. The rows then go away when the panel is freed, or when the container is. Because there is always a container, a list never causes the error that the next section is about.

## "This Effect Has No Owner"

What if none of the rules applies? In that case, xeno reports an error:

```text
This effect has no owner, so nothing stops it automatically. Pass a node as its owner, or create it in a scope.
```

The effect still runs, and reacts to changes until you call `stop()` on it. If you don't, it stays in memory until the game quits.

The usual cause is a lambda that uses only local variables, such as the parameter `score` in this function:

```gdscript
func show_score(score: ReactiveState):
	X.effect(func(): print("Score: ", score.value)) # Error: no owner.
```

To find the effect, look in the backtrace below the error for the first line that is not in `addons/xeno`. Then decide how long the effect should live:

- **As long as a node.** Pass that node, which is often `self`.

- **Until you stop it yourself.** Create it in a [scope](./scopes.md). Calling `stop()` on the effect works too, but does not prevent the error.

In our example, we can pass `self`:

```gdscript
func show_score(score: ReactiveState):
	X.effect(func(): print("Score: ", score.value), self)
```

## Nodes Spawned Inside Effects

Say that every wave should bring a new enemy, so we add one in an effect that reads `wave`:

<!-- given: var wave := X.state(1) -->
<!-- given: var enemy_scene: PackedScene -->
```gdscript
func _ready():
	X.effect(func():
		print("Wave ", wave.value)
		add_child(enemy_scene.instantiate()))
```

Adding a node to the tree runs its `_ready()` immediately, and that of its children, while the outer effect is still running. But what a node does in its `_ready()` is its own business, as if you had placed it in the scene by hand:

- **What it creates there belongs to the enemy.** When the next wave starts, the enemies of the last one go on as before.
- **What it reads there does not run the outer effect again.** An enemy can keep `health.value` as its maximum in `_ready()`, and hitting it does not spawn another one.

This holds for `_ready()`, also if it waits there with `await owner.ready`. If the enemy reads a state in its `_init()` or `_enter_tree()`, or in a method that the outer effect calls, such as `setup()`, then the outer effect follows that state too, and adds another enemy when it changes. Wrap such a call in [`X.untracked`](./batching.md#read-without-tracking), or do it in `_ready()`.

If you want one node for each item of a list, use [`X.sync_each`](./lists.md) to spawn them.

## Effects That Pile Up

Rule 3 has a price. Here, an effect of the game calls a method of a panel, and that method creates an effect:

<!-- given: class Unit: var title := ""; var health := X.state(100) -->
<!-- given: class UnitPanel extends Node: func show_unit(_unit: Unit): pass -->
<!-- given: var selected := X.state() -->
<!-- given: var panel: UnitPanel -->
```gdscript
# game.gd
func _ready():
	X.effect(func(): if selected.value: panel.show_unit(selected.value))
```

<!-- given: class Unit: var title := ""; var health := X.state(100) -->
```gdscript
# unit_panel.gd
func show_unit(unit: Unit):
	$Title.text = unit.title
	X.effect(func(): $Health.text = str(unit.health.value))  # Wrong: one more for every unit.
```

The new effect belongs to the panel, which is another node than the game, so it does not stop when the game's effect runs again. Select the knight and then the mage, and there are two effects that write the same label. When the knight is hit, the panel shows the name of the mage with the health of the knight, and there is no error.

To avoid this, **create effects in `_ready()`**, which runs once per node. Let the panel hold the unit in a state, so that its one effect follows whichever unit that is:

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

The effects also pile up if you pass an owner to an effect inside another one, because rule 1 always comes first.

## When the Owner Goes Away

Only freeing the owner stops its effects. Taking it out of the tree does not:

| What happens to the node | Its effects |
| --- | --- |
| `free()` | stop at once |
| `queue_free()` | keep running until Godot frees the node at the end of the frame |
| its parent is freed, or the scene is changed | stop when the node is freed |
| `remove_child()` | keep running |
| `reparent()` | keep running |

As a result, a node outside the tree still updates, and it is current when you add it back. On the other hand, code in its effects must not assume that it is in the tree: outside of it, `get_tree()` reports an error and returns `null`.

Be careful when you create effects in `_enter_tree()`. While `_ready()` runs once per node, `_enter_tree()` runs every time the node is added. An effect created there is therefore created again each time, next to the previous one. To run effects only while the node is in the tree, [stop a scope in `_exit_tree()`](./scopes.md#run-effects-only-while-a-node-is-in-the-tree).

If you want to stop an effect before its owner goes away, [call `stop()` on it](./effect.md#stop-an-effect).

## Order of Cleanup

When an owner is freed, its effects stop in reverse order: the newest first, and nested effects before the effect that contains them. For example, this node creates an effect for its dialogue, with one for a hint inside it, and then one for its music:

```gdscript
func _ready():
	X.effect(func():
		X.effect(func(): return func(): print("hint"))
		return func(): print("dialogue"), self)
	X.effect(func(): return func(): print("music"), self)
```

When the node is freed, this prints `music`, `hint`, `dialogue`.

By the time an owner's cleanups run, the node has already left the tree. They can still use its members and the child nodes that its scene started with. However, they cannot use:

- `get_tree()`, or anything else that needs the tree
- children that were added after the node's first effect was created, because Godot may have freed them already

::: details How xeno notices that a node is freed
Godot has no signal for this: `tree_exiting` is also emitted when a node is reparented. Instead, xeno adds a hidden internal child to each owner. Godot frees children along with their parent, and the hidden child stops the effects when that happens. It does not show up in `get_children()` or `get_child_count()` unless you ask for internal children.
:::

## Objects That Are Not Nodes

Rule 3 only finds nodes. A quest therefore cannot own its effects if it extends `RefCounted` or `Resource`, even if the callback is one of its methods. In such a class, pass a node as the owner, or keep a scope and stop it when you are done:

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

Here `start()` creates the effect inside the scope, so it belongs to the scope by rule 2, and `finish()` stops it.

If the object behind a callback is freed while its effect is still active, the effect stops at the next change instead of calling it.

This is the last page of the Essentials. From here, you may want to play the [example game](../examples.md) and look at how it is built, or pick something from the [Recipes](./recipes.md), which are complete examples for common jobs in a game.

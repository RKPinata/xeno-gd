# Lifetime and owners

A listener keeps running until something stops it. That is the job of its owner: when the owner goes away, the listener stops and its cleanup runs.

Most of the time the owner is the node whose script creates the listener, and there is nothing to do:

<!-- given: class Player extends Node: var health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var player: Player

func _ready():
	X.sync(func(): value = player.health.value)
```

The lambda uses `value` and `player`, which are members of the bar, so it belongs to the bar. When the bar is freed, the listener stops. The player and its `health` are not affected.

`X.sync` and `X.on_change` both create a listener, so everything on this page applies to both. State and derived values need no owner. For how a derived value is freed, see [Derived values](./derived.md#how-long-a-derived-value-lives).

## The three owner rules

The owner is the first of these that exists:

1. the `owner` node you pass as the last argument
2. the listener, scope or derived value that is running when the new listener is created
3. the node that the callback belongs to

The owner is decided once, when the listener is created, and never changes.

### 1. The node you pass

Pass a node when the listener should live as long as that node. This helper can be called from anywhere, and the listener stops when the label is freed:

```gdscript
func bind_text(label: Label, source: ReactiveState):
	X.sync(func(): label.text = str(source.value), label)
```

The other functions take the owner last as well: `X.on_change(source, callback, owner)` and `X.scope(fn, owner)`.

### 2. Whatever is running

A listener created while another listener runs belongs to that outer listener. It stops when the outer listener [runs again or stops](./sync.md#create-listeners-inside-listeners).

The same holds inside [`scope.run()`](./scopes.md) and inside the getter of a derived value. It does not hold inside `X.untracked`, an `X.on_change` callback or a cleanup. Nothing counts as running there, so a listener created there needs an owner by rule 1 or 3.

### 3. The node of the callback

When nothing is running and you pass no owner, the callback decides:

| Callback | Belongs to |
| --- | --- |
| `update_bar`, a method of a node | that node |
| `func(): $Bar.value = 1` | the node whose script contains the lambda |
| `func(): print(health.value)`, where `health` is a member | the node whose script contains the lambda |
| `func(): print(hp.value)`, where `hp` is a local variable | no node |
| a method of a `RefCounted` or `Resource` | no node |

A lambda belongs to a node only if it uses `self`, a member or `$Node`. Godot does not record where any other lambda came from.

Rule 3 picks the node that contains the lambda, which can differ from the node the lambda changes. Here a hand of cards creates one listener per card. Without the last argument the listeners would belong to the hand, and would use a card after it is freed:

<!-- given: var energy := X.state(3) -->
```gdscript
func add_card(card: Control, cost: int):
	add_child(card)
	X.sync(func(): card.modulate.a = 1.0 if energy.value >= cost else 0.5, card)
```

### Lists

[`X.sync_each`](./lists.md) takes no owner. A list always belongs to its container, so the error below cannot happen. It also belongs to what rule 2 or 3 finds, with the function that makes the rows as the callback. It stops, and frees its rows, when the first of the two goes away.

For example, a panel can fill a container elsewhere in the scene, with a method of its own that makes the rows. The rows go when the panel is freed, or when the container is.

## "This listener has no owner"

If none of the rules applies, xeno reports an error:

```text
This listener has no owner, so nothing stops it automatically. Pass a node as its owner, or create it in a scope.
```

The listener still runs, and reacts to changes until you call `stop()` on it. If you do not, it stays in memory until the game quits.

The usual cause is a lambda that uses only local variables:

```gdscript
func show_score(score: ReactiveState):
	X.sync(func(): print("Score: ", score.value)) # Error: no owner.
```

To find the listener, look in the backtrace below the error for the first line that is not in `addons/xeno`. Then choose one:

- **It should live as long as a node.** Pass that node, which is often `self`.
- **You want to stop it yourself.** Create it in a [scope](./scopes.md). Calling `stop()` on the listener works too, but does not prevent the error.

```gdscript
func show_score(score: ReactiveState):
	X.sync(func(): print("Score: ", score.value), self)
```

## Nodes spawned inside listeners

Adding a node to the tree runs its `_ready` immediately. If that happens inside a listener, the listeners in that `_ready` are created while the outer listener runs, so by rule 2 they belong to the outer listener. The next time it runs, they stop, although the spawned node still exists.

<!-- given: var wave := X.state(1) -->
<!-- given: var enemy_scene: PackedScene -->
```gdscript
func _ready():
	X.sync(func():
		print("Wave ", wave.value)
		add_child(enemy_scene.instantiate())) # Its listeners stop at the next wave.
```

The symptom is a node that is correct at first and stops updating later, with no error message.

Spawn from `X.on_change` instead. Its callback does not count as running, so the listeners in the enemy's `_ready` belong to the enemy:

<!-- given: var wave := X.state(1) -->
<!-- given: var enemy_scene: PackedScene -->
```gdscript
func _ready():
	X.on_change(wave, func(): add_child(enemy_scene.instantiate()))
```

There are two other ways:

- In a listener, wrap the spawning code in [`X.untracked`](./batching.md#read-without-tracking).
- In the spawned scene, pass `self` as the owner of its listeners. This makes the scene safe wherever it is spawned.

The same happens to a [list](./lists.md). A panel that calls `X.sync_each` in `_ready` and is spawned inside an `X.sync` loses all its rows when that listener runs again. `X.sync_each` takes no owner, so to make such a panel safe wherever it is spawned, call it inside `X.untracked`.

The rows that `X.sync_each` adds do not have this problem. The listeners in a row's `_ready` belong to the row. To spawn one node for each item of a list, use `X.sync_each` instead of `X.on_change`.

::: warning
Rule 1 also wins inside a listener. An inner listener with an owner node does not stop when the outer listener runs again, so each run adds another one. Pass an owner there only if the code creates the listener once per node.
:::

## When the owner goes away

Only freeing the owner stops its listeners:

| What happens to the node | Its listeners |
| --- | --- |
| `free()` | stop at once |
| `queue_free()` | keep running until Godot frees the node at the end of the frame |
| its parent is freed, or the scene is changed | stop when the node is freed |
| `remove_child()` | keep running |
| `reparent()` | keep running |

A node outside the tree still updates, so it is current when you add it back. Code in its listeners must not assume that it is in the tree: there, `get_tree()` reports an error and returns `null`.

`_ready` runs once per node, but `_enter_tree` runs every time the node is added. A listener created in `_enter_tree` is therefore created again each time, next to the previous one. To run listeners only while the node is in the tree, [stop a scope in `_exit_tree`](./scopes.md#run-listeners-only-while-a-node-is-in-the-tree).

To stop a listener before its owner goes away, [call `stop()` on it](./sync.md#stop-a-listener).

## Order of cleanup

When an owner is freed, its listeners stop in reverse order: the newest first, and nested listeners before the listener that contains them. This prints `music`, `hint`, `dialogue`:

```gdscript
func _ready():
	X.sync(func():
		X.sync(func(): return func(): print("hint"))
		return func(): print("dialogue"), self)
	X.sync(func(): return func(): print("music"), self)
```

By the time an owner's cleanups run, the node has already left the tree. They can use its members and the child nodes that its scene started with. They cannot use:

- `get_tree()`, or anything else that needs the tree
- children that were added after the node's first listener was created, because Godot may have freed them already

::: details How xeno notices that a node is freed
Godot has no signal for this: `tree_exiting` is also emitted when a node is reparented. xeno adds a hidden internal child to each owner. Godot frees children along with their parent, and the hidden child stops the listeners when that happens. It does not show up in `get_children()` or `get_child_count()` unless you ask for internal children.
:::

## Objects that are not nodes

Rule 3 only finds nodes. In a class that extends `RefCounted` or `Resource`, pass a node as the owner, or keep a scope and stop it when you are done:

```gdscript
class_name Quest
extends RefCounted

var kills := X.state(0)
var _scope := X.scope()

func start():
	_scope.run(func(): X.on_change(kills, _on_kills_changed))

func finish():
	_scope.stop()

func _on_kills_changed(count):
	print(count, " of 10 wolves")
```

If the object behind a callback is freed while its listener is still active, the listener stops at the next change instead of calling it.

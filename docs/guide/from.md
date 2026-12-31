# Values from Other Nodes

`X.from` gets a value from another node that can come and go. If the node isn't there, you get a fallback.

## Basic Example

Say a monster gets angry when the player is weak. It then moves faster and plays another animation, so it needs the player's health. Monsters are spawned while the game runs, so you can't assign the player in the inspector.

The code that spawns a monster can give it the player, with `monster.player = player`. That is enough if the player is never freed. If the player can be freed and spawned again, every monster needs the new one. You could put the player in a group and look it up:

```gdscript
# monster.gd
extends Node2D

# Wrong: an error without a player, and it never sees a new one.
var player_health := X.derived(func():
	return get_tree().get_first_node_in_group("player").health.value)
```

This gives an error while there is no player. It also doesn't see a new player. A group isn't a state, so nothing runs the lookup again, and the value stays what it was.

`X.from` handles both:

```gdscript
# monster.gd
extends Node2D

var player_health := X.from("player", func(p): return p.health.value, 100)
var is_enraged := X.derived(
	func(): return player_health.value < 30
)
var speed := X.derived(
	func(): return 120.0 if is_enraged.value else 50.0
)

func _ready():
	X.effect(
		func(): $Sprite.play("run" if is_enraged.value else "walk")
	)

func _process(delta: float):
	position.x += speed.value * delta
```

The speed is a value, so it is derived. Playing an animation changes a node, so it is an effect.

You give it:

1. **Where to look:** the name of a group, or [a node](#take-a-value-from-one-specific-node)
2. **What to read:** a function that gets the node and returns the value
3. **The fallback:** the value to use when there is no node

The player needs no extra code. It keeps its health in a state and is in the group `player`:

```gdscript
# player.gd, in the group "player"
extends Node2D

var health := X.state(100)
```

`X.from` returns a [derived value](./derived.md). You can't write to it, it is cached, and it doesn't need an owner.

## When the Node Comes and Goes

The value changes when something the function read changes, and when the node comes or goes:

| What happens | The value |
| --- | --- |
| There is no player yet | The fallback |
| A player enters the tree | The health of that player |
| Its health changes | The new health |
| It leaves the tree, or is freed | The fallback, or [the next node of the group](#several-nodes-in-a-group) |
| Another player enters | The health of the new one |

Everything that uses the value updates each time. In the example above, the monster calms down when the player dies, and uses the health of the new player as soon as there is one.

When there is no node, the function isn't called, so it never has to check for `null`.

## Choose the Fallback

There is no default fallback, because a wrong one is easy to miss. Here, `0` is wrong:

```gdscript
var player_health := X.from("player", func(p): return p.health.value, 0)
var is_enraged := X.derived( # Wrong: true without a player.
	func(): return player_health.value < 30
)
```

`0` looks right for "no health". But monsters get angry below 30, so all of them are angry while there is no player. Think about what should happen when there is no node, and pick a value that gives you that. Without a player, a monster should be calm, so the fallback is full health.

If no value fits, use `null` and check for it:

```gdscript
var player_health := X.from("player", func(p): return p.health.value, null)

func _ready():
	X.effect(func():
		$Health.visible = player_health.value != null
		if $Health.visible:
			$Health.value = player_health.value)
```

You also get the fallback for a moment when the scene changes or the game quits, because the player leaves the tree then.

## Take a Value from One Specific Node

A group is good for something there is only one of, such as the player. For one node out of many, pass the node instead of a name. This bar in the HUD shows the health of one monster, such as a boss. It is empty when the monster has been freed:

<!-- given: class Monster extends Node: var health := X.state(100) -->
```gdscript
# monster_bar.gd
extends ProgressBar

@export var monster: Monster
@onready var health := X.from(monster, func(m): return m.health.value, 0)

func _ready():
	X.effect(
		func(): value = health.value
	)
```

**If you pass a node, the variable has to be `@onready`.** Godot sets up member variables first, and fills in the values from the inspector after that. Without `@onready`, `monster` is still `null` when `X.from` gets it. xeno then reports an error, and the value is always the fallback:

```text
X.from needs a node, or the name of a group, and was given null. A variable that uses an exported node or a child has to be @onready.
```

This is also true for a child node, such as `$Weapon`. The name of a group doesn't need `@onready`, because xeno looks it up when you first read the value.

If the other node is always there when yours is, you don't need `X.from`. A health bar inside the monster's own scene can read `monster.health.value` directly, as in [Effects](./effect.md).

## What the Function Can Use

xeno uses a node as soon as it enters the tree. This is before its `_ready()` runs, so what the function reads has to exist by then:

```gdscript
# player.gd
extends Node2D

var health := X.state(100)
@onready var mana := X.state(50) # Wrong: other nodes may read this before it is there.
```

A normal member variable such as `health` is set when the node is created. An `@onready` variable is still `null` when the player enters the tree, so a function that reads `p.mana.value` fails. It doesn't run again until another node takes the player's place.

The node's children have the same problem, because they enter the tree after it. Only read states and derived values that are normal member variables.

## Several Nodes in a Group

In a two-player game, the group `player` has two nodes. `X.from` uses the one that joined first. When the second one joins, nothing changes and nothing runs.

When the first one leaves the tree, `X.from` uses the second one. When that one leaves too, you get the fallback. A node that leaves and comes back goes to the end of the line.

`X.from` skips a node that is waiting for `queue_free()`. You can replace the player like this, and no effect sees the fallback in between:

<!-- given: var player: Node -->
<!-- given: var player_scene: PackedScene -->
```gdscript
player.queue_free()
player = player_scene.instantiate()
add_child(player)
```

To use all nodes of a group, for example to count the enemies that are left, keep them in an array in a state. [`X.each`](./lists.md) can show them.

## Limits

- **A typo in a group name is not an error.** It looks the same as an empty group, so you get the fallback. If a value never changes, check the name first.
- **xeno may be late to see a node join or leave a group.** Godot doesn't say when a node that is already in the tree calls `add_to_group()` or `remove_from_group()`. xeno checks again at the end of any frame in which a node was added. So `add_to_group()` in `_ready()` works, one frame late. At other times, it can take until the next node is added. To be sure, add the node to its group before it enters the tree, in the editor or in `_init()`.
- **Moving a node to another parent takes it out of the tree and puts it back.** Effects that use it may run twice, first with the fallback. The node also becomes the last of its group.
- **Once you use a group, xeno checks every node that enters the tree.** This takes about 0.3 µs for each node, and 3 µs for a node in the group. If you never use a group with `X.from`, nothing is checked.

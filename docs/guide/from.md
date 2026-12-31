# Values from Other Nodes

## Basic Example

A monster gets angry when the player is weak, so it needs the player's health. A health bar can have an `@export` for the player, because both are in the same scene. But monsters are spawned while the game runs, so there is nothing to drag into the inspector.

The code that spawns a monster can give it the player, with `monster.player = player`. If the player is never freed, that is all you need. If the player can be freed and spawned again, every monster needs the new one. You could put the player in a group and look it up:

```gdscript
# monster.gd
extends Node2D

var player_health := X.derived(func():
	return get_tree().get_first_node_in_group("player").health.value)
```

The lookup is an error while there is no player. A group is also not a state, so nothing runs the lookup again when the player is replaced. The value stays what it was, and the monster does not notice the new player.

`X.from` takes care of both:

```gdscript
# monster.gd
extends Node2D

var player_health := X.from("player", func(p): return p.health.value, 100)
var is_enraged := X.derived(
	func(): return player_health.value < 30
)
var speed := 50.0

func _ready():
	X.effect(
		func(): speed = 120.0 if is_enraged.value else 50.0
	)
```

It takes three things:

1. **Who has the value:** the name of a group, or [a node](#take-a-value-from-one-specific-node)
2. **How to read it:** a function that receives the node and returns the value
3. **The fallback:** the value while there is no such node

The player needs no code for this. It holds its health in a state, is in the group `player`, and knows nothing about monsters:

```gdscript
# player.gd, in the group "player"
extends Node2D

var health := X.state(100)
```

What `X.from` returns is a [derived value](./derived.md). It is read-only, computed when it is read, and cached. It needs no owner either.

## When the Node Comes and Goes

The value depends on what the function reads, and also on whether the node is there:

| What happens | The value |
| --- | --- |
| There is no player yet | The fallback |
| A player enters the tree | The health of that player |
| Its health changes | The new health |
| It leaves the tree, or is freed | The fallback, or [the next node of the group](#several-nodes-in-a-group) |
| Another player enters | The health of the new one |

Everything that depends on the value is updated each time, as with any other derived value. In our example, the monster calms down when the player dies, and looks at the new player as soon as there is one.

While there is no node, the function is not called. It never has to check whether it received one.

## Choose the Fallback

The fallback is required, because a wrong one is easy to miss. What if we had written `0`?

```gdscript
var player_health := X.from("player", func(p): return p.health.value, 0)
var is_enraged := X.derived( # Wrong: true without a player.
	func(): return player_health.value < 30
)
```

`0` looks like a natural value for no health. But the rule asks for less than 30, so all monsters are enraged while there is no player. To pick a fallback, ask **what should happen while there is no such node**, and choose the value that leads to it. A monster should be calm without a player, so its fallback is full health.

If no value fits, use `null` and check for it:

```gdscript
var player_health := X.from("player", func(p): return p.health.value, null)

func _ready():
	X.effect(func():
		$Health.visible = player_health.value != null
		if $Health.visible:
			$Health.value = player_health.value)
```

Keep in mind that the fallback also appears for a moment when the scene changes or the game quits, because the player leaves the tree then.

## Take a Value from One Specific Node

A group is right for something that there is one of, such as the player. The health bar above a monster needs the health of that one monster. For this, pass the node instead of a name:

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

**With a node, the variable has to be `@onready`.** Godot sets up the member variables first, and fills in what you chose in the inspector after that. Without `@onready`, `monster` is still `null` when `X.from` receives it. xeno then reports an error, and the value is always the fallback:

```text
X.from needs a node, or the name of a group, and was given null. A variable that uses an exported node or a child has to be @onready.
```

The same goes for a child node, such as `$Weapon`. The name of a group needs no `@onready`, because it is looked up when the value is first read.

If the node is always there while your node is, you don't need `X.from`. Read `monster.health.value` directly, as in [Effects](./effect.md).

## What the Function Can Use

A node counts as there from the moment it enters the tree. This is **before its `_ready()` runs**, so what the function reads must exist by then:

```gdscript
# player.gd
extends Node2D

var health := X.state(100)
@onready var mana := X.state(50) # Wrong: other nodes may read this before it is there.
```

A member variable such as `health` is set up when the node is created. An `@onready` variable is still `null` when the player enters, so a function that reads `p.mana.value` fails. After that, it does not run again until another node takes the player's place.

Children of the node have the same problem: they enter the tree after it. So let the function read states and derived values that are plain member variables. This is the usual place for them anyway.

## Several Nodes in a Group

In a game for two, the group `player` has two nodes. `X.from` takes the one that joined first. A second one changes nothing, and does not run anything either.

When the first one leaves the tree, it is the second one's turn. When that one is gone too, we are back at the fallback. A node that comes back goes to the end of the line.

A node that waits for `queue_free()` is passed over. So you can replace the player in one go, and nothing sees the time in between:

<!-- given: var player: Node -->
<!-- given: var player_scene: PackedScene -->
```gdscript
player.queue_free()
player = player_scene.instantiate()
add_child(player)
```

To use all nodes of a group, for example to count the enemies that are left, keep them in an array in a state instead. [`X.each`](./lists.md) can then show them.

## Limits

- **A typo in the name of a group is not an error.** xeno cannot tell it from a group that is empty for now, so you get the fallback. If a value never changes, check the name first.

- **Joining or leaving a group in the middle may be noticed late.** Godot does not say when a node that is already in the tree calls `add_to_group()` or `remove_from_group()`. xeno looks again at the end of a frame in which any node was added. So `add_to_group()` in `_ready()` works, one frame late. At other times, it may take until the next node is added. To be sure, add the node to its group before it enters the tree, in the editor or in `_init()`.

- **Moving a node to another parent takes it out of the tree and back.** What depends on it may run twice, first with the fallback, and the node becomes the last of its group.

- **Every node that enters the tree is checked** once you use a group. This takes about 0.3 µs for each, and 3 µs for a node that is in the group. Nothing is checked in a game that uses no groups with `X.from`.

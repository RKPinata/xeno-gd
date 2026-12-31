# Values and Events

## Basic Example

`X.effect` describes how something should be for the current state. However, there are cases where it is not the state that matters, but what just happened. For example, a sound should play when the player gets hurt. We could try to do that with an effect:

<!-- given: var health := X.state(100) -->
```gdscript
X.effect(func():
	$Health.value = health.value
	$HurtSound.play())  # Wrong: also plays at the start.
```

The function runs right away, so the sound plays as soon as the scene starts. It plays when the player heals too, because all the function knows is the current health.

The effect cannot know better, because health is a **value**: at any moment, there is one. Getting hurt is an **event**: it happens, and is over. xeno is for values. For events, Godot already has signals, and the function that causes the event can send one:

```gdscript
# player.gd
class_name Player
extends Node2D

signal hit(damage)

var health := X.state(100)

func take_damage(damage: int):
	health.value = maxi(health.value - damage, 0)
	hit.emit(damage)
```

The HUD follows the value with an effect, and connects to the event:

<!-- given: class Player extends Node: signal hit(damage); var health := X.state(100) -->
```gdscript
# hud.gd
extends CanvasLayer

@export var player: Player

func _ready():
	X.effect(
		func(): $Health.value = player.health.value
	)
	player.hit.connect(_on_hit)

func _on_hit(damage):
	$Damage.text = "-%d" % damage
	$HurtSound.play()
```

By the time the signal is sent, the write above it has already run the effects. So in `_on_hit`, the health bar shows the new health.

## Value or Event?

Sometimes it is not obvious which of the two something is. In that case, ask yourself: **if a save is loaded where this is already true, should it happen again?**

| Yes, it is a value: `X.effect` | No, it is an event: a signal |
| --- | --- |
| The bar shows the health | A number shows the damage |
| A dead enemy lies on the ground | A dead enemy drops loot |
| The music follows the mood | "Level up!" appears |

Some things are both. When an enemy dies, it lies down and it drops loot. Lying down is a value: a dead enemy lies on the ground, no matter when we look. The loot is an event, because we don't want more of it each time a save is loaded. So use both:

```gdscript
# enemy.gd
extends Node2D

signal died

var health := X.state(100)
var is_dead := X.derived(
	func(): return health.value <= 0
)

func _ready():
	X.effect(
		func(): $Sprite.flip_v = is_dead.value
	)

func take_damage(damage: int):
	if is_dead.value:
		return
	health.value -= damage
	if is_dead.value:
		died.emit()
```

`take_damage` can ask for `is_dead` right after the write, because a derived value is always up to date.

Each of the two would do the other's job badly:

- **A value misses events that look the same.** Writing the value that a state already has [is not a change](./state.md#what-counts-as-a-change). With a `last_damage` state, the second of two hits of 10 would play no sound.

- **An event says nothing about the present.** A HUD that is added in the middle of a fight shows the right health at once, because its effect runs when it is created. With only a signal, you have to do a first update yourself.

## Send It from the Function That Causes It

A signal is sent only if some code sends it. Code that writes `health.value` directly changes the bar, but nobody hears about a hit. So if a change has an event, make it in **one function**, such as `take_damage`, and call that from everywhere.

This is more work than a function that is called on every change. In return, the function knows the reason, which the value cannot tell. Health can go down because of a hit, because of poison, or because a save was loaded, and only one of these should play the sound.

::: tip
If a connected function belongs to a node, Godot disconnects it when the node is freed, so it needs no owner. For a lambda, the [same rule](./lifetime.md#_3-the-node-of-the-callback) as in xeno decides: it belongs to a node only if it uses `self`, a member, or `$Node`.
:::

## Compare with the Last Value

What if you cannot change the code that writes the value, or need the old value? An effect only gets the new one. However, it can remember the last one in a member variable:

<!-- given: var level := X.state(1) -->
```gdscript
var _last_level: int

func _ready():
	_last_level = level.value
	X.effect(func():
		var before := _last_level
		_last_level = level.value
		if _last_level > before:
			$LevelUp.text = "%d to %d" % [before, _last_level])
```

The first run finds the same level twice, so nothing happens at the start. After that, each run can compare the two.

There are three things to know about this pattern:

- **Use a member variable, not a local one.** A lambda [has its own copy](./effect.md#remember-something-between-runs) of local variables.

- **It cannot tell why the value changed.** Here, loading a save with a higher level also shows "Level up!". If that is wrong, use a signal.

- **Everything the function reads counts.** To react to one value only, put the rest in [`X.untracked`](./batching.md#read-without-tracking). This includes [sending a signal](./recipes.md#emit-a-godot-signal-when-a-value-changes), because the connected functions run inside the effect.

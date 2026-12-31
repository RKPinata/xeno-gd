# Values and Events

## Basic Example

An effect shows how things are now. It doesn't work for something that happens once, such as a sound when the player gets hurt:

<!-- given: var health := X.state(100) -->
```gdscript
X.effect(func():
	$Health.value = health.value
	$HurtSound.play())  # Wrong: also plays at the start.
```

The function runs right away, so the sound plays as soon as the scene starts. It also plays when the player heals, because the function only sees the current health.

Health is a **value**: the player always has one. Getting hurt is an **event**: it happens, and then it is over. Use xeno for values and Godot signals for events. The function that causes the event emits the signal:

```gdscript
# player.gd
class_name Player
extends Node2D

signal hit(damage: int)

var health := X.state(100)

func take_damage(damage: int):
	health.value = maxi(health.value - damage, 0)
	hit.emit(damage)
```

The HUD shows the health with an effect, and connects to the signal:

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

func _on_hit(damage: int):
	$Damage.text = "-%d" % damage
	$HurtSound.play()
```

`take_damage` writes the health before it emits `hit`, and the write runs the effects right away. So in `_on_hit`, the health bar already shows the new health.

## Value or Event?

If you aren't sure which one something is, think of loading a save where it has already happened, such as a save with a dead enemy. **If you want it after loading too, it is a value. If you don't, it is an event.**

| A value: use `X.effect` | An event: use a signal |
| --- | --- |
| The bar shows the health | A number shows the damage |
| A dead enemy lies on the ground | A dead enemy drops loot |
| The battle music plays during a fight | "Level up!" appears |

Sometimes you need both. When an enemy dies, it lies down and it drops loot. Lying down is a value, because a dead enemy should also lie there after you load a save. The loot is an event, because loading the save shouldn't drop more of it:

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

`take_damage` can read `is_dead` right after the write, because a derived value is always up to date.

Don't use one for the other:

- A value misses events that look the same. Writing the value that a state already has [is not a change](./state.md#what-counts-as-a-change). With a `last_damage` state, the second of two hits of 10 would play no sound.
- An event doesn't tell you how things are now. A HUD that you add in the middle of a fight shows the right health at once, because its effect runs when it is created. With only a signal, you have to do that first update yourself.

## Send It from the Function That Causes It

If other code writes `health.value` directly, the bar changes, but `hit` isn't emitted. So if a change has an event, make the change in one function, such as `take_damage`, and call that function from everywhere.

That function also knows the reason for the change. Health can go down because of a hit, because of poison, or because a save was loaded. Only the hit should play the sound.

::: tip
If you connect a method of a node, Godot disconnects it when the node is freed, so it doesn't need an owner. A lambda follows the [same rule](./lifetime.md#_3-the-node-of-the-callback) as in xeno: it only belongs to a node if it uses `self`, a member, or `$Node`.
:::

## Compare with the Last Value

An effect only gets the new value. If you need the old one too, or you can't change the code that writes the value, remember the last value in a member variable:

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

In the first run, both levels are the same, so nothing happens at the start. After that, each run can compare the two.

- Use a member variable, because a lambda [has its own copy](./effect.md#remember-something-between-runs) of local variables.
- The effect doesn't know why the value changed. Loading a save with a higher level also shows the text. If that is wrong, use a signal.
- The effect runs again when anything it read changes. To react to one value only, read the rest in [`X.untracked`](./batching.md#read-without-tracking). Do the same when you [emit a signal](./recipes.md#emit-a-godot-signal-when-a-value-changes), because the connected functions run inside the effect, so what they read counts too.

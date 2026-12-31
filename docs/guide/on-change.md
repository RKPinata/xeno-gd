# On Change

## Basic Example

`X.effect` describes how something should look for the current state. However, there are cases where the change itself is what matters. A sound should play when the player gets hurt. With `X.effect`, it would also play when the scene starts, because the function runs right away. It would play when the player heals too, because the function only knows the current health, not the one before.

Instead, we can use `X.on_change`, which calls a function each time one particular value changes:

```gdscript
var health := X.state(100)

func _ready():
	X.on_change(health, func(now, before):
		if now < before:
			$HurtSound.play())
```

The first argument, `health`, is the **source**. The second is the **callback**, which receives the new and the old value of the source. Here, we compare the two to find out whether the player was hurt or healed.

Nothing is called until the source changes, so there is no sound when the scene starts.

## On Change vs. Effect

Both functions create an effect, but for different jobs:

- `X.effect` is for what should always match the state. Use it to set a label, a bar, or a visibility.

- `X.on_change`, on the other hand, reacts to a moment. Use it to play a sound, save the game, spawn a node, or emit a signal, or when you need the old value.

This is also why they differ in when they run, and in what they receive:

| | `X.effect` | `X.on_change` |
| --- | --- | --- |
| First call | Right away | On the first change |
| Runs again for | Everything it read | The source only |
| Receives | Nothing | The new and the old value |

The callback is **not tracked**. It can read any state without depending on it. For example, if the callback above also read `volume.value`, changing the volume would not call it. Effects created in the callback do not belong to it either. They follow the usual [owner rules](./lifetime.md#the-four-owner-rules).

## Choose a Source

The source can be a state, a derived value, or a function that reads some:

<!-- given: var health := X.state(100) -->
<!-- given: var is_dead := X.derived(func(): return health.value <= 0) -->
<!-- given: func save_game(): pass -->
<!-- given: func set_alarm(_is_on): pass -->
```gdscript
X.on_change(health, save_game)
X.on_change(is_dead, func(dead): if dead: $DeathSound.play())
X.on_change(func(): return health.value < 20, set_alarm)
```

Pass the state itself, not `health.value`, which is only a number.

A function source works like a [derived value](./derived.md): the callback is called only when its result changes. In the last line, going from 15 to 10 health calls nothing, because the result is `true` both times.

What if we want to follow several values? We can return them in an array. It is a new array each time, so a change of any of them calls back:

<!-- given: var level := X.state(1) -->
<!-- given: var gold := X.state(0) -->
<!-- given: func save_progress(_level, _gold): pass -->
```gdscript
X.on_change(
	func(): return [level.value, gold.value],
	func(now): save_progress(now[0], now[1]))
```

If a state holds an array that you [change in place](./state.md#change-arrays-and-dictionaries) and announce with `X.mark_changed()`, there are two things to know:

- **The source has to be the state itself.** A function that returns `items.value` has an unchanged result, so nothing is called.

- **The new and the old value are the same array**, so you cannot compare them. To compare sizes, use the size as the source: `func(): return items.value.size()`.

## Callback Parameters

You may have noticed that the callbacks above have different numbers of parameters. A callback may take the new and the old value, only the new one, or nothing. xeno looks at how many parameters it has and passes that many.

Keep in mind that **optional parameters count too**. A method `func refresh(force = false)` receives the new value as `force`. Wrap it to avoid that: `func(): refresh()`.

A required third parameter is an error, because there is nothing to pass for it. If you add arguments with `bind()`, they come after the ones from xeno.

A callback that accepts any number of arguments reports that it takes none, so it gets none. This applies to functions declared with only `...args`, and to the `emit` of a signal. To emit a signal with the value, [wrap it in a lambda](./recipes.md#emit-a-godot-signal-when-a-value-changes): `func(now): health_changed.emit(now)`.

A signal without parameters does not need this: `X.on_change(is_dead, died.emit, self)` works. The `self` is required, because `died.emit` belongs to no node.

## Also Run It at the Start

`X.on_change` never calls back before a change. But sometimes the same thing also has to happen once at the start: the first level needs enemies too, not only the levels that follow. In that case, call the function yourself:

<!-- given: var level := X.state(1) -->
<!-- given: func spawn_enemies(_level): pass -->
```gdscript
func _ready():
	spawn_enemies(level.value)
	X.on_change(level, spawn_enemies)
```

If all it does is show the current state, use [`X.effect`](./effect.md) instead, or [`X.sync_each`](./lists.md) for a list. Both cover the start and every change.

## Clean Up

A callback can start something that takes a while, such as a tween that makes a sprite flash whenever the health changes. What if the next change comes before the flash is over? Both tweens would then animate the same property.

As in [`X.effect`](./effect.md#clean-up), the callback may return a `Callable` as its cleanup. It runs before the next call and when the effect stops. This way, a new flash replaces one that is still running:

<!-- given: var health := X.state(100) -->
```gdscript
X.on_change(health, func():
	var tween := create_tween()
	tween.tween_property($Sprite, "modulate", Color.WHITE, 0.3).from(Color.RED)
	return tween.kill)
```

## Stop It

The effect stops with its owner, like one created by `X.effect`. If the callback uses [nothing from its node](./lifetime.md#_3-the-node-of-the-callback), pass the owner as the last argument: `X.on_change(source, callback, self)`.

To stop it earlier, keep the `ReactiveEffect` that `X.on_change` returns, and call `stop()` on it. For example, this callback reacts to the first points only:

<!-- given: var score := X.state(0) -->
```gdscript
var first_points: ReactiveEffect

func _ready():
	first_points = X.on_change(score, func():
		first_points.stop()
		$Tutorial.show())
```

`first_points` has to be a member variable. A local variable would not work here, because a lambda copies local variables when it is created, and that is before `X.on_change()` has returned.

## Write to the Source from the Callback

You may want to use a callback to limit a value, by writing a corrected one back to the source. However, this is not reliable. The write does not call the callback again at once, and what happens later depends on the rest of your code:

- If other code then reads the source, a later update can call the callback with the written value, even an update of an unrelated state.

- Otherwise, the written value is not recorded, and the next call passes the value from the previous call as the old one.

Do not rely on either. To limit a value, do so where it is written, for example in a [property setter](./state.md#limit-a-value).

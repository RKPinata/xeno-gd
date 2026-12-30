# On change

`X.on_change` calls a function each time one particular value changes, and passes it the new and the old value.

```gdscript
var health := X.state(100)

func _ready():
	X.on_change(health, func(now, before):
		if now < before:
			$HurtSound.play())
```

The first argument is the source, the second is the callback. Nothing is called until the source changes.

## Choose between on_change and sync

`X.sync` describes how something should look for the current state. `X.on_change` reacts to a moment.

| | `X.sync` | `X.on_change` |
| --- | --- | --- |
| First call | Right away | On the first change |
| Runs again for | Everything it read | The source only |
| Receives | Nothing | The new and the old value |

Use `X.sync` to set a label, a bar or a visibility. Use `X.on_change` to play a sound, save the game, spawn a node or emit a signal, or when you need the old value.

The callback is not tracked. It can read any state without depending on it, and listeners created in it do not belong to it. They follow the usual [owner rules](./lifetime.md#the-three-owner-rules).

## Choose a source

The source is a state, a derived value or a function that reads some:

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

A function source works like a [derived value](./derived.md): the callback is called only when its result changes. In the last line, going from 15 to 10 health calls nothing.

To follow several values, return them in an array. It is a new array each time, so a change of any of them calls back:

<!-- given: var level := X.state(1) -->
<!-- given: var gold := X.state(0) -->
<!-- given: func save_progress(_level, _gold): pass -->
```gdscript
X.on_change(
	func(): return [level.value, gold.value],
	func(now): save_progress(now[0], now[1]))
```

An array that was [changed in place](./state.md#change-arrays-and-dictionaries) and announced with `X.mark_changed()` arrives as both the new and the old value, since it is the same array. This needs the state itself as the source: a function that returns `items.value` has an unchanged result, so nothing is called. To compare sizes, use the size as the source: `func(): return items.value.size()`.

## Callback parameters

The callback may take the new and the old value, only the new one, or nothing. xeno looks at how many parameters it has and passes that many.

Optional parameters count. A method `func refresh(force = false)` receives the new value as `force`. Wrap it to avoid that: `func(): refresh()`.

A required third parameter is an error, because there is nothing to pass for it. Arguments that you add with `bind()` come after the ones from xeno.

A callback that accepts any number of arguments reports that it takes none, so it gets none. This applies to functions declared with only `...args` and to the `emit` of a signal. To emit a signal with the value, [wrap it in a lambda](./recipes.md#emit-a-godot-signal-when-a-value-changes): `func(now): health_changed.emit(now)`.

For a signal without parameters, `X.on_change(is_dead, died.emit, self)` works. It needs `self`, because `died.emit` belongs to no node.

## Also run it at the start

`X.on_change` never calls back before a change. If something also has to happen once at the start, call it yourself:

<!-- given: var level := X.state(1) -->
<!-- given: func spawn_enemies(_level): pass -->
```gdscript
func _ready():
	spawn_enemies(level.value)
	X.on_change(level, spawn_enemies)
```

If all it does is show the current state, use [`X.sync`](./sync.md) instead, or [`X.sync_each`](./lists.md) for a list. Both cover the start and every change.

## Clean up

As in [`X.sync`](./sync.md#clean-up), the callback may return a `Callable`. It runs before the next call and when the listener stops. Here a new hit replaces a flash that is still going:

<!-- given: var health := X.state(100) -->
```gdscript
X.on_change(health, func():
	var tween := create_tween()
	tween.tween_property($Sprite, "modulate", Color.WHITE, 0.3).from(Color.RED)
	return tween.kill)
```

## Stop listening

`X.on_change` returns a `ReactiveListener`, like `X.sync`, and stops with its owner in the same way. If the callback uses [nothing from its node](./lifetime.md#_3-the-node-of-the-callback), pass the owner as the last argument: `X.on_change(source, callback, self)`.

To stop it yourself, keep the returned object. This one reacts once:

<!-- given: var score := X.state(0) -->
```gdscript
var first_points: ReactiveListener

func _ready():
	first_points = X.on_change(score, func():
		first_points.stop()
		$Tutorial.show())
```

Use a member variable for this. A lambda copies local variables when it is created, which is before `X.on_change()` has returned.

## Write to the source from the callback

A write that the callback makes to its own source does not call it again at once. If other code then reads the source, a later update can call it with the written value, even an update of an unrelated state. Otherwise the written value is not recorded, and the next call passes the value from the previous call as the old one.

Do not rely on either. To limit a value, do so where it is written, for example in a [property setter](./state.md#give-the-value-a-type).

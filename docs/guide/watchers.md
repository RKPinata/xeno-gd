# Watchers

A watcher calls a function when one particular value changes, and passes it the new and the old value.

```gdscript
var health := X.ref(100)

func _ready():
	X.watch(health, func(now, before):
		if now < before:
			$HurtSound.play())
```

The first argument is the source, the second is the callback. Nothing is called until the source changes for the first time.

## Choose between a watcher and an effect

An effect describes how something should look for the current state. A watcher reacts to an event: the moment a value changed.

| | `X.effect` | `X.watch` |
| --- | --- | --- |
| First call | Right away | On the first change |
| Runs again for | Everything it read | The source only |
| Receives | Nothing | The new and the old value |

Use an effect to set a label, a bar or a visibility. Use a watcher to play a sound, save the game, spawn a node or emit a signal, or when you need the old value.

The callback is not tracked. It can read any ref without depending on it, and effects created in it do not belong to the watcher. Such effects follow the usual [owner rules](./lifetime.md#the-three-owner-rules).

## Choose a source

The source is a ref, a computed or a function that reads some:

<!-- given: var health := X.ref(100) -->
<!-- given: var is_dead := X.computed(func(): return health.value <= 0) -->
<!-- given: func save_game(): pass -->
<!-- given: func show_low_health(_is_low): pass -->
```gdscript
X.watch(health, save_game)
X.watch(is_dead, func(dead): $Corpse.visible = dead)
X.watch(func(): return health.value < 20, show_low_health)
```

Pass the ref itself, not `health.value`, which is only a number.

A function source works like a [computed](./computed.md): the callback is called only when its result changes. In the last line, going from 15 to 10 health calls nothing.

To watch several values, return them in an array. It is a new array each time, so a change of any of them calls back:

<!-- given: var health := X.ref(100) -->
<!-- given: var max_health := X.ref(100) -->
```gdscript
X.watch(
	func(): return [health.value, max_health.value],
	func(now): $Label.text = "%d / %d" % now)
```

An array that was [changed in place](./refs.md#change-arrays-and-dictionaries) and announced with `X.trigger()` arrives as both the new and the old value, since it is the same array. This needs the ref itself as the source: a function that returns `items.value` has an unchanged result, so nothing is called. To compare sizes, watch the size: `func(): return items.value.size()`.

## Callback parameters

The callback may take the new and the old value, only the new one, or nothing. xeno looks at how many parameters it has and passes that many.

Optional parameters count. A method `func refresh(force = false)` receives the new value as `force`. Wrap it to avoid that: `func(): refresh()`.

A required third parameter is an error, because there is nothing to pass for it. Arguments that you add with `bind()` come after the ones from the watcher.

A callback that accepts any number of arguments reports that it takes none, so the watcher passes none. This applies to functions declared with only `...args` and to the `emit` of a signal. To emit a signal with the value, [wrap it in a lambda](./recipes.md#emit-a-godot-signal-when-a-value-changes): `func(now): health_changed.emit(now)`.

For a signal without parameters, `X.watch(is_dead, died.emit, false, self)` works. It needs `self`, because `died.emit` belongs to no node.

## Call the callback right away

Pass `true` as the third argument to also call the callback once immediately:

<!-- given: var level := X.ref(1) -->
```gdscript
X.watch(level, func(now, before):
	if before != null:
		$LevelUp.play()
	$Label.text = "Level %d" % now
, true)
```

There is no old value in that first call, so `before` is `null`.

::: warning
Do not give the old value a type here. `null` does not fit a parameter such as `before: int`, so the first call fails with an error and the callback does not run. Later calls work.
:::

## Clean up

As in an [effect](./effects.md#clean-up), the callback may return a `Callable`. It runs before the next call and when the watcher stops:

<!-- given: var target := X.ref("") -->
<!-- given: func show_marker(_name): pass -->
<!-- given: func hide_marker(_name): pass -->
```gdscript
X.watch(target, func(now):
	show_marker(now)
	return func(): hide_marker(now)
, true)
```

## Stop watching

A watcher is a `ReactiveEffect` and stops with its owner like any other. If the callback uses [nothing from its node](./lifetime.md#_3-the-node-of-the-callback), pass the owner as the fourth argument: `X.watch(source, callback, false, self)`.

To stop it yourself, keep the returned object. This watcher reacts once:

<!-- given: var score := X.ref(0) -->
```gdscript
var first_points: ReactiveEffect

func _ready():
	first_points = X.watch(score, func():
		first_points.stop()
		$Tutorial.show())
```

Use a member variable for this. A lambda copies local variables when it is created, which is before `X.watch()` has returned. For the same reason, this does not work with an immediate call.

## Write to the source from the callback

A write that the callback makes to its own source does not call it again at once. If other code then reads the source, a later update can call it with the written value, even an update of an unrelated ref. Otherwise the written value is not recorded, and the next call passes the value from the previous call as the old one.

Do not rely on either. To limit a value, do so where it is written, for example in a [property setter](./refs.md#give-the-value-a-type).

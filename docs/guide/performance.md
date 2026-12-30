# Performance

On the native core, a change costs about as much as a setter and a signal that you wire by hand. In pure GDScript it costs about 7 µs. Both suit interfaces and game state. A value that changes on every frame gains nothing from it.

## Next to plain Godot

A HUD shows 100 values, each in its own label, and one of them changes:

| | 20 labels | 100 labels | 500 labels |
| --- | --- | --- | --- |
| xeno, native core | 0.7 µs | 0.7 µs | 0.8 µs |
| A signal for each value, connected to its label | 0.7 µs | 0.7 µs | 0.8 µs |
| One signal, which writes every label again | 4 µs | 18 µs | 87 µs |
| xeno, pure GDScript | 7 µs | 7 µs | 8 µs |

With one signal for everything, the time grows with the HUD, because every label is written again. With xeno, only the label that reads the value is. In pure GDScript that pays off in a large HUD, but not in one with 20 labels.

## Measurements

| Operation | Native core | GDScript |
| --- | --- | --- |
| Read a state | 0.05 µs | 0.39 µs |
| Read a derived value that is up to date | 0.05 µs | 0.32 µs |
| Write to a state that nothing reads | 0.04 µs | 0.41 µs |
| Write to a state read by 1 listener | 0.25 µs | 6.5 µs |
| Write to a state read by 1 derived value, read by 1 listener | 0.45 µs | 11 µs |
| Write to a state read by 100 listeners | 20 µs | 420 µs |
| Write to a state at the start of a chain of 100 derived values, read by 1 listener | 20 µs | 380 µs |

By hand, a setter that emits a signal takes 0.35 µs with 1 function connected, and 12 µs with 100.

These are medians, with the cost of the loop subtracted. They include running the listeners and getters, each of which reads one value and does next to nothing with it. Your own code comes on top. The reads were measured outside listeners and getters.

The figures were measured with Godot 4.7.2 on a cloud machine with an Intel Xeon processor at 2.30 GHz. Godot ran as an editor build, which is also what you use when you run a project from the editor. Exported builds were not measured.

To measure on your own machine, clone the repository and run this in its root folder. It takes about ten seconds.

```sh
godot --headless --path . --import
godot --headless --path . -s res://tools/bench/bench.gd
godot --headless --path . -s res://tools/bench/hud.gd
```

## Lists

A panel shows 500 towers, sorted by level, with a row for each. In milliseconds:

| | By hand | All rows made again, native core | [`X.sync_each`](./lists.md), native core | `X.sync_each`, GDScript |
| --- | --- | --- | --- | --- |
| Upgrade a tower, which changes its text and its place | 4.1 | 56 | 1.6 | 8.1 |
| Add a tower | 3.3 | 55 | 0.5 | 0.5 |
| Sell a tower | 0.03 | 56 | 0.3 | 0.3 |
| Open the panel | 36 | 43 | 49 | 68 |

By hand means plain GDScript with signals. When a tower is added or upgraded, it puts all rows in order again.

An upgrade costs gold, and every row reads the gold to know whether its button is disabled. So an upgrade runs a listener in each of the 500 rows, which is most of its time with `X.sync_each`.

A row took 17 KB of memory by hand, 22 KB with `X.sync_each` on the native core, and 34 KB in GDScript.

This was measured with the same version and build of Godot, headless on a cloud machine. Drawing the rows and laying them out is not included. To measure it yourself, clone the repository and run this in its root folder. It takes about a minute, and also prints the times for 10 and 100 rows.

```sh
GODOT=/path/to/godot experiments/run.sh sync_each
```

It uses the version of xeno in `addons/xeno`, which is the GDScript one. For the native core, replace that folder first.

## What to expect in a frame

At 60 frames per second a frame lasts 16.7 ms. On the native core, a write that re-runs 100 small listeners takes 0.1% of it. In GDScript it takes 2.5%, which does not matter after a player action, but is a permanent cost on every frame.

Between writes, listeners and derived values take no processing time. xeno does nothing per frame.

## Keep per-frame values in plain variables

A value that changes on every frame, such as a position, a velocity or a timer, gains nothing from tracking. Keep it in a plain variable and use it in `_process`. Put the result in a state when it is something that changes now and then:

```gdscript
extends Node

var time_left := 60.0
var seconds_left := X.state(60)

func _ready():
	X.sync(func(): $Clock.text = str(seconds_left.value))

func _process(delta: float):
	time_left = maxf(time_left - delta, 0.0)
	seconds_left.value = ceili(time_left)
```

The write happens on every frame, but writing the same value again costs about as much as a read. The listener runs once per second.

## Read once before a loop

The times from here on are for the GDScript version.

Every `.value` is a tracked read, even if the same callback has read it before. In a loop, read it into a local variable first:

<!-- given: var damages := X.state([5, 8, 13]) -->
<!-- given: var armor := X.state(2) -->

```gdscript
var total := X.derived(func():
	var reduction: int = armor.value
	var sum := 0
	for damage in damages.value:
		sum += maxi(damage - reduction, 0)
	return sum
)
```

With 1,000 entries in `damages`, this getter took about 80 µs. With `armor.value` inside the loop, it took about 1,100 µs.

## Batch related writes

If a listener reads three states and you write to all of them, it runs three times. Inside `X.batch` it runs once. With a listener that adds up three numbers, that took 18 µs instead of 36 µs. The more a listener does, the closer the difference gets to a factor of three. See [Batching and tracking](./batching.md).

## Put a derived value in front of expensive listeners

If a listener depends on a value that changes less often than its source, let it read a derived value. The listener then runs only when the result differs. See [Derived values](./derived.md#an-unchanged-result-stops-the-update).

The listeners behind the derived value are still marked and checked on every write. A write that left the result unchanged took 270 µs with 100 listeners behind one derived value, compared with 530 µs when the 100 listeners read the state and ran. For listeners that do more than read a number, the saving is larger.

## Split large listeners

A listener re-runs as a whole. If one listener updates a health bar, a name and an inventory list, a change in health rebuilds the list too. Use one listener for each part that changes on its own. For the list, use [`X.sync_each`](./lists.md), with an `X.sync` in each row.

The same goes for what you work out from a list. A derived value that sums the array in a state goes through all of it after each change, which took about 45 µs for 1,000 numbers. If you hold a large collection of items that change one at a time, give each item its own states and its own listener.

## Memory

A state took about 1.3 KB in the same editor build, and a derived value that reads one state about 3.7 KB. For a large grid or thousands of entities, use one state that holds an array and announce changes with [`X.mark_changed`](./state.md#change-arrays-and-dictionaries), or do not use states at all.

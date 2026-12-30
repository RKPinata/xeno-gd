# Performance

Re-running a listener or a derived value costs several microseconds on top of the work it does, and reading a value costs about half a microsecond, or one microsecond inside a listener or a getter. That suits interfaces and game state. It does not suit work on hundreds of entities every frame.

## Measurements

| Operation | Time |
| --- | --- |
| Read a plain member variable | 0.02 µs |
| Call a plain method that returns it | 0.1 µs |
| Read a state | 0.5 µs |
| Read a derived value that is up to date | 0.4 µs |
| Write to a state that nothing reads | 0.5 µs |
| Write to a state read by 1 listener | 8 µs |
| Write to a state read by 1 derived value, read by 1 listener | 13 µs |
| Write to a state read by 100 listeners | 520 µs |
| Write to a state at the start of a chain of 100 derived values, read by 1 listener | 480 µs |

These are rounded medians, with the cost of the loop subtracted. They include running the listeners and getters, each of which reads one value and does next to nothing with it. Your own code comes on top. The reads were measured outside listeners and getters. Inside, where they are tracked, they take about twice as long.

The figures were measured with Godot 4.7.2 on a cloud machine with an Intel Xeon processor at 2.10 GHz. Repeated runs differed by up to a quarter for the short operations. Godot ran as an editor build, which is also what you use when you run a project from the editor. Exported builds were not measured.

To measure on your own machine, clone the repository and run this in its root folder. It takes about ten seconds.

```sh
godot --headless --path . --import
godot --headless --path . -s res://tools/bench/bench.gd
```

## What to expect in a frame

At 60 frames per second a frame lasts 16.7 ms. By the figures above, a write that re-runs 100 small listeners takes about 0.5 ms, or 3% of it. That does not matter after a player action. On every frame it is a permanent cost, and 1,000 such listeners take about a third of the frame before doing anything useful.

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

A listener re-runs as a whole. If one listener updates a health bar, a name and an inventory list, a change in health rebuilds the list too. Use one listener for each part that changes on its own.

The same goes for lists. A derived value that sums the array in a state goes through all of it after each change, which took about 45 µs for 1,000 numbers. If you hold a large collection of items that change one at a time, give each item its own states and its own listener.

## Memory

A state took about 1.3 KB in the same editor build, and a derived value that reads one state about 3.7 KB. For a large grid or thousands of entities, use one state that holds an array and announce changes with [`X.mark_changed`](./state.md#change-arrays-and-dictionaries), or do not use states at all.

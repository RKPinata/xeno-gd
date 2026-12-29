# Performance

Re-running an effect or a computed costs several microseconds on top of the work it does, and reading a value costs about half a microsecond, or one microsecond inside an effect or a getter. That suits interfaces and game state. It does not suit work on hundreds of entities every frame.

## Measurements

| Operation | Time |
| --- | --- |
| Read a plain member variable | 0.02 µs |
| Call a plain method that returns it | 0.1 µs |
| Read a ref | 0.5 µs |
| Read a computed that is up to date | 0.4 µs |
| Write to a ref that nothing reads | 0.5 µs |
| Write to a ref read by 1 effect | 8 µs |
| Write to a ref read by 1 computed, read by 1 effect | 13 µs |
| Write to a ref read by 100 effects | 520 µs |
| Write to a ref at the start of a chain of 100 computeds, read by 1 effect | 480 µs |

These are rounded medians, with the cost of the loop subtracted. They include running the effects and getters, each of which reads one value and does next to nothing with it. Your own code comes on top. The reads were measured outside effects and getters. Inside, where they are tracked, they take about twice as long.

The figures were measured with Godot 4.7.2 on a cloud machine with an Intel Xeon processor at 2.10 GHz. Repeated runs differed by up to a quarter for the short operations. Godot ran as an editor build, which is also what you use when you run a project from the editor. Exported builds were not measured.

To measure on your own machine, clone the repository and run this in its root folder. It takes about ten seconds.

```sh
godot --headless --path . --import
godot --headless --path . -s res://tools/bench/bench.gd
```

## What to expect in a frame

At 60 frames per second a frame lasts 16.7 ms. By the figures above, a write that re-runs 100 small effects takes about 0.5 ms, or 3% of it. That does not matter after a player action. On every frame it is a permanent cost, and 1,000 such effects take about a third of the frame before doing anything useful.

Between writes, effects and computeds take no processing time. xeno does nothing per frame.

## Keep per-frame values in plain variables

A value that changes on every frame, such as a position, a velocity or a timer, gains nothing from tracking. Keep it in a plain variable and use it in `_process`. Put the result in a ref when it is something that changes now and then:

```gdscript
extends Node

var time_left := 60.0
var seconds_left := X.ref(60)

func _ready():
	X.effect(func(): $Clock.text = str(seconds_left.value))

func _process(delta: float):
	time_left = maxf(time_left - delta, 0.0)
	seconds_left.value = ceili(time_left)
```

The write happens on every frame, but writing the same value again costs about as much as a read. The effect runs once per second.

## Read once before a loop

Every `.value` is a tracked read, even if the same callback has read it before. In a loop, read it into a local variable first:

<!-- given: var damages := X.ref([5, 8, 13]) -->
<!-- given: var armor := X.ref(2) -->

```gdscript
var total := X.computed(func():
	var reduction: int = armor.value
	var sum := 0
	for damage in damages.value:
		sum += maxi(damage - reduction, 0)
	return sum
)
```

With 1,000 entries in `damages`, this getter took about 80 µs. With `armor.value` inside the loop, it took about 1,100 µs.

## Batch related writes

If an effect reads three refs and you write to all of them, it runs three times. Inside `X.batch` it runs once. With an effect that adds up three numbers, that took 18 µs instead of 36 µs. The more an effect does, the closer the difference gets to a factor of three. See [Batching and tracking](./batching.md).

## Put a computed in front of expensive effects

If an effect depends on a value that changes less often than its source, let it read a computed. The effect then runs only when the result differs. See [Computed values](./computed.md#an-unchanged-result-stops-the-update).

The effects behind the computed are still marked and checked on every write. A write that left the result unchanged took 270 µs with 100 effects behind one computed, compared with 530 µs when the 100 effects read the ref and ran. For effects that do more than read a number, the saving is larger.

## Split large effects

An effect re-runs as a whole. If one effect updates a health bar, a name and an inventory list, a change in health rebuilds the list too. Use one effect for each part that changes on its own.

The same goes for lists. A computed that sums the array in a ref goes through all of it after each change, which took about 45 µs for 1,000 numbers. If you hold a large collection of items that change one at a time, give each item its own refs and its own effect.

## Memory

A ref took about 1.3 KB in the same editor build, and a computed that reads one ref about 3.7 KB. For a large grid or thousands of entities, use one ref that holds an array and announce changes with [`X.trigger`](./refs.md#change-arrays-and-dictionaries), or do not use refs at all.

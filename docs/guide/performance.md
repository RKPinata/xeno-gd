# Performance

What does it cost to let xeno run your listeners? A change costs about as much as a setter and a signal that you write yourself. That suits interfaces and game state. The exception is a value that changes on every frame, which [gains nothing from xeno](#keep-per-frame-values-in-plain-variables).

This page starts with the measurements. If you already have an update that takes too long, you can skip to [Optimizations](#optimizations).

## Next to Plain Godot

A HUD shows 100 values, each in its own label, and one of them changes. In plain Godot, we could do this in two ways. Each value can have a signal of its own that is connected to its label, or the whole HUD can share one signal, which writes every label again. Here is how long one change takes, also for a smaller and a larger HUD:

| | 20 labels | 100 labels | 500 labels |
| --- | --- | --- | --- |
| xeno | 0.7 µs | 0.7 µs | 0.8 µs |
| A signal for each value, connected to its label | 0.7 µs | 0.7 µs | 0.8 µs |
| One signal, which writes every label again | 4 µs | 18 µs | 87 µs |

With one signal for everything, the time grows with the HUD, because whenever any value changes, **every** label is written again. With xeno, only the label that reads the value is.

## Measurements

To estimate what your own states and listeners will cost, you can look up the basic operations:

| Operation | Time |
| --- | --- |
| Read a state | 0.05 µs |
| Read a derived value that is up to date | 0.05 µs |
| Write to a state that nothing reads | 0.04 µs |
| Write to a state read by 1 listener | 0.25 µs |
| Write to a state read by 1 derived value, read by 1 listener | 0.45 µs |
| Write to a state read by 100 listeners | 20 µs |
| Write to a state at the start of a chain of 100 derived values, read by 1 listener | 20 µs |

The time of a write depends mostly on how many listeners and getters it runs. By hand, it is similar: a setter that emits a signal takes 0.35 µs with 1 function connected, and 12 µs with 100.

These are medians, with the cost of the loop subtracted. They include running the listeners and getters, each of which reads one value and does next to nothing with it, so your own code comes on top. The reads were measured outside listeners and getters.

The figures were measured with Godot 4.7.2 on a cloud machine with an Intel Xeon processor at 2.30 GHz. Godot ran as an editor build, which is also what you use when you run a project from the editor. Exported builds were not measured.

To measure on your own machine, clone the repository, unpack [`xeno.zip`](https://github.com/RKPinata/xeno-gd/releases/latest/download/xeno.zip) in its root folder, and run this there. It takes about ten seconds:

```sh
godot --headless --path . --import
godot --headless --path . -s res://tools/bench/bench.gd
godot --headless --path . -s res://tools/bench/hud.gd
```

## What to Expect in a Frame

To judge these numbers, compare them with the length of a frame, which is 16.7 ms at 60 frames per second. A write that re-runs 100 small listeners takes 0.1% of that. After a player action, this does not matter. If the write happens on every frame, however, it is a permanent cost, and what your listeners do comes on top.

Between writes, listeners and derived values take no processing time. xeno does nothing per frame.

## Lists

Imagine a panel that shows 500 towers, sorted by level, with a row for each. A row has a button that upgrades its tower, and the button is disabled when the player has too little gold. We could make all rows again whenever something changes. While this works, the problem is that upgrading **one** tower then builds 500 rows. [`X.sync_each`](./lists.md) avoids this by keeping the row of every item that stays in the list. Here is the difference in milliseconds, where "by hand" means plain GDScript with signals:

| | By hand | All rows made again | [`X.sync_each`](./lists.md) |
| --- | --- | --- | --- |
| Upgrade a tower, which changes its text and its place | 4.1 | 56 | 1.6 |
| Add a tower | 3.3 | 55 | 0.5 |
| Sell a tower | 0.03 | 56 | 0.3 |
| Open the panel | 36 | 43 | 49 |

With all rows made again, upgrading, adding, or selling a tower takes more than three frames at 60 frames per second, even though a sale only has to remove one row.

When a tower is added or upgraded, the version by hand puts all rows in order again, while `X.sync_each` only puts the row of that tower in its place.

An upgrade costs gold, and every row reads the gold for its button. So an upgrade runs a listener in each of the 500 rows, which is most of its time with `X.sync_each`.

However, opening the panel takes longer than by hand, and each row needs more memory. A row took 17 KB by hand, and 22 KB with `X.sync_each`.

This was measured with the same version and build of Godot, headless on a cloud machine. Drawing the rows and laying them out is not included. To measure it yourself, set up the repository as above and run this in its root folder. It takes about a minute, and also prints the times for 10 and 100 rows:

```sh
GODOT=/path/to/godot experiments/run.sh sync_each
```

## Optimizations

An update takes a long time when it runs many listeners, or when a listener or getter does a lot of work. The following sections show how to avoid both. Their times were measured with the same build of Godot, on an Intel Xeon processor at 2.10 GHz.

### Keep Per-Frame Values in Plain Variables

Suppose we want to show a countdown in whole seconds. We could keep the remaining time in a state:

```gdscript
extends Node

var time_left := X.state(60.0)

func _ready():
	X.sync(func(): $Clock.text = str(ceili(time_left.value)))

func _process(delta: float):
	time_left.value = maxf(time_left.value - delta, 0.0)
```

This works, but the listener runs on every frame, although the text changes only once per second. xeno saves work by running a listener only when something it read has changed. A value that changes on every frame, such as a position, a velocity, or a timer, therefore gains nothing from tracking.

Instead, keep it in a plain variable and use it in `_process`. Put the result in a state when it is something that changes now and then:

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

The write still happens on every frame, but writing the same value again costs about as much as a read. The listener now runs once per second.

### Read Once Before a Loop

Every `.value` is a tracked read, even if the same callback has read it before. In a loop, the same read is repeated for every entry. To avoid this, read the value into a local variable first:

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

With 1,000 entries in `damages`, this getter took 66 µs. With `armor.value` inside the loop, it took 132 µs.

### Batch Related Writes

If a listener reads three states and you write to all of them, it runs three times, although only the last run shows the final result. Inside [`X.batch`](./batching.md), it runs once.

With a listener that only adds up three numbers, this hardly matters: the batch took 1.9 µs, and the separate writes 2.2 µs. The more a listener does, the closer the difference gets to a factor of three.

### Put a Derived Value in Front of Expensive Listeners

Sometimes a listener depends on a value that changes less often than its source. For example, if 100 listeners check whether `health.value <= 0`, all of them run on every hit, even though the player is still alive. If they read a [derived value](./derived.md#an-unchanged-result-stops-the-update) instead, they run only when the result differs.

The writes in between are not free: the listeners behind the derived value are still marked and checked on every write. However, that takes little time. A write that left the result unchanged took 1.7 µs with 100 listeners behind one derived value, compared with 27 µs when the 100 listeners read the state and ran. For listeners that do more than read a number, the saving is larger.

### Split Large Listeners

A listener re-runs as a whole. Consider one that updates a health bar, a name, and an inventory list:

<!-- given: var health := X.state(100) -->
<!-- given: var title := X.state("Ada") -->
<!-- given: var items := X.state([]) -->
<!-- given: func rebuild_list(_items): pass -->
```gdscript
X.sync(func():
	$Health.value = health.value
	$Title.text = title.value
	rebuild_list(items.value))
```

Here, a change in health rebuilds the list too. Instead, use one listener for each part that changes on its own. For the list, use [`X.sync_each`](./lists.md), with an `X.sync` in each row:

<!-- given: var health := X.state(100) -->
<!-- given: var title := X.state("Ada") -->
<!-- given: var items := X.state([]) -->
<!-- given: func make_row(_item): pass -->
```gdscript
X.sync(func(): $Health.value = health.value)
X.sync(func(): $Title.text = title.value)
X.sync_each(items, $Items, make_row)
```

The same goes for what you compute from a list. A derived value that sums the array in a state goes through all of it after each change, which took 44 µs for 1,000 numbers. If you hold a large collection of items that change one at a time, give each item its own states and its own listener.

## Memory

States for each item, as in the section above, save time but cost memory. In the same editor build, a state took about 0.4 KB of Godot's memory, and a derived value that reads one state about 0.6 KB. What xeno's core keeps for each comes on top. For a large grid or thousands of entities, this adds up. In that case, use one state that holds an array and announce changes with [`X.mark_changed`](./state.md#change-arrays-and-dictionaries), or do not use states at all.

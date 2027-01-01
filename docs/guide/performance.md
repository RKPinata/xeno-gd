# Performance

Writing to a state costs about as much as a setter and a signal that you write yourself. That is fast enough for interfaces and game state. A value that changes every frame [gains nothing from xeno](#keep-per-frame-values-in-plain-variables).

If you already have an update that is too slow, go to [Optimizations](#optimizations).

## Next to Plain Godot

A HUD shows 100 values, each in its own label, and one of them changes. This is how long the update takes, also with 20 and with 500 labels:

| | 20 labels | 100 labels | 500 labels |
| --- | --- | --- | --- |
| xeno | 0.7 µs | 0.7 µs | 0.8 µs |
| A signal for each value, connected to its label | 0.7 µs | 0.7 µs | 0.8 µs |
| One signal, which writes every label again | 4 µs | 18 µs | 87 µs |

xeno and a signal for each value only write the label that changed, so the size of the HUD makes almost no difference. In the last row, every label is written each time, so a larger HUD takes longer.

You can also use one signal that says which value changed. This was measured later, on another machine. With 100 labels, one change took:

- 1.20 µs with one signal that says which value changed
- 1.25 µs with a signal for each value
- 1.33 µs with xeno

So xeno is about as fast as signals that update one label. These times are for setting the text. Godot lays out and draws it later in the frame, which takes longer than any of them.

## Measurements

Use this table to estimate what your own states and effects will cost:

| Operation | Time |
| --- | --- |
| Read a state | 0.05 µs |
| Read a derived value that is up to date | 0.05 µs |
| Write to a state that nothing reads | 0.04 µs |
| Write to a state read by 1 effect | 0.25 µs |
| Write to a state read by 1 derived value, read by 1 effect | 0.45 µs |
| Write to a state read by 100 effects | 20 µs |
| Write to a state at the start of a chain of 100 derived values, read by 1 effect | 20 µs |

The time of a write depends mostly on how many effects and getters it runs. The same is true for signals: a setter that emits one takes 0.35 µs with 1 function connected, and 12 µs with 100.

Each time is a median, without the cost of the loop around it. It includes running the effects and getters, which only read one value and do almost nothing with it. What your own code does comes on top. The reads were measured outside effects and getters.

All of this was measured with Godot 4.7.2 on a cloud machine with an Intel Xeon processor at 2.30 GHz. It was an editor build of Godot, which is also what runs when you play your project from the editor. Exported builds were not measured.

To measure on your own machine, clone the repository, unpack [`xeno.zip`](https://github.com/RKPinata/xeno-gd/releases/latest/download/xeno.zip) in its root folder, and run this there. It takes about ten seconds:

```sh
godot --headless --path . --import
godot --headless --path . -s res://tools/bench/bench.gd
godot --headless --path . -s res://tools/bench/hud.gd
```

## What to Expect in a Frame

At 60 frames per second, a frame is 16.7 ms long. A write that runs 100 small effects takes 0.1% of that. After a player action, that doesn't matter. If you write every frame, it takes that much of every frame, and what your effects do comes on top.

Between writes, effects and derived values take no time. xeno does nothing per frame, except in debug builds: there, `X.each` looks at its list every frame, to warn you about a change inside the array that xeno didn't see.

## Lists

A panel shows 500 towers, sorted by level, with a row for each. Each row has a button that upgrades its tower. The button is disabled when the player has too little gold.

The table compares three ways to write this panel. "By hand" is plain GDScript with signals. It keeps its rows, and adds or frees one when a tower is added or sold. "All rows made again" frees every row and makes new ones after each change. [`X.each`](./lists.md) keeps the row of every tower that stays in the list. Times are in milliseconds:

| | By hand | All rows made again | [`X.each`](./lists.md) |
| --- | --- | --- | --- |
| Upgrade a tower, which changes its text and its place | 3.3 | 46 | 2.1 |
| Add a tower | 2.6 | 45 | 1.1 |
| Sell a tower | 0.02 | 46 | 1.0 |
| Open the panel | 31 | 34 | 36 |

Making all rows again takes almost three frames at 60 frames per second, even for a sale, where only one row has to go.

The first and the last column don't sort in the same way. The version by hand uses `sort_custom`, and the list for `X.each` is sorted [by keys that are read once](./lists.md#sort-and-filter). When `X.each` also used `sort_custom`, an upgrade took 4.1 ms. When both use the keys, the version by hand is faster. On another machine, an upgrade then took 1.8 ms by hand, 2.8 ms with `X.each`, and 62 ms with all rows made again.

Selling is much faster by hand, because that version only sorts when a tower is added or upgraded. With `X.each`, the sorted list is a derived value, which is worked out again after each change. When you add or sell a tower, this takes most of the time.

An upgrade costs gold, and every row reads the gold for its button. So an upgrade also runs an effect in each of the 500 rows.

Opening the panel takes a little longer than by hand. Each row also needs more memory: 17 KB by hand, and 20 KB with `X.each`.

This was measured with the same version and build of Godot, headless on a cloud machine. Drawing the rows and laying them out is not included. To measure it yourself, set up the repository as above and run this in its root folder. It takes about a minute, and also prints the times for 10 and 100 rows:

```sh
GODOT=/path/to/godot experiments/run.sh each
```

## Optimizations

An update is slow when it runs many effects, or when an effect or getter does a lot of work. The times below were measured with the same build of Godot, on an Intel Xeon processor at 2.10 GHz.

### Keep Per-Frame Values in Plain Variables

This countdown shows whole seconds, and keeps the time left in a state:

```gdscript
extends Node

var time_left := X.state(60.0)

func _ready():
	X.effect(
		func(): $Clock.text = str(ceili(time_left.value))
	)

func _process(delta: float):
	time_left.value = maxf(time_left.value - delta, 0.0)
```

It works, but the effect runs every frame, and the text only changes once per second. xeno saves work by only running an effect when a value has changed. A value that changes every frame, such as a position, a velocity, or a timer, gains nothing from xeno.

Keep the time in a plain variable instead. Only put the seconds in a state, because they change now and then:

```gdscript
extends Node

var time_left := 60.0
var seconds_left := X.state(60)

func _ready():
	X.effect(
		func(): $Clock.text = str(seconds_left.value)
	)

func _process(delta: float):
	time_left = maxf(time_left - delta, 0.0)
	seconds_left.value = ceili(time_left)
```

This still writes to the state every frame, but writing the same value again costs about as much as a read. The effect now runs once per second.

### Read Once Before a Loop

In an effect or a getter, xeno tracks every `.value` that you read, even if the same function has read it before. In a loop, that work is repeated for every entry. Read the value into a local variable before the loop:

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

If an effect reads three states and you write to all of them, it runs three times. Only the last run shows the final result. Inside [`X.batch`](./batching.md), it runs once.

For a small effect, this hardly matters. With one that only adds up three numbers, the batch took 1.9 µs, and the separate writes took 2.2 µs. The more an effect does, the closer the batch gets to being three times as fast.

### Put a Derived Value in Front of Expensive Effects

If 100 effects check `health.value <= 0`, all of them run on every hit, even if the player survives it. Put the check in a [derived value](./derived.md#an-unchanged-result-stops-the-update), and read that in the effects. They then only run when the result changes.

On every write, xeno still has to mark and check the effects behind the derived value, but that takes little time. A write that left the result unchanged took 1.7 µs with 100 effects behind one derived value. When the 100 effects read the state and ran, it took 27 µs. If your effects do more than read a number, you save more.

### Split Large Effects

When an effect runs again, all of it runs. This one updates a health bar, a name, and an inventory list:

<!-- given: var health := X.state(100) -->
<!-- given: var title := X.state("Ada") -->
<!-- given: var items := X.state([]) -->
<!-- given: func rebuild_list(_items): pass -->
```gdscript
X.effect(func():
	$Health.value = health.value
	$Title.text = title.value
	rebuild_list(items.value))
```

Each time the health changes, the list is made again too. Use one effect for each part that changes on its own. For the list, use [`X.each`](./lists.md), with an `X.effect` in each row:

<!-- given: var health := X.state(100) -->
<!-- given: var title := X.state("Ada") -->
<!-- given: var items := X.state([]) -->
<!-- given: func make_row(_item): pass -->
```gdscript
X.effect(
	func(): $Health.value = health.value
)
X.effect(
	func(): $Title.text = title.value
)
X.each(items, $Items, make_row)
```

A derived value that adds up an array also goes through all of it after each change. That took 44 µs for 1,000 numbers. If you have many items that change one at a time, give each item its own states and its own effect.

## Memory

States for each item save time, but they take memory. In the same editor build, a state took about 0.4 KB of Godot's memory, and a derived value that reads one state about 0.6 KB. xeno's core needs some more for each. For a large grid or thousands of entities, this adds up. For those, use one state that holds an array and call [`X.mark_changed`](./state.md#change-arrays-and-dictionaries) after you change it, or use no state at all.

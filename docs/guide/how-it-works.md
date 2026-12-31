# How It Works

You never tell xeno what depends on what. You read a value in a function, and the function runs again when the value changes.

You don't need to know how that works to use xeno. It helps when you want to find out why an effect ran, or why it didn't.

## Links

When an effect reads a state, xeno stores a **link** between the two. Derived values have links too: to the values that they read, and to whatever reads them. The states, derived values, and effects, with the links between them, form the **graph**.

Links are made while your code runs. When an effect or a getter runs, xeno remembers it as the **active subscriber**. If you read a `.value` during that time, you get the value, and xeno adds a link between what you read and the active subscriber. When no effect or getter is running, you only get the value.

Here is an example:

```gdscript
extends Control

var width := X.state(4)
var height := X.state(3)
var area := X.derived(
	func(): return width.value * height.value
)
var perimeter := X.derived(
	func(): return 2 * (width.value + height.value)
)

func _ready():
	X.effect(
		func(): $Info.text = "%d, %d" % [area.value, perimeter.value]
	)
```

The effect runs and reads `area`. Nothing has read `area` before, so its getter runs now, and reads `width` and `height`. The same happens for `perimeter`. After this first run, there are six links: two into `area`, two into `perimeter`, and two into the effect.

There are two ways from `width` to the effect, one through `area` and one through `perimeter`. This shape is a **diamond**. When `width` changes, the effect should run once, and it should never show the new area next to the old perimeter.

To get this right, xeno updates the graph in two steps. In the **push** step, it marks everything that may be out of date. In the **pull** step, it runs what has to run. Press a button in the diagram to write to one of the states. The marks spread first, before any value is worked out again:

<ReactiveGraph scenario="diamond"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

## Push: Mark What May Be Stale

When you write to a state, xeno first compares the new value with the old one. If they are the same, nothing else happens.

If they are different, xeno follows the links from the state to every derived value and effect that depends on it, directly or through others. It marks each of them as possibly **stale**, which means out of date, and puts the effects in a queue. None of your code runs during this step, so no getter or effect can see a half-updated graph.

After `width.value = 5`, xeno gets to the effect twice: through `area`, and then through `perimeter`. The second time, the effect is already marked, so xeno skips it, and the effect is in the queue only once.

Derived values are marked, but they don't go in the queue. If nothing reads a derived value, it stays marked, and its getter doesn't run, no matter how often you write to the state.

## Pull: Run What Has to Run

Next, xeno takes the effects from the queue one by one.

A mark only means that something may have changed. So before xeno runs an effect, it checks each value that the effect read last time, in the order it read them. If one of them is a marked derived value, xeno first checks what that one read, and runs its getter if something changed. As soon as one value turns out to be different, xeno stops checking and runs the effect.

You can see this if you add a `print` to each function of the script above. `width.value = 5` then prints:

```text
area: 15
effect starts
perimeter: 16
effect ends
```

`area` changed, so the effect has to run, and xeno doesn't check `perimeter`. The getter of `perimeter` runs later, when the effect reads it. xeno always brings a marked derived value up to date before you get its value, so the effect never sees a new `area` with an old `perimeter`.

All of this happens during the write. When your next line of code runs, the queue is empty. In a [batch](./batching.md), writes only do the push step. The pull step waits for the end of the batch.

## Equality Cut-Off

If everything that an effect read still has the same value, the effect doesn't run, and xeno removes its mark.

For example, this swaps the width and the height. Both states change, but the area and the perimeter stay the same:

<!-- given: var width := X.state(4) -->
<!-- given: var height := X.state(3) -->

```gdscript
X.batch(func():
	var old_width: int = width.value
	width.value = height.value
	height.value = old_width
)
```

Both getters run once and return what they returned before, so the effect doesn't run. Derived values that read other derived values work the same way: a getter only runs if something it read has changed.

[Derived Values](./derived.md#an-unchanged-result-stops-the-update) shows how to use this, and [State](./state.md#what-counts-as-a-change) shows when two values count as the same.

## Why an Effect Runs Once per Write

An effect is only in the queue once, and it only runs after everything is marked. So an effect:

- runs at most once per write or batch
- only sees values that are up to date
- doesn't run if nothing it read has changed

This is true as long as no effect writes to a state. If an effect does, both steps start again for that write, and effects that read that state may run more than once. See [Write to a State from an Effect](./effect.md#write-to-a-state-from-an-effect).

## How Links Follow the Latest Run

An effect only depends on [what its latest run read](./effect.md#dependencies-follow-the-latest-run). So xeno updates the links on every run.

While the function runs, xeno goes through the links from the last run, one by one. If the function reads the same thing as last time, xeno keeps the link. If it reads something else, xeno adds a new link. After the run, it removes the links that were not used again. If a function reads the same things in the same order as last time, there are no new links at all.

A state that nothing reads has no links, so a write to it marks nothing.

## Where to Find It in the Source

These are the main files in the [repository](https://github.com/RKPinata/xeno-gd):

- `native/graph.blood` holds the graph. `propagate` is the push step. `link` and `cut` add and remove links.
- `native/engine.blood` runs getters, effects, and cleanups. `check_dirty` is the pull step, and `flush` goes through the queue.
- `addons/xeno/reactive_runtime.gd` decides which node owns which effect.
- `addons/xeno/reactive_each.gd` makes `X.each` out of effects and scopes.

The first two are written in [Blood](https://github.com/anomalyco/blood), a language that compiles to native code. The [README of the core](https://github.com/RKPinata/xeno-gd/tree/main/native) lists the other files.

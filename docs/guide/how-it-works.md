# How It Works

You never tell xeno what depends on what. You read a value in a function, and the function runs again when the value changes. This page explains how xeno finds that out, and why listeners run when they do.

You don't need this page to use xeno. It is here for when you are curious, or when you want to know why a listener ran, or didn't.

## Links

Internally, xeno keeps a graph of what reads what. It consists of states, derived values, and listeners, joined by **links**. A link says that one of them reads another.

You do not create links yourself. While a listener or a getter runs, xeno remembers it as the **active subscriber**. Reading `.value` then does two things: it returns the value, and it links the state or derived value to that subscriber. When nothing is running, a read only returns the value.

Let's take this script as an example:

```gdscript
extends Control

var width := X.state(4)
var height := X.state(3)
var area := X.derived(func(): return width.value * height.value)
var perimeter := X.derived(func(): return 2 * (width.value + height.value))

func _ready():
	X.sync(func(): $Info.text = "%d, %d" % [area.value, perimeter.value])
```

When the listener runs, it reads `area`. This is the first time that anyone asks for `area`, so its getter runs, and reads `width` and `height`. The same happens for `perimeter`. After that first run there are six links: two into `area`, two into `perimeter`, and two into the listener.

`width` reaches the listener by two routes, once through `area` and once through `perimeter`. This shape is known as a **diamond**, and it is where simpler approaches go wrong. If `width` changes, does the listener run twice? Could it see the new area next to the old perimeter?

To avoid both, xeno updates the graph in two phases. This approach is called **push-pull**. Press a button in the diagram to write to one of the states, and watch the marks spread before anything is computed again:

<ReactiveGraph scenario="diamond"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

## Push: Mark What May Be Stale

A write to a state first compares the new value with the old one. If they are the same, nothing else happens.

Otherwise xeno follows the links from the state to everything downstream. It marks each derived value and listener as possibly stale, and puts the listeners in a queue. This is the push phase. It runs none of your code, so no getter or listener can see a half-updated graph.

What about the listener that can be reached by two routes? After `width.value = 5`, xeno arrives at it through `area`, and again through `perimeter`. But a derived value or listener that is already marked is not visited again, so the listener is queued only once.

Derived values are marked, but not queued. This is what makes them lazy: if nothing reads a derived value, it stays marked, and its getter does not run however many writes follow.

## Pull: Run What Has to Run

Next, xeno takes the listeners from the queue one by one. This is the pull phase.

"Possibly stale" is not enough reason to run a listener. So xeno first goes through what the listener read last time, in the same order, and brings each entry up to date. A marked derived value does the same with its own dependencies first. As soon as one entry turns out to have a different value, the listener runs.

We can watch this happen by adding a `print` to each callback of the script above. `width.value = 5` then gives this order:

```text
area: 15
listener starts
perimeter: 16
listener ends
```

`area` changed, which settles that the listener must run, so xeno doesn't check any further. `perimeter` is computed when the listener reads it. Because reading a marked derived value always brings it up to date first, the listener never combines a new `area` with an old `perimeter`.

The queue is empty when the write returns. In a [batch](./batching.md), writes only mark, and the pull phase waits for the end of the batch.

## Equality Cut-Off

But what if every dependency of a listener turns out to have the same value as before? In that case the listener does not run, and its mark is cleared.

For example, swapping the two sides changes both states, but neither the area nor the perimeter:

<!-- given: var width := X.state(4) -->
<!-- given: var height := X.state(3) -->

```gdscript
X.batch(func():
	var old_width: int = width.value
	width.value = height.value
	height.value = old_width
)
```

Both getters run once and return what they returned before, so the listener stays idle. The same check applies between derived values: a getter runs only if something it read has changed.

[Derived Values](./derived.md#an-unchanged-result-stops-the-update) shows how to make use of this, and [State](./state.md#what-counts-as-a-change) explains when two values count as the same.

## Why a Listener Runs Once per Write

Together, the two phases guarantee that a listener runs at most once per write or batch, sees only current values, and does not run if nothing it read has changed. This holds as long as no listener writes to a state itself.

Compare this with running listeners directly during the push phase. The listener above would run once for `area` and once for `perimeter`, and the first of those runs could show a mix of old and new values.

A listener that does write to a state starts a new round of both phases, so listeners that read that state may run more than once. This is discussed in more detail in [Write to a State from a Listener](./sync.md#write-to-a-state-from-a-listener).

## How Links Follow the Latest Run

As covered in [Sync](./sync.md#dependencies-follow-the-latest-run), a listener depends only on what its latest run read, so links have to be brought up to date on every run.

xeno does this by walking through the links of the previous run while the callback reads. A read that matches the next link reuses it, and a different read adds a new one. Links that were not read again are removed at the end. If a callback reads the same things in the same order as last time, the new run creates no links at all.

Writing to a state that has no links marks nothing.

## Where to Find It in the Source

If you would like to read the code, these are the files to look at in the [repository](https://github.com/RKPinata/xeno-gd):

- `native/graph.blood` holds the graph and the algorithm. `propagate` is the push phase, and `link` and `cut` maintain the links.
- `native/engine.blood` runs getters, callbacks, and cleanups. `check_dirty` is the pull phase, and `flush` goes through the queue.
- `addons/xeno/reactive_runtime.gd` decides which node owns which listener.
- `addons/xeno/reactive_each.gd` makes `X.sync_each` out of listeners and scopes.

The first two are written in [Blood](https://github.com/anomalyco/blood), a language that compiles to native code. The [README of the core](https://github.com/RKPinata/xeno-gd/tree/main/native) lists the other files.

# How it works

xeno keeps a graph of what reads what. A write marks everything that may be affected, then each marked listener checks whether it has to run. This is called push-pull. You do not need this page to use xeno; it explains why listeners run when they do.

## Links

The graph consists of states, derived values and listeners, joined by links. A link says that one of them reads another.

You do not create links yourself. While a listener or a getter runs, xeno remembers it as the active subscriber. Reading `.value` returns the value and links the state or derived value to that subscriber. When nothing is running, a read only returns the value.

Take this script:

```gdscript
extends Control

var width := X.state(4)
var height := X.state(3)
var area := X.derived(func(): return width.value * height.value)
var perimeter := X.derived(func(): return 2 * (width.value + height.value))

func _ready():
	X.sync(func(): $Info.text = "%d, %d" % [area.value, perimeter.value])
```

The listener reads `area`, whose getter then runs for the first time and reads `width` and `height`. The same happens for `perimeter`. After that first run there are six links: two into `area`, two into `perimeter` and two into the listener. This shape, where one source reaches the same listener by two routes, is known as a diamond.

Press a button to write to one of the states, and watch the marks spread before anything is recomputed.

<ReactiveGraph scenario="diamond"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

## Push: mark what may be stale

A write to a state first compares the new value with the old one. If they are the same, nothing else happens.

Otherwise xeno follows the links from the state to everything downstream. It marks each derived value and listener as possibly stale and puts the listeners in a queue. This is the push phase. It runs none of your code, so no getter or listener can see a half-updated graph.

A derived value or listener that is already marked is not visited again. After `width.value = 5`, the listener is reached through `area` and again through `perimeter`, but it is queued once.

Derived values are not queued. A marked derived value that nothing reads stays marked, and its getter does not run however many writes follow.

## Pull: run what has to run

Next, xeno takes the listeners from the queue one by one. This is the pull phase. "Possibly stale" is not enough reason to run a listener, so xeno goes through what the listener read last time, in the same order, and brings each entry up to date. A marked derived value does the same with its own dependencies first.

As soon as one entry turns out to have a different value, the listener runs. With a `print` in each callback of the script above, `width.value = 5` gives this order:

```text
area: 15
listener starts
perimeter: 16
listener ends
```

`area` changed, which settles that the listener must run. `perimeter` is recomputed when the listener reads it. Reading a marked derived value always brings it up to date first, so the listener never combines a new `area` with an old `perimeter`.

The queue is empty when the write returns. In a [batch](./batching.md), writes only mark, and the pull phase waits for the end of the batch.

## Equality cut-off

If every dependency of a listener turns out to have the same value as before, the listener does not run. Its mark is cleared.

Swapping the two sides changes both states, but neither the area nor the perimeter:

<!-- given: var width := X.state(4) -->
<!-- given: var height := X.state(3) -->

```gdscript
X.batch(func():
	var old_width: int = width.value
	width.value = height.value
	height.value = old_width
)
```

Both getters run once and return what they returned before, so the listener stays idle. The same check applies between derived values: a getter runs only if something it read has changed. [Derived values](./derived.md#an-unchanged-result-stops-the-update) shows how to use this, and [State](./state.md#what-counts-as-a-change) explains when two values count as the same.

## Why a listener runs once per write

As long as no listener writes to a state itself, the two phases together guarantee this for each listener:

- It runs at most once per write or batch, because it is queued at most once.
- It sees only current values, because every read of a marked derived value brings it up to date.
- It does not run if nothing it read has changed, because its dependencies are checked first.

If listeners ran directly during the push phase, the listener above would run once for `area` and once for `perimeter`, and the first of those runs could show a mix of old and new values.

A listener that writes to a state starts a new round of both phases, so listeners that read that state may run more than once. See [Write to a state from a listener](./sync.md#write-to-a-state-from-a-listener).

## How links follow the latest run

[Dependencies follow the latest run](./sync.md#dependencies-follow-the-latest-run), so links are brought up to date every time. xeno walks through the links of the previous run as the callback reads. A read that matches the next link reuses it, a different read adds one, and links that were not read again are removed at the end.

Writing to a state that has no links marks nothing. If a callback reads the same things in the same order as last time, the new run creates no links.

## Where to find it in the source

`reactive_system.gd` holds the algorithm: `propagate` is the push phase, `check_dirty` is the pull phase, and `link` and `unlink` maintain the graph. `reactive_runtime.gd` adds states, derived values, listeners, the queue and owners on top. `reactive_each.gd` makes `X.sync_each` out of listeners and scopes.

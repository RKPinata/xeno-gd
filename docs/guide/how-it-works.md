# How it works

xeno keeps a graph of what reads what. A write marks everything that may be affected, then each marked effect checks whether it has to run. This is called push-pull. You do not need this page to use xeno; it explains why effects run when they do.

## Links

The graph consists of refs, computeds and effects, joined by links. A link says that one of them reads another.

You do not create links yourself. While an effect or a getter runs, xeno remembers it as the active subscriber. Reading `.value` returns the value and links the ref or computed to that subscriber. When nothing is running, a read only returns the value.

Take this script:

```gdscript
extends Control

var width := X.ref(4)
var height := X.ref(3)
var area := X.computed(func(): return width.value * height.value)
var perimeter := X.computed(func(): return 2 * (width.value + height.value))

func _ready():
	X.effect(func(): $Info.text = "%d, %d" % [area.value, perimeter.value])
```

The effect reads `area`, whose getter then runs for the first time and reads `width` and `height`. The same happens for `perimeter`. After that first run there are six links: two into `area`, two into `perimeter` and two into the effect. This shape, where one source reaches the same effect by two routes, is known as a diamond.

Press a button to write to one of the refs, and watch the marks spread before anything is recomputed.

<ReactiveGraph scenario="diamond"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

## Push: mark what may be stale

A write to a ref first compares the new value with the old one. If they are the same, nothing else happens.

Otherwise xeno follows the links from the ref to everything downstream. It marks each computed and effect as possibly stale and puts the effects in a queue. This is the push phase. It runs none of your code, so no getter or effect can see a half-updated graph.

A computed or effect that is already marked is not visited again. After `width.value = 5`, the effect is reached through `area` and again through `perimeter`, but it is queued once.

Computeds are not queued. A marked computed that nothing reads stays marked, and its getter does not run however many writes follow.

## Pull: run what has to run

Next, xeno takes the effects from the queue one by one. This is the pull phase. "Possibly stale" is not enough reason to run an effect, so xeno goes through what the effect read last time, in the same order, and brings each entry up to date. A marked computed does the same with its own dependencies first.

As soon as one entry turns out to have a different value, the effect runs. With a `print` in each callback of the script above, `width.value = 5` gives this order:

```text
area: 15
effect starts
perimeter: 16
effect ends
```

`area` changed, which settles that the effect must run. `perimeter` is recomputed when the effect reads it. Reading a marked computed always brings it up to date first, so the effect never combines a new `area` with an old `perimeter`.

The queue is empty when the write returns. In a [batch](./batching.md), writes only mark, and the pull phase waits for the end of the batch.

## Equality cut-off

If every dependency of an effect turns out to have the same value as before, the effect does not run. Its mark is cleared.

Swapping the two sides changes both refs, but neither the area nor the perimeter:

<!-- given: var width := X.ref(4) -->
<!-- given: var height := X.ref(3) -->

```gdscript
X.batch(func():
	var old_width: int = width.value
	width.value = height.value
	height.value = old_width
)
```

Both getters run once and return what they returned before, so the effect stays idle. The same check applies between computeds: a getter runs only if something it read has changed. [Computed values](./computed.md#an-unchanged-result-stops-the-update) shows how to use this, and [Refs](./refs.md#what-counts-as-a-change) explains when two values count as the same.

## Why an effect runs once per write

As long as no effect writes to a ref itself, the two phases together guarantee this for each effect:

- It runs at most once per write or batch, because it is queued at most once.
- It sees only current values, because every read of a marked computed brings it up to date.
- It does not run if nothing it read has changed, because its dependencies are checked first.

If effects ran directly during the push phase, the effect above would run once for `area` and once for `perimeter`, and the first of those runs could show a mix of old and new values.

An effect that writes to a ref starts a new round of both phases, so effects that read that ref may run more than once. See [Write to refs from an effect](./effects.md#write-to-refs-from-an-effect).

## How links follow the latest run

[Dependencies follow the latest run](./effects.md#dependencies-follow-the-latest-run), so links are brought up to date every time. xeno walks through the links of the previous run as the callback reads. A read that matches the next link reuses it, a different read adds one, and links that were not read again are removed at the end.

Writing to a ref that has no links marks nothing. If a callback reads the same things in the same order as last time, the new run creates no links.

## Where to find it in the source

`reactive_system.gd` holds the algorithm: `propagate` is the push phase, `check_dirty` is the pull phase, and `link` and `unlink` maintain the graph. `reactive_runtime.gd` adds refs, computeds, effects, the queue and owners on top.

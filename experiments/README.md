# Experiments

Prototypes and what we learned from them. Nothing in this folder is part of the addon, and Godot ignores it.

```sh
GODOT=/path/to/godot experiments/run.sh each   # also: native, blood, crowd, grand_strategy
```

All times were measured headless with an editor build of Godot 4.7.2 on a cloud machine. They leave out drawing and layout. "GDScript" is xeno as it was then, when its core was written in GDScript. `X.sync` is what `X.effect` was called then, and a listener is an effect.

## Where things stand

| Topic | Status |
| --- | --- |
| [Lists](each) | In the addon as `X.each`, see [Lists](../docs/guide/lists.md). The benchmark and the random checks are still here |
| [Small native core in Rust](native) | A spike, 7 to 17 times faster than GDScript. Not safe to use, see below |
| [The same in Blood](blood) | About as fast overall: slower reads, faster writes |
| [All of xeno in Blood](../native) | Grew into xeno's core |
| [Huge crowds](crowd) | Shelved as a separate problem |
| [A grand strategy game](grand_strategy) | Plain Godot is enough |
| [A resolver for effects](effects) | Works for two games, but plain code is as good |
| [Names for a smaller API](api_names) | In the addon: `state`, `derived`, `from`, `effect` and `each` |

## Lists

In the addon, this is `X.each` now. It was first built as `X.sync_each`, and the first part below is about that.

xeno kept one value on screen in sync, but had no good answer for a list. The recipe in the docs rebuilt every row when the list changed, which is slow and loses the keyboard selection. Solid's `<For>`, Vide's `values()`, Fusion's `ForValues` and React's keyed lists solve the same problem.

Decisions for `X.sync_each`:

- The function returns the row. xeno adds it, orders it and frees it. When users called `add_child` themselves, xeno could not keep the order right.
- If the function itself reads a state, that one row is built again. This is slower and loses the selection, but it is never wrong. Users should not have to know edge cases to get a correct list.
- Sorting is an argument because a hand-written sort reads `.value` for every comparison. That took 32 ms for 500 rows. With a sort key, a change moves one row.
- Each item has a scope next to the listener that follows the list, not inside it. Inside, it would stop each time the list changes.
- There is no owner argument. A list stops with its container, or when an `X.sync` in the same place would, whichever comes first.

What the prototype got wrong, found with tests that are now in [`tests/test_each.gd`](../tests/test_each.gd):

- **Ownership.** Only the container stopped a list. In an `X.sync` that ran again, the old list went on next to the new one. A panel that filled a container elsewhere left its rows behind when it was freed.
- **Order when a row's code writes state.** Making, sorting, adding and cleaning up a row all run code of the game, which can move, rebuild or remove other rows. The prototype remembered places across those calls, and rows ended up in the wrong order. Now nothing is remembered that they could change.
- **Sort keys.** Rows with equal keys changed places when a key changed and changed back. In a key that is an array, whole numbers and floats were not sorted together. Names (`StringName`) came in an order of their own, and one `null` among numbers mixed up the rest.
- **Dictionaries as items.** They were compared one by one. Putting 2,000 of them in a new order took 144 ms, and now takes 18 ms.

`X.sync_each` was never released. `X.each(list, parent, make)` took its place, with three jobs less:

- **No sort key.** Sorting is a derived value like any other. With the core in Blood, sorting 500 rows by hand takes 2 to 4 ms for each change, where a sort key took 1 ms. The panel by hand takes 3 ms.
- **The function that makes a row runs once for each item.** What changes goes in an effect. This is one rule less to know, and the row is never made again by surprise.
- **A list belongs to its parent, and to nothing else.** That needs a check that a parent has only one list, because a list that is made twice no longer replaces itself.

More came out of testing it. A row whose `_ready()` changes the list was left out of date without a word, so a list now looks again after it has made rows. And `cities.value.append(city)` is what everybody types first, so a debug build says when a list on screen was changed in place. A leaderboard where the last player takes the lead used to move every other row, and now moves one.

**Nodes that an effect adds** came from the same tests. The first version put a hidden child into the new node, to know when its first `_ready()` runs. But children do not get ready in the order of their places, some of them wait with `await owner.ready`, and a game that counts children noticed the hidden one. Now nothing counts as running from when the node has entered the tree until it is ready, and nothing is added to it.

[Performance](../docs/guide/performance.md#lists) has the times for a panel of 500 towers. An upgrade costs gold, which every row reads. With the core in GDScript, most of the time of an upgrade went to one listener per row, at about 5 µs of xeno's own time each. Trimming that core gained 5 to 10%, so it was dropped.

`run.sh` uses the xeno in `addons/xeno`, so [build its core](../native/README.md) first.

## Native core

A small Rust core with `state`, `sync` and `batch`, behind the same kind of API. Callbacks stay GDScript.

| | GDScript | Rust |
| --- | --- | --- |
| Update a row's text and button | 10.8 µs | 1.3 µs |
| Read a state | 0.41 µs | 0.05 µs |
| 1,000 entities with a listener each, all change | 9 ms | 0.6 ms |
| 10,000 entities, same | 108 ms | 7 ms |

**The small cores behave differently from xeno**, which is why the real algorithm was ported. They are a simple list of subscribers:

- Two listeners that write to states the other one reads loop forever. xeno stops after 3 runs. The same goes for a listener that creates one that writes to what it read.
- A write inside a listener reaches other listeners only once that listener ends, so the code after it can read old values. xeno updates them at the point of the write.
- A value that changes and changes back within a batch still runs its listeners. xeno checks first and skips them.
- Listeners of the same state can run in another order after one of them reads its states in a new order.
- A callback that cannot be called, such as one with too many parameters, fails without an error message.

`same.gd` compares every run of every listener with xeno on random programs, but only covers the third and fourth.

Missing: `derived`, cleanup, owners, scopes and `sync_each`. It never frees states or listeners. The Rust core crashes when Godot quits while a listener with a lambda is alive, unless `NX.reset()` runs first. Only Linux was built. On the web, an extension needs its own WebAssembly build and the Extensions Support export option, which is off by default. Not tried with this one.

The idea was to keep two cores behind one API: GDScript as the one that works everywhere, native as an option. That lasted for one release. Now [the one in Blood](../native) is the only one, and it also runs on the web.

## Blood

[Blood](https://github.com/anomalyco/blood) is an early pre-alpha language that compiles to native code. The same small core, written in it, loads in Godot and passes the same checks. No C and no bindings: [`graph.blood`](blood/graph.blood) is the reactive part and [`godot.blood`](blood/godot.blood) talks to Godot.

```sh
# The compiler is a download from GitHub. It needs Clang 16 or newer.
curl -fLO https://github.com/anomalyco/blood/releases/download/v0.0.27/blood-0.0.27-linux-x86_64.tar.gz
GODOT=/path/to/godot BLOOD=/path/to/blood experiments/run.sh blood
```

| | GDScript | Rust | Blood |
| --- | --- | --- | --- |
| Update a row's text and button | 11 µs | 1.4 µs | 1.5 µs |
| Run one listener that does nothing | | 0.22 µs | 0.21 µs |
| Read a state | 0.44 µs | 0.05 µs | 0.08 µs |
| Write a number nobody reads | 0.49 µs | 0.32 µs | 0.08 µs |
| 10,000 entities with a listener each, all change | 100 ms | 6 ms | 4.6 ms |
| Library | | 3.4 MB | 0.2 MB |
| Build again after a change | | 75 s | 2 s |

From 3 alternating rounds on a shared cloud machine, so differences of about 10% mean nothing. Call it a tie. Blood is probably faster at writes because its version compares numbers itself instead of asking Godot, which the Rust one could do too. Blood targets newer processors by default (AVX2).

What we learned:

- **No global variables.** The graph lives in a `std.hot` box, and Godot passes its handle back with every call. Borrowing it takes about 25 ns, which is why reads are slower. It moves its content out and back each time, so keep that small.
- **A crash becomes an error code.** A failed check inside an exported function ends the call and returns zero. Godot does not notice, so a real version has to report `blood_last_trap_code()`.
- The compiler's messages say what to write instead. A helper that takes a callback has to pass it straight on; calling it from a block of its own is not supported yet.
- Valgrind found no memory errors in shortened scripts, also when quitting without `NX.reset()`. Set `BLOOD_RT_NOCACHE=1` for this, because Blood keeps a cache of freed memory that can hide them.

Not tried: Windows, macOS, a release build of Godot, and what happens after a failed check. The language changes quickly, so pin the compiler version.

## Huge crowds

10,000 zombies that move every frame do not belong in xeno. Simulated in plain arrays, with a `MultiMesh` and a few totals written to states once per frame, a frame took 2.2 ms, of which xeno took 0.04 ms. The crowd is a simulation, and xeno is the dashboard. The test had no collisions or pathfinding.

## A grand strategy game

5,000 provinces that change every day, and a panel with totals of one country. With every value in a state, a day took 7.1 ms, and 1.4 ms with plain variables. With plain provinces and states only for the panel, xeno was as fast as one signal and a function that refreshes the panel, but it also saved little work. [The write-up](grand_strategy/README.md) has the numbers, the plain way and what this does not show.

## A resolver for effects

Not about xeno, but about what could be worth building instead: a library that runs the effects of a turn-based game in the right order. One resolver of 63 lines ran a card fight and a tactics battle without a change. But both took more code than in plain GDScript, where a function call already gives the right order. [The write-up](effects/README.md) has the comparison, and three rules to copy instead.

## Tried and dropped

- **A table of rows with change tracking** (`X.table`, inspired by Bevy and Flecs). 3 to 7 times faster than a listener each, but needed a class with setters and new timing rules. At 100 entities states are enough, and at 10,000 it is still too slow.
- **A code generator** for those setters. It worked, but brought a build step, stale files and nowhere to put methods.

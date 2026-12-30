# Experiments

Prototypes and what we learned from them. Nothing here is part of the addon, and Godot ignores this folder.

```sh
GODOT=/path/to/godot experiments/run.sh sync_each   # also: native, crowd
```

All times were measured headless with an editor build of Godot 4.7.2 on a cloud machine. They leave out drawing and layout.

## Where things stand

| Topic | Status |
| --- | --- |
| [`sync_each`](sync_each) | Designed and tested. Next: add it to the addon, with tests in `tests/`, a docs page and a new inventory recipe |
| [Native core](native) | The spike was 7 to 17 times faster. Next: decide on a language and build the rest |
| Blood as that language | Not tried yet, see [below](#blood) |
| [Huge crowds](crowd) | Shelved as a separate problem |

## The problem

xeno keeps one value on screen in sync, but has no good answer for a list. The recipe in the docs rebuilds every row when one item changes, which is slow and loses the keyboard selection. Solid's `<For>`, Vide's `values()`, Fusion's `ForValues` and React's keyed lists solve the same problem.

## `X.sync_each`

`X.sync`, once for each item in a list:

```gdscript
# panel.gd
func _ready():
	X.sync_each(game.towers, $Rows, func(tower):
		var row := TowerRow.instantiate()
		row.tower = tower
		return row,
		func(tower): return [-tower.level.value, tower.title]) # Optional: sort by.
```

**The rule to teach:** `sync_each` makes the rows, and each row looks after itself with `X.sync` in its own `_ready`.

Decisions:

- The function returns the row. xeno adds it, orders it and frees it. When users called `add_child` themselves, xeno could not keep the order right.
- Returning `null` means no row for now. The row comes back in the right place.
- If the function itself reads a state, that one row is built again. This is slower and loses the selection, but it is never wrong. Users should not have to know edge cases to get a correct list.
- The source is a state, a derived value or a function, so filtering works.
- Equal items, such as two strings, are matched first to first.
- Sorting is an argument because a hand-written sort reads `.value` for every comparison. That took 32 ms for 500 rows. With a sort key, a change moves one row.
- Each item has a scope next to the listener that follows the list, not inside it. Inside, it would stop each time the list changes.

Limits:

- The rows need a container of their own.
- A removed row is freed at once, so it cannot fade out yet.
- Loading a whole list again builds every row again, because the items are new objects.
- `append` goes unnoticed, as for any state. Use `+=`.

A panel of 500 towers, in milliseconds:

| | Vanilla GDScript | Rebuild, as in the docs | `sync_each` |
| --- | --- | --- | --- |
| Upgrade a tower | 4.4 | 96 | 8 |
| Earn gold, which every row reads | 1.2 | 8.8 | 7.7 |
| Build a tower | 3.3 | 93 | 0.7 |
| Sell a tower | 0.03 | 93 | 0.4 |

With 100 rows, everything but opening the panel takes less than 2 ms. What remains at 500 is one listener per row, at about 5 µs of xeno's own time each. Trimming the GDScript core gained 5 to 10%, so it was dropped.

## Native core

A small Rust core with `state`, `sync` and `batch`, behind the same kind of API. Callbacks stay GDScript.

| | GDScript | Native |
| --- | --- | --- |
| Update a row's text and button | 10.8 µs | 1.3 µs |
| Read a state | 0.41 µs | 0.05 µs |
| 1,000 entities with a listener each, all change | 9 ms | 0.6 ms |
| 10,000 entities, same | 108 ms | 7 ms |

Missing: `derived`, cleanup, owners, scopes and `sync_each`. It never frees states or listeners. It crashes when Godot quits unless `NX.reset()` runs first, which is also why the import step of `run.sh` may abort. Only Linux was built. Godot's official web templates do not load native extensions.

The idea is to keep two cores behind one API: GDScript as the one that works everywhere, native as an option. Both have to pass the same tests.

## Blood

[Blood](https://github.com/anomalyco/blood) compiles to native code and is early pre-alpha. The open questions, in order:

1. Can its compiler be installed? The installer is on blood-lang.org.
2. Can it build a shared library that exports a C function? Godot calls the `entry_symbol` of a `.gdextension` file.
3. Can it call C function pointers, and give Godot pointers to its own functions? All of GDExtension works that way, and there are no bindings for Blood.

If so, port the small core and run the three scripts in `native/project` against it. Most of the gain should come from being compiled, not from Rust.

## Huge crowds

10,000 zombies that move every frame do not belong in xeno. Simulated in plain arrays, with a `MultiMesh` and a few totals written to states once per frame, a frame took 2.2 ms, of which xeno took 0.04 ms. The crowd is a simulation, and xeno is the dashboard. The test had no collisions or pathfinding.

## Tried and dropped

- **A table of rows with change tracking** (`X.table`, inspired by Bevy and Flecs). 3 to 7 times faster than a listener each, but needed a class with setters and new timing rules. At 100 entities states are enough, and at 10,000 it is still too slow.
- **A code generator** for those setters. It worked, but brought a build step, stale files and nowhere to put methods.

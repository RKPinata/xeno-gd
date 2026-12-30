# Batching and Tracking

A listener runs as soon as a state that it read is written. This keeps the scene up to date after every line of your code, but sometimes it is more than you want. For example, when a hit changes two states, a listener that reads both of them runs twice. And a listener that needs a value, but should not follow it, still runs when that value changes.

There is a function for each of these cases. `X.batch` groups several writes so that listeners run once, after the last one. `X.untracked` reads a value without depending on it.

## Group Writes

Let's start with the hit. A listener prints the total of `hp` and `shield`, and `hit()` lowers both:

```gdscript
var hp := X.state(10)
var shield := X.state(5)
var total := X.derived(func(): return hp.value + shield.value)

func _ready():
	X.sync(func(): print(total.value)) # 15

func hit():
	hp.value = 8     # 13
	shield.value = 3 # 11
```

Each of these writes prints a line, although there was only one hit. Notice the 13 in between: it is a total that mixes a new and an old value.

To avoid this, make both writes in a batch. The listener then runs once, with both new values:

<!-- given: var hp := X.state(10) -->
<!-- given: var shield := X.state(5) -->
```gdscript
func hit():
	X.batch(func():
		hp.value = 8
		shield.value = 3) # 11
```

In the diagram below, write to both states with and without a batch, and compare how often the listener runs:

<ReactiveGraph scenario="batch"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

Only listeners wait. Everything else inside the batch works as usual:

- **Reads are up to date.** A state returns the value you wrote, and a derived value that depends on it returns the new result.

- **New listeners run at once.** A listener created in a batch has its first run immediately.

After the batch, a listener runs only if something it read has changed. `X.on_change` sees one change, from the value before the batch to the value after it.

Setting `hp` to 1 and back to 10 in a batch therefore runs nothing. The exception is when `hp` is read in between:

<!-- given: var hp := X.state(10) -->
```gdscript
X.batch(func():
	hp.value = 1
	hp.value += 9)  # 10 again, but the 1 was read.
```

`+=` reads the 1 before it adds to it, so the change to 1 counts. Listeners that read `hp` run, and `X.on_change(hp, …)` calls back with 10 as both the new and the old value.

`X.batch` returns what the function returns. Batches can be nested, for instance when a function that batches calls another one. Listeners then wait for the outermost batch.

## Announce Several In-Place Changes

A change made inside an array, dictionary, or object goes unnoticed until you announce it with `X.mark_changed(state)`, as described in [State](./state.md#change-arrays-and-dictionaries). But what if one action changes two of them? If we announce them one after the other, we are back at the problem from above: a listener that uses both of them runs twice.

Instead, pass a function that reads every changed state. Reading them is all it has to do, and here it returns them in an array. A listener that uses more than one of them then runs once:

```gdscript
var items := X.state([])
var equipped := X.state({})

func equip(item):
	items.value.erase(item)
	equipped.value[item.slot] = item
	X.mark_changed(func(): return [items.value, equipped.value])
```

In a batch, listeners also wait when you call `X.mark_changed`.

## Read Without Tracking

Batches are about writes, and `X.untracked` is about reads. A listener runs again when anything it read changes. However, sometimes it needs a value without following it.

Let's print who scored after each point. We don't want another line when the player changes their name, though. To read the name without depending on it, use `X.untracked`, which returns what the function returns:

```gdscript
var score := X.state(0)
var player_name := X.state("Ada")

func _ready():
	X.sync(func():
		var who: String = X.untracked(func(): return player_name.value)
		print(who, " scored ", score.value))
```

This prints a line when `score` changes, but not when `player_name` does.

`X.untracked` affects only tracking. A write inside it still runs listeners immediately. Listeners created inside it do not belong to the listener around it, so they need [an owner of their own](./lifetime.md#the-three-owner-rules).

If a listener should depend on one value and leave everything else untracked, [`X.on_change`](./on-change.md) is shorter.

## Low-Level Functions

`X.batch` and `X.untracked` are built from functions that you can also call yourself. This helps when a callback does not fit, for example when a batch begins in one function and ends in another.

`X.start_batch()` and `X.end_batch()` begin and end a batch, and `X.get_batch_depth()` returns how many batches are open. Here is the hit from above again, without a callback:

<!-- given: var hp := X.state(10) -->
<!-- given: var shield := X.state(5) -->
```gdscript
X.start_batch()
hp.value = 8
shield.value = 3
X.end_batch()
```

::: warning
**Every `start_batch()` needs exactly one `end_batch()`.** After a missing or an extra `end_batch()`, writes no longer run listeners anywhere in the game. A `return` or a script error between the two calls can skip `end_batch()`. `X.batch`, on the other hand, ends the batch even if its function fails.
:::

For tracking, `X.get_active_sub()` returns the listener, scope, or derived value that is currently tracking reads, or `null`. `X.set_active_sub(sub)` replaces it and returns the previous one, which you must put back:

<!-- given: var player_name := X.state("Ada") -->
```gdscript
var previous := X.set_active_sub(null)
print(player_name.value) # Not tracked.
X.set_active_sub(previous)
```

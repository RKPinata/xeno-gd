# Batching and tracking

Listeners run as soon as a state they read is written. `X.batch` groups several writes so that listeners run once, after the last one. `X.untracked` reads a value without depending on it.

## Group writes

Without a batch, each of these writes prints a line:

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

The first of these runs prints a total that mixes a new and an old value. In a batch the listener runs once, with both new values:

<!-- given: var hp := X.state(10) -->
<!-- given: var shield := X.state(5) -->
```gdscript
func hit():
	X.batch(func():
		hp.value = 8
		shield.value = 3) # 11
```

Write to both states with and without a batch, and compare how often the listener runs:

<ReactiveGraph scenario="batch"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

Only listeners wait. Inside the batch:

- **Reads are up to date.** A state returns the value you wrote, and a derived value that depends on it returns the new result.
- **New listeners run at once.** A listener created in a batch has its first run immediately.

After the batch, a listener runs only if something it read has changed. `X.on_change` sees one change, from the value before the batch to the value after it.

Setting `hp` to 1 and back to 10 therefore runs nothing. The exception is when `hp` was read in between, as `hp.value += 9` does. Listeners then run, and `X.on_change(hp, …)` calls back with 10 as both the new and the old value.

`X.batch` returns what the function returns. Batches can be nested, for instance when a function that batches calls another one. Listeners then wait for the outermost batch.

## Announce several in-place changes

`X.mark_changed(state)` announces a change made inside an array, dictionary or object, as described in [State](./state.md#change-arrays-and-dictionaries). To announce several at once, pass a function that reads every changed state. A listener that uses more than one of them runs once:

```gdscript
var items := X.state([])
var equipped := X.state({})

func equip(item):
	items.value.erase(item)
	equipped.value[item.slot] = item
	X.mark_changed(func():
		items.value
		equipped.value)
```

In a batch, listeners also wait when you call `X.mark_changed`.

## Read without tracking

A listener runs again when anything it read changes. To read a value without that, use `X.untracked`, which returns what the function returns:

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

## Low-level functions

`X.batch` and `X.untracked` are built from functions that you can call yourself when a callback does not fit, for example when a batch begins in one function and ends in another.

`X.start_batch()` and `X.end_batch()` begin and end a batch. `X.get_batch_depth()` returns how many batches are open.

<!-- given: var hp := X.state(10) -->
<!-- given: var shield := X.state(5) -->
```gdscript
X.start_batch()
hp.value = 8
shield.value = 3
X.end_batch()
```

::: warning
Every `start_batch` needs exactly one `end_batch`. After a missing or an extra `end_batch`, writes no longer run listeners anywhere in the game. A `return` or a script error between the two calls can skip `end_batch`. `X.batch` ends the batch even if its function fails.
:::

`X.get_active_sub()` returns the listener, scope or derived value that is currently tracking reads, or `null`. `X.set_active_sub(sub)` replaces it and returns the previous one, which you must put back:

<!-- given: var player_name := X.state("Ada") -->
```gdscript
var previous := X.set_active_sub(null)
print(player_name.value) # Not tracked.
X.set_active_sub(previous)
```

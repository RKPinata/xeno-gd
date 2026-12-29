# Batching and tracking

Effects run as soon as a ref they read is written. `X.batch` groups several writes so that effects run once, after the last one. `X.untracked` reads a value without depending on it.

## Group writes

Without a batch, each of these writes runs the effect:

```gdscript
var hp := X.ref(10)
var shield := X.ref(5)
var total := X.computed(func(): return hp.value + shield.value)

func _ready():
	X.effect(func(): print(total.value)) # 15

func hit():
	hp.value = 8     # 13
	shield.value = 3 # 11
```

The first of these runs prints a total that mixes a new and an old value. In a batch the effect runs once, with both new values:

<!-- given: var hp := X.ref(10) -->
<!-- given: var shield := X.ref(5) -->
```gdscript
func hit():
	X.batch(func():
		hp.value = 8
		shield.value = 3) # 11
```

Write to both refs with and without a batch, and compare how often the effect runs:

<ReactiveGraph scenario="batch"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

Only effects and watchers wait. Inside the batch:

- **Reads are up to date.** A ref returns the value you wrote, and a computed that depends on it returns the new result.
- **New effects run at once.** An effect created in a batch has its first run immediately.

After the batch, an effect runs only if something it read has changed. A watcher sees one change, from the value before the batch to the value after it.

Setting `hp` to 1 and back to 10 therefore runs nothing. The exception is when `hp` was read in between, as `hp.value += 9` does. Effects then run, and a watcher of `hp` is called with 10 as both the new and the old value.

`X.batch` returns what the function returns. Batches can be nested, for instance when a function that batches calls another one. Effects then wait for the outermost batch.

## Announce several in-place changes

`X.trigger(ref)` announces a change made inside an array, dictionary or object, as described in [Refs](./refs.md#change-arrays-and-dictionaries). To announce several at once, pass a function that reads every changed ref. An effect that uses more than one of them runs once:

```gdscript
var items := X.ref([])
var equipped := X.ref({})

func equip(item):
	items.value.erase(item)
	equipped.value[item.slot] = item
	X.trigger(func():
		items.value
		equipped.value)
```

In a batch, effects also wait when you call `X.trigger`.

## Read without tracking

An effect runs again when anything it read changes. To read a value without that, use `X.untracked`, which returns what the function returns:

```gdscript
var score := X.ref(0)
var player_name := X.ref("Ada")

func _ready():
	X.effect(func():
		var who: String = X.untracked(func(): return player_name.value)
		print(who, " scored ", score.value))
```

This prints a line when `score` changes, but not when `player_name` does.

`X.untracked` affects only tracking. A write inside it still runs effects immediately. Effects created inside it do not belong to the effect around it, so they need [an owner of their own](./lifetime.md#the-three-owner-rules).

If an effect should depend on one value and leave everything else untracked, a [watcher](./watchers.md) is shorter.

## Low-level functions

`X.batch` and `X.untracked` are built from functions that you can call yourself when a callback does not fit, for example when a batch begins in one function and ends in another.

`X.start_batch()` and `X.end_batch()` begin and end a batch. `X.get_batch_depth()` returns how many batches are open.

<!-- given: var hp := X.ref(10) -->
<!-- given: var shield := X.ref(5) -->
```gdscript
X.start_batch()
hp.value = 8
shield.value = 3
X.end_batch()
```

::: warning
Every `start_batch` needs exactly one `end_batch`. After a missing or an extra `end_batch`, writes no longer run effects anywhere in the game. A `return` or a script error between the two calls can skip `end_batch`. `X.batch` ends the batch even if its function fails.
:::

`X.get_active_sub()` returns the effect, scope or computed that is currently tracking reads, or `null`. `X.set_active_sub(sub)` replaces it and returns the previous one, which you must put back:

<!-- given: var player_name := X.ref("Ada") -->
```gdscript
var previous := X.set_active_sub(null)
print(player_name.value) # Not tracked.
X.set_active_sub(previous)
```

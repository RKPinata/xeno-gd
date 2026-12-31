# Batching and Tracking

An effect runs as soon as you write to a state that it read. If a hit changes two states, an effect that reads both runs twice. With `X.batch`, you can make several writes and run each effect once, after the last one.

An effect also depends on every state that it reads. With `X.untracked`, it can read a value without depending on it.

## Group Writes

This effect prints the total of `hp` and `shield`, and `hit()` lowers both:

```gdscript
var hp := X.state(10)
var shield := X.state(5)
var total := X.derived(
	func(): return hp.value + shield.value
)

func _ready():
	X.effect(
		func(): print(total.value) # 15
	)

func hit():
	hp.value = 8     # 13
	shield.value = 3 # 11
```

Each write prints a line, so one hit prints two. The 13 is wrong: it is the new `hp` plus the old `shield`.

To avoid this, make both writes in a batch. The effect then runs once, with both new values:

<!-- given: var hp := X.state(10) -->
<!-- given: var shield := X.state(5) -->
```gdscript
func hit():
	X.batch(func():
		hp.value = 8
		shield.value = 3) # 11
```

In the diagram below, write to both states with and without a batch, and compare how many times the effect runs:

<ReactiveGraph scenario="batch"><em>An interactive diagram is here on the docs website.</em></ReactiveGraph>

Only effects wait. Everything else inside the batch works as usual:

- A state returns the value you wrote, and a derived value that depends on it returns the new result.
- An effect that you create in a batch runs for the first time right away.

After the batch, an effect runs only if something it read has changed. It only sees the last value you wrote.

If you set `hp` to 1 and back to 10 in a batch, nothing runs, unless something reads `hp` in between:

<!-- given: var hp := X.state(10) -->
```gdscript
X.batch(func():
	hp.value = 1
	hp.value += 9)  # 10 again, but the 1 was read.
```

`+=` reads the 1 before it adds to it, so the change to 1 counts. Effects that read `hp` run, even though it is 10 again.

`X.batch` returns what its function returns. You can nest batches, for example when a function that uses a batch calls another one that does. Effects then wait until the outermost batch ends.

## Mark Several Changes at Once

xeno doesn't see a change inside an array, dictionary, or object until you call `X.mark_changed(state)`, as described in [State](./state.md#change-arrays-and-dictionaries). If you change two of them and call it for each, an effect that uses both runs twice.

Pass a function that reads every changed state instead. An effect that uses more than one of them then runs once. The function only has to read the states. This one returns them in an array:

<!-- given: class Item: var slot := "hand" -->
```gdscript
var items := X.state([])
var equipped := X.state({})

func equip(item: Item):
	items.value.erase(item)
	equipped.value[item.slot] = item
	X.mark_changed(func(): return [items.value, equipped.value])
```

If you call `X.mark_changed` in a batch, effects wait until the batch ends.

## Read Without Tracking

An effect runs again when anything it read changes. Sometimes it needs a value, but shouldn't run again when that value changes.

This effect prints who scored after each point. It shouldn't print another line when the player's name changes, so it reads the name inside `X.untracked`, which returns what its function returns:

```gdscript
var score := X.state(0)
var player_name := X.state("Ada")

func _ready():
	X.effect(func():
		var who: String = X.untracked(func(): return player_name.value)
		print(who, " scored ", score.value))
```

`X.untracked` only turns off tracking. A write inside it still runs effects right away. An effect that you create inside it doesn't belong to the effect around it, so it needs [an owner of its own](./lifetime.md#the-four-owner-rules).

If an effect should depend on one value only, read that value first, and put everything else in `X.untracked`:

<!-- given: var score := X.state(0) -->
<!-- given: func save_game(_score): pass -->
```gdscript
X.effect(func():
	var now: int = score.value
	X.untracked(func(): save_game(now)))
```

## Low-Level Functions

`X.batch` and `X.untracked` are made from smaller functions that you can also call yourself. Use those if your code doesn't fit in one function, for example when a batch starts in one function and ends in another.

`X.start_batch()` and `X.end_batch()` start and end a batch, and `X.get_batch_depth()` returns how many batches are open. This does the same as the batch in `hit()` above:

<!-- given: var hp := X.state(10) -->
<!-- given: var shield := X.state(5) -->
```gdscript
X.start_batch()
hp.value = 8
shield.value = 3
X.end_batch()
```

::: warning
**Every `start_batch()` needs exactly one `end_batch()`.** After a missing or an extra `end_batch()`, writes no longer run effects anywhere in the game. A `return` or a script error between the two calls can skip `end_batch()`. `X.batch` always ends its batch, even if its function fails.
:::

For tracking, `X.get_active_sub()` returns the effect, scope, or derived value that is tracking reads right now, or `null`. `X.set_active_sub(sub)` replaces it and returns the previous one. You have to put that one back:

<!-- given: var player_name := X.state("Ada") -->
```gdscript
var previous := X.set_active_sub(null)
print(player_name.value) # Not tracked.
X.set_active_sub(previous)
```

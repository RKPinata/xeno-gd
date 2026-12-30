# Coming from Vue

xeno has ideas in common with Vue's reactivity functions, but uses names of its own. This page maps the names and lists the differences.

## API mapping

| Vue | xeno |
| --- | --- |
| `ref(v)`, `shallowRef(v)` | `X.state(v)`, always shallow |
| `reactive(obj)` | none, use [a class with state members](#no-deep-reactivity) |
| `computed(fn)` | `X.derived(fn)`, read-only |
| `computed({ get, set })` | none, use [a property](#derived-values-are-read-only) |
| `watchEffect(fn)` | `X.sync(fn, owner)` |
| `watch(source, cb, options)` | `X.on_change(source, cb, owner)` |
| `v-for` | `X.sync_each(source, container, build)`, [without a `:key`](#lists-have-no-key) |
| `onWatcherCleanup(fn)` | return a `Callable` from the callback |
| the stop handle | `.stop()` on the returned listener |
| `effectScope()` | `X.scope(fn, owner)`, with `.run(fn)` and `.stop()` |
| `triggerRef(r)` | `X.mark_changed(r)` |
| `nextTick()` | none, listeners are [synchronous](#listeners-are-synchronous) |
| `isRef(x)` | `X.is_state(x) or X.is_derived(x)` |

`X.batch` and `X.untracked` have no counterpart in Vue's documented API. See [Batching and tracking](./batching.md).

The rest of the template, components, props, `provide` and `inject` have no counterpart either. Your scene takes the place of the template, and listeners write to its nodes.

## No deep reactivity

There are no proxies. A state notices when its `.value` is replaced, and nothing that happens inside the value. `X.state` behaves like `shallowRef`:

<!-- given: var items := X.state(["sword"]) -->
```gdscript
items.value.append("bow")           # nothing runs
X.mark_changed(items)                    # now it does, like triggerRef()

items.value = items.value + ["axe"] # a new array also works
```

Where you would use `reactive()`, make a class whose members are states. States are never unwrapped for you, so `.value` is always needed:

```gdscript
class Player:
	var name := X.state("Ann")
	var health := X.state(100)
```

For the same reason `X.on_change` has no `deep` option. [State](./state.md#change-arrays-and-dictionaries) covers changes made in place.

## Listeners are synchronous

Vue queues `on_change` listeners and runs them later, once per tick. xeno has no scheduler. Listeners run before the write returns, as with `flush: 'sync'`:

<!-- given: var health := X.state(100) -->
```gdscript
X.sync(func(): $Label.text = str(health.value))
health.value = 70
print($Label.text) # 70
```

You never wait for an update, so there is no `nextTick()`. In return, two writes run a dependent listener twice. Group them with `X.batch` to run it once:

<!-- given: var health := X.state(100) -->
<!-- given: var shield := X.state(50) -->
```gdscript
X.batch(func():
	health.value = 100
	shield.value = 50)
```

## Values are compared with `is_same()`

Vue compares with `Object.is()`, xeno with Godot's `is_same()`. NaN equals itself in both. Two differences follow:

- `1` and `1.0` are different values, because GDScript has separate integer and float types.
- Strings, vectors, colors and other value types are compared by content. Replacing `Vector2(1, 2)` with another `Vector2(1, 2)` runs nothing.

Arrays, dictionaries and objects are compared by identity, as in JavaScript.

## Listeners belong to nodes

Vue ties an `on_change` listener to the component whose `setup()` is running. xeno has no current component. A listener belongs to the node you pass as `owner`, or else to the listener, scope or derived value that is running, or else to the node its callback uses. It stops when that owner goes away.

What this changes:

- **A callback that uses only local variables has no node.** Creating its listener reports an error unless something else owns it. Pass `self` as the last argument.
- **Removing a node from the tree does not stop its listeners.** Freeing it does. There is no equivalent of unmounting.
- **You can create listeners after an `await`.** In `_ready()`, for example, the callback still belongs to its node. The callback itself must not `await`.

[Lifetime and owners](./lifetime.md) has the full rules.

## Nested listeners stop when the outer one re-runs

In Vue, a `watchEffect` created inside another one keeps running when the outer one runs again, so each outer run adds one more. In xeno the inner listener belongs to the outer listener, which stops it before running again. See [Sync](./sync.md#create-listeners-inside-listeners).

## `on_change` is not quite `watch`

There are no options. The callback runs on changes only, and `owner` is the last argument:

<!-- given: var health := X.state(100) -->
```gdscript
X.on_change(health, func(now, old): print(old, " -> ", now), self)
```

- The callback receives the new value, then the old one, as in Vue. It may take fewer parameters.
- There is no `immediate`. Use `X.sync`, or [call the function once yourself](./on-change.md#also-run-it-at-the-start).
- The callback is not tracked, as in Vue. A state it reads does not cause it to run again.
- Vue calls a watcher again when its callback writes to the source. xeno does not do so at once, but [a later update may](./on-change.md#write-to-the-source-from-the-callback). Other listeners see the value right away.
- There is no `once` and no pausing. Call `.stop()` on the returned listener.

An array of sources is not accepted. Return the array from a getter, which gives a new array whenever one of them changes:

<!-- given: var health := X.state(100) -->
<!-- given: var shield := X.state(50) -->
```gdscript
X.on_change(func(): return [health.value, shield.value], func(now): print(now), self)
```

## Lists have no `:key`

[`X.sync_each`](./lists.md) does the job of `v-for`: it keeps one node for each item, and a node stays with its item when the list changes.

- Items are matched with `is_same()`, not by a key. If you load a list again as new objects, all rows are built again, where Vue would find the old ones by their `id`.
- The function that makes a row takes the place of the component's template, but it is not reactive in parts. What changes in the row goes in an `X.sync` in the row itself. If the function reads a state, a change builds the whole row again.
- To sort, pass a function that returns the sort key. You do not need a sorted copy of the list.

## Derived values are read-only

Assigning to a derived value reports an error and changes nothing. For a value that can be read and written, use a GDScript property. Reading it inside a listener is tracked, because its getter reads states:

```gdscript
var health := X.state(100)
var max_health := X.state(200)

var health_ratio: float:
	get:
		return float(health.value) / max_health.value
	set(ratio):
		health.value = roundi(ratio * max_health.value)

func _ready():
	X.sync(func(): $Bar.value = 100.0 * health_ratio)
```

Unlike a derived value, a property is not cached.

`X.is_state()` returns `false` for a derived value, where Vue's `isRef()` returns `true`. Use `X.is_derived()` to check for one.

## Lambdas copy local variables

A JavaScript closure shares the variables around it. A GDScript lambda copies local variables when it is created, so assigning to one inside the lambda does not change the original:

```gdscript
var runs := 0
var add_run := func(): runs += 1
add_run.call()
print(runs) # 0
```

Member variables are not copied, because the lambda reaches them through `self`. States are objects, so a copy refers to the same state, and `count.value += 1` works on a local `count`.

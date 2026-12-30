# Coming from Vue

xeno has ideas in common with Vue's reactivity functions: there is something like a ref, something like a computed ref, and something like `watchEffect()`. However, xeno uses names of its own, and some of its functions behave differently. This page maps the names first, and then goes through the differences.

## Basic Example

Here is a counter in Vue:

```vue
<script setup>
import { ref } from 'vue'

const count = ref(0)
</script>

<template>
  <button @click="count++">Count is: {{ count }}</button>
</template>
```

And the same counter in xeno, as a script on a `Button`:

```gdscript
extends Button

var count := X.state(0)

func _ready():
	X.sync(func(): text = "Count is: %d" % count.value)
	pressed.connect(func(): count.value += 1)
```

`X.state` takes the place of `ref()`, and tracking works the way you are used to: the function reads `count.value`, so it runs again when `count` changes. What is missing is the template. Your scene takes its place, and listeners, such as the one that `X.sync` creates here, write to its nodes.

## API Mapping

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

The rest of the template, components, props, `provide`, and `inject` have no counterpart in xeno. In the other direction, `X.batch` and `X.untracked` have none in Vue's documented API. They are covered in [Batching and Tracking](./batching.md).

## No Deep Reactivity

In Vue, `ref()` and `reactive()` wrap an object in a proxy, so they notice changes anywhere inside it. xeno has no proxies. A state notices when its `.value` is replaced, but nothing that happens inside the value. `X.state` behaves like `shallowRef()`:

<!-- given: var items := X.state(["sword"]) -->
```gdscript
items.value.append("bow")           # nothing runs
X.mark_changed(items)               # now it does, like triggerRef()

items.value = items.value + ["axe"] # a new array also works
```

For the same reason, `X.on_change` has no `deep` option. Changes made in place are discussed in more detail in [State](./state.md#change-arrays-and-dictionaries).

Where you would use `reactive()`, make a class whose members are states:

```gdscript
class Player:
	var name := X.state("Ann")
	var health := X.state(100)
```

States are **never unwrapped** for you, so `.value` is always needed: `player.health.value`, not `player.health`.

## Listeners Are Synchronous

When you change a ref, Vue does not run your watchers right away. It queues them and runs them later, once per tick. xeno has no scheduler. Listeners run before the write returns, as watchers do with `flush: 'sync'`:

<!-- given: var health := X.state(100) -->
```gdscript
X.sync(func(): $Label.text = str(health.value))
health.value = 70
print($Label.text) # 70
```

You never wait for an update, so there is no `nextTick()`. In return, two writes run a dependent listener twice. To run it once, group them with `X.batch`:

<!-- given: var health := X.state(100) -->
<!-- given: var shield := X.state(50) -->
```gdscript
X.batch(func():
	health.value = 100
	shield.value = 50)
```

## Values Are Compared with `is_same()`

Vue uses `Object.is()` to tell whether a value has changed, and xeno uses Godot's `is_same()`. NaN equals itself in both, and arrays, dictionaries, and objects are compared by identity, as in JavaScript. The differences come from the types that GDScript has:

- `1` and `1.0` are different values, because GDScript has separate integer and float types. However, a state that starts as `1` [converts](./state.md#when-another-type-is-written) `1.0` to `1` before it compares them.
- Vectors, colors, and other value types are compared by content, as strings are. Replacing `Vector2(1, 2)` with another `Vector2(1, 2)` runs nothing.

## Listeners Belong to Nodes

Vue ties a watcher to the component whose `setup()` is running, and stops it when that component is unmounted. xeno has no current component. Instead, a listener belongs to an owner, and stops when the owner goes away. The owner is the node you pass as `owner`, or else the listener, scope, or derived value that is running, or else the node that the callback uses.

Most of the time, the callback uses its node, and there is nothing to pass. But there are a few consequences that you may not expect:

- **A callback that uses only local variables has no node.** Creating its listener reports an error, unless something else owns it. To fix this, pass `self` as the last argument.

- **Removing a node from the tree does not stop its listeners.** Only freeing it does. There is no equivalent of unmounting.

- **You can create listeners after an `await`.** In Vue, a watcher that is created in an async callback is not bound to the component. In xeno, the callback still belongs to its node, for example after an `await` in `_ready()`. The callback itself, on the other hand, must not `await`.

[Lifetime and Owners](./lifetime.md) has the full rules.

## Nested Listeners Stop When the Outer One Re-Runs

In Vue, a `watchEffect()` that is created inside another one keeps running when the outer one runs again, so each outer run adds one more. In xeno, the inner listener belongs to the outer listener, which stops it before running again, unless you pass the inner one an owner of its own. See [Sync](./sync.md#create-listeners-inside-listeners) for an example.

## `on_change` Is Not Quite `watch`

`X.on_change` takes a source and a callback, as `watch()` does, but no options. The callback runs on changes only, and `owner` is the last argument:

<!-- given: var health := X.state(100) -->
```gdscript
X.on_change(health, func(now, old): print(old, " -> ", now), self)
```

Two things work as in Vue:

- The callback receives the new value, then the old one. It may take fewer parameters.
- The callback is not tracked. A state it reads does not cause it to run again.

The rest is different:

- There is no `immediate`. Use `X.sync`, or [call the function once yourself](./on-change.md#also-run-it-at-the-start).
- There is no `once` and no pausing. Call `.stop()` on the returned listener instead.
- Vue calls a watcher again when its callback writes to the source. xeno does not do so at once, but [a later update may](./on-change.md#write-to-the-source-from-the-callback). Other listeners see the written value right away.

Unlike `watch()`, `X.on_change` does not accept an array of sources. Instead, return the array from a getter, which gives a new array whenever one of them changes:

<!-- given: var health := X.state(100) -->
<!-- given: var shield := X.state(50) -->
```gdscript
X.on_change(func(): return [health.value, shield.value], func(now): print(now), self)
```

## Lists Have No `:key`

[`X.sync_each`](./lists.md) does the job of `v-for`: it keeps one node for each item, and a node stays with its item when the list changes. However, some things work differently:

- **Items are matched with `is_same()`, not by a key.** If you load a list again as new objects, all rows are built again, where Vue would find the old ones by their `id`.

- **The function that makes a row is not reactive in parts.** It takes the place of the component's template, but if it reads a state, a change of that state builds the whole row again. What changes in the row therefore goes in an `X.sync` in the row itself.

- **Sorting needs no sorted copy of the list.** Instead, you pass a function that returns the sort key.

## Derived Values Are Read-Only

Assigning to a derived value reports an error and changes nothing. Unlike `computed()`, `X.derived` does not take a setter. For a value that can be both read and written, use a GDScript property instead:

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

The listener never mentions a state, but still follows `health` and `max_health`. Reading the property runs its getter, and what the getter reads is tracked. Unlike a derived value, a property is not cached.

Also, `X.is_state()` returns `false` for a derived value, where Vue's `isRef()` returns `true` for a computed ref. Use `X.is_derived()` to check for one.

## Lambdas Copy Local Variables

The last difference comes from the language. A JavaScript closure shares the variables around it. A GDScript lambda copies local variables when it is created, so assigning to one inside the lambda does not change the original:

```gdscript
var runs := 0
var add_run := func(): runs += 1
add_run.call()
print(runs) # 0
```

Member variables are not copied, because the lambda reaches them through `self`. States are objects, so a copy refers to the same state. This is why `count.value += 1` works even if `count` is a local variable.

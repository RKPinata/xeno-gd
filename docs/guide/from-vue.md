# Coming from Vue

xeno works much like Vue's reactivity functions. `X.state` is like `ref()`, `X.derived` is like `computed()`, and `X.effect` is like `watchEffect()`. Some of them behave differently.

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

This is the same counter in xeno, as a script on a `Button`:

```gdscript
extends Button

var count := X.state(0)

func _ready():
	X.effect(
		func(): text = "Count is: %d" % count.value
	)
	pressed.connect(func(): count.value += 1)
```

The effect reads `count.value`, so it runs again when `count` changes. There is no template. You build the scene in Godot, and effects write to its nodes.

## API Mapping

| Vue | xeno |
| --- | --- |
| `ref(v)`, `shallowRef(v)` | `X.state(v)`, always shallow |
| `reactive(obj)` | none, use [a class with state members](#no-deep-reactivity) |
| `computed(fn)` | `X.derived(fn)`, read-only |
| `computed({ get, set })` | none, use [a property](#derived-values-are-read-only) |
| `watchEffect(fn)` | `X.effect(fn, owner)` |
| `watch(source, cb, options)` | none, use [an effect or a signal](#there-is-no-watch) |
| `v-for` | `X.each(list, parent, make)`, [without a `:key`](#lists-have-no-key) |
| `onWatcherCleanup(fn)` | return a `Callable` from the callback |
| the stop handle | `.stop()` on the returned effect |
| `effectScope()` | `X.scope(fn, owner)`, with `.run(fn)` and `.stop()` |
| `triggerRef(r)` | `X.mark_changed(r)` |
| `nextTick()` | none, effects are [synchronous](#effects-are-synchronous) |
| `isRef(x)` | `X.is_state(x) or X.is_derived(x)` |

xeno has nothing like components, props, `provide`, `inject`, or the rest of the template.

`X.from`, `X.batch`, and `X.untracked` have no match in Vue's documented API. `X.from` [gets a value from another node](./from.md). For the other two, see [Batching and Tracking](./batching.md).

## No Deep Reactivity

In Vue, `ref()` and `reactive()` wrap an object in a proxy, so Vue sees changes anywhere inside it. xeno has no proxies. A state sees when you replace its `.value`, but not when you change something inside it. It works like `shallowRef()`:

<!-- given: var items := X.state(["sword"]) -->
```gdscript
items.value.append("bow")           # nothing runs
X.mark_changed(items)               # now it does, like triggerRef()

items.value = items.value + ["axe"] # a new array also works
```

There is also nothing like the `deep` option of `watch()`. [State](./state.md#change-arrays-and-dictionaries) has more about changes inside an array, dictionary, or object.

Where you would use `reactive()`, make a class whose members are states:

```gdscript
class Player:
	var name := X.state("Ann")
	var health := X.state(100)
```

xeno never unwraps a state for you. Always write `.value`: `player.health.value`, not `player.health`.

## Effects Are Synchronous

When you change a ref, Vue puts your watchers in a queue and runs them later, once per tick. xeno runs effects before the write returns, as Vue does with `flush: 'sync'`:

<!-- given: var health := X.state(100) -->
```gdscript
X.effect(
	func(): $Label.text = str(health.value)
)
health.value = 70
print($Label.text) # 70
```

You never wait for an update, so there is no `nextTick()`. If an effect reads two states and you write to both, it runs twice. To run it once, group the writes with `X.batch`:

<!-- given: var health := X.state(100) -->
<!-- given: var shield := X.state(50) -->
```gdscript
X.batch(func():
	health.value = 100
	shield.value = 50)
```

## Values Are Compared with `is_same()`

Vue uses `Object.is()` to see if a value has changed. xeno uses Godot's `is_same()`. In both, NaN equals itself, and an array or an object is never equal to another one with the same content. Dictionaries work the same way. The differences come from the types that GDScript has:

- `1` and `1.0` are different values, because GDScript has separate types for integers and floats. A state that starts as `1` [converts](./state.md#when-another-type-is-written) `1.0` to `1` before it compares them.
- Vectors, colors, and other value types are compared by content, as strings are. If a state holds `Vector2(1, 2)` and you write another `Vector2(1, 2)`, nothing runs.

## Effects Belong to Nodes

Vue ties a watcher to the component whose `setup()` is running, and stops it when that component is unmounted. xeno has no current component. An effect belongs to an owner, and stops when the owner is freed or stopped. The owner is the node you pass as `owner`. Without one, it is the scope that is running, or else the node that the callback uses.

Most of the time, the callback uses its node, and you don't have to pass anything. Some cases differ from Vue:

- A callback that only uses local variables has no node. Creating its effect is an error, unless something else owns it. Pass `self` as the last argument.
- Removing a node from the tree doesn't stop its effects. Only freeing it does. There is nothing like unmounting.
- You can create effects after an `await`. In Vue, a watcher that is created in an async callback isn't tied to the component. In xeno, the callback still belongs to its node, for example after an `await` in `_ready()`. The callback itself can't use `await`.

[Lifetime and Owners](./lifetime.md) has the full rules.

## Nested Effects Stop When the Outer One Re-Runs

In Vue, a `watchEffect()` that is created inside another one keeps running when the outer one runs again, so each outer run adds one more. In xeno, the inner effect belongs to the outer effect, which stops it before running again. If the inner effect belongs to another node, it isn't stopped. See [Effects](./effect.md#create-effects-inside-effects) for an example.

## There Is No `watch`

What to use instead of `watch()` depends on what you want to do:

- To keep something matching a value, use `X.effect`. It is like a `watch()` with `immediate: true`. It also runs at the start, so you don't have to set the first value yourself.
- To react to something that happened, connect to a signal. In Vue, you often have to watch a value to find out that something happened. In Godot, the function that causes it can emit a signal. [Values and Events](./events.md) helps you tell the two apart.

This is what to use for each feature of `watch()`:

| `watch()` | xeno |
| --- | --- |
| A getter as the source | [a derived value](./derived.md), which the effect reads. The effect runs only when its result changes |
| Several sources | read all of them in the effect |
| A callback that is not tracked | put it in [`X.untracked`](./batching.md#read-without-tracking) |
| The old value | [remember it in a member variable](./events.md#compare-with-the-last-value) |
| Not at the start | compare with that same variable |
| `once` | call `.stop()` on the effect |

For example, this runs when `health` changes, but not when `player_name` does:

<!-- given: var health := X.state(100) -->
<!-- given: var player_name := X.state("Ann") -->
```gdscript
X.effect(func():
	var now: int = health.value
	X.untracked(func(): print(player_name.value, " has ", now)))
```

## Lists Have No `:key`

[`X.each`](./lists.md) does the job of `v-for`. It keeps one node for each item, and a node stays with its item when the list changes. Some things work differently:

- Items are matched with `is_same()`, not by a key. If you load a list again as new objects, all rows are made again. With `:key="item.id"`, Vue would find the old ones.
- The function that makes a row isn't a template. It runs once for each item, like the `setup` of a component. Setting `row.tower = tower` in it is like passing a prop. What changes in the row goes in an `X.effect`, in this function or in the row itself.
- A prop never changes. A row always shows the same item. If another object takes the item's place in the list, it gets a new row.

## Derived Values Are Read-Only

If you assign to a derived value, you get an error and nothing changes. `X.derived` doesn't take a setter like `computed()` does. For a value that you can read and write, use a GDScript property:

```gdscript
var health := X.state(100)
var max_health := X.state(200)

var health_ratio: float:
	get:
		return float(health.value) / max_health.value
	set(ratio):
		health.value = roundi(ratio * max_health.value)

func _ready():
	X.effect(
		func(): $Bar.value = 100.0 * health_ratio
	)
```

When the effect reads `health_ratio`, the `get` of the property runs and reads `health` and `max_health`. So the effect depends on both. A property isn't cached, so its `get` runs on every read.

`X.is_state()` returns `false` for a derived value, but Vue's `isRef()` returns `true` for a computed ref. Use `X.is_derived()` to check for a derived value.

## Lambdas Copy Local Variables

A JavaScript closure shares the variables around it. A GDScript lambda copies local variables when it is created, so assigning to one inside the lambda doesn't change the original:

```gdscript
var runs := 0
var add_run := func(): runs += 1
add_run.call()
print(runs) # 0
```

Member variables aren't copied, because the lambda gets them through `self`. States are objects, so a copy is still the same state. That is why `count.value += 1` works even if `count` is a local variable.

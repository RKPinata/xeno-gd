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
	X.effect(
		func(): text = "Count is: %d" % count.value
	)
	pressed.connect(func(): count.value += 1)
```

`X.state` takes the place of `ref()`, and tracking works the way you are used to: the function reads `count.value`, so it runs again when `count` changes. What is missing is the template. Your scene takes its place, and effects, such as the one that `X.effect` creates here, write to its nodes.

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

The rest of the template, components, props, `provide`, and `inject` have no counterpart in xeno. In the other direction, three functions have none in Vue's documented API: `X.from`, which [takes a value from another node](./from.md), and `X.batch` and `X.untracked`, which are covered in [Batching and Tracking](./batching.md).

## No Deep Reactivity

In Vue, `ref()` and `reactive()` wrap an object in a proxy, so they notice changes anywhere inside it. xeno has no proxies. A state notices when its `.value` is replaced, but nothing that happens inside the value. `X.state` behaves like `shallowRef()`:

<!-- given: var items := X.state(["sword"]) -->
```gdscript
items.value.append("bow")           # nothing runs
X.mark_changed(items)               # now it does, like triggerRef()

items.value = items.value + ["axe"] # a new array also works
```

For the same reason, there is nothing like the `deep` option of `watch()`. Changes made in place are discussed in more detail in [State](./state.md#change-arrays-and-dictionaries).

Where you would use `reactive()`, make a class whose members are states:

```gdscript
class Player:
	var name := X.state("Ann")
	var health := X.state(100)
```

States are **never unwrapped** for you, so `.value` is always needed: `player.health.value`, not `player.health`.

## Effects Are Synchronous

When you change a ref, Vue does not run your watchers right away. It queues them and runs them later, once per tick. xeno has no scheduler. Effects run before the write returns, as watchers do with `flush: 'sync'`:

<!-- given: var health := X.state(100) -->
```gdscript
X.effect(
	func(): $Label.text = str(health.value)
)
health.value = 70
print($Label.text) # 70
```

You never wait for an update, so there is no `nextTick()`. In return, two writes run a dependent effect twice. To run it once, group them with `X.batch`:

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

## Effects Belong to Nodes

Vue ties a watcher to the component whose `setup()` is running, and stops it when that component is unmounted. xeno has no current component. Instead, an effect belongs to an owner, and stops when the owner goes away. The owner is the node you pass as `owner`, or else the scope that is running, or else the node that the callback uses.

Most of the time, the callback uses its node, and there is nothing to pass. But there are a few consequences that you may not expect:

- **A callback that uses only local variables has no node.** Creating its effect reports an error, unless something else owns it. To fix this, pass `self` as the last argument.

- **Removing a node from the tree does not stop its effects.** Only freeing it does. There is no equivalent of unmounting.

- **You can create effects after an `await`.** In Vue, a watcher that is created in an async callback is not bound to the component. In xeno, the callback still belongs to its node, for example after an `await` in `_ready()`. The callback itself, on the other hand, must not `await`.

[Lifetime and Owners](./lifetime.md) has the full rules.

## Nested Effects Stop When the Outer One Re-Runs

In Vue, a `watchEffect()` that is created inside another one keeps running when the outer one runs again, so each outer run adds one more. In xeno, the inner effect belongs to the outer effect, which stops it before running again, unless the inner one belongs to another node. See [Effects](./effect.md#create-effects-inside-effects) for an example.

## There Is No `watch`

`watchEffect()` has a counterpart, but `watch()` does not. In Vue, it is the place for everything that should happen when a value changes. In Godot, there are two better places, depending on what you want to do:

- **To keep something matching a value, use `X.effect`.** This is a `watch()` with `immediate: true`. It covers the start as well, so there is no second line that sets things up.

- **To react to something that happened, connect to a signal.** A Vue app often has to watch a value to find out that something happened. In Godot, the function that causes it can send a signal, and that is how the rest of the engine works. [Values and Events](./events.md) helps you to tell the two apart.

What you know from the arguments of `watch()` is still possible:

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

[`X.each`](./lists.md) does the job of `v-for`: it keeps one node for each item, and a node stays with its item when the list changes. However, some things work differently:

- **Items are matched with `is_same()`, not by a key.** If you load a list again as new objects, all rows are made again, where Vue would find the old ones by their `id`.

- **The function that makes a row is not a template.** It runs once for each item, like the `setup` of a component. Setting `row.tower = tower` in it is like passing a prop. What changes in the row goes in an `X.effect`, in this function or in the row itself.

- **A prop never changes.** A row always shows the same item. If another object takes the item's place in the list, it gets a new row.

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
	X.effect(
		func(): $Bar.value = 100.0 * health_ratio
	)
```

The effect never mentions a state, but still follows `health` and `max_health`. Reading the property runs its getter, and what the getter reads is tracked. Unlike a derived value, a property is not cached.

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

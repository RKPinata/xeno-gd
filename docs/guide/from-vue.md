# Coming from Vue

The API of xeno is modelled on Vue's reactivity functions, so most of what you know carries over. This page maps the names and lists the differences.

## API mapping

| Vue | xeno |
| --- | --- |
| `ref(v)`, `shallowRef(v)` | `X.ref(v)`, always shallow |
| `reactive(obj)` | none, use [a class with ref members](#no-deep-reactivity) |
| `computed(fn)` | `X.computed(fn)`, read-only |
| `computed({ get, set })` | none, use [a property](#computeds-are-read-only) |
| `watchEffect(fn)` | `X.effect(fn, owner)` |
| `watch(source, cb, options)` | `X.watch(source, cb, immediate, owner)` |
| `onWatcherCleanup(fn)` | return a `Callable` from the effect or watch callback |
| the stop handle | `.stop()` on the returned effect |
| `effectScope()` | `X.effect_scope(fn, owner)`, with `.run(fn)` and `.stop()` |
| `triggerRef(r)` | `X.trigger(r)` |
| `nextTick()` | none, effects are [synchronous](#effects-are-synchronous) |
| `isRef(x)` | `X.is_ref(x) or X.is_computed(x)` |

`X.batch` and `X.untracked` have no counterpart in Vue's documented API. See [Batching and tracking](./batching.md).

Templates, components, props, `provide` and `inject` have no counterpart either. Your scene takes the place of the template, and effects write to its nodes.

## No deep reactivity

There are no proxies. A ref notices when its `.value` is replaced, and nothing that happens inside the value. `X.ref` behaves like `shallowRef`:

<!-- given: var items := X.ref(["sword"]) -->
```gdscript
items.value.append("bow")           # nothing runs
X.trigger(items)                    # now it does, like triggerRef()

items.value = items.value + ["axe"] # a new array also works
```

Where you would use `reactive()`, make a class whose members are refs. Refs are never unwrapped for you, so `.value` is always needed:

```gdscript
class Player:
	var name := X.ref("Ann")
	var health := X.ref(100)
```

For the same reason `X.watch` has no `deep` option. [Refs](./refs.md#change-arrays-and-dictionaries) covers changes made in place.

## Effects are synchronous

Vue queues watchers and runs them later, once per tick. xeno has no scheduler. Effects run before the write returns, as with `flush: 'sync'`:

<!-- given: var health := X.ref(100) -->
```gdscript
X.effect(func(): $Label.text = str(health.value))
health.value = 70
print($Label.text) # 70
```

You never wait for an update, so there is no `nextTick()`. In return, two writes run a dependent effect twice. Group them with `X.batch` to run it once:

<!-- given: var health := X.ref(100) -->
<!-- given: var shield := X.ref(50) -->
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

## Effects belong to nodes

Vue ties a watcher to the component whose `setup()` is running. xeno has no current component. An effect belongs to the node you pass as `owner`, or else to the effect, scope or computed that is running, or else to the node its callback uses. It stops when that owner goes away.

What this changes:

- **A callback that uses only local variables has no node.** Creating its effect reports an error unless something else owns it. Pass `self` as the last argument.
- **Removing a node from the tree does not stop its effects.** Freeing it does. There is no equivalent of unmounting.
- **You can create effects after an `await`.** In `_ready()`, for example, the callback still belongs to its node. The callback itself must not `await`.

[Lifetime and owners](./lifetime.md) has the full rules.

## Nested effects stop when the outer one re-runs

In Vue, a `watchEffect` created inside another one keeps running when the outer one runs again, so each outer run adds one more. In xeno the inner effect belongs to the outer effect, which stops it before running again. See [Effects](./effects.md#create-effects-inside-effects).

## `watch` takes positional arguments

There is no options object. `immediate` is the third argument and `owner` the fourth, so passing an owner means writing `immediate` too:

<!-- given: var health := X.ref(100) -->
```gdscript
X.watch(health, func(now, old): print(old, " -> ", now), false, self)
```

- The callback receives the new value, then the old one, as in Vue. It may take fewer parameters.
- With `immediate`, the first old value is `null`. Leave that parameter untyped: `old: int` fails with a script error.
- The callback is not tracked, as in Vue. Refs it reads do not cause it to run again.
- Vue calls a watcher again when its callback writes to the source. xeno does not do so at once, but [a later update may](./watchers.md#write-to-the-source-from-the-callback). Other effects see the value right away.
- There is no `once` option and no pausing. Call `.stop()` on the returned effect.

An array of sources is not accepted. Return the array from a getter, which gives a new array whenever one of them changes:

<!-- given: var health := X.ref(100) -->
<!-- given: var shield := X.ref(50) -->
```gdscript
X.watch(func(): return [health.value, shield.value], func(now): print(now), false, self)
```

## Computeds are read-only

Assigning to a computed reports an error and changes nothing. For a value that can be read and written, use a GDScript property. Reading it inside an effect is tracked, because its getter reads refs:

```gdscript
var health := X.ref(100)
var max_health := X.ref(200)

var health_ratio: float:
	get:
		return float(health.value) / max_health.value
	set(ratio):
		health.value = roundi(ratio * max_health.value)

func _ready():
	X.effect(func(): $Bar.value = 100.0 * health_ratio)
```

Unlike a computed, a property is not cached.

`X.is_ref()` returns `false` for a computed, where Vue's `isRef()` returns `true`. Use `X.is_computed()` to check for one.

## Lambdas copy local variables

A JavaScript closure shares the variables around it. A GDScript lambda copies local variables when it is created, so assigning to one inside the lambda does not change the original:

```gdscript
var runs := 0
var add_run := func(): runs += 1
add_run.call()
print(runs) # 0
```

Member variables are not copied, because the lambda reaches them through `self`. Refs are objects, so a copy refers to the same ref, and `count.value += 1` works on a local `count`.

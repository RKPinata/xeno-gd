# xeno-gd

Fine-grained reactivity for Godot 4. Refs, computed values and effects in pure GDScript, with an API that Vue users will recognise. No autoload, no plugin to enable, no dependencies.

```gdscript
var health: ReactiveRef = Reactive.ref(100)
var is_dead: ReactiveComputed = Reactive.computed(func() -> bool: return health.value <= 0)

func _ready() -> void:
	# Runs now, and again whenever something it read changes.
	Reactive.effect(func() -> void: $Bar.value = health.value)
	# Runs only on change. The callback itself is not tracked.
	Reactive.watch(is_dead, func(dead: bool) -> void: $Corpse.visible = dead)

func hit(damage: int) -> void:
	health.value -= damage
```

- **Automatic tracking.** Dependencies are whatever the latest run read, so branches that were not taken cost nothing.
- **Lazy computeds.** They run on the first read, then only when a dependency changed. If the result is the same, nothing downstream runs.
- **Synchronous effects.** They run before the write returns. Use `Reactive.batch(fn)` to group writes.
- **Cleanup.** An effect may return a `Callable`, which runs before its next run and when it stops.
- **In-place changes** to an array, dictionary or object go unnoticed: replace the value, or call `Reactive.trigger(ref)`.

## Install

Copy `addons/xeno/` into your project's `addons/` folder. Its classes are then available everywhere: `Reactive` is the API, the others start with `Reactive` too.

Needs Godot 4.5 or later.

## Lifetime

Every effect and scope has one owner that stops it. The first of these that applies:

1. the `owner` node passed as the last argument
2. the effect, scope or computed that is running when it is created
3. the node its callback belongs to

An effect with none of these is an error, because nothing would ever stop it. (It still runs.) To manage effects yourself, create them in a scope. Only scopes may go without an owner:

```gdscript
var scope: ReactiveEffectScope = Reactive.effect_scope()
scope.run(func() -> void: Reactive.effect(func() -> void: print(count.value)))
scope.stop()
```

Things to know:

- **A lambda belongs to a node only if it uses `self` or a member.** `func(d: bool) -> void: print(d)` does not, so pass `self` as the owner.
- **Adding a node to the tree inside an effect runs its `_ready` there**, so by rule 2 its effects belong to that effect and stop when it re-runs. Spawn nodes from `watch` or `untracked`, or have them pass `self` as the owner.
- **Nothing counts as running inside `untracked`, a `watch` callback or a cleanup.** Effects created there need an owner by rule 1 or 3, or a scope.

The owner's effects stop when it is deleted, in whichever way. Leaving the tree or being reparented does not stop them. This works through a hidden internal child node. The owner itself still works when its cleanups run, but children added after its first effect are already gone.

A computed needs no owner: it detaches when the last reference to it is dropped. In a class that is itself reference counted (`RefCounted`, `Resource`), give a computed member a method rather than a lambda that uses `self`. Such a lambda keeps its object alive, which keeps the computed alive, so neither is ever freed.

## API

| | |
| --- | --- |
| `Reactive.ref(value)` | A value: `.value` |
| `Reactive.computed(getter)` | A derived value: `.value`, read-only |
| `Reactive.effect(fn, owner)` | Runs now and on change: `.stop()`, `.active` |
| `Reactive.watch(source, callback, immediate, owner)` | Calls back with the new and old value |
| `Reactive.effect_scope(fn, owner)` | Groups effects: `.run(fn)`, `.stop()`, `.active` |
| `Reactive.trigger(source)` | Announces a change made in place |
| `Reactive.batch(fn)`, `start_batch()`, `end_batch()`, `get_batch_depth()` | Group writes |
| `Reactive.untracked(fn)`, `get_active_sub()`, `set_active_sub(sub)` | Control tracking |
| `Reactive.is_ref(x)`, `is_computed(x)`, `is_effect(x)`, `is_effect_scope(x)` | Type checks |

## Good to know

- **Values are compared with `is_same()`.** Arrays and dictionaries count as changed only when replaced, NaN equals itself, and `1` differs from `1.0`.
- **An error aborts only the callback it happens in**, which then returns its type's default value. Other effects still run. A computed that fails takes that default as its value.
- **Effects may be stopped at any moment**, even by their own run. Everything the run created is stopped too, and its cleanup runs.

## Limits

- Main thread only.
- Do not keep a computed that has been read in a `static var`: Godot then reports leaked objects when the game quits. Hold it on a node or autoload.
- Callbacks must not `await`. Godot reports an error, and whatever happens after the `await` is neither tracked nor batched, nor can it return a cleanup.
- Chains of computeds recurse on their first read, which fails at a little over 500 levels, and when they are dropped, which prints engine errors from about 340. Updates do not recurse.

## Performance

Recomputing one value costs about 6 µs and reading one about 0.5 µs on a cloud CPU. That suits UI and game state, not work on hundreds of entities every frame.

## Development

The repository root is a Godot project that holds the addon, its tests and [GUT](https://github.com/bitwes/Gut). The tests need Godot 4.7, because this version of GUT does. Import the project once, then run them:

```sh
godot --headless --path . --import
godot --headless --path . -s res://addons/gut/gut_cmdln.gd -gexit
```

There is also a fuzzer, see [docs/upstream.md](docs/upstream.md).

## License

MIT. Ported from [alien-signals](https://github.com/stackblitz/alien-signals) by Johnson Chu.

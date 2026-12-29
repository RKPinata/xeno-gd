# xeno-gd

Fine-grained reactivity for Godot 4. Refs, computed values and effects in pure GDScript, ported from [alien-signals](https://github.com/stackblitz/alien-signals) with a Vue-inspired API. No autoload, no plugin to enable, no dependencies.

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

| alien-signals | Here |
| --- | --- |
| `signal(v)`, `s()`, `s(v)` | `Reactive.ref(v)`, `.value`, `.value = v` (`signal` is a GDScript keyword) |
| `computed(fn)`, `c()` | `Reactive.computed(fn)`, `.value` |
| `effect(fn)`, returns dispose | `Reactive.effect(fn, owner)`, `.stop()`, `.active` |
| `effectScope(fn)`, returns dispose | `Reactive.effect_scope(fn, owner)`, `.run(fn)`, `.stop()`, `.active` |
| `trigger(s)`, `trigger(fn)` | `Reactive.trigger(ref_or_fn)` |
| `startBatch`, `endBatch`, `getBatchDepth` | `start_batch`, `end_batch`, `get_batch_depth`, and `batch(fn)` |
| `getActiveSub`, `setActiveSub` | `get_active_sub`, `set_active_sub`, and `untracked(fn)` |
| `isSignal`, `isComputed`, `isEffect`, `isEffectScope` | `is_ref`, `is_computed`, `is_effect`, `is_effect_scope` |
| `createReactiveSystem({...})` | extend `ReactiveSystem` |
| none | `Reactive.watch(source, callback, immediate, owner)` |

## Differences from upstream

The port follows alien-signals 3.2.1 plus the `trigger` fix that is on its main branch but not released yet. Behaviour matches except for the following.

**Errors do not propagate**, because GDScript has no exceptions. A script error aborts only the callback it happens in, which then returns its type's default value. A callback that cannot be called at all (say, with the wrong number of parameters) reports an error and counts as returning null.

- The other effects of the same flush still run; upstream abandons them.
- A computed that fails takes that default as its value. Its readers are not aborted.
- An effect whose cleanup fails keeps running; upstream's stays dead.

**Equality is `is_same()`** instead of `===`. NaN equals itself (as in Vue), and `1` differs from `1.0`.

**Stopping is safe at any moment.** In upstream, an effect that is stopped by its own run, or by a cleanup during teardown, can run once more, leave nested effects running, lose the cleanup it returned, corrupt the graph or throw a `TypeError`. Here it stops, along with everything its run created, and its cleanup runs.

**One recompute more, rarely.** When a computed loses its last subscriber during its own evaluation, upstream forgets to detach it from what it reads. Here it is detached, so a computed it was reading may run once more on its next read. That only shows if the getter has side effects or uses its previous result.

**Effects must have an owner.** Upstream allows effects without one, which JavaScript can garbage collect. Godot counts references, and an effect and what it reads refer to each other, so it would never be freed.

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

`tests/` holds ports of alien-signals' own specs (`test_effect.gd`, `test_effect_scope.gd`, `test_trigger.gd`) and of its conformance suite (`conformance/`, 179 cases from `reactive-framework-test-suite` 0.0.2, numbered as upstream). The rest covers what is specific to this port.

The fuzzer runs random programs on both this port and the original JavaScript library, and compares everything they do. It needs Node.js, npm and git, and downloads alien-signals from npm.

```sh
python3 tools/fuzz/fuzz.py                  # expect no differences
python3 tools/fuzz/fuzz.py --help
```

It compares against alien-signals with the patches in `tools/fuzz/patches/` applied, which are the deliberate differences listed above in code. When porting a newer alien-signals, run the fuzzer first and then the tests: most bugs in this port were found that way, not by the ported tests.

## License

MIT, like alien-signals. See `LICENSE`.

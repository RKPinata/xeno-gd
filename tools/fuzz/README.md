# Relation to alien-signals

For maintainers. xeno's algorithm is that of alien-signals: `native/graph.blood` follows its `system.ts` and `native/engine.blood` its `index.ts`, close enough that upstream fixes can be carried over.

## API mapping

| alien-signals | xeno |
| --- | --- |
| `signal(v)`, `s()`, `s(v)` | `X.state(v)`, `.value`, `.value = v` (`signal` is a GDScript keyword) |
| `computed(fn)`, `c()` | `X.derived(fn)`, `.value` |
| `effect(fn)`, returns dispose | `X.sync(fn, owner)`, `.stop()`, `.active` |
| `effectScope(fn)`, returns dispose | `X.scope(fn, owner)`, `.run(fn)`, `.stop()`, `.active` |
| `trigger(s)`, `trigger(fn)` | `X.mark_changed(state_or_fn)` |
| `startBatch`, `endBatch`, `getBatchDepth` | `start_batch`, `end_batch`, `get_batch_depth`, and `batch(fn)` |
| `getActiveSub`, `setActiveSub` | `get_active_sub`, `set_active_sub`, and `untracked(fn)` |
| `isSignal`, `isComputed`, `isEffect`, `isEffectScope` | `is_state`, `is_derived`, `is_listener`, `is_scope` |
| `createReactiveSystem({...})` | extend `ReactiveSystem` |
| none | `X.on_change(source, callback, owner)` |

Below, *effect* and *computed* are upstream's names for a listener and a derived value. So they are in the ported tests and in the fuzzer.

## Differences from upstream

The port follows alien-signals 3.2.1 plus the `trigger` fix that is on its main branch but not released yet. Behaviour matches except for the following.

**Errors do not propagate**, because GDScript has no exceptions. A script error aborts only the callback it happens in, which then returns its type's default value. A callback that cannot be called at all (say, with the wrong number of parameters) reports an error and counts as returning null.

- The other effects of the same flush still run; upstream abandons them.
- A computed that fails takes that default as its value. Its readers are not aborted.
- An effect whose cleanup fails keeps running; upstream's stays dead.

**Equality is `is_same()`** instead of `===`. NaN equals itself, and `1` differs from `1.0`.

**Stopping is safe at any moment.** In upstream, an effect that is stopped by its own run, or by a cleanup during teardown, can run once more, leave nested effects running, lose the cleanup it returned, corrupt the graph or throw a `TypeError`. Here it stops, along with everything its run created, and its cleanup runs.

**No effect goes deaf.** In upstream, an effect that writes a signal behind a computed it has read misses later writes, if its own writes reach the computed twice in one run: two writes, or one that the computed reads along two ways. Here it runs again at the next write.

**A running effect is not queued because of its nested effects.** Upstream queues an effect together with the nested one that a write reaches, even in the middle of its own run. Then it can run again inside that run, without end, or never again if it has no dependency at that moment. Here only the nested one is queued.

**One recompute more, rarely.** When a computed loses its last subscriber during its own evaluation, upstream forgets to detach it from what it reads. Here it is detached, so a computed it was reading may run once more on its next read. That only shows if the getter has side effects or uses its previous result.

A few of the fuzzer's programs in 100,000 still differ, because of an effect inside a computed whose cleanup writes. `--shrink 9:713` shows one.

**Effects must have an owner.** Upstream allows effects without one, which JavaScript can garbage collect. Godot counts references, and an effect and what it reads refer to each other, so it would never be freed.

## Tests

`tests/` holds ports of alien-signals' own specs (`test_sync.gd`, `test_scope.gd`, `test_mark_changed.gd`) and of its conformance suite (`conformance/`, 179 cases from `reactive-framework-test-suite` 0.0.2, numbered as upstream). The rest covers what is specific to this port.

The fuzzer runs random programs on both this port and the original JavaScript library, and compares everything they do. It needs Node.js, npm and git, and downloads alien-signals from npm.

```sh
python3 tools/fuzz/fuzz.py                  # expect no differences
python3 tools/fuzz/fuzz.py --help
```

`--values string` or `--values object` puts something else than numbers in the states.

It compares against alien-signals with the patches in `tools/fuzz/patches/` applied, which are the deliberate differences above, in code. When porting a newer alien-signals, run the fuzzer first and then the tests: most bugs in this port were found that way, not by the ported tests.

`more.py` runs random programs with what alien-signals does not have: owners, scopes that are filled later, errors, callbacks that cannot be called, and derived values that are made and dropped along the way. It checks that nothing crashes, leaks or keeps running. It needs only Godot and takes `--values` too.

```sh
python3 tools/fuzz/more.py                       # expect no differences
python3 tools/fuzz/more.py --against ../before   # the same as a second checkout, with its core built
python3 tools/fuzz/more.py --record              # after a deliberate change
```

Seeds 1 to 4, the default, also have to do exactly what they did before. `more.json` has their fingerprints, and `--record` writes new ones.

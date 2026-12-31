# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org).

## Unreleased

### Added

- [Instructions for coding agents](skills/xeno-report/SKILL.md) that find out whether a problem comes from xeno, and draft the issue. [How to use them](CONTRIBUTING.md#report-a-bug).

## 0.3.0 - 2026-12-31

### Added

- [One command updates xeno](docs/guide/getting-started.md#update). It downloads the newest release, shows what changed, and replaces `addons/xeno`. It is part of xeno from this version on, so replace the folder by hand one last time.
- [`X.VERSION`](docs/reference/api.md#version), the version of xeno in your project.

## 0.2.1 - 2026-12-31

### Fixed

- xeno works in Godot 4.5 again. In 0.2.0, its scripts did not compile there.
- The download no longer holds the library for Windows twice.

## 0.2.0 - 2026-12-31

### Added

- xeno runs on the web. [Turn on Extensions Support](docs/guide/getting-started.md#export-to-the-web) in the export preset.
- [`X.from`](docs/guide/from.md), which takes a value from another node that may come and go. It gets the name of a group or a node, and a fallback for while there is none.
- [`X.each`](docs/guide/lists.md), which keeps one node for each item of a list, in order. An item that stays keeps its node. In a debug build, it warns when the list was changed in place, for example with `cities.value.append(city)`.
- [Types for states](docs/guide/state.md#give-the-value-a-type). Write one down, as in `var health: ReactiveInt = X.state(100)`, and the editor checks it. There is a class for `int`, `float`, `bool`, `String`, `Vector2`, `Vector2i`, `Vector3`, `Vector3i`, `Color`, `StringName` and `NodePath`. Extend `ReactiveState` for a type of your own.

### Changed

- `X.sync` is now [`X.effect`](docs/guide/effect.md), `ReactiveListener` is `ReactiveEffect`, and `X.is_listener` is `X.is_effect`. Replace the names in your project; what they do is the same.
- The download is now `xeno.zip`. To update, close the project and replace the folder `addons/xeno`.
- A state that starts as a number, a boolean, text, a vector (`Vector2`, `Vector2i`, `Vector3` or `Vector3i`), a color, a `StringName` or a `NodePath` keeps that type. Start it with `X.state()` if it has to hold `null` or different types.
- A node that is spawned inside an effect keeps its own effects when the outer one runs again. They belong to [the node of their callback](docs/guide/lifetime.md#the-four-owner-rules) now, unless that is also the node of the outer effect. In return, a method of another node that creates an effect [adds one more](docs/guide/lifetime.md#effects-that-pile-up) each time an effect calls it.
- What a node does in its `_ready()` is [its own business](docs/guide/lifetime.md#nodes-spawned-inside-effects), also when an effect or scope adds it to the tree. What it reads there no longer runs that effect again, and what it creates there no longer stops with it. If nothing else owns what it creates, that is now an error, as for a node that you place by hand.
- Adding many children to a node that owns effects is much faster if your code looks at the children in between, for example with `get_index()` or `move_child()`.

### Removed

- `X.on_change`. It mixed two things: [values and events](docs/guide/events.md). To keep something matching a value, use `X.effect`, which also runs at the start. For something that happens once, such as a sound, send a Godot signal from the function that causes it. If you need the old value, [remember it](docs/guide/events.md#compare-with-the-last-value).
- The version in pure GDScript. Only the one with the native core is left, so xeno does not run on phones and Macs with an Intel processor for now.

### Fixed

- An effect whose cleanup frees the object of its own callback stops, instead of calling it once more, which was an error.
- An effect that writes to a state behind a derived value it has read no longer misses later changes of that state. This happened if its writes reached the derived value twice in one run, for example with two writes.
- An effect that has nested effects no longer runs again in the middle of its own run, possibly without end, when it writes to a state that a nested one reads. It also no longer stops reacting if it stops that nested effect in the same batch.
- A cleanup that is a method, such as `return buff.undo`, also runs when the effect stops if only the effect's own function held the object.
- `stop` of an effect or scope works from a signal or a cleanup when no variable holds the effect or scope any more. In the native version, it did nothing.

## 0.1.0 - 2026-12-30

### Added

- `X.state`, `X.derived`, `X.sync`, `X.on_change`, `X.mark_changed`, `X.scope`, `X.batch` and `X.untracked`.
- Listeners that stop when the node that owns them is freed.
- Documentation, an example game and a benchmark.
- [Instructions for coding agents](skills/xeno/SKILL.md), which install xeno and use it.
- A [native version](native/README.md) with the same API, for Windows, Linux and Macs with Apple silicon.

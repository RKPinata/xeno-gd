# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org).

## Unreleased

### Added

- [`X.sync_each`](docs/guide/lists.md), which keeps one node for each item of a list, in order. An item that stays keeps its node.
- [Types for states](docs/guide/state.md#give-the-value-a-type). Write one down, as in `var health: ReactiveInt = X.state(100)`, and the editor checks it. Extend `ReactiveState` for a type of your own.

### Changed

- A state that starts as a number, a boolean or text keeps that type. Start it with `X.state()` if it has to hold `null` or different types.
- Adding many children to a node that owns listeners is much faster if your code looks at the children in between, for example with `get_index()` or `move_child()`.

## 0.1.0 - 2026-12-30

### Added

- `X.state`, `X.derived`, `X.sync`, `X.on_change`, `X.mark_changed`, `X.scope`, `X.batch` and `X.untracked`.
- Listeners that stop when the node that owns them is freed.
- Documentation, an example game and a benchmark.
- [Instructions for coding agents](skills/xeno/SKILL.md), which install xeno and use it.
- A [native version](native/README.md) with the same API, for Windows, Linux and Macs with Apple silicon.

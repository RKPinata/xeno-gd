# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org).

## 0.1.0 - 2026-12-30

### Added

- `X.state`, `X.derived`, `X.sync`, `X.on_change`, `X.mark_changed`, `X.scope`, `X.batch` and `X.untracked`.
- States that keep the type they start with. Write it down, as in `var health: ReactiveInt = X.state(100)`, and the editor checks it. Extend `ReactiveState` for a type of your own.
- Listeners that stop when the node that owns them is freed.
- Documentation, an example game and a benchmark.
- [Instructions for coding agents](skills/xeno/SKILL.md), which install xeno and use it.
- A [native version](native/README.md) with the same API, for Windows, Linux and Macs with Apple silicon.

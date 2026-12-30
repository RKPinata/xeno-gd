# Example game

A small shooting gallery whose state is all `X.state` and `X.derived`. The panel on the right draws the reactive graph of the running game: a node lights up when it is written, recomputed or run.

<GodotDemo />

Click an enemy to hit it, and press <kbd>R</kbd> to reload. Then try these:

- **Turn on "Show accuracy".** The `$Accuracy` listener starts to read `accuracy`, and an edge appears between them. Turn it off and the edge is gone. `accuracy` is not computed again until something reads it.
- **Watch `is_empty` while you shoot.** Every shot recomputes it, but `$Reload` runs only when the answer changes.
- **Defeat an enemy.** Each one has a `health` state and listeners of its own. They leave the graph when the enemy is freed.

## Run it yourself

The [repository](https://github.com/RKPinata/xeno-gd) is a Godot 4.7 project, and the game is its main scene. Clone it, open it in the editor and press <kbd>F5</kbd>.

## How it is built

| File | What it does |
| --- | --- |
| [`state.gd`](https://github.com/RKPinata/xeno-gd/blob/main/examples/state.gd) | The state: five values and three derived values, without any scene |
| [`hud.gd`](https://github.com/RKPinata/xeno-gd/blob/main/examples/hud.gd) | One listener for each thing on screen |
| [`enemy.gd`](https://github.com/RKPinata/xeno-gd/blob/main/examples/enemy.gd) | An enemy with its own state |
| [`game.gd`](https://github.com/RKPinata/xeno-gd/blob/main/examples/game.gd) | Input and spawning |
| [`graph_view.gd`](https://github.com/RKPinata/xeno-gd/blob/main/examples/graph_view.gd) | The panel that draws the graph |

The state does not know about the scene, and the scene does not know how the state changes. This is the whole of `state.gd`, apart from its comments:

```gdscript
extends RefCounted

const CLIP := 8
const POINTS := 10

var score := X.state(0)
var ammo := X.state(CLIP)
var shots := X.state(0)
var hits := X.state(0)
var show_accuracy := X.state(false)

var wave := X.derived(_get_wave)
var is_empty := X.derived(_get_is_empty)
var accuracy := X.derived(_get_accuracy)

func shoot(is_hit: bool) -> void:
	X.batch(func():
		ammo.value -= 1
		shots.value += 1
		if is_hit:
			hits.value += 1)

func reload() -> void:
	ammo.value = CLIP

func _get_wave() -> int:
	return score.value / 50 + 1

func _get_is_empty() -> bool:
	return ammo.value <= 0

func _get_accuracy() -> int:
	return roundi(100.0 * hits.value / shots.value) if shots.value > 0 else 0
```

The derived values are given methods instead of lambdas, because the class is reference counted. [Derived values](./guide/derived.md) explains why. The three writes of a shot are [batched](./guide/batching.md), so each listener runs once per shot.

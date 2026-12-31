# Example Game

This is a small shooting gallery whose state consists entirely of `X.state` and `X.derived`. The panel on the right draws what depends on what in the running game, so you can see what happens inside xeno while you play. Circles are states, squares are derived values, and hexagons are effects. A shape lights up when it is written, computed, or run:

<GodotDemo />

Click an enemy to hit it, and press <kbd>R</kbd> to reload. Here are a few things to try:

- **Turn on "Show accuracy".** The `$Accuracy` effect starts to read `accuracy`, and a line appears between them. Turn it off, and the line is gone. From then on `accuracy` is not computed again until something reads it.

- **Watch `is_empty` while you shoot.** Every shot computes it again, but `$Reload` runs only when the answer changes.

- **Defeat an enemy.** Each enemy has a `health` state and effects of its own. They leave the graph when the enemy is freed.

## Run It Yourself

The [repository](https://github.com/RKPinata/xeno-gd) is a Godot 4.7 project, and the game is its main scene. Clone it and unpack [`xeno.zip`](https://github.com/RKPinata/xeno-gd/releases/latest/download/xeno.zip) in its folder, which adds the compiled core of xeno. Then open the project in the editor, and press <kbd>F5</kbd>.

## How It Is Built

These are the files to look at:

| File | What it does |
| --- | --- |
| [`state.gd`](https://github.com/RKPinata/xeno-gd/blob/main/examples/state.gd) | The state: five values and three derived values, without any scene |
| [`hud.gd`](https://github.com/RKPinata/xeno-gd/blob/main/examples/hud.gd) | One effect for each thing on screen |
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

There are two things to note here. The derived values are given methods instead of lambdas, because the class is reference counted. We discuss why in [How Long a Derived Value Lives](./guide/derived.md#how-long-a-derived-value-lives). And the writes of a shot are [batched](./guide/batching.md), so each effect runs once per shot rather than once per write.

The enemy shows the difference between [a value and an event](./guide/events.md). A dead enemy falls over, so an effect that reads `is_dead` takes care of it. Points are given only once, at the moment it dies. For that, `hit()` sends the signal `died`.

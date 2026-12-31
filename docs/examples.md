# Example Game

This is a small shooting gallery made with xeno. The panel on the right shows what depends on what in the running game, so you can see what xeno does while you play. Circles are states, squares are derived values, and hexagons are effects. A state lights up when it changes, and the others light up when their function runs:

<GodotDemo />

Click an enemy to hit it, and press <kbd>R</kbd> to reload. Some things to try:

- Turn on "Show accuracy". The `$Accuracy` effect starts to read `accuracy`, and a line appears between them. Turn it off, and the line is gone. `accuracy` isn't worked out again until something reads it.
- Watch `is_empty` while you shoot. It is worked out again on every shot, but `$Reload` only runs when the result changes.
- Defeat an enemy. Each enemy has its own `health` state and its own effects. They disappear from the graph when the enemy is freed.

## Run It Yourself

The [repository](https://github.com/RKPinata/xeno-gd) is a Godot 4.7 project, and the game is its main scene. Clone it and unpack [`xeno.zip`](https://github.com/RKPinata/xeno-gd/releases/latest/download/xeno.zip) in its folder. This adds the compiled core of xeno, which isn't in the repository. Then open the project in the editor, and press <kbd>F5</kbd>.

## How It Is Built

| File | What it does |
| --- | --- |
| [`state.gd`](https://github.com/RKPinata/xeno-gd/blob/main/examples/state.gd) | Five states and three derived values, without any scene |
| [`hud.gd`](https://github.com/RKPinata/xeno-gd/blob/main/examples/hud.gd) | One effect for each thing on screen |
| [`enemy.gd`](https://github.com/RKPinata/xeno-gd/blob/main/examples/enemy.gd) | An enemy with its own state |
| [`game.gd`](https://github.com/RKPinata/xeno-gd/blob/main/examples/game.gd) | Input and spawning |
| [`graph_view.gd`](https://github.com/RKPinata/xeno-gd/blob/main/examples/graph_view.gd) | The panel that draws the graph |

`state.gd` doesn't use the scene at all. This is the whole file, without its comments:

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

The derived values get methods instead of lambdas, because the class is reference counted. [How Long a Derived Value Lives](./guide/derived.md#how-long-a-derived-value-lives) says why. The writes of a shot are [batched](./guide/batching.md), so each effect runs once per shot.

An enemy has both [a value and an event](./guide/events.md). An effect that reads `is_dead` makes a dead enemy fall over. You get the points once, when the enemy dies, so `hit()` emits the signal `died`.

# A grand strategy game

Grand strategy games looked like the best case for xeno: many screens, and numbers that depend on many things. So we built a small one, to see if plain Godot is enough.

**It is.** One signal and a panel that refreshes itself do the job. xeno is as fast if only the panel uses it, and five times slower if the whole game does.

```sh
GODOT=/path/to/godot experiments/run.sh grand_strategy
```

## What we built

5,000 provinces with 10 values each. Every day, 5 of the values change in every province. A panel shows 10 totals of one country, which has 100 provinces. [`run.gd`](run.gd) has it in three ways:

| | The provinces | The panel |
| --- | --- | --- |
| **Plain** | Plain variables | Refreshes on one signal, `changed`, while it is on screen |
| **States everywhere** | Every value is an `X.state` | One `X.effect` for each total |
| **States for the panel** | Plain variables | One `X.effect` for each total. They follow a state that is written when something changed |

In 400 random steps, with days, actions of the player, other countries and a hidden panel, all three showed the right numbers.

## Results

| | Plain | States everywhere | States for the panel |
| --- | --- | --- | --- |
| One day, no panel open | 1.4 ms | 7.1 ms | as plain |
| One day, panel open | 1.6 ms | 7.1 ms in `X.batch`, 29 ms without | 1.7 ms |
| Show another country | 0.2 ms | 0.6 ms | 0.2 ms |
| Memory for the provinces | 4 MB | 34 MB | as plain |

Each time is the middle of 6 runs. Single runs were up to 20% away from it.

If the player fast-forwards at one day per frame, the days take 8% of each frame at 60 frames per second with plain variables, and 43% with states everywhere.

## What we learned

- **The game moves in days, so nobody has to know which value changed.** It is enough to know that a day has passed. That is one signal, not one for each of 50,000 values.
- **Only what is on screen has to be right.** The plain panel does nothing while it is hidden, and refreshes when it is shown again.
- **Do not put the simulation in states.** Every read and write costs more, nearly all of them are for provinces that nobody looks at, and `.value` ends up all over the rules of the game.
- **With states everywhere, `X.batch` is easy to forget.** Without it, the totals are worked out again after every write to a province of the country on screen.
- **xeno for the panel alone works well, but adds little.** The game still has to say that something changed, by a write to a state instead of a signal. So the main reason to use xeno, that you cannot forget to update something, is gone. What is left is taste.

## The plain way

```gdscript
# live_panel.gd
class_name LivePanel
extends Control

func _ready():
	Game.changed.connect(_refresh_if_shown)
	visibility_changed.connect(_refresh_if_shown)
	_refresh_if_shown()

func _refresh_if_shown():
	if is_visible_in_tree():
		refresh()

func refresh():
	pass  # Each panel writes its labels here.
```

`Game` is an autoload with the signal `changed`. Emit it after each day, and after each action of the player. Without the second one, a paused game shows old numbers: when we left it out, 22 of the 400 steps were wrong. If all actions go through one function, it is one line.

## When states everywhere would make sense

When values change one at a time, now and then, and many things on screen follow them. An inventory or a settings screen is like that. A simulation that changes everything at once is the opposite.

## What this does not show

- It is a toy. Real rules do more work for each value, so the gap between plain variables and states would be smaller.
- There was one panel. Ten open panels cost ten times as much to refresh, and a panel with slow text or many rows costs more. Refreshing a few times per second, instead of on every day, would help then.
- Drawing and layout are not included. It ran headless, with an editor build of Godot 4.7.2 on a cloud machine with an Intel Xeon processor at 2.10 GHz.
- The memory is what the process grew by. For plain variables this is a bit low, because Godot first uses memory that it already has.
- Nobody made a real game with it. How it feels after a month is not something a benchmark can tell.

The hard parts of these games are still open, and xeno helps with none of them: tables with thousands of rows, tooltips that explain where a number comes from, saving, the AI and the map.

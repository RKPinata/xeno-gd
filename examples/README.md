# Example game

A small shooting gallery that draws its own reactive graph while you play. Open the repository in Godot 4.7 and press <kbd>F5</kbd>.

Click an enemy to hit it, and press <kbd>R</kbd> to reload.

| File | What it does |
| --- | --- |
| [`state.gd`](state.gd) | The state and what is derived from it, without any scene |
| [`hud.gd`](hud.gd) | One listener for each thing on screen |
| [`enemy.gd`](enemy.gd) | An enemy with its own state |
| [`game.gd`](game.gd) | Input and spawning |
| [`graph_view.gd`](graph_view.gd) | The panel that draws the graph |

[Example game](../docs/examples.md) in the docs explains what to look for.

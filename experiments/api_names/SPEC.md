# Spec: `state`, `derived`, `from` and `effect`

Status: built, all four steps. [README](README.md) explains the names. [`prototype.patch`](prototype.patch) is the first try, for the version in GDScript that xeno had then. It applies to commit `5674c64`. "Must" marks what a test has to check, and "today" is before this was built.

What turned out differently:

- **An effect that belongs to no node** is missing from O3 and O4. It counts as another node, so the new effect goes to the node that made `fn`. What the function of a list makes belongs to the row. With the prototype, it outlived the row.
- **O3 was not enough for a spawned node.** What it read in its `_ready()` still ran the effect that spawned it again, so hitting an enemy could spawn another one. Now nothing counts as running in the `_ready()` of a node that an effect adds.
- **The price of O3 is higher** than one more effect for each run: the old ones can write the wrong value. A panel whose `show_unit(unit)` makes an effect shows the health of a unit that is no longer selected. The docs say so.
- **F4:** a node that is given before it enters the tree counts as gone until it does.
- **F5:** Godot does not say in which order nodes joined a group before it was watched. They count in the order of the tree.
- **F8** also covers an object that was freed, and anything that is neither text nor a node.
- **Cost:** 0.3 µs for each node that enters the tree, and 2.9 µs for one that is in the group.
- **`X.on_change` is gone.** The example game got shorter where it spawns enemies, and its enemy a little longer.

## Goal

A script says what it needs from its own side. The player holds its health and knows nobody. A monster takes the health, has its own rule for it, and acts on it.

```gdscript
# player.gd, in the group "player"
class_name Player
extends Node2D

signal hit(damage)

var health := X.state(100)

func take_damage(damage: int):
	health.value = maxi(health.value - damage, 0)
	hit.emit(damage)
```

```gdscript
# monster.gd
extends Node2D

var player_health := X.from("player", func(p): return p.health.value, 100)
var is_enraged := X.derived(func(): return player_health.value < 30)
var speed := 50.0

func _ready():
	X.effect(func(): speed = 120.0 if is_enraged.value else 50.0)
```

**Not part of this:** links that are typed in the editor, limits such as "not below 0", and effects that run once per frame.

## Overview

| Function | Role | Compared with today |
| --- | --- | --- |
| `X.state(value)` | A value that I own | Same |
| `X.derived(getter)` | A value worked out from other values | Same |
| `X.from(who, read, fallback)` | A value that I take from another node | New |
| `X.effect(fn, owner = null)` | Runs a function now, and again whenever a value it used changes | `X.sync` with a new name and a new owner rule |

`X.batch`, `X.mark_changed`, `X.untracked` and `X.scope` stay as they are. `X.on_change` goes, see [Events](#events).

## `X.effect`

```gdscript
static func effect(fn: Callable, owner: Node = null) -> ReactiveEffect
```

| | Rule |
| --- | --- |
| E1 | It must run `fn` once before it returns. |
| E2 | It depends on every `.value` that the latest run read, also in functions that `fn` calls. |
| E3 | It must run again when one of those values is different, and not when the same value is written. |
| E4 | It must run before the write returns, or at the end of the outermost `X.batch`. |
| E5 | If `fn` returns a `Callable`, that is the cleanup. It must run before the next run, and when the effect stops. |
| E6 | `stop()` ends it for good. `active` says whether it is still going. |
| E7 | There are no options. |

E1 to E6 are what `X.sync` does today.

### Who Owns an Effect

An effect stops when its owner is freed. The owner is the first of these that exists:

| | Owner | When |
| --- | --- | --- |
| O1 | The `owner` that was passed | Always |
| O2 | The scope that is running | In `scope.run()` |
| O3 | The node whose script made `fn` | Nothing is running, or an effect of **another** node is |
| O4 | The effect that is running | It was made by the same node, or `fn` belongs to no node |

If there is none, xeno reports an error and the effect still runs, as today.

**O3 is new.** Today, a node that is spawned in an effect loses its own effects when the outer one runs again. It is right at first, and then stops updating without an error. With O3, this must work:

```gdscript
X.effect(func():
	for i in wave.value:
		add_child(enemy_scene.instantiate()))  # Each enemy keeps the effects of its _ready().
```

**The price:** if an effect calls a method of another node, and that method makes an effect, every run adds one more. Five runs left five effects in the prototype, where the old rule leaves one. The docs must say to create effects in `_ready()`. One test has to change for this, `test_on_change_inside_a_sync_belongs_to_that_listener`. The other 350 pass.

## `X.from`

```gdscript
static func from(who: Variant, read: Callable, fallback: Variant) -> ReactiveDerived
```

- `who`: the name of a group, or a node
- `read`: receives the node, and returns the value to take from it
- `fallback`: the value while there is no node. It is required, because a wrong one is easy to miss: with `0` in the example above, all monsters are enraged while there is no player

| | Rule |
| --- | --- |
| F1 | It returns a derived value: read-only, computed when read, and cached. |
| F2 | It depends on what `read` reads, and on whether the node is there. |
| F3 | Without a node, the value must be `fallback`, and `read` must not be called. |
| F4 | A node counts as gone when it leaves the tree, and as back when it enters again. Freeing it does the same. |
| F5 | If a group has several nodes, it must take the one that joined first, and pass over nodes that wait for `queue_free()`. A second player that joins changes nothing. |
| F6 | When that node goes, it must move on to the next one, or to `fallback`. |
| F7 | A node that calls `add_to_group()` in its `_ready()` must be noticed by the next frame. |
| F8 | If `who` is `null`, it must report an error that mentions `@onready`, and use `fallback`. |
| F9 | Nothing is watched until a group is used for the first time. |

**With a node, the variable needs `@onready`**, because an exported variable is still empty when the others are set up:

```gdscript
@export var player: Player
@onready var health := X.from(player, func(p): return p.health.value, 0)
```

**Limits, for the docs:**

- A typo in the name of a group is not an error. It gives the fallback.
- Godot does not say when a node joins or leaves a group while it stays in the tree, so this may be noticed late or not at all.
- Moving a node to another parent takes it out of the tree and back. What depends on it may run twice, and it becomes the last of its group.

**Cost:** once a group is watched, each node that enters the tree is checked. Adding 500 nodes took 2.6 µs each if they were not in the group, and 26 µs if they were. The second one copies the list each time and can be improved.

## Events

`X.on_change` goes, because it mixes two things. A value answers "what is true now?", and an event answers "what just happened?" Events are Godot signals, sent by the function that causes them.

To tell them apart: **if a save is loaded where this is already true, should it happen again?**

| Yes: `X.effect` | No: a signal |
| --- | --- |
| The bar shows the health | A number shows the damage |
| A dead player lies down | A dead player drops loot |
| The music follows the mood | "Level up!" appears |

**What is lost:** the old value, and events for code that writes `health.value` itself instead of calling `take_damage()`.

## Changing Existing Code

| Today | Then |
| --- | --- |
| `X.sync(fn)` | `X.effect(fn)` |
| `X.on_change(is_dead, func(dead): if dead: fall())` | `X.effect(func(): if is_dead.value: fall())` |
| `X.on_change(health, play_hurt_sound)` | `player.hit.connect(play_hurt_sound)` |
| `Game.player`, with `_enter_tree()` and `_exit_tree()` | `X.from("player", …)` |
| `ReactiveListener`, `X.is_listener()` | `ReactiveEffect`, `X.is_effect()` |

Outside `experiments/`, `X.sync(` appears 467 times in 72 files, and `X.on_change(` 77 times in 27. No release was published on GitHub, so the old names can go without a transition.

## Order of Work

Each step can be merged on its own.

1. **O3**, the new owner rule, still under the name `X.sync`. It fixes a real trap, whatever happens to the rest.
2. **`X.from`**, with a test for each of F1 to F9.
3. **Rename** `X.sync` to `X.effect` in the addon, tests, docs, example and skill.
4. **Remove `X.on_change`**, after the example game was rewritten without it. If that turns out worse, it stays.

It is done when the tests, the examples in the docs and the fuzzers pass, and the example game uses nothing that was removed.

## To Decide

| Question | Suggestion |
| --- | --- |
| Can `X.on_change` go? | Yes, but last, see step 4 |
| Is the price of O3 worth it? | Yes. Spawning in an effect is common, and fails without an error |
| What is `X.sync_each` called, and who owns its list? | `X.each`, and the list belongs to its parent |

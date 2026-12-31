---
name: xeno
description: Installs, updates and uses xeno, an addon that keeps Godot 4 nodes in sync with game state (X.state, X.derived, X.from, X.effect, X.each). Use when a Godot project contains addons/xeno, when the user asks to install or update xeno, or when HUD, menu, inventory or settings code should follow a value without a setter and a signal for each one.
---

# xeno

A value goes in `X.state`. A function given to `X.effect` runs now, and again whenever a value it read changes. There is nothing to connect, and the function stops when its node is freed.

## Install

xeno is one folder, `addons/xeno/`: a little GDScript and a compiled core.

1. Find the folder with `project.godot`. xeno needs Godot 4.5 or later: look at `config/features` in that file, or run `godot --version`. Stop and say so if it is older.
2. Find out where the game has to run: on the user's own system, and on each `platform=` in `export_presets.cfg`, if there is one. xeno runs on 64-bit Windows and Linux, Linux on ARM, macOS 15 or later with Apple silicon, and the web. **It does not run on Android, iOS or Macs with an Intel processor.** A macOS preset includes Intel unless its `binary_format/architecture` is `arm64`. If the game needs one of those, tell the user plainly, and only go on if they still want xeno.
3. If `addons/xeno/` is already there, go to [Update](#update) instead.
4. Run this in the folder with `project.godot`. If the download fails, stop and say so. A copy from the repository does not work, because the compiled core is only in the download.

   ```sh
   curl -fL -o xeno.zip https://github.com/RKPinata/xeno-gd/releases/latest/download/xeno.zip
   unzip xeno.zip && rm xeno.zip
   ```

5. Let Godot find the new classes. Without this, `X` is not declared on the command line:

   ```sh
   godot --headless --path . --import
   ```

   The first run may crash at its very end, which is a bug in Godot. The import is done by then, so run it again and go on if that works.

   If there is no `godot` command, look for the program (on macOS, `/Applications/Godot.app/Contents/MacOS/Godot`) and use its path here and in step 7. If you cannot find it, ask the user to open the project in the editor once. The import creates a folder `.godot/`, which belongs in `.gitignore`, and `.uid` files, which belong in the repository.
6. If the game is exported to the web, set two options of that preset in `export_presets.cfg`: `variant/extensions_support=true` and `variant/thread_support=false`. If threads were on, ask first, because xeno has no library for a web export with threads.
7. Check that it works. Save the script below as `xeno_check.gd` next to `project.godot`, and run `godot --headless --path . -s res://xeno_check.gd`. It prints `xeno works`. Then delete it, along with `xeno_check.gd.uid` if there is one.

```gdscript
extends SceneTree

func _initialize():
	var health := X.state(100)
	var seen := []
	var scope := X.scope(func(): X.effect(func(): seen.append(health.value)))
	health.value -= 25
	scope.stop()
	print("xeno works" if seen == [100, 75] else "xeno does not work: %s" % [seen])
	quit()
```

There is no plugin to enable and no autoload to add, so leave `project.godot` alone. Tell the user what you added, and offer to change one value, such as the health behind a bar, as a first step, unless they already asked for a change. Do not convert a project on your own.

If the user wants you to know xeno in later sessions, copy this file into the project where your skills are kept, for example `.claude/skills/xeno/SKILL.md`.

## Update

1. Look at `git status`. If there are changes in `addons/xeno/`, ask before you go on, because the folder will be replaced.
2. Run this in the folder with `project.godot`. It downloads the newest release, replaces the folder and prints what changed. If it says that xeno was not updated, the folder is as it was: tell the user why.

   ```sh
   godot --headless --path . -s addons/xeno/update.gd
   ```

   If there is no `update.gd`, the version is 0.2.1 or older. Ask the user to close the editor, remove the folder, and do steps 4 to 7 of [Install](#install). What changed is then in `addons/xeno/CHANGELOG.md`.
3. Read "Changed" and "Removed" for the versions after the old one. Search the whole project for each name in them, and change the code as it says.
4. Do steps 5 and 7 of [Install](#install), and run the tests of the project, if it has any.
5. Tell the user the old and the new version, what you changed in their code, and to restart the editor if the project is open in it.

## Use

```gdscript
# enemy.gd
class_name Enemy
extends Node2D

signal died

var health := X.state(100)
var is_dead := X.derived(func(): return health.value <= 0)

func _ready():
	X.effect(func(): $Sprite.modulate = Color.RED if is_dead.value else Color.WHITE)

func hit():
	if is_dead.value: return
	health.value -= 25
	if is_dead.value: died.emit()
```

<!-- given: class Enemy extends Node: var health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var enemy: Enemy

func _ready():
	X.effect(func(): value = enemy.health.value)
```

| To | Use |
| --- | --- |
| hold a value that something else shows or follows | `X.state(value)`, and read and write `.value` |
| work out a value from others | `X.derived(getter)`, read-only |
| take a value from a node that comes and goes, such as the player | `X.from("player", func(p): return p.health.value, 100)`: the name of a group, or a node, and the value while there is none |
| keep a node matching the state, from the start | `X.effect(fn)` |
| show a list, with one node for each item | `X.each(items, $Rows, make_row)`, where `make_row(item)` returns a new node |
| do something at the moment it happens: a sound, a drop, "Level up!" | not xeno, but a Godot signal, sent by the function that causes it |
| write several values, and update once | `X.batch(fn)` |
| announce a change inside an array, dictionary or object | `X.mark_changed(state)` |
| stop several effects together | `X.scope(fn)`, then `stop()` |

These are all the functions most code needs. Do not guess others: the full list is in `addons/xeno/x.gd`.

## Change a setter and a signal to a state

1. Make the variable a state, and remove its setter and the signal that announced it, if nothing else connects to that signal.
2. Search the whole project for the variable, scenes and other scripts included. Every read and write now needs `.value`.
3. In each node that showed it, replace the connection and the first update with one `X.effect`.
4. Keep signals that announce an event, such as `died`. The setter that emitted them is gone, so emit them from the function that causes the event, after its write. If several places write the value, give them one function to call, such as `take_damage(amount)`. Tell the user where that differs.

A variable with `@export` cannot be a state. Keep it for the inspector, and make a state from it in `_ready()`.

## Rules

- **Create effects in `_ready()`**, not in `_enter_tree()` or `_process()`, so that each is made once. States and derived values can be member variables.
- **Each node creates its own effects.** The bar reads the enemy's health. The enemy does not know the bar.
- **An effect needs an owner.** It finds its node by itself if the lambda uses `self`, a member or `$Path`. If it uses only local variables, pass one: `X.effect(fn, self)`. If it changes a node created in the same function, pass that node.
- **`X.from` with a node needs `@onready`**, as in `@onready var hp := X.from(enemy, func(e): return e.health.value, 0)`. With the name of a group, it does not. Choose the last argument so that the right thing happens while there is no node. The function runs before the `_ready()` of that node, so let it read plain member variables, not `@onready` ones.
- **Changes inside an array go unnoticed.** `items.value.append(x)` updates nothing. Write `items.value += [x]`, or call `X.mark_changed(items)` afterwards.
- **A list is an `X.each`**, not a loop that makes all rows again. Call it once, in `_ready()`. `make_row` returns the new row, and runs once for each item. What changes about an item is a state in that item, which the row reads in an `X.effect` in its own `_ready()`. Give the rows a parent of their own, with one list in it. To remove a row, take its item out of the list. To sort or filter, pass an `X.derived` value that returns a sorted or filtered copy (`items.value.duplicate()`, then `sort_custom`). To show another list in the same place, pass a function that returns the one to show now: `X.each(func(): return city.value.towers.value if city.value else [], $Rows, make_row)`.
- **A value is an effect, an event is a signal.** Ask: if a save is loaded where this is already true, should it happen again? If yes, use `X.effect`. If no, send a signal from the function that causes it. An effect also runs at the start, and cannot tell why a value changed.
- **Pass the state, not its value:** `X.each(items, ...)`, never `X.each(items.value, ...)`.
- **A state keeps the type it starts with**, if that is a number, a boolean, text, a vector or a color. `X.state(100)` holds whole numbers, so start with `100.0` for fractions. If the value can be `null`, start with `X.state()`.
- **Name the type when you read:** `var hp: int = health.value`. With `:=` it is a parse error, unless the state was declared as `var health: ReactiveInt = X.state(100)`. The others are named the same way, for `float`, `bool`, `String`, `Vector2`, `Vector2i`, `Vector3`, `Vector3i`, `Color`, `StringName` and `NodePath`. There is none for arrays, dictionaries, objects and the rest: those are a `ReactiveAny`.
- **Do not create effects in a method that an effect of another node calls.** Each run adds one more, and the old ones go on writing old values. Let that method write a state instead, and follow it with one effect made in `_ready()`. A node that is spawned in an effect is fine: what it does in its `_ready()` is its own business.
- **No `await` in a callback.** Call a method that awaits instead, without passing that method itself.
- **Write from the main thread if an effect follows the state.** Effects only run there. From another thread, use `state.set_deferred("value", result)`.
- **Leave values that change every frame alone.** Positions, velocities and timers stay in plain variables. Put what the screen shows of them in a state, such as whole seconds.

Keep a plain setter where one node uses a value that rarely changes. Keep Godot signals for events, such as "the player jumped".

## When something is wrong

If xeno does something that the rules above do not explain, or the user finds it awkward, follow [the xeno-report skill](https://github.com/RKPinata/xeno-gd/blob/main/skills/xeno-report/SKILL.md). It finds out with a small script whether it is a bug, and drafts the issue.

## Read more

- [Values from Other Nodes](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/from.md), for `X.from`
- [Effects](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/effect.md), [Values and Events](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/events.md) and [Derived Values](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/derived.md)
- [Lists](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/lists.md), to sort and filter rows, and for what keeps a row
- [Lifetime and Owners](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/lifetime.md), for the error "This effect has no owner"
- [Errors and Limits](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/errors-and-limits.md), for every other message
- [Recipes](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/recipes.md): shared state, saving and resetting, lists, settings, signals, tweens and tests

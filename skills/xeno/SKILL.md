---
name: xeno
description: Installs and uses xeno, a GDScript library that keeps Godot 4 nodes in sync with game state (X.state, X.derived, X.sync, X.sync_each, X.on_change). Use when a Godot project contains addons/xeno, when the user asks to install xeno, or when HUD, menu, inventory or settings code should follow a value without a setter and a signal for each one.
---

# xeno

A value goes in `X.state`. A function given to `X.sync` runs now, and again whenever a value it read changes. There is nothing to connect, and the function stops when its node is freed.

## Install

xeno is one folder, `addons/xeno/`, in one of two versions with the same API. Install the native one unless the project needs the other.

1. Find the folder with `project.godot`. xeno needs Godot 4.5 or later: look at `config/features` in that file, or run `godot --version`. Stop and say so if it is older.
2. If `addons/xeno/` is already there, ask before you replace it. Never mix the two versions: remove the old folder first.
3. Choose the version:

   - **Native**, by default. It runs on 64-bit Windows and Linux, and on macOS 15 or later with Apple silicon.
   - **GDScript**, if the user works on another system, or if the game is exported to the web, Android, iOS or Macs with an Intel processor. Look for `platform=` in `export_presets.cfg`. Without that file, assume native.

   Then run the lines for it in the folder with `project.godot`. If the native download fails, use the GDScript version, and say so.

   ```sh
   # Native. The editor has to be closed if xeno was installed before.
   curl -fL -o xeno-native.zip https://github.com/RKPinata/xeno-gd/releases/latest/download/xeno-native.zip
   unzip xeno-native.zip && rm xeno-native.zip
   ```

   ```sh
   # GDScript. Only addons/xeno is needed; the rest is tests, docs and an example.
   xeno="$(mktemp -d)"
   git clone --depth 1 https://github.com/RKPinata/xeno-gd "$xeno"
   mkdir -p addons && cp -r "$xeno/addons/xeno" addons/ && rm -rf "$xeno"
   ```

4. Let Godot find the new classes. Without this, `X` is not declared on the command line:

   ```sh
   godot --headless --path . --import
   ```

   If there is no `godot` command, look for the program (on macOS, `/Applications/Godot.app/Contents/MacOS/Godot`) and use its path here and in step 5. If you cannot find it, ask the user to open the project in the editor once. The import creates a folder `.godot/`, which belongs in `.gitignore`, and `.uid` files, which belong in the repository.
5. Check that it works. Save the script below as `xeno_check.gd` next to `project.godot`, and run `godot --headless --path . -s res://xeno_check.gd`. It prints `xeno works`. Then delete it, along with `xeno_check.gd.uid` if there is one.

```gdscript
extends SceneTree

func _initialize():
	var health := X.state(100)
	var seen := []
	var scope := X.scope(func(): X.sync(func(): seen.append(health.value)))
	health.value -= 25
	scope.stop()
	print("xeno works" if seen == [100, 75] else "xeno does not work: %s" % [seen])
	quit()
```

There is no plugin to enable and no autoload to add, so leave `project.godot` alone. Tell the user what you added and which version it is, and offer to change one value, such as the health behind a bar, as a first step, unless they already asked for a change. Do not convert a project on your own.

If the user wants you to know xeno in later sessions, copy this file into the project where your skills are kept, for example `.claude/skills/xeno/SKILL.md`.

The two versions can be swapped later by replacing the folder. No code changes.

## Use

```gdscript
# enemy.gd
class_name Enemy
extends Node2D

var health := X.state(100)
var is_dead := X.derived(func(): return health.value <= 0)

func _ready():
	X.on_change(is_dead, _fall)

func hit():
	health.value -= 25

func _fall(dead):
	if dead: queue_free()
```

<!-- given: class Enemy extends Node: var health := X.state(100) -->
```gdscript
# health_bar.gd
extends ProgressBar

@export var enemy: Enemy

func _ready():
	X.sync(func(): value = enemy.health.value)
```

| To | Use |
| --- | --- |
| hold a value that something else shows or follows | `X.state(value)`, and read and write `.value` |
| work out a value from others | `X.derived(getter)`, read-only |
| keep a node matching the state, from the start | `X.sync(fn)` |
| show a list, with one node for each item | `X.sync_each(items, container, make_row)`, where `make_row(item)` returns a new node |
| do something at the moment a value changes: a sound, a save, a spawn | `X.on_change(source, callback)`, which gets the new and the old value |
| write several values, and update once | `X.batch(fn)` |
| announce a change inside an array, dictionary or object | `X.mark_changed(state)` |
| stop several listeners together | `X.scope(fn)`, then `stop()` |

These are all the functions most code needs. Do not guess others: the full list is in `addons/xeno/x.gd`.

## Change a setter and a signal to a state

1. Make the variable a state, and remove its setter and the signal that announced it, if nothing else connects to that signal.
2. Search the whole project for the variable, scenes and other scripts included. Every read and write now needs `.value`.
3. In each node that showed it, replace the connection and the first update with one `X.sync`.
4. Keep signals that announce an event, such as `died`, and emit them from `X.on_change`. It runs once per change, so an event that a setter emitted on every write below zero now comes once. Tell the user where that differs.

A variable with `@export` cannot be a state. Keep it for the inspector, and make a state from it in `_ready()`.

## Rules

- **Create listeners in `_ready()`**, not in `_enter_tree()` or `_process()`, so that each is made once. States and derived values can be member variables.
- **Each node listens for itself.** The bar reads the enemy's health. The enemy does not know the bar.
- **A listener needs an owner.** It finds its node by itself if the lambda uses `self`, a member or `$Path`. If it uses only local variables, pass one: `X.sync(fn, self)`. If it changes a node created in the same function, pass that node.
- **Changes inside an array go unnoticed.** `items.value.append(x)` updates nothing. Write `items.value += [x]`, or call `X.mark_changed(items)` afterwards.
- **A list is an `X.sync_each`**, not a loop that makes all rows again. `make_row` returns the new row and does not call `add_child`. The row reads its states in an `X.sync` in its own `_ready()`. Give the rows a container of their own. To remove a row, take its item out of the list. To sort, pass a function that returns an item's sort key, lowest first, as the fourth argument.
- **Pass the state, not its value:** `X.on_change(health, f)`, never `X.on_change(health.value, f)`.
- **A state keeps the type it starts with.** `X.state(100)` holds whole numbers, so start with `100.0` for fractions. If the value can be `null`, start with `X.state()`.
- **Name the type when you read:** `var hp: int = health.value`. With `:=` it is a parse error, unless the state was declared as `var health: ReactiveInt = X.state(100)`. The others are `ReactiveFloat`, `ReactiveBool` and `ReactiveString`.
- **Spawn nodes in `X.on_change`, not in `X.sync`.** Listeners made while a sync runs stop the next time it runs.
- **No `await` in a callback.** Call a method that awaits instead, without passing that method itself.
- **Main thread only.** From another thread, use `state.set_deferred("value", result)`.
- **Leave values that change every frame alone.** Positions, velocities and timers stay in plain variables. Put what the screen shows of them in a state, such as whole seconds.

Keep a plain setter where one node uses a value that rarely changes. Keep Godot signals for events, such as "the player jumped".

## Read more

- [Sync](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/sync.md), [On Change](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/on-change.md) and [Derived Values](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/derived.md)
- [Lists](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/lists.md), to sort and filter rows, and for what keeps a row
- [Lifetime and Owners](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/lifetime.md), for the error "This listener has no owner"
- [Errors and Limits](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/errors-and-limits.md), for every other message
- [Recipes](https://github.com/RKPinata/xeno-gd/blob/main/docs/guide/recipes.md): shared state, saving and resetting, lists, settings, signals, tweens and tests

# Quick Start

In this section, we will install xeno and build a small health display with two buttons, one that hurts the player and one that heals it. We start with a single value, and add `X.state`, `X.effect`, and `X.derived` one at a time. At the end, we add something that xeno is not for.

## Install

xeno needs Godot 4.5 or later. You can let a coding agent install it, or do it by hand. Either way, you end up with one folder in your project, `addons/xeno/`. There is nothing to enable in the project settings: the class `X` is available in every script, along with the types it returns, such as `ReactiveState` and `ReactiveEffect`.

### With a Coding Agent

Open your agent in the folder of your Godot project, and paste this:

```text
Install xeno in this Godot project from https://github.com/RKPinata/xeno-gd, following its skills/xeno/SKILL.md.
```

The agent adds the folder and checks that xeno works.

[The instructions it follows](https://github.com/RKPinata/xeno-gd/blob/main/skills/xeno/SKILL.md) also hold the rules for writing code with xeno, so you can ask for a first change right after: "Keep the health bar in sync with the player's health."

### By Hand

1. Download [`xeno.zip`](https://github.com/RKPinata/xeno-gd/releases/latest/download/xeno.zip).
2. Unpack it in the folder of your project, so that you have `addons/xeno/`.

If a command-line or CI run then reports that `X` is not declared, Godot has not scanned the new files yet. Open the project in the editor, or run `godot --headless --path . --import` once. In Godot 4.7.2, the first import can crash at its very end, because of a bug in Godot. The files are imported by then, so run it a second time.

Do not copy the folder from the repository instead, because the compiled core is only in the download.

### Update

A new release can fix a bug that you ran into, but it can also rename something that your game uses. So commit your project first, and then run this in its folder:

```sh
godot --headless --path . -s addons/xeno/update.gd
```

This downloads the newest release, shows what changed since yours, and replaces `addons/xeno/`. If something goes wrong on the way, it leaves the folder as it was. If the project is open in the editor, restart the editor afterwards.

Look for "Changed" and "Removed" in what it prints, because those are the parts that may need changes in your code. A coding agent can do all of this for you: "Update xeno, following its skills/xeno/SKILL.md."

If there is no `update.gd` in the folder, you have version 0.2.1 or older. In that case, close the project, delete `addons/xeno/`, and install xeno again as above. To see which version you have later on, print [`X.VERSION`](../reference/api.md#version).

### Where It Runs

The core of xeno is compiled, so it runs only where the download has a library for it:

- Windows and Linux, 64-bit, and Linux on ARM
- macOS 15 or later on Apple silicon
- The web

It does not run on phones or on Macs with an Intel processor yet.

### Export to the Web

A web game can load a compiled addon only if its export allows it. In your web export preset, turn on **Extensions Support**. Leave **Thread Support** off, as it is by default, because xeno has no library for an export with threads.

Your server needs no special headers. A web game with extension support loads about 1 MB more, compressed. xeno is tested in Chromium.

## Build the Scene

Now that xeno is installed, let's build the health display. Create a scene with these nodes and save it as `hud.tscn`:

```text
HUD (VBoxContainer)
├── Bar (ProgressBar)
├── Status (Label)
├── Hit (Button)       text: "Take 30 damage"
└── Heal (Button)      text: "Heal 20"
```

Leave the other properties at their defaults. A `ProgressBar` already goes from 0 to 100, which is the range we need. Then attach a new script, `hud.gd`, to the `HUD` node.

## Show a Value

Let's start with the bar. We put the health in a **state**, which is an object that holds a value, and use `X.effect` to keep the bar in sync with it:

```gdscript
extends VBoxContainer

var health := X.state(100)

func _ready():
	X.effect(
		func(): $Bar.value = health.value
	)
```

Run the scene. The bar is full, because `X.effect` runs its function once right away. While the function ran, it read `health.value`, so it now depends on `health`. We call what `X.effect` creates an **effect**.

Notice that we call `X.effect` in `_ready()`. Because it runs the function right away, the nodes that the function uses have to exist by then, so call it in `_ready()` or later. States and derived values don't need nodes, so you can create them where you declare the variable.

## Change the Value

Next, let's make the buttons work. Connect them at the end of `_ready()`:

<!-- given: var health := X.state(100) -->
```gdscript
$Hit.pressed.connect(func(): health.value = maxi(health.value - 30, 0))
$Heal.pressed.connect(func(): health.value = mini(health.value + 20, 100))
```

Run the scene and press the buttons. The bar follows, although neither button knows about it. They only write to `health`. Because the function in `X.effect` depends on `health`, the write runs it again, and that updates the bar.

## Derive a Value

Let's also show the health as a number, and the word "Dead" when there is none left. For this we need to know whether the player is dead. We could store that in a second state, but then we would have to update it every time the health changes. Instead, we can derive it from the health. Add this below `health`:

<!-- given: var health := X.state(100) -->
```gdscript
var is_dead := X.derived(
	func(): return health.value <= 0
)
```

`X.derived` computes a value from states and other derived values. We can now use it in a second `X.effect`, in `_ready()`:

<!-- given: var health := X.state(100) -->
<!-- given: var is_dead := X.derived(func(): return health.value <= 0) -->
```gdscript
X.effect(
	func(): $Status.text = "Dead" if is_dead.value else "%d HP" % health.value
)
```

Run the scene. The label shows "100 HP", counts down as you take damage, and shows "Dead" at zero.

You read a derived value through `.value`, like a state, but you cannot write to it, because it always follows from the values that it was computed from.

## Disable a Button

A dead player cannot take more damage, so the hit button should be disabled. If we did this where the damage is dealt, the heal button would have to enable it again, and so would everything else that heals the player.

However, the rule itself is short: the button is disabled whenever the player is dead. That has to hold at all times, so it is a job for `X.effect` too. Add this to `_ready()`:

<!-- given: var health := X.state(100) -->
<!-- given: var is_dead := X.derived(func(): return health.value <= 0) -->
```gdscript
X.effect(
	func(): $Hit.disabled = is_dead.value
)
```

After its first run, this function runs when `is_dead` becomes true, and again when healing makes it false. Hits that leave `is_dead` unchanged do not run it.

## React to a Hit

So far, we have described how things should be for the current health. But some things belong to a moment, and should not happen when the scene starts. For example, we may want the bar to flash red when the player takes damage. An effect is not the place for that: it would also flash at the start, and when the player heals.

Instead, let the code that deals the damage do it. Add a function to the script:

<!-- given: var health := X.state(100) -->
```gdscript
func take_damage(amount: int):
	health.value = maxi(health.value - amount, 0)
	create_tween().tween_property($Bar, "modulate", Color.WHITE, 0.3).from(Color.RED)
```

Then call it from the button, in place of the line that we connected to `$Hit` before:

<!-- given: func take_damage(_amount): pass -->
```gdscript
$Hit.pressed.connect(func(): take_damage(30))
```

Run the scene. The bar flashes when you take damage, but not at the start, and not when you heal. In a game, this is also the place to play a sound or shake the screen.

## The Complete Script

Here is everything we have built so far:

```gdscript
extends VBoxContainer

var health := X.state(100)
var is_dead := X.derived(
	func(): return health.value <= 0
)

func _ready():
	X.effect(
		func(): $Bar.value = health.value
	)
	X.effect(
		func(): $Status.text = "Dead" if is_dead.value else "%d HP" % health.value
	)
	X.effect(
		func(): $Hit.disabled = is_dead.value
	)

	$Hit.pressed.connect(func(): take_damage(30))
	$Heal.pressed.connect(func(): health.value = mini(health.value + 20, 100))

func take_damage(amount: int):
	health.value = maxi(health.value - amount, 0)
	create_tween().tween_property($Bar, "modulate", Color.WHITE, 0.3).from(Color.RED)
```

If you press **Take 30 damage** four times and then **Heal 20**, you should see this:

| Press | Bar | Status | Hit button |
| --- | --- | --- | --- |
| (start) | 100 | 100 HP | enabled |
| Take 30 damage | 70 | 70 HP | enabled |
| Take 30 damage | 40 | 40 HP | enabled |
| Take 30 damage | 10 | 10 HP | enabled |
| Take 30 damage | 0 | Dead | disabled |
| Heal 20 | 20 | 20 HP | enabled |

What happens to our effects when the HUD is freed? The script does not have to stop them: their callbacks use `$Bar`, `$Hit`, and other members of the `HUD` node, so the node owns them, and they stop when it is freed. If a callback uses nothing from its node, you pass the owner yourself. The rules are explained in [Lifetime and Owners](./lifetime.md).

## Move the Health to the Player

One script is enough to try things out. In a game, however, health belongs to the player, and the HUD only follows it. So let's move the state and the derived value to the player, along with the functions that change the health.

The flash stays in the HUD, because the player should not have to know that there is a bar. But how does the HUD find out about a hit? `take_damage` tells it with a Godot signal:

```gdscript
# player.gd
class_name Player
extends Node2D

signal hit

var health := X.state(100)
var is_dead := X.derived(
	func(): return health.value <= 0
)

func take_damage(amount: int):
	health.value = maxi(health.value - amount, 0)
	hit.emit()

func heal(amount: int):
	health.value = mini(health.value + amount, 100)
```

The effects stay with the nodes that they change. They now read the health of the player, and the flash is connected to the signal:

<!-- given: class Healable extends Node: func heal(_amount): pass -->
<!-- given: class Player extends Healable: signal hit; var health := X.state(100); var is_dead := X.state(false); func take_damage(_amount): pass -->
```gdscript
# hud.gd
extends VBoxContainer

@export var player: Player

func _ready():
	X.effect(
		func(): $Bar.value = player.health.value
	)
	X.effect(
		func(): $Status.text = "Dead" if player.is_dead.value else "%d HP" % player.health.value
	)
	X.effect(
		func(): $Hit.disabled = player.is_dead.value
	)
	player.hit.connect(_flash)

	$Hit.pressed.connect(func(): player.take_damage(30))
	$Heal.pressed.connect(func(): player.heal(20))

func _flash():
	create_tween().tween_property($Bar, "modulate", Color.WHITE, 0.3).from(Color.RED)
```

Put a `Player` node and the HUD in the same scene, select the HUD, and assign the player in the inspector.

It works as before, but the player no longer needs a HUD. If another node should show the health, such as a bar above the player's head, it gets [an effect of its own](./effect.md#let-the-node-follow), and `player.gd` does not change.

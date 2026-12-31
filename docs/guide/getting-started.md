# Quick Start

Install xeno, then build a small health display with two buttons: one hurts the player, one heals it.

## Install

xeno needs Godot 4.5 or later. A coding agent can install it, or you can do it by hand. Both ways add one folder to your project, `addons/xeno/`.

You don't have to turn anything on in the project settings. Every script can use the class `X` and the types it returns, such as `ReactiveState` and `ReactiveEffect`.

### With a Coding Agent

Open your agent in the folder of your Godot project and paste this:

```text
Install xeno in this Godot project from https://github.com/RKPinata/xeno-gd, following its skills/xeno/SKILL.md.
```

The agent adds the folder and checks that xeno works.

[The file it follows](https://github.com/RKPinata/xeno-gd/blob/main/skills/xeno/SKILL.md) also has the rules for writing code with xeno, so you can ask for something right after: "Make the health bar show the player's health."

### By Hand

1. Download [`xeno.zip`](https://github.com/RKPinata/xeno-gd/releases/latest/download/xeno.zip).
2. Unpack it in the folder of your project, so that you have `addons/xeno/`.

Don't copy the folder from the repository. The compiled core is only in the download.

If a command-line or CI run says that `X` is not declared, Godot hasn't scanned the new files yet. Open the project in the editor, or run `godot --headless --path . --import` once. In Godot 4.7.2, a bug in Godot can crash the first import at the very end. The files are imported by then, so run it again.

### Update

A new release can rename something that your game uses, so commit your project first. Then run this in the folder of your project:

```sh
godot --headless --path . -s addons/xeno/update.gd
```

This downloads the newest release, shows what changed since your version, and replaces `addons/xeno/`. If something goes wrong, `addons/xeno/` stays as it was. If the project is open in the editor, restart the editor afterwards.

Look for "Changed" and "Removed" in the output, because your code may need changes for those. A coding agent can do all of this: "Update xeno, following its skills/xeno/SKILL.md."

If the folder has no `update.gd`, you have version 0.2.1 or older. Close the project, delete `addons/xeno/`, and install xeno again. In newer versions, you can print [`X.VERSION`](../reference/api.md#version) to see which one you have.

### Where It Runs

The core of xeno is compiled, so it only runs on:

- 64-bit Windows (x86_64)
- 64-bit Linux (x86_64 or arm64)
- macOS 15 or later on Apple silicon
- The web

It does not run on phones or Intel Macs yet.

### Export to the Web

In your web export preset, turn on **Extensions Support**. Without it, a web game can't load a compiled addon. Leave **Thread Support** off, as it is by default. xeno has no build for web exports with threads.

Your server needs no special headers. With extension support, a web game loads about 1 MB more, compressed. xeno is tested in Chromium.

## Build the Scene

Create a scene with these nodes and save it as `hud.tscn`:

```text
HUD (VBoxContainer)
├── Bar (ProgressBar)
├── Status (Label)
├── Hit (Button)       text: "Take 30 damage"
└── Heal (Button)      text: "Heal 20"
```

Leave the other properties alone. A `ProgressBar` already goes from 0 to 100.

Attach a new script, `hud.gd`, to the `HUD` node.

## Show a Value

`X.state` creates a **state**: an object that holds a value. `X.effect` creates an **effect**: a function that runs now, and again when a value it read changes. Put the health in a state, and use an effect to show it in the bar:

```gdscript
extends VBoxContainer

var health := X.state(100)

func _ready():
	X.effect(
		func(): $Bar.value = health.value
	)
```

Run the scene. The bar is full, because the effect runs once right away.

Call `X.effect` in `_ready()` or later, because the nodes that the function uses have to exist by then. States and derived values don't need nodes, so you can create them where you declare the variable.

## Change the Value

Connect the buttons at the end of `_ready()`:

<!-- given: var health := X.state(100) -->
```gdscript
$Hit.pressed.connect(func(): health.value = maxi(health.value - 30, 0))
$Heal.pressed.connect(func(): health.value = mini(health.value + 20, 100))
```

Run the scene and press the buttons. The bar updates, because the effect read `health.value`. The buttons only change `health`. They don't have to know about the bar.

## Derive a Value

Next, show the health as a number, and the word "Dead" when it reaches 0. `X.derived` creates a **derived value**: a value worked out from other values. Add this below `health`:

<!-- given: var health := X.state(100) -->
```gdscript
var is_dead := X.derived(
	func(): return health.value <= 0
)
```

You never set `is_dead` yourself, so you can't forget to. Use it in a second effect, in `_ready()`:

<!-- given: var health := X.state(100) -->
<!-- given: var is_dead := X.derived(func(): return health.value <= 0) -->
```gdscript
X.effect(
	func(): $Status.text = "Dead" if is_dead.value else "%d HP" % health.value
)
```

Run the scene. The label starts at "100 HP", goes down as you take damage, and shows "Dead" at 0.

You read a derived value with `.value`, like a state. You can't write to it.

## Disable a Button

A dead player can't take more damage, so disable the hit button when the player is dead. Add this to `_ready()`:

<!-- given: var health := X.state(100) -->
<!-- given: var is_dead := X.derived(func(): return health.value <= 0) -->
```gdscript
X.effect(
	func(): $Hit.disabled = is_dead.value
)
```

This effect runs once at the start, then only when `is_dead` changes. Hits that don't kill the player don't run it.

## React to a Hit

The bar should also flash red when the player takes damage. Don't use an effect for this. An effect also runs at the start and when the player heals, so the bar would flash then too.

Flash the bar in the function that deals the damage. Add it to the script:

<!-- given: var health := X.state(100) -->
```gdscript
func take_damage(amount: int):
	health.value = maxi(health.value - amount, 0)
	create_tween().tween_property($Bar, "modulate", Color.WHITE, 0.3).from(Color.RED)
```

Then call it from the button. Replace the `$Hit` line from before with this one:

<!-- given: func take_damage(_amount): pass -->
```gdscript
$Hit.pressed.connect(func(): take_damage(30))
```

Run the scene. The bar flashes when you take damage, but not at the start or when you heal. In a game, this is also where you would play a sound or shake the screen.

## The Complete Script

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

Press **Take 30 damage** four times and then **Heal 20**. You should see this:

| Press | Bar | Status | Hit button |
| --- | --- | --- | --- |
| (start) | 100 | 100 HP | enabled |
| Take 30 damage | 70 | 70 HP | enabled |
| Take 30 damage | 40 | 40 HP | enabled |
| Take 30 damage | 10 | 10 HP | enabled |
| Take 30 damage | 0 | Dead | disabled |
| Heal 20 | 20 | 20 HP | enabled |

The effects stop on their own when the HUD is freed. Their functions use `$Bar`, `$Hit`, and other parts of the `HUD` node, so that node is their **owner**. If a function uses nothing from its node, you have to pass the owner yourself. See [Lifetime and Owners](./lifetime.md).

## Move the Health to the Player

In a real game, the health belongs to the player, and the HUD only shows it. Move the state, the derived value, and the functions that change the health to the player.

The flash stays in the HUD, so the player doesn't have to know about the bar. `take_damage` emits a Godot signal to tell the HUD about a hit:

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

The effects stay in the HUD, with the nodes they change. They now read the player's health, and the flash is connected to the signal:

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

It works as before, but the player no longer needs a HUD. To show the health somewhere else too, such as a bar above the player's head, give that bar [its own effect](./effect.md#let-the-node-follow). You don't change `player.gd`.

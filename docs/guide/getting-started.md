# Install and first scene

This page installs xeno and builds a small health display with two buttons. It uses a ref, a computed, effects and a watcher.

## Install

xeno needs Godot 4.5 or later.

1. Download or clone the [repository](https://github.com/RKPinata/xeno-gd).
2. Copy its `addons/xeno/` folder into the `addons/` folder of your project. Create `addons/` if it does not exist.

There is nothing to enable in the project settings. The class `X` is now available in every script, along with the types it returns, such as `ReactiveRef` and `ReactiveEffect`.

::: tip
If a command-line or CI run reports that `X` is not declared, Godot has not scanned the new files yet. Open the project in the editor, or run `godot --headless --path . --import` once.
:::

## Build the scene

Create a scene with these nodes and save it as `hud.tscn`:

```text
HUD (VBoxContainer)
├── Bar (ProgressBar)
├── Status (Label)
├── Hit (Button)       text: "Take 30 damage"
└── Heal (Button)      text: "Heal 20"
```

Leave the other properties at their defaults. A `ProgressBar` already goes from 0 to 100. Attach a new script, `hud.gd`, to the `HUD` node.

## Show a value

Put the health in a ref, and set the bar in an effect:

```gdscript
extends VBoxContainer

var health := X.ref(100)

func _ready():
	X.effect(func(): $Bar.value = health.value)
```

Run the scene. The bar is full, because an effect runs once as soon as you create it. It read `health.value`, so it now depends on `health`.

Create effects in `_ready()` or later, when the nodes they use exist. Refs and computeds do not need nodes, so you can create them where you declare the variable.

## Change the value

Connect the buttons at the end of `_ready()`:

<!-- given: var health := X.ref(100) -->
```gdscript
$Hit.pressed.connect(func(): health.value = maxi(health.value - 30, 0))
$Heal.pressed.connect(func(): health.value = mini(health.value + 20, 100))
```

Run the scene and press the buttons. The bar follows. Neither button knows about the bar: they write to `health`, and the write runs the effect.

## Derive a value

Add a computed below `health`. It works out a value from refs and other computeds:

<!-- given: var health := X.ref(100) -->
```gdscript
var is_dead := X.computed(func(): return health.value <= 0)
```

Then use it in a second effect, in `_ready()`:

<!-- given: var health := X.ref(100) -->
<!-- given: var is_dead := X.computed(func(): return health.value <= 0) -->
```gdscript
X.effect(func(): $Status.text = "Dead" if is_dead.value else "%d HP" % health.value)
```

You read a computed through `.value`, like a ref, but you cannot write to it. The label shows "100 HP", counts down as you take damage, and shows "Dead" at zero.

## React to a change

An effect describes how something should be at all times. To do something at the moment a value changes, use `X.watch`. Add this to `_ready()`:

<!-- given: var health := X.ref(100) -->
<!-- given: var is_dead := X.computed(func(): return health.value <= 0) -->
```gdscript
X.watch(is_dead, func(dead): $Hit.disabled = dead)
```

The callback does not run at the start. It runs when `is_dead` becomes true, and again when healing makes it false. Hits that leave `is_dead` unchanged do not call it.

## The complete script

```gdscript
extends VBoxContainer

var health := X.ref(100)
var is_dead := X.computed(func(): return health.value <= 0)

func _ready():
	X.effect(func(): $Bar.value = health.value)
	X.effect(func(): $Status.text = "Dead" if is_dead.value else "%d HP" % health.value)
	X.watch(is_dead, func(dead): $Hit.disabled = dead)

	$Hit.pressed.connect(func(): health.value = maxi(health.value - 30, 0))
	$Heal.pressed.connect(func(): health.value = mini(health.value + 20, 100))
```

Pressing **Take 30 damage** four times and then **Heal 20** gives:

| Press | Bar | Status | Hit button |
| --- | --- | --- | --- |
| (start) | 100 | 100 HP | enabled |
| Take 30 damage | 70 | 70 HP | enabled |
| Take 30 damage | 40 | 40 HP | enabled |
| Take 30 damage | 10 | 10 HP | enabled |
| Take 30 damage | 0 | Dead | disabled |
| Heal 20 | 20 | 20 HP | enabled |

The script does not have to stop its effects. The three callbacks use `$Bar`, `$Status` and `$Hit`, so the `HUD` node owns their effects, and they stop when it is freed. If a callback uses nothing from its node, you pass the owner yourself. [Lifetime and owners](./lifetime.md) has the rules.

## Move the health to the player

One script is enough to try things out. In a game, health belongs to the player, and the HUD only listens to it. The refs and computeds move to the player, along with the functions that change them:

```gdscript
# player.gd
class_name Player
extends Node2D

var health := X.ref(100)
var is_dead := X.computed(func(): return health.value <= 0)

func take_damage(amount: int):
	health.value = maxi(health.value - amount, 0)

func heal(amount: int):
	health.value = mini(health.value + amount, 100)
```

The effects stay with the nodes that they change:

<!-- given: class Healable extends Node: func heal(_amount): pass -->
<!-- given: class Player extends Healable: var health := X.ref(100); var is_dead := X.ref(false); func take_damage(_amount): pass -->
```gdscript
# hud.gd
extends VBoxContainer

@export var player: Player

func _ready():
	X.effect(func(): $Bar.value = player.health.value)
	X.effect(func(): $Status.text = "Dead" if player.is_dead.value else "%d HP" % player.health.value)
	X.watch(player.is_dead, func(dead): $Hit.disabled = dead)

	$Hit.pressed.connect(func(): player.take_damage(30))
	$Heal.pressed.connect(func(): player.heal(20))
```

Put a `Player` node and the HUD in the same scene, select the HUD, and assign the player in the inspector. It works as before, but the player no longer needs a HUD. Another node that shows health, such as a bar above the player's head, gets [an effect of its own](./effects.md#put-the-effect-in-the-node-that-listens), and `player.gd` does not change.

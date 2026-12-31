# Names for a smaller API

A proposal. **Nothing here is in the addon yet**, except where the "Today" column says so.

`X.sync` has two jobs today: it shows a value of another node, and it runs a function that uses several values. That makes it hard to explain. Here, each role gets one definition and one name.

## The idea

```gdscript
# player.gd: holds its state, and knows nobody
var health := X.state(100)
```

```gdscript
# monster.gd: takes what it needs, and has its own rule
var player_health := X.from("player", func(p): return p.health.value, 100)
var is_enraged := X.derived(func(): return player_health.value < 30)
var speed := 50.0

func _ready():
	X.effect(func(): speed = 120.0 if is_enraged.value else 50.0)
```

`"player"` is a Godot group, and `100` is the value to use while there is no player.

## Roles

| Role | Definition | Runs |
| --- | --- | --- |
| **State** | A value that I own | – |
| **Derived** | A value worked out from other values | When it is read, if something it read has changed |
| **From** | A value that I take from another node | Like a derived value, and also when that node comes, goes, or is replaced |
| **Effect** | Does something with values | Now, and again when something it read changes |

`X.` always gives you something that stays up to date. The names do not have to repeat that.

## Names

| Role | Today | Proposed | Also considered | Why not those |
| --- | --- | --- | --- | --- |
| State | `X.state` | **`X.state`** | `value`, `ref`, `signal` | `value` clashes with `.value`, `ref` is Vue jargon, and `signal` is a keyword in GDScript |
| Derived | `X.derived` | **`X.derived`** | `computed` | As good, but no reason to change |
| From | – | **`X.from`** | `follow` | In a game, following is moving: `X.follow("player")` in a monster looks like a chase. Godot has a `PathFollow2D` |
| | | | `bind` | In Godot, it adds arguments to a function: `use_item.bind(item)` |
| | | | `watch` | Sounds as if it runs something, but it gives you a value |
| | | | `sync` | Suggests multiplayer: Godot has a `MultiplayerSynchronizer` |
| | | | `link`, `inject`, `read` | Does not say which way the value goes, is jargon, and sounds like reading once |
| Effect | `X.sync` | **`X.effect`** | `sync` | As above |
| | | | `autorun` | Says what it does, but Godot users do not know the word |

## Why `from` is not a derived value

In Vue, what a computed value reads is always there. In Godot, nodes come and go. We tried both in a prototype:

| | `X.derived` | `X.from` |
| --- | --- | --- |
| There is no player yet | An error | The fallback |
| The player is freed | Keeps the last value | The fallback |
| Another player takes its place | Not noticed | Switches to the new one |

It also takes a node instead of a group: `X.from(player, …)`. That is for one specific node, such as the monster that a health bar belongs to.

## Not decided

- **`X.effect` or `X.autorun`.** In a game, an effect may also be particles, a sound effect, or poison.
- **What happens to `X.on_change`.** An effect also runs at the start, so it cannot play a sound on every hit without playing one too many. A hit is an event, and Godot has signals for those. But `X.on_change` also gives the old value, which a signal does not.
- **A new name for `X.sync_each`**, if `X.sync` goes.
- **Several nodes in one group.** The prototype takes the newest one.

## Known problems

- A typo in the name of a group is not an error. It gives the fallback.
- The wrong fallback is easy to miss. With `0` above, every monster would be enraged while there is no player.
- Godot does not say when a node joins or leaves a group while it is in the tree, so `X.from` does not notice.
- Watching groups makes adding nodes slower. This was not measured for `X.from`.
- The prototype was only tried with the GDScript version.

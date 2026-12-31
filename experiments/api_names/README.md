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
| **Effect** | Runs a function that uses values | Now, and again when something it read changes |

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
| | | | `watch` | In Vue, it takes a source and skips the start. This does neither |

## Why `from` is not a derived value

In Vue, what a computed value reads is always there. In Godot, nodes come and go. We tried both in a prototype:

| | `X.derived` | `X.from` |
| --- | --- | --- |
| There is no player yet | An error | The fallback |
| The player is freed | Keeps the last value | The fallback |
| Another player takes its place | Not noticed | Switches to the new one |

It also takes a node instead of a group: `X.from(player, …)`. That is for one specific node, such as the monster that a health bar belongs to.

## Effects

**Runs a function now, and again whenever a value it used changes.**

- **It runs now** because that is how xeno finds out what the function reads. It also makes the screen right from the start.
- **It runs at the write**, before the next line of code, and not once per frame. When health went 40, 0, 100 within a frame, an effect that ran once per frame only saw 100, and missed the death. `X.batch` is there to write several values and run once.
- **It has one shape and no options.** One function with options, like `watch` in Vue, took 9.5 µs per change where an effect took 7.0 µs. The checks are not the reason, at 0.003 to 0.07 µs each. The rest is work that an effect does not need, such as keeping the old value.

## Values and events

There is only one function that does something, because xeno is for values. Events are plain Godot signals, sent by the function that causes them:

| | Answers | Use |
| --- | --- | --- |
| **Value** | What is true now? | `X.effect` |
| **Event** | What just happened? | A Godot signal, such as `hit` in `take_damage()` |

To tell them apart: **if a save is loaded where this is already true, should it happen again?** If yes, it is a value. Some things are both: a dead player lies down, which is a value, and drops loot, which is an event.

A value cannot say why it changed. In the prototype, a "Level up!" that followed the level also appeared when a save was loaded.

`X.on_change` would go, then. It mixes the two.

## Not decided

- **Whether `X.on_change` can really go.** It is the only one that gives the old value. A signal needs every change to go through a function, and code that writes `health.value` itself sends none.
- **A new name for `X.sync_each`**, if `X.sync` goes.
- **Several nodes in one group.** The prototype takes the newest one.

## Known problems

- **Nodes that are spawned in an effect stop updating when it runs again**, because their own effects belong to it. This is so today, see [Lifetime](../../docs/guide/lifetime.md#nodes-spawned-inside-listeners). It has to be solved before an effect can start a wave.
- A typo in the name of a group is not an error. It gives the fallback.
- The wrong fallback is easy to miss. With `0` above, every monster would be enraged while there is no player.
- Godot does not say when a node joins or leaves a group while it is in the tree, so `X.from` does not notice.
- Watching groups makes adding nodes slower. This was not measured for `X.from`.
- The prototype was only tried with the GDScript version.

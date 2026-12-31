# Spec: Types for States

What a state with a type does. [ROADMAP.md](ROADMAP.md) says which types may come next. For how to use them, read [the guide](docs/guide/state.md#give-the-value-a-type).

What this spec says about Godot was measured in 4.7.2.

## Goals

- The editor knows the type of `.value`: it completes it, infers it with `:=`, and reports a wrong type before the game runs.
- A state never holds a value of another type, whichever way it is written.
- `X.state(first_value)` stays the only thing to learn. Without a class written down, code works as before.

Not covered: types for `X.derived` and `X.from`, and changes inside an array or dictionary, which are [next on the roadmap](ROADMAP.md#next-arrays-and-dictionaries).

## Classes

A class is called `Reactive` and then Godot's name for the type.

| First value | Class |
| --- | --- |
| `int`, `float`, `bool`, `String` | `ReactiveInt`, `ReactiveFloat`, `ReactiveBool`, `ReactiveString` |
| `Vector2`, `Vector2i`, `Vector3`, `Vector3i` | `ReactiveVector2`, `ReactiveVector2i`, `ReactiveVector3`, `ReactiveVector3i` |
| `Color`, `StringName`, `NodePath` | `ReactiveColor`, `ReactiveStringName`, `ReactiveNodePath` |
| `null` and every other type | `ReactiveAny`, which holds anything |

- `X.state` picks the class from the type of the first value, and from nothing else.
- Each class has a `value` of its type. It extends `ReactiveState`, so it works wherever a state does.
- Its `read()` and `write()` follow the same rules as `value`.
- A class that a user makes by extending `ReactiveState` is not affected by any of this.

```gdscript
var position_on_map: ReactiveVector2 = X.state(Vector2.ZERO)

var p := position_on_map.value       # Known to be a Vector2.
position_on_map.value = "x"          # Parse error.
position_on_map += Vector2.ONE       # Parse error: .value is missing.
```

## Writing

A write goes through these steps, in this order:

1. **It fits.** A value of the state's own type is taken as it is.
2. **It is converted.** A value in the table below is turned into the state's type.
3. **It is refused.** Anything else, `null` included, is an error. The state keeps its value, no effect runs, and the function that made the write stops.

Then the result is compared with the old value by `is_same()`, and only a different one is a change. So the order matters: `Vector2i(0, 0)` written to a state that holds `Vector2(0, 0)` is no change, and neither is `"idle"` written to one that holds `&"idle"`.

This holds for every way to write: `.value`, `write()`, `set()`, `set_deferred()` and tweens.

### Conversions

These are the ones that Godot makes when a script writes to a typed variable of an object, as in `player.tint = "red"`. A local variable or a parameter takes fewer: no `StringName` for a `Color`, for example. xeno adds none, and leaves out two: text for a number, where Godot takes 0 if it cannot read it, and [text that is not a color](#text-that-is-not-a-color).

| State | Also takes | Result |
| --- | --- | --- |
| `int`, `float`, `bool` | Each other | As in [the guide](docs/guide/state.md#when-another-type-is-written) |
| `String` | `StringName`, `NodePath` | The same text |
| `Vector2` | `Vector2i` | The same numbers |
| `Vector2i` | `Vector2` | Without the fraction, towards zero: `(-2.7, 2.7)` becomes `(-2, 2)` |
| `Vector3` | `Vector3i` | The same numbers |
| `Vector3i` | `Vector3` | Without the fraction, towards zero |
| `Color` | `String`, `StringName`, `NodePath` | The color with that name or code, such as `"red"` or `"#ff0000"`. See [below](#text-that-is-not-a-color) for other text |
| `Color` | `int` | The color with that number, such as `0xff0000ff` |
| `StringName` | `String`, `NodePath` | The same text |
| `NodePath` | `String`, `StringName` | The same text |

A number that is too large for a `Vector2i` or `Vector3i`, `INF` or `NAN` gives a result that nobody should rely on. The state still holds the right type.

### One Component

`state.value.x = 5` reads the vector, changes it and writes it back, so it counts as a change. The same goes for `tint.value.a = 0.5`.

Two components are two writes, and effects run after each. To run them once, write the whole value or use `X.batch`.

### Text That Is Not a Color

For text that it cannot read, Godot prints an error and gives black. `JSON.stringify` writes a color as such text: `(1.0, 0.0, 0.0, 1.0)`. A color that was saved as plain JSON therefore comes back black.

xeno refuses such a write, and the state keeps its color. `Color.from_string` tells the two apart, because it gives back a default of our choice for text that it cannot read.

The docs warn about this where they describe saving as JSON.

**xeno cannot refuse a constant** if the class of the state is written down, as in `tint.value = "nope"` with `var tint: ReactiveColor`. GDScript turns the text into a color when it loads the script, so what arrives is black. Godot does print `Invalid color name: nope.` then.

## Breaking Changes

Once a type has its class, a state that starts with it can no longer hold `null` or another type. Before, it was a `ReactiveAny`. This changes code that:

- writes `null` to mean "nothing yet". Start with `X.state()` instead.
- checks `state is ReactiveAny`. Use `X.is_state(state)` instead.

So each new type goes in the changelog under "Changed", and types that are ready together are released together.

## Tests

Each type needs a test for each of these, in `tests/`:

- `X.state` picks its class, and `:=` infers its type.
- Every conversion in the table, and that an equal value after converting is no change.
- `null` and types that do not fit are refused through `value` and `write()`, and no effect runs.
- For vectors and colors: writing one component is a change.

`native/checks/held.gd` tries every other way in, such as `set_deferred` and the setter behind the property. It also writes many values of all kinds to each type of state and to a typed variable, and compares what they make of them.

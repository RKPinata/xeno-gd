# Spec: Types for States

What a state with a type does, for the types that exist and the ones that are planned. [ROADMAP.md](ROADMAP.md) says which come when. For how to use them, read [the guide](docs/guide/state.md#give-the-value-a-type).

Both versions of xeno follow this spec. [Where they differ](#where-the-versions-differ) is listed at the end. What it says about Godot was measured in 4.7.2.

## Goals

- The editor knows the type of `.value`: it completes it, infers it with `:=`, and reports a wrong type before the game runs.
- A state never holds a value of another type, whichever way it is written.
- `X.state(first_value)` stays the only thing to learn. Without a class written down, code works as before.

Not covered: types for `X.derived`, and changes inside an array or dictionary, which are [step 3 of the roadmap](ROADMAP.md#step-3-arrays-and-dictionaries).

## Classes

A class is called `Reactive` and then Godot's name for the type.

| First value | Class | Status |
| --- | --- | --- |
| `int`, `float`, `bool`, `String` | `ReactiveInt`, `ReactiveFloat`, `ReactiveBool`, `ReactiveString` | Done |
| `Vector2`, `Vector2i`, `Vector3`, `Color` | `ReactiveVector2`, `ReactiveVector2i`, `ReactiveVector3`, `ReactiveColor` | Step 1 |
| `Vector3i`, `StringName`, `NodePath` | `ReactiveVector3i`, `ReactiveStringName`, `ReactiveNodePath` | Step 2 |
| `null` and every other type | `ReactiveAny`, which holds anything | Done |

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
3. **It is refused.** Anything else, `null` included, is an error. The state keeps its value, no listener runs, and the function that made the write stops.

Then the result is compared with the old value by `is_same()`, and only a different one is a change. So the order matters: `Vector2i(0, 0)` written to a state that holds `Vector2(0, 0)` is no change, and neither is `"idle"` written to one that holds `&"idle"`.

This holds for every way to write: `.value`, `write()`, `set()`, `set_deferred()` and tweens.

### Conversions

These are the ones that Godot makes for a typed variable. xeno adds none.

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

Two components are two writes, and listeners run after each. To run them once, write the whole value or use `X.batch`.

### Text That Is Not a Color

For text that it cannot read, Godot prints an error and gives black. `JSON.stringify` writes a color as such text: `(1.0, 0.0, 0.0, 1.0)`. A color that was saved as plain JSON therefore comes back black.

- **GDScript version:** the state turns black. Godot converts the text before xeno sees it, so this cannot be prevented.
- **Native version:** the write is refused, and the state keeps its color. `Color.from_string` tells the two apart, because it gives back a default of our choice for text that it cannot read.

The docs warn about this where they describe saving as JSON.

## Breaking Changes

Once a type has its class, a state that starts with it can no longer hold `null` or another type. Before, it was a `ReactiveAny`. This changes code that:

- writes `null` to mean "nothing yet". Start with `X.state()` instead.
- checks `state is ReactiveAny`. Use `X.is_state(state)` instead.

So each new type goes in the changelog under "Changed", and types that are ready together are released together.

## Where the Versions Differ

| | GDScript | Native |
| --- | --- | --- |
| Text written to a number | Converted by Godot, to `0` if it is not a number | Refused |
| Text that is not a color | Black | Refused |
| `X.state(1) is ReactiveAny` | `false` | `true`: the typed classes extend `ReactiveAny` |
| Completing `.value` without a class written down | No | Yes |

## Tests

Each type needs a test for each of these, in `tests/`, which runs on both versions:

- `X.state` picks its class, and `:=` infers its type.
- Every conversion in the table, and that an equal value after converting is no change.
- `null` and types that do not fit are refused through `value` and `write()`, and no listener runs.
- For vectors and colors: writing one component is a change.

`native/checks/held.gd` tries every other way in, such as `set_deferred` and the setter behind the property.

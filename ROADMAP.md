# Roadmap: Types for States

A state that starts as a number, a boolean, text, a vector or a color [keeps that type](docs/guide/state.md#give-the-value-a-type), and the editor can check it. This is the plan for the other types in Godot. [SPEC.md](SPEC.md) says how they behave.

A `Variant` can hold 38 types besides `null`:

| Group | Types | Count |
| --- | --- | --- |
| Done | `int`, `float`, `bool`, `String`, `Vector2`, `Vector2i`, `Vector3`, `Vector3i`, `Color`, `StringName`, `NodePath` | 11 |
| [Next](#next-arrays-and-dictionaries) | `Array`, `Dictionary` | 2 |
| After those, if it fits them | The packed arrays | 10 |
| When someone asks | `Rect2`, `Rect2i`, `Vector4`, `Vector4i`, `Transform2D`, `Transform3D`, `Basis`, `Quaternion`, `Plane`, `AABB`, `Projection` | 11 |
| Not planned | `Object`, `Callable`, `Signal`, `RID` | 4 |

An `Object` type would not say which class it holds. [A class of your own](docs/guide/state.md#a-type-of-your-own) does, and it works for every type in this table today.

**The types that are done go out together, in the next release.** A new type is [a breaking change](SPEC.md#breaking-changes): `X.state(Vector2.ZERO)` could hold `null` in 0.1.0, and cannot any more. This way, it happens to users once.

## Next: Arrays and Dictionaries

This needs a design before any code. A class with a typed `value` would not fix the real problem, which is that `items.value.append(x)` updates nothing without `X.mark_changed`.

To decide first:

- Do the classes get methods that change the array and update, such as `items.append(x)`? Which ones?
- How does an effect that [compares with the last value](docs/guide/events.md#compare-with-the-last-value) tell what changed, when the array is the same one as before?
- Can they hold an `Array[Enemy]`, and does the editor know the type of an item?
- Does `X.state([])` return one? If so, that is another breaking change.

## Add a Type

1. `classes.blood`: its number, its class in `class_for`, and its place in `TYPED`. `godot.blood`: the name of the class. `help.blood`: its help.
2. [Its conversions](SPEC.md#conversions) come from Godot. Look for text or numbers that Godot takes without being able to read them, and refuse those.
3. `test_typed_state.gd`: [the tests in the spec](SPEC.md#tests). `checks/held.gd` and `checks/misuse.gd`: add the class.
4. The tables in `state.md`, `api.md` and the spec, the list in `x.gd` and `skills/xeno/SKILL.md`, and "Changed" in `CHANGELOG.md`.

## Done Means

- [The tests in the spec](SPEC.md#tests) are there, and all tests pass, [in a browser](native/README.md#build-it-for-the-web) too.
- Every example in the docs compiles.
- [The checks of the core](native/README.md#check-it) and both fuzzers find nothing.

# Roadmap: Types for States

A state that starts as an `int`, `float`, `bool` or `String` [keeps that type](docs/guide/state.md#give-the-value-a-type), and the editor can check it. This is the plan for the other types in Godot.

A `Variant` can hold 38 types besides `null`:

| Group | Types | Count |
| --- | --- | --- |
| Done | `int`, `float`, `bool`, `String` | 4 |
| [Step 1](#step-1-common-game-state) | `Vector2`, `Vector2i`, `Vector3`, `Color` | 4 |
| [Step 2](#step-2-names-and-3d-grids) | `Vector3i`, `StringName`, `NodePath` | 3 |
| [Step 3](#step-3-arrays-and-dictionaries) | `Array`, `Dictionary` | 2 |
| After step 3, if it fits them | The packed arrays | 10 |
| When someone asks | `Rect2`, `Rect2i`, `Vector4`, `Vector4i`, `Transform2D`, `Transform3D`, `Basis`, `Quaternion`, `Plane`, `AABB`, `Projection` | 11 |
| Not planned | `Object`, `Callable`, `Signal`, `RID` | 4 |

An `Object` type would not say which class it holds. [A class of your own](docs/guide/state.md#a-type-of-your-own) does, and it works for every type in this table today.

**Steps 1 and 2 belong in the same release as the first four types**, which are not released yet. A new type is a breaking change: `X.state(Vector2.ZERO)` can hold `null` today, and will not once `ReactiveVector2` exists. This way, it happens to users once.

## Step 1: Common Game State

`ReactiveVector2`, `ReactiveVector2i`, `ReactiveVector3` and `ReactiveColor`.

GDScript version:

- [ ] A class for each in `addons/xeno/`, like `reactive_int.gd`
- [ ] A line for each in `X.state`

Native version, in the same pull request, so that the two keep behaving alike:

- [ ] `classes.blood`: register the classes, pick them in `object_of`, and let `holds` be more than the first four types
- [ ] `classes.blood`: convert between `Vector2` and `Vector2i`, and from `Vector3i` to `Vector3`
- [ ] `godot.blood` and `help.blood`: their names and built-in help

Tests and docs:

- [ ] `test_typed_state.gd`: move `Vector2` out of the types that become a `ReactiveAny`, and add the conversions
- [ ] `checks/held.gd` and `checks/misuse.gd`: add the new classes
- [ ] The tables in `state.md` and `api.md`, `skills/xeno/SKILL.md` and `CHANGELOG.md`
- [ ] `recipes.md`: what happens to vectors and colors from plain JSON

### What Godot Converts

Measured in Godot 4.7.2 by writing to a typed `value`. Everything else is an error, and the state keeps what it had.

| State | Also takes |
| --- | --- |
| `Vector2` | `Vector2i` |
| `Vector2i` | `Vector2`, without the fraction: `(2.7, 2.7)` becomes `(2, 2)` |
| `Vector3` | `Vector3i` |
| `Vector3i` | `Vector3`, without the fraction |
| `Color` | `int`, `String`, `StringName`, `NodePath` |
| `StringName` | `String`, `NodePath` |
| `NodePath` | `String`, `StringName` |

**Watch out for `Color`.** For text that is not a color, Godot prints an error, but the state still turns black. Plain JSON saves a color as such text, so loading it does this. The GDScript version cannot prevent this, because Godot converts the text before xeno sees it. The native version should refuse text and numbers, as it already refuses text for a number, and the docs should say so.

## Step 2: Names and 3D Grids

`ReactiveVector3i`, `ReactiveStringName` and `ReactiveNodePath`, with the same list of work as step 1.

The native version can already turn a `StringName` or a `NodePath` into a `String`. This step needs the other directions.

## Step 3: Arrays and Dictionaries

This needs a design before any code. A class with a typed `value` would not fix the real problem, which is that `items.value.append(x)` updates nothing without `X.mark_changed`.

To decide first:

- Do the classes get methods that change the array and update, such as `items.append(x)`? Which ones?
- What does `X.on_change` pass as the old value, when the array is the same one as before?
- Can they hold an `Array[Enemy]`, and does the editor know the type of an item?
- Does `X.state([])` return one? If so, that is another breaking change.

## Done Means

- All tests pass on both versions. For the native one, put `[native]` in the title of the pull request.
- Every example in the docs compiles.
- `native/fuzz/compare.py` finds no difference between the two versions.

extends ReactivityTest
## States that hold one type, and classes that extend ReactiveState for a type of
## their own. What the editor makes of them is in native/checks/typed.gd.


class Enemy:
	var title: String

	func _init(new_title: String) -> void:
		title = new_title


class EnemyState extends ReactiveState:
	var value: Enemy:
		get: return read()
		set(new_value): write(new_value)


class StartsWith extends ReactiveState:
	var value: Enemy:
		get: return read()
		set(new_value): write(new_value)

	func _init(enemy: Enemy) -> void:
		value = enemy


func test_the_first_value_decides_what_a_state_holds() -> void:
	assert_true(X.state(1) is ReactiveInt)
	assert_true(X.state(1.0) is ReactiveFloat)
	assert_true(X.state(true) is ReactiveBool)
	assert_true(X.state("") is ReactiveString)
	assert_true(X.state(Vector2.ZERO) is ReactiveVector2)
	assert_true(X.state(Vector2i.ZERO) is ReactiveVector2i)
	assert_true(X.state(Vector3.ZERO) is ReactiveVector3)
	assert_true(X.state(Vector3i.ZERO) is ReactiveVector3i)
	assert_true(X.state(Color.RED) is ReactiveColor)
	assert_true(X.state(&"") is ReactiveStringName)
	assert_true(X.state(^"") is ReactiveNodePath)
	for anything: Variant in [null, [], {}, Vector4.ONE, Rect2(), PackedVector2Array(), self]:
		var made: ReactiveState = X.state(anything)
		assert_eq(made.get_class(), "ReactiveAny", str(anything))
		assert_same(made.value, anything)


func test_scripts_see_the_type() -> void:
	var health: ReactiveInt = X.state(100)
	var speed: ReactiveFloat = X.state(1.5)
	var is_open: ReactiveBool = X.state(false)
	var title: ReactiveString = X.state("Slime")
	# Would not compile if these were Variants.
	var hp := health.value
	var pace := speed.value
	var open := is_open.value
	var shown := title.value
	assert_eq([hp, pace, open, shown], [100, 1.5, false, "Slime"])
	health.value -= 10
	title.value += "!"
	assert_eq([health.value, title.value], [90, "Slime!"])


func test_scripts_see_the_type_of_vectors_colors_and_names() -> void:
	var place: ReactiveVector2 = X.state(Vector2(1, 2))
	var cell: ReactiveVector2i = X.state(Vector2i(1, 2))
	var spot: ReactiveVector3 = X.state(Vector3(1, 2, 3))
	var block: ReactiveVector3i = X.state(Vector3i(1, 2, 3))
	var tint: ReactiveColor = X.state(Color.RED)
	var animation: ReactiveStringName = X.state(&"idle")
	var target: ReactiveNodePath = X.state(^"A/B")
	# Would not compile if these were Variants.
	var a := place.value
	var b := cell.value
	var c := spot.value
	var d := block.value
	var e := tint.value
	var f := animation.value
	var g := target.value
	assert_eq([a, b, c, d], [Vector2(1, 2), Vector2i(1, 2), Vector3(1, 2, 3), Vector3i(1, 2, 3)])
	assert_eq([e, f, g], [Color.RED, &"idle", ^"A/B"])
	place.value += Vector2.ONE
	cell.value *= 2
	assert_eq([place.value, cell.value], [Vector2(2, 3), Vector2i(2, 4)])


func test_numbers_are_converted_like_in_a_typed_variable() -> void:
	# As a Variant, so that the compiler does not convert them first.
	var health: ReactiveState = X.state(100)
	for pair: Array in [[90.0, 90], [80.7, 80], [-2.5, -2], [true, 1], [70, 70]]:
		health.value = pair[0]
		assert_same(health.value, pair[1])
	var speed: ReactiveState = X.state(1.5)
	for pair: Array in [[5, 5.0], [-3, -3.0], [true, 1.0], [0.25, 0.25]]:
		speed.value = pair[0]
		assert_same(speed.value, pair[1])
	var is_open: ReactiveState = X.state(false)
	for pair: Array in [[5, true], [0, false], [0.5, true], [0.0, false]]:
		is_open.value = pair[0]
		assert_same(is_open.value, pair[1])
	var title: ReactiveState = X.state("")
	for pair: Array in [[&"name", "name"], [^"A/B", "A/B"], ["text", "text"]]:
		title.value = pair[0]
		assert_same(title.value, pair[1])


# Each written value, and what the state then holds.
func _assert_converts(state: ReactiveState, pairs: Array) -> void:
	for pair: Array in pairs:
		var before: Variant = state.value
		for write: Callable in [func(v: Variant) -> void: state.value = v, state.write, func(v: Variant) -> void: state.set("value", v)]:
			state.value = before
			write.call(pair[0])
			assert_same(state.value, pair[1], "%s from %s" % [state.get_class(), var_to_str(pair[0])])


func test_vectors_are_converted() -> void:
	_assert_converts(X.state(Vector2.ZERO), [[Vector2i(3, -4), Vector2(3, -4)], [Vector2(0.5, 1), Vector2(0.5, 1)]])
	_assert_converts(X.state(Vector2i.ZERO), [[Vector2(-2.7, 2.7), Vector2i(-2, 2)], [Vector2i(5, 6), Vector2i(5, 6)]])
	_assert_converts(X.state(Vector3.ZERO), [[Vector3i(3, -4, 5), Vector3(3, -4, 5)]])
	_assert_converts(X.state(Vector3i.ZERO), [[Vector3(-2.7, 2.7, 9.9), Vector3i(-2, 2, 9)]])


func test_text_and_numbers_become_colors() -> void:
	_assert_converts(X.state(Color.WHITE), [
		["red", Color.RED], [&"blue", Color.BLUE], [^"lime", Color.LIME], ["Dark Red", Color.DARK_RED],
		["#ff0000", Color.RED], ["0f0", Color.LIME], ["#0000ff80", Color("#0000ff80")],
		["transparent", Color.TRANSPARENT], [Color.RED.to_html(), Color.RED], ["black", Color.BLACK], [0xff0000ff, Color.RED]])


func test_text_becomes_a_name_or_a_path() -> void:
	_assert_converts(X.state(&"idle"), [["run", &"run"], [^"A/B", &"A/B"], ["", &""]])
	_assert_converts(X.state(^"A"), [["B/C:x", ^"B/C:x"], [&"D", ^"D"], ["", ^""]])


func test_text_that_is_not_a_color_is_refused() -> void:
	var tint: ReactiveState = X.state(Color.RED)
	var changes: Array = []
	X.on_change(tint, func(now: Color) -> void: changes.push_back(now))
	# Godot itself would print an error and take black. The first is how JSON.stringify writes a color.
	for wrong: Variant in [JSON.parse_string(JSON.stringify(Color.BLUE)), "", "nope", "#ff00001", &"nope", ^"nope"]:
		attempt(func() -> void: tint.value = wrong)
		attempt(func() -> void: tint.write(wrong))
		assert_same(tint.value, Color.RED, str(wrong))
	assert_eq(changes, [])


func test_a_value_that_is_equal_after_converting_is_no_change() -> void:
	for pair: Array in [[Vector2(1, 2), Vector2i(1, 2)], [Vector2i(1, 2), Vector2(1.5, 2.5)], [Vector3(1, 2, 3), Vector3i(1, 2, 3)],
			[Vector3i(1, 2, 3), Vector3(1.5, 2.5, 3.5)], [Color.RED, "red"], [Color.RED, 0xff0000ff], [&"idle", "idle"], [^"A/B", "A/B"]]:
		var state: ReactiveState = X.state(pair[0])
		var changes: Array = []
		X.on_change(state, func(now: Variant) -> void: changes.push_back(now))
		state.value = pair[1]
		assert_eq(changes, [], state.get_class())
		assert_same(state.value, pair[0])


func test_writing_one_component_is_a_change() -> void:
	var place: ReactiveVector2 = X.state(Vector2.ZERO)
	var cell: ReactiveVector2i = X.state(Vector2i.ZERO)
	var spot: ReactiveVector3 = X.state(Vector3.ZERO)
	var block: ReactiveVector3i = X.state(Vector3i.ZERO)
	var tint: ReactiveColor = X.state(Color.RED)
	var seen: Array = []
	for state: ReactiveState in [place, cell, spot, block, tint]:
		X.on_change(state, func(now: Variant) -> void: seen.push_back(now))
	place.value.x = 5
	cell.value.y = 6
	spot.value.z = 7
	block.value.x = 8
	tint.value.a = 0.5
	assert_eq(seen, [Vector2(5, 0), Vector2i(0, 6), Vector3(0, 0, 7), Vector3i(8, 0, 0), Color(1, 0, 0, 0.5)])
	seen.clear()
	place.value.x = 5
	assert_eq(seen, [], "The same number again")
	place.value.x = 1
	place.value.y = 2
	assert_eq(seen, [Vector2(1, 0), Vector2(1, 2)], "Two components are two writes")
	seen.clear()
	X.batch(func() -> void:
		place.value.x = 3
		place.value.y = 4)
	assert_eq(seen, [Vector2(3, 4)])


func test_a_tween_keeps_the_type() -> void:
	var place: ReactiveVector2 = X.state(Vector2.ZERO)
	var cell: ReactiveVector2i = X.state(Vector2i.ZERO)
	var tint: ReactiveColor = X.state(Color.RED)
	var kinds: Dictionary = {}
	for state: ReactiveState in [place, cell, tint]:
		X.on_change(state, func(now: Variant) -> void: kinds[typeof(now)] = true)
	var tween: Tween = create_tween().set_parallel()
	tween.tween_property(place, "value", Vector2(8, 8), 0.05)
	tween.tween_property(cell, "value", Vector2i(8, 8), 0.05)
	tween.tween_property(tint, "value", Color.BLUE, 0.05)
	await tween.finished
	assert_eq([place.value, cell.value, tint.value], [Vector2(8, 8), Vector2i(8, 8), Color.BLUE])
	assert_eq_deep(kinds, {TYPE_VECTOR2: true, TYPE_VECTOR2I: true, TYPE_COLOR: true})


func test_the_same_number_from_json_is_no_change() -> void:
	var health: ReactiveState = X.state(90)
	var changes: Array = []
	X.on_change(health, func(now: int) -> void: changes.push_back(now))
	var saved: Dictionary = JSON.parse_string('{"health": 90, "later": 50}')
	assert_true(saved.health is float)
	health.value = saved.health
	assert_eq(changes, [])
	health.value = saved.later
	assert_eq(changes, [50])
	assert_true(changes[0] is int)


func test_a_value_that_does_not_fit_is_an_error_and_changes_nothing() -> void:
	var states: Array[ReactiveState] = [X.state(100), X.state(1.5), X.state(true), X.state("s"),
			X.state(Vector2.ONE), X.state(Vector2i.ONE), X.state(Vector3.ONE), X.state(Vector3i.ONE),
			X.state(Color.RED), X.state(&"s"), X.state(^"s")]
	for state: ReactiveState in states:
		var before: Variant = state.value
		var runs: Array = []
		X.sync(func() -> void: runs.push_back(state.value))
		for wrong: Variant in [null, Vector4.ONE, [1], {}, self]:
			attempt(func() -> void: state.value = wrong)
			assert_same(state.value, before)
			attempt(func() -> void: state.write(wrong))
			assert_same(state.value, before, "Not through the method of the base class either")
		assert_eq(runs, [before])


func test_a_state_without_a_type_of_its_own_keeps_what_it_gets() -> void:
	var anything: ReactiveState = X.state()
	for value: Variant in [1, 1.0, true, "text", &"name", ^"path", Vector2.ONE, Vector2i.ONE, Color.RED, null]:
		anything.value = value
		assert_same(anything.value, value)


func test_a_class_of_your_own() -> void:
	var target := EnemyState.new()
	var seen: Array = []
	var changes: Array = []
	assert_true(X.is_state(target))
	assert_null(target.value)
	X.sync(func() -> void: seen.push_back(target.value.title if target.value else "nobody"))
	X.on_change(target, func(now: Enemy, before: Enemy) -> void: changes.push_back([now, before]))
	var slime := Enemy.new("Slime")
	target.value = slime
	target.value = slime
	var title := target.value.title  # Would not compile if this were a Variant.
	assert_eq(title, "Slime")
	assert_eq(seen, ["nobody", "Slime"])
	assert_eq(changes, [[slime, null]])
	slime.title = "Big slime"
	X.mark_changed(target)
	assert_eq(seen, ["nobody", "Slime", "Big slime"])


func test_a_class_of_your_own_in_derived_values_and_batches() -> void:
	var target := EnemyState.new()
	var other := EnemyState.new()
	var title: ReactiveDerived = X.derived(func() -> String:
		return target.value.title if target.value else other.value.title if other.value else "")
	var seen: Array = []
	X.sync(func() -> void: seen.push_back(title.value))
	X.batch(func() -> void:
		other.value = Enemy.new("Bat")
		target.value = Enemy.new("Slime"))
	other.value = null
	target.value = null
	assert_eq(seen, ["", "Slime", ""])


func test_a_class_of_your_own_can_take_its_first_value() -> void:
	var bat := Enemy.new("Bat")
	assert_same(StartsWith.new(bat).value, bat)


func test_a_class_of_your_own_lets_go_of_its_value() -> void:
	var target := EnemyState.new()
	var first: WeakRef = _give_enemy(target)
	assert_true(_is_alive(first))
	var second: WeakRef = _give_enemy(target)
	assert_false(_is_alive(first), "Replaced")
	assert_true(_is_alive(second))
	assert_false(_is_alive(_give_enemy_to_nobody()), "Gone with the state")


# In functions of their own, because GDScript holds on to what it used in one.
func _give_enemy(state: EnemyState) -> WeakRef:
	state.value = Enemy.new("Slime")
	# Tracked by the scope around the test otherwise, which would keep the state.
	return X.untracked(func() -> WeakRef: return weakref(state.value))


func _give_enemy_to_nobody() -> WeakRef:
	return _give_enemy(EnemyState.new())


func _is_alive(ref: WeakRef) -> bool:
	return ref.get_ref() != null


class EnemyList extends ReactiveState:
	var value: Array[Enemy]:
		get: return read()
		set(new_value): write(new_value)

	func _init() -> void:
		value = []


func test_a_typed_list_of_your_own_in_sync_each() -> void:
	var enemies := EnemyList.new()
	var limit: ReactiveInt = X.state(2)
	var parent: Node = add_child_autofree(Node.new())
	X.sync_each(enemies, parent, func(enemy: Enemy) -> Node:
		var row := Node.new()
		row.name = enemy.title
		return row, func(enemy: Enemy) -> int: return int(enemy.title.length() <= limit.value))
	enemies.value = [Enemy.new("Bat"), Enemy.new("Ox")] as Array[Enemy]
	assert_eq(parent.get_children().map(func(row: Node) -> String: return row.name), ["Bat", "Ox"])
	limit.value = 3.0  # Now they are equal, and in the order of the list.
	assert_same(limit.value, 3)
	enemies.value += [Enemy.new("Slime")] as Array[Enemy]
	assert_eq(parent.get_children().map(func(row: Node) -> String: return row.name), ["Slime", "Bat", "Ox"])
	enemies.value.clear()
	X.mark_changed(enemies)
	await wait_process_frames(1)  # Rows are freed at the end of the frame.
	assert_eq(parent.get_child_count(), 0)


func test_printing_a_typed_state_shows_the_value() -> void:
	assert_eq(str(X.state(100)), "<ReactiveState: 100>")
	assert_eq(str(X.state("text")), "<ReactiveState: text>")
	assert_eq(str(EnemyState.new()), "<ReactiveState: <null>>")

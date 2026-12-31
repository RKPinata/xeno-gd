extends ReactivityTest
## X.mark_changed().


func _size_of(source: ReactiveState) -> ReactiveDerived:
	return X.derived(func() -> int: return (source.value as Array).size())


func test_should_not_throw_when_triggering_with_no_dependencies() -> void:
	X.mark_changed(func() -> void: pass)
	assert_engine_error_count(0)


func test_should_trigger_updates_for_dependent_computed_signals() -> void:
	var arr: ReactiveState = X.state([])
	var length: ReactiveDerived = _size_of(arr)

	assert_eq(length.value, 0)
	(arr.value as Array).push_back(1)
	assert_eq(length.value, 0, "A change made in place goes unnoticed")
	X.mark_changed(arr)
	assert_eq(length.value, 1)


func test_should_trigger_updates_for_the_second_source_signal() -> void:
	var src1: ReactiveState = X.state([])
	var src2: ReactiveState = X.state([])
	var length: ReactiveDerived = _size_of(src2)

	assert_eq(length.value, 0)
	(src2.value as Array).push_back(1)
	X.mark_changed(func() -> void:
		src1.value
		src2.value)
	assert_eq(length.value, 1)


func test_should_trigger_effect_once() -> void:
	var src1: ReactiveState = X.state([])
	var src2: ReactiveState = X.state([])
	var n: Dictionary = {triggers = 0}

	X.effect(func() -> void:
		n.triggers += 1
		src1.value
		src2.value)

	assert_eq(n.triggers, 1)
	X.mark_changed(func() -> void:
		src1.value
		src2.value)
	assert_eq(n.triggers, 2)


func test_should_not_notify_the_trigger_function_sub() -> void:
	var src1: ReactiveState = X.state([])
	var src2: ReactiveDerived = X.derived(func() -> Array: return src1.value)

	X.effect(func() -> void:
		src1.value
		src2.value)
	X.mark_changed(func() -> void:
		src1.value
		src2.value)
	assert_engine_error_count(0)


func test_should_allow_writing_a_signal_after_reading_it() -> void:
	var src1: ReactiveState = X.state(1)

	X.mark_changed(func() -> void:
		src1.value
		src1.value = src1.value + 1)
	assert_eq(src1.value, 2)


func test_should_rerun_effect_once_when_writing_a_signal_after_reading_it() -> void:
	var src1: ReactiveState = X.state(1)
	var n: Dictionary = {triggers = 0}

	X.effect(func() -> void:
		n.triggers += 1
		src1.value)

	assert_eq(n.triggers, 1)
	X.mark_changed(func() -> void:
		src1.value
		src1.value = src1.value + 1)
	assert_eq(n.triggers, 2)
	assert_eq(src1.value, 2)


func test_effect_sees_a_change_made_in_place() -> void:
	# Not in upstream's tests.
	var a: ReactiveState = X.state([1])
	var sizes: Array[int] = []
	X.effect(func() -> void: sizes.push_back((a.value as Array).size()))
	(a.value as Array).push_back(2)
	assert_eq(sizes, [1])
	X.mark_changed(a)
	assert_eq(sizes, [1, 2])


func test_effect_created_and_notified_while_triggering() -> void:
	# Not in upstream's tests.
	var a: ReactiveState = X.state(0)
	var seen: Array[int] = []
	X.mark_changed(func() -> void:
		X.effect(func() -> void: seen.push_back(a.value))
		a.value = 1)
	X.effect(func() -> void: seen.push_back(a.value * 10))
	seen.clear()
	a.value = 2
	assert_has(seen, 20)

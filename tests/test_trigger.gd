extends ReactivityTest
## Port of alien-signals 3.2.1 tests/trigger.spec.ts.


func _size_of(source: ReactiveRef) -> ReactiveComputed:
	return Reactive.computed(func() -> int: return (source.value as Array).size())


func test_should_not_throw_when_triggering_with_no_dependencies() -> void:
	Reactive.trigger(func() -> void: pass)
	assert_engine_error_count(0)


func test_should_trigger_updates_for_dependent_computed_signals() -> void:
	var arr: ReactiveRef = Reactive.ref([])
	var length: ReactiveComputed = _size_of(arr)

	assert_eq(length.value, 0)
	(arr.value as Array).push_back(1)
	assert_eq(length.value, 0, "A change made in place goes unnoticed")
	Reactive.trigger(arr)
	assert_eq(length.value, 1)


func test_should_trigger_updates_for_the_second_source_signal() -> void:
	var src1: ReactiveRef = Reactive.ref([])
	var src2: ReactiveRef = Reactive.ref([])
	var length: ReactiveComputed = _size_of(src2)

	assert_eq(length.value, 0)
	(src2.value as Array).push_back(1)
	Reactive.trigger(func() -> void:
		src1.value
		src2.value)
	assert_eq(length.value, 1)


func test_should_trigger_effect_once() -> void:
	var src1: ReactiveRef = Reactive.ref([])
	var src2: ReactiveRef = Reactive.ref([])
	var n: Dictionary = {triggers = 0}

	Reactive.effect(func() -> void:
		n.triggers += 1
		src1.value
		src2.value)

	assert_eq(n.triggers, 1)
	Reactive.trigger(func() -> void:
		src1.value
		src2.value)
	assert_eq(n.triggers, 2)


func test_should_not_notify_the_trigger_function_sub() -> void:
	var src1: ReactiveRef = Reactive.ref([])
	var src2: ReactiveComputed = Reactive.computed(func() -> Array: return src1.value)

	Reactive.effect(func() -> void:
		src1.value
		src2.value)
	Reactive.trigger(func() -> void:
		src1.value
		src2.value)
	assert_engine_error_count(0)


func test_should_allow_writing_a_signal_after_reading_it() -> void:
	var src1: ReactiveRef = Reactive.ref(1)

	Reactive.trigger(func() -> void:
		src1.value
		src1.value = src1.value + 1)
	assert_eq(src1.value, 2)


func test_should_rerun_effect_once_when_writing_a_signal_after_reading_it() -> void:
	var src1: ReactiveRef = Reactive.ref(1)
	var n: Dictionary = {triggers = 0}

	Reactive.effect(func() -> void:
		n.triggers += 1
		src1.value)

	assert_eq(n.triggers, 1)
	Reactive.trigger(func() -> void:
		src1.value
		src1.value = src1.value + 1)
	assert_eq(n.triggers, 2)
	assert_eq(src1.value, 2)


func test_effect_created_and_notified_while_triggering() -> void:
	# Not in upstream's tests.
	var a: ReactiveRef = Reactive.ref(0)
	var seen: Array[int] = []
	Reactive.trigger(func() -> void:
		Reactive.effect(func() -> void: seen.push_back(a.value))
		a.value = 1)
	Reactive.effect(func() -> void: seen.push_back(a.value * 10))
	seen.clear()
	a.value = 2
	assert_has(seen, 20)

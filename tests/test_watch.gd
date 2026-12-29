extends ReactivityTest
## Reactive.watch(), which has no upstream counterpart.


func test_watch_calls_back_with_new_and_old_value() -> void:
	var a: ReactiveRef = Reactive.ref(1)
	var calls: Array = []
	var watcher: ReactiveEffect = Reactive.watch(a, func(new: int, old: int) -> void:
		calls.push_back([new, old]))
	assert_eq(calls, [], "Not called for the initial value")
	a.value = 2
	a.value = 3
	assert_eq(calls, [[2, 1], [3, 2]])
	watcher.stop()
	a.value = 4
	assert_eq(calls.size(), 2)


func test_watch_callback_may_take_fewer_arguments() -> void:
	var a: ReactiveRef = Reactive.ref(1)
	var calls: Array = []
	Reactive.watch(a, func() -> void: calls.push_back("none"))
	Reactive.watch(a, func(new: int) -> void: calls.push_back(new))
	a.value = 2
	assert_eq(calls, ["none", 2])


func test_watch_immediate_calls_back_right_away() -> void:
	var a: ReactiveRef = Reactive.ref(1)
	var calls: Array = []
	Reactive.watch(a, func(new: Variant, old: Variant) -> void: calls.push_back([new, old]), true)
	assert_eq(calls, [[1, null]])
	a.value = 2
	assert_eq(calls, [[1, null], [2, 1]])


func test_watch_getter_only_reports_changes_of_its_result() -> void:
	var a: ReactiveRef = Reactive.ref(1)
	var calls: Array[bool] = []
	Reactive.watch(func() -> bool: return a.value > 2, func(big: bool) -> void: calls.push_back(big))
	a.value = 2
	assert_eq(calls, [])
	a.value = 3
	a.value = 4
	assert_eq(calls, [true])


func test_watch_computed() -> void:
	var a: ReactiveRef = Reactive.ref(1)
	var double: ReactiveComputed = Reactive.computed(func() -> int: return a.value * 2)
	var calls: Array = []
	Reactive.watch(double, func(new: int, old: int) -> void: calls.push_back([new, old]))
	a.value = 2
	assert_eq(calls, [[4, 2]])


func test_watch_callback_is_not_tracked() -> void:
	var a: ReactiveRef = Reactive.ref(1)
	var other: ReactiveRef = Reactive.ref(1)
	var n: Dictionary = {calls = 0}
	Reactive.watch(a, func() -> void:
		other.value
		n.calls += 1)
	a.value = 2
	other.value = 2
	assert_eq(n.calls, 1)


func test_watch_callback_may_return_a_cleanup() -> void:
	var a: ReactiveRef = Reactive.ref(1)
	var log: Array[String] = []
	var watcher: ReactiveEffect = Reactive.watch(a, func(new: int) -> Callable:
		log.push_back("run %d" % new)
		return func() -> void: log.push_back("clean %d" % new))
	a.value = 2
	a.value = 3
	watcher.stop()
	assert_eq(log, ["run 2", "clean 2", "run 3", "clean 3"])


func test_watch_sees_a_triggered_change_made_in_place() -> void:
	var a: ReactiveRef = Reactive.ref([1])
	var sizes: Array[int] = []
	Reactive.watch(a, func(new: Array) -> void: sizes.push_back(new.size()))
	(a.value as Array).push_back(2)
	Reactive.trigger(a)
	assert_eq(sizes, [2])


func test_watch_skips_a_batch_that_restores_the_value() -> void:
	var a: ReactiveRef = Reactive.ref(1)
	var n: Dictionary = {calls = 0}
	Reactive.watch(a, func() -> void: n.calls += 1)
	Reactive.batch(func() -> void:
		a.value = 2
		a.value = 1)
	assert_eq(n.calls, 0)

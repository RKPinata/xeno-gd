extends ReactivityTest
## X.on_change(), which has no upstream counterpart.

signal _picked


func test_on_change_calls_back_with_new_and_old_value() -> void:
	var a: ReactiveState = X.state(1)
	var calls: Array = []
	var listener: ReactiveListener = X.on_change(a, func(new: int, old: int) -> void:
		calls.push_back([new, old]))
	assert_eq(calls, [], "Not called for the initial value")
	a.value = 2
	a.value = 3
	assert_eq(calls, [[2, 1], [3, 2]])
	listener.stop()
	a.value = 4
	assert_eq(calls.size(), 2)


func test_on_change_callback_may_take_fewer_arguments() -> void:
	var a: ReactiveState = X.state(1)
	var calls: Array = []
	X.on_change(a, func() -> void: calls.push_back("none"))
	X.on_change(a, func(new: int) -> void: calls.push_back(new))
	a.value = 2
	assert_eq(calls, ["none", 2])


func test_on_change_of_a_getter_only_reports_changes_of_its_result() -> void:
	var a: ReactiveState = X.state(1)
	var calls: Array[bool] = []
	X.on_change(func() -> bool: return a.value > 2, func(big: bool) -> void: calls.push_back(big))
	a.value = 2
	assert_eq(calls, [])
	a.value = 3
	a.value = 4
	assert_eq(calls, [true])


func test_on_change_of_a_derived_value() -> void:
	var a: ReactiveState = X.state(1)
	var double: ReactiveDerived = X.derived(func() -> int: return a.value * 2)
	var calls: Array = []
	X.on_change(double, func(new: int, old: int) -> void: calls.push_back([new, old]))
	a.value = 2
	assert_eq(calls, [[4, 2]])


func test_on_change_callback_is_not_tracked() -> void:
	var a: ReactiveState = X.state(1)
	var other: ReactiveState = X.state(1)
	var n: Dictionary = {calls = 0}
	X.on_change(a, func() -> void:
		other.value
		n.calls += 1)
	a.value = 2
	other.value = 2
	assert_eq(n.calls, 1)


func test_on_change_callback_may_return_a_cleanup() -> void:
	var a: ReactiveState = X.state(1)
	var log: Array[String] = []
	var listener: ReactiveListener = X.on_change(a, func(new: int) -> Callable:
		log.push_back("run %d" % new)
		return func() -> void: log.push_back("clean %d" % new))
	a.value = 2
	a.value = 3
	listener.stop()
	assert_eq(log, ["run 2", "clean 2", "run 3", "clean 3"])


func test_on_change_sees_a_marked_change_made_in_place() -> void:
	var a: ReactiveState = X.state([1])
	var sizes: Array[int] = []
	X.on_change(a, func(new: Array) -> void: sizes.push_back(new.size()))
	(a.value as Array).push_back(2)
	X.mark_changed(a)
	assert_eq(sizes, [2])


func test_on_change_skips_a_batch_that_restores_the_value() -> void:
	var a: ReactiveState = X.state(1)
	var n: Dictionary = {calls = 0}
	X.on_change(a, func() -> void: n.calls += 1)
	X.batch(func() -> void:
		a.value = 2
		a.value = 1)
	assert_eq(n.calls, 0)


func test_on_change_waits_for_a_change_where_sync_runs_at_once() -> void:
	var a: ReactiveState = X.state(1)
	var log: Array[String] = []
	X.sync(func() -> void: log.push_back("sync %d" % a.value))
	X.on_change(a, func(now: int) -> void: log.push_back("on_change %d" % now))
	a.value = 1
	assert_eq(log, ["sync 1"], "Writing the same value is not a change")
	a.value = 2
	assert_eq(log, ["sync 1", "sync 2", "on_change 2"])


func test_on_change_gives_a_signal_only_its_bound_arguments() -> void:
	var seen: Array[Array] = []
	_picked.connect(func(...args: Array) -> void: seen.push_back(args))
	for count: int in 4:
		var bound: Array[String] = ["a", "b", "c"]
		var a: ReactiveState = X.state(0)
		X.on_change(a, _picked.emit.bindv(bound.slice(0, count)))
		a.value = 1
	assert_eq(seen, [[], ["a"], ["a", "b"], ["a", "b", "c"]])
	assert_engine_error_count(0)


func test_on_change_stops_when_its_own_cleanup_frees_its_object() -> void:
	var a: ReactiveState = X.state(0)
	var popup: Popup_ = Popup_.new()
	var listener: ReactiveListener = X.on_change(a, popup.show_value)
	a.value = 1
	assert_true(listener.active)
	a.value = 2
	assert_false(is_instance_valid(popup))
	assert_false(listener.active)
	assert_engine_error_count(0)


class Popup_ extends Object:
	func show_value(_new: int) -> Callable:
		return free

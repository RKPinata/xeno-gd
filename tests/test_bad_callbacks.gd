extends ReactivityTest
## Callbacks that cannot be called, or that await, fail outside their own body.
## That must not leave the runtime tracking, batching or running anything.


func _bad_callbacks() -> Dictionary[String, Callable]:
	return {
		"wrong argument count": func(_a: int, _b: int, _c: int) -> void: pass,
		"null": Callable(),
		"await": func() -> void: await get_tree().process_frame,
	}


func _assert_healthy(what: String) -> void:
	assert_same(X.get_active_sub(), _scope, what)
	assert_eq(X.get_batch_depth(), 0, what)
	assert_eq(X.runtime._run_depth, 0, what)
	var a: ReactiveState = X.state(0)
	var seen: Array[int] = []
	X.effect(func() -> void: seen.push_back(a.value))
	a.value = 1
	assert_eq(seen, [0, 1], what)


func test_every_way_to_pass_one() -> void:
	var bad: Dictionary[String, Callable] = _bad_callbacks()
	for kind: String in bad:
		var fn: Callable = bad[kind]
		var uses: Dictionary[String, Callable] = {
			"effect": func() -> void: X.effect(fn),
			"scope": func() -> void: X.scope().run(fn),
			"batch": func() -> void: X.batch(fn),
			"untracked": func() -> void: X.untracked(fn),
			"mark_changed": func() -> void: X.mark_changed(fn),
			"derived": func() -> void: X.derived(fn).value,
			"on_change": func() -> void:
				var a: ReactiveState = X.state(0)
				X.on_change(a, fn)
				a.value = 1,
			"cleanup": func() -> void: X.effect(func() -> Callable: return fn).stop(),
		}
		for use: String in uses:
			attempt(uses[use])
			_assert_healthy("%s given %s" % [use, kind])
	await wait_process_frames(2)


func test_on_change_outlives_arguments_that_do_not_fit() -> void:
	var a: ReactiveState = X.state("x")
	var seen: Array[String] = []
	X.on_change(a, func(new: String) -> void: seen.push_back(new))
	attempt(func() -> void: a.value = null)
	a.value = "y"
	assert_eq(seen, ["y"])


func test_bound_arguments_that_do_not_fit_are_reported() -> void:
	var fn: Callable = (func(_text: String) -> void: pass).bind(5)
	var a: ReactiveState = X.state(0)
	X.effect(fn)
	X.derived(fn).value
	X.on_change(a, fn)
	a.value = 1
	assert_engine_error_count(3)

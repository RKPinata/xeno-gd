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
	assert_same(Reactive.get_active_sub(), _scope, what)
	assert_eq(Reactive.get_batch_depth(), 0, what)
	assert_eq(Reactive.runtime._run_depth, 0, what)
	var a: ReactiveRef = Reactive.ref(0)
	var seen: Array[int] = []
	Reactive.effect(func() -> void: seen.push_back(a.value))
	a.value = 1
	assert_eq(seen, [0, 1], what)


func test_every_way_to_pass_one() -> void:
	var bad: Dictionary[String, Callable] = _bad_callbacks()
	for kind: String in bad:
		var fn: Callable = bad[kind]
		var uses: Dictionary[String, Callable] = {
			"effect": func() -> void: Reactive.effect(fn),
			"effect_scope": func() -> void: Reactive.effect_scope().run(fn),
			"batch": func() -> void: Reactive.batch(fn),
			"untracked": func() -> void: Reactive.untracked(fn),
			"trigger": func() -> void: Reactive.trigger(fn),
			"computed": func() -> void: Reactive.computed(fn).value,
			"watch": func() -> void: Reactive.watch(Reactive.ref(0), fn, true),
			"cleanup": func() -> void: Reactive.effect(func() -> Callable: return fn).stop(),
		}
		for use: String in uses:
			attempt(uses[use])
			_assert_healthy("%s given %s" % [use, kind])
	await wait_process_frames(2)


func test_watch_outlives_arguments_that_do_not_fit() -> void:
	var a: ReactiveRef = Reactive.ref("x")
	var seen: Array[String] = []
	Reactive.watch(a, func(new: String) -> void: seen.push_back(new))
	attempt(func() -> void: a.value = null)
	a.value = "y"
	assert_eq(seen, ["y"])

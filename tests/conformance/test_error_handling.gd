extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/errorHandling.ts.
##
## Errors inside computeds, effects or cleanups must not corrupt the graph:
## recovery writes produce correct values, unrelated branches stay intact and no
## stale scheduled work leaks across updates.
##
## A GDScript error stays in the callback it happens in, so where upstream's
## caller catches an exception, these tests check that the error was raised.
## Getters that may raise return a Variant: they yield null when they do.
##
## In the graphs: S signal (ref), C computed, E effect, → is read by, ⚡ may raise.


func test_84_graph_stays_consistent_after_error_in_initial_computed() -> void:
	# S(a) → C(b) ⚡ when a == 0
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> Variant:
		if a.value == 0:
			assert(raise("initial error"))
		return a.value)

	assert_raises(func() -> void: b.value, "initial error")

	a.value = 1
	assert_eq(b.value, 1)


func test_89_effect_cleanup_reset_when_effect_throws() -> void:
	# S(a) ← E(eff ⚡ when a == 1, → cleanup)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {cleanup_called = false}

	attempt(func() -> void:
		Reactive.effect(func() -> Callable:
			a.value
			if a.value == 1:
				assert(raise("effect error"))
			return func() -> void: n.cleanup_called = true))

	attempt(func() -> void: a.value = 1)

	# Cleanup from previous successful run should have been called
	assert_true(n.cleanup_called)


func test_90_effect_disposed_when_cleanup_throws() -> void:
	# S(a) ← E(eff → cleanup ⚡)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {effect_runs = 0}
	var handle: Dictionary = {}

	attempt(func() -> void:
		handle.effect = Reactive.effect(func() -> Callable:
			n.effect_runs += 1
			a.value
			return func() -> void: assert(raise("cleanup error"))))

	attempt(func() -> void: a.value = 1)

	var runs_after_error: int = n.effect_runs

	attempt(func() -> void: a.value = 2)

	# Effect should be bounded: no infinite loop due to the cleanup error
	assert_lte(n.effect_runs, runs_after_error + 1)

	# The error does not dispose the effect here, so its last cleanup is still
	# to come. Have it raise now rather than while the test is torn down.
	attempt(func() -> void: handle.effect.stop())


func test_91_exception_halts_propagation_but_other_branches_remain_intact() -> void:
	# S(a) → C(bad) ⚡     S(b) → C(good)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(10)

	var bad: ReactiveComputed = Reactive.computed(func() -> Variant:
		if a.value > 0:
			assert(raise("branch error"))
		return a.value)

	var n: Dictionary = {good_calls = 0}
	var good: ReactiveComputed = Reactive.computed(func() -> int:
		n.good_calls += 1
		return b.value * 2)

	assert_eq(good.value, 20)

	a.value = 1
	attempt(func() -> void: bad.value)

	# Good branch should still work
	n.good_calls = 0
	b.value = 20
	assert_eq(good.value, 40)
	assert_eq(n.good_calls, 1)


func test_92_no_stale_scheduled_updates_left_after_exception() -> void:
	# S(a) → C(b) ⚡ when a == 1
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> Variant:
		if a.value == 1:
			assert(raise("stale error"))
		return a.value * 2)

	assert_eq(b.value, 0)

	a.value = 1
	assert_raises(func() -> void: b.value, "stale error")

	# After recovery, no stale state should remain
	a.value = 2
	assert_eq(b.value, 4)

	a.value = 3
	assert_eq(b.value, 6)


func test_154_batch_throw_effects_survive_graph_consistent() -> void:
	# batch { write S(a); ⚡ } ← E(eff)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}

	Reactive.effect(func() -> void:
		a.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	attempt(func() -> void:
		Reactive.batch(func() -> void:
			a.value = 1
			assert(raise("batch boom"))))

	assert_gte(n.runs, 2)

	a.value = 2
	assert_gte(n.runs, 3)
	assert_eq(a.value, 2)


func test_155_errors_cached_when_watched_by_effect_live_caching() -> void:
	# S(a) → C(c) ⚡ when a == 0 ← E(eff)
	# Re-reading c must not recompute excessively.
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {compute_calls = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> Variant:
		n.compute_calls += 1
		if a.value == 0:
			assert(raise("live error"))
		return a.value)

	# Upstream's effect also catches the error itself. Here it never gets there.
	attempt(func() -> void:
		Reactive.effect(func() -> void: c.value))

	var calls_after: int = n.compute_calls

	attempt(func() -> void: c.value)

	assert_lte(n.compute_calls, calls_after + 1)

	a.value = 1
	assert_eq(c.value, 1)


func test_177_skipped_effects_from_failed_flush_not_re_triggered_by_unrelated_signal() -> void:
	# S(a)  S(b)  S(c) → C(d)
	# E1 reads a; E2 ⚡ reads a; E3 reads a, d
	# After the failed flush, writing to unrelated b must not run E3.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var c: ReactiveRef = Reactive.ref(0)
	var d: ReactiveComputed = Reactive.computed(func() -> int: return c.value)

	Reactive.effect(func() -> void: a.value)

	attempt(func() -> void:
		Reactive.effect(func() -> void:
			if a.value == 2:
				assert(raise("effect2 error"))))

	var n: Dictionary = {effect3_runs = 0}
	Reactive.effect(func() -> void:
		a.value
		d.value
		n.effect3_runs += 1)
	n.effect3_runs = 0

	attempt(func() -> void: a.value = 2)
	n.effect3_runs = 0

	b.value = 1
	assert_eq(n.effect3_runs, 0)


func test_211_computed_error_chain_downstream_computed_also_throws() -> void:
	# S(a) → C(b) ⚡ → C(c)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> Variant:
		if a.value == 1:
			assert(raise("source error"))
		return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> Variant: return b.value * 2)

	assert_eq(c.value, 0)

	# b's error does not propagate, but it leaves b null, and null * 2 is an
	# error of c's own. So c fails as well, which shows in its value.
	a.value = 1
	assert_raises(func() -> void: c.value, "source error")
	assert_null(c.value)

	# Recovery: both b and c return to normal
	a.value = 2
	assert_eq(b.value, 2)
	assert_eq(c.value, 4)


func test_93_exception_recovery_in_computed() -> void:
	# S(a) → C(b) ⚡ when a is true
	var a: ReactiveRef = Reactive.ref(true)
	var b: ReactiveComputed = Reactive.computed(func() -> Variant:
		if a.value:
			assert(raise("fail"))
		return "ok")

	assert_raises(func() -> void: b.value, "fail")

	a.value = false
	assert_eq(b.value, "ok")

	a.value = true
	assert_raises(func() -> void: b.value, "fail")

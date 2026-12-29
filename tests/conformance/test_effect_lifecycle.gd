extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/effectLifecycle.ts.


func test_35_effect_runs_callback_immediately_on_creation() -> void:
	# S(a) <- E(eff)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		a.value
		n.runs += 1)
	assert_eq(n.runs, 1)


func test_36_effect_re_runs_when_dependency_changes() -> void:
	# S(a) <- E(eff)
	var a: ReactiveRef = Reactive.ref("a")
	var values: Array[String] = []
	Reactive.effect(func() -> void: values.push_back(a.value))
	assert_eq(values, ["a"])

	a.value = "b"
	assert_eq(values, ["a", "b"])

	a.value = "c"
	assert_eq(values, ["a", "b", "c"])


func test_38_effect_cleanup_fn_called_before_each_re_run() -> void:
	# S(a) <- E(eff -> cleanup)
	var a: ReactiveRef = Reactive.ref(0)
	var log: Array[String] = []
	Reactive.effect(func() -> Callable:
		var v: int = a.value
		log.push_back("run:%d" % v)
		return func() -> void: log.push_back("cleanup:%d" % v))
	assert_eq(log, ["run:0"])

	a.value = 1
	assert_eq(log, ["run:0", "cleanup:0", "run:1"])

	a.value = 2
	assert_eq(log, ["run:0", "cleanup:0", "run:1", "cleanup:1", "run:2"])


func test_39_effect_cleanup_fn_called_on_disposal() -> void:
	# S(a) <- E(eff -> cleanup) -> dispose
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {cleanup_called = false}
	var eff: ReactiveEffect = Reactive.effect(func() -> Callable:
		a.value
		return func() -> void: n.cleanup_called = true)
	assert_eq(n.cleanup_called, false)

	eff.stop()
	assert_eq(n.cleanup_called, true)


func test_40_effect_cleanup_runs_outside_reactive_evaluation_context() -> void:
	# S(a) <- E(eff -> cleanup reads S(b))
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(100)
	var n: Dictionary = {effect_runs = 0}

	Reactive.effect(func() -> Callable:
		a.value
		n.effect_runs += 1
		# Reading b in cleanup should NOT create a dependency.
		return func() -> void: b.value)
	assert_eq(n.effect_runs, 1)

	a.value = 1
	assert_eq(n.effect_runs, 2)

	# b is only read in cleanup, so it should not trigger a re-run.
	b.value = 200
	assert_eq(n.effect_runs, 2)


func test_42_effect_not_executed_if_disposed_during_pending_batch() -> void:
	# batch { S(a).write; E(eff).dispose }
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}
	var eff: ReactiveEffect = Reactive.effect(func() -> void:
		a.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	Reactive.batch(func() -> void:
		a.value = 1
		eff.stop())
	assert_eq(n.runs, 1)


func test_108_effect_self_dispose_during_execution_is_safe() -> void:
	# S(a) <- E(eff) -> self-dispose on 2nd run
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0, eff = null}

	n.eff = Reactive.effect(func() -> void:
		n.runs += 1
		a.value
		if n.runs == 2:
			n.eff.stop())
	assert_eq(n.runs, 1)

	a.value = 1
	assert_eq(n.runs, 2)

	a.value = 2
	assert_eq(n.runs, 2)


func test_110_double_dispose_is_safe() -> void:
	# S(a) <- E(eff -> cleanup) -> dispose -> dispose
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {cleanup_count = 0}
	var eff: ReactiveEffect = Reactive.effect(func() -> Callable:
		a.value
		return func() -> void: n.cleanup_count += 1)

	eff.stop()
	assert_eq(n.cleanup_count, 1)

	# Upstream: expect(...).not.toThrow(). GUT fails a test on any engine error.
	eff.stop()
	assert_lte(n.cleanup_count, 2)


func test_111_cleanup_triggered_dispose_prevents_re_run() -> void:
	# S(a) <- E(eff -> cleanup calls dispose)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0, eff = null}

	n.eff = Reactive.effect(func() -> Callable:
		n.runs += 1
		a.value
		return func() -> void: n.eff.stop())
	assert_eq(n.runs, 1)

	a.value = 1
	assert_lte(n.runs, 2)

	a.value = 2
	assert_lte(n.runs, 2)


func test_141_dispose_during_execution_then_continue_no_re_run() -> void:
	# S(a)  S(b) <- E(eff) -> self-dispose mid-run, then read b
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0, eff = null}

	n.eff = Reactive.effect(func() -> void:
		n.runs += 1
		var va: int = a.value
		if va == 1:
			n.eff.stop()
		b.value)
	assert_eq(n.runs, 1)

	a.value = 1
	assert_eq(n.runs, 2)

	b.value = 1
	assert_eq(n.runs, 2)

	a.value = 2
	assert_eq(n.runs, 2)


func test_143_destroyed_effect_not_re_scheduled_on_later_updates() -> void:
	# S(a)  S(b) <- E(eff) -> dispose
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}

	var eff: ReactiveEffect = Reactive.effect(func() -> void:
		a.value
		b.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	eff.stop()

	a.value = 1
	b.value = 1
	a.value = 2
	b.value = 2
	assert_eq(n.runs, 1)


func test_178_dispose_cleanup_reads_dont_leak_to_parent_tracking_context() -> void:
	# S(a) <- E(inner -> cleanup reads S(b))
	# S(a) <- E(outer disposes inner when a == 1)
	#
	# b must NOT become a dependency of the outer effect.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(100)
	var n: Dictionary = {outer_runs = 0}

	var inner: ReactiveEffect = Reactive.effect(func() -> Callable:
		a.value
		return func() -> void: b.value)

	Reactive.effect(func() -> void:
		a.value
		n.outer_runs += 1
		if a.value == 1:
			inner.stop())
	n.outer_runs = 0

	a.value = 1
	assert_eq(n.outer_runs, 1)

	n.outer_runs = 0
	b.value = 200
	assert_eq(n.outer_runs, 0)


func test_214_parent_disposes_and_recreates_child_downstream_sees_correct_value() -> void:
	# S(a) <- E(eff creates C(c) reading a)
	var a: ReactiveRef = Reactive.ref(1)
	var n: Dictionary = {inner_computed = null}

	Reactive.effect(func() -> void:
		var c: ReactiveComputed = Reactive.computed(func() -> int: return a.value)
		a.value
		n.inner_computed = c)

	assert_eq(n.inner_computed.value, 1)

	a.value = 2
	assert_eq(n.inner_computed.value, 2)

	a.value = 3
	assert_eq(n.inner_computed.value, 3)


func test_201_computed_triggered_disposal_effect_skipped_and_no_subscription_leak() -> void:
	# S(s) -> C(a) <- E(e1) [disposed by a when s == 1]
	#              <- E(e2) [keeps a alive]
	var s: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {e1 = null, e1_runs = 0}

	var a: ReactiveComputed = Reactive.computed(func() -> int:
		if s.value == 1:
			n.e1.stop()
		return s.value)

	n.e1 = Reactive.effect(func() -> void:
		a.value
		n.e1_runs += 1)
	Reactive.effect(func() -> void: a.value)  # keep `a` alive

	assert_eq(n.e1_runs, 1)
	s.value = 1
	assert_eq(n.e1_runs, 1, "Disposed during propagation, should not re-run")

	s.value = 2
	s.value = 3
	assert_eq(n.e1_runs, 1, "No subscription leak")
	n.clear()


func test_202_computed_triggered_disposal_sibling_effects_still_notified() -> void:
	# S(s) -> C(a) <- E(e1) [disposed by a when s == 1]
	#              <- E(e2) [must still see a's new value]
	var s: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {e1 = null, e2_value = -1}

	var a: ReactiveComputed = Reactive.computed(func() -> int:
		if s.value == 1:
			n.e1.stop()
		return s.value)

	n.e1 = Reactive.effect(func() -> void: a.value)
	Reactive.effect(func() -> void: n.e2_value = a.value)

	assert_eq(n.e2_value, 0)
	s.value = 1
	assert_eq(n.e2_value, 1)
	n.clear()


func test_203_computed_disposal_with_unchanged_value_sibling_computed() -> void:
	# S(s) -> *C(a)  [always returns 0]
	# S(s) ->  C(a2) [disposes eff when s is truthy]
	#   {a, a2} -> C(b) <- E(eff)
	var s: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {eff = null}

	var a: ReactiveComputed = Reactive.computed(func() -> int:
		s.value
		return 0)  # value never changes
	var a2: ReactiveComputed = Reactive.computed(func() -> int:
		if s.value:
			n.eff.stop()
		return s.value)
	var b: ReactiveComputed = Reactive.computed(func() -> int:
		a.value
		a2.value
		return 0)

	n.eff = Reactive.effect(func() -> void: b.value)

	s.value = 1  # should not crash
	# Upstream asserts nothing beyond getting here. GUT fails a test on any engine
	# error; this also checks that the scenario took place.
	assert_false(n.eff.active, "The disposal did happen")
	n.clear()


func test_216_effects_fire_in_creation_order_on_shared_signal() -> void:
	# S(a) <- E(eff1)
	#      <- E(eff2)
	#      <- E(eff3)
	var a: ReactiveRef = Reactive.ref(0)
	var order: Array[int] = []

	Reactive.effect(func() -> void:
		a.value
		order.push_back(1))
	Reactive.effect(func() -> void:
		a.value
		order.push_back(2))
	Reactive.effect(func() -> void:
		a.value
		order.push_back(3))
	order.clear()

	a.value = 1
	assert_eq(order, [1, 2, 3])

	order.clear()
	a.value = 2
	assert_eq(order, [1, 2, 3])


func test_217_new_effect_after_dispose_works_normally() -> void:
	# S(a) <- E1 -> dispose
	#      <- E2  (created after E1 disposed)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {e1_runs = 0, e2_runs = 0}

	var e1: ReactiveEffect = Reactive.effect(func() -> void:
		a.value
		n.e1_runs += 1)
	assert_eq(n.e1_runs, 1)

	e1.stop()
	a.value = 1
	assert_eq(n.e1_runs, 1)

	Reactive.effect(func() -> void:
		a.value
		n.e2_runs += 1)
	assert_eq(n.e2_runs, 1)

	a.value = 2
	assert_eq(n.e2_runs, 2)
	assert_eq(n.e1_runs, 1)


func test_222_effect_created_inside_cleanup_tracks_its_own_deps() -> void:
	# S(a) <- E_outer (-> cleanup creates E_inner <- S(b))
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {inner_runs = 0}
	var inners: Array[ReactiveEffect] = []

	var outer: ReactiveEffect = Reactive.effect(func() -> Callable:
		a.value
		return func() -> void:
			inners.push_back(Reactive.effect(func() -> void:
				b.value
				n.inner_runs += 1, self)))
	assert_eq(n.inner_runs, 0)

	# Trigger cleanup once: the cleanup-created effect should run initially.
	a.value = 1
	assert_eq(n.inner_runs, 1)

	# The cleanup-created effect must track b independently.
	b.value = 1
	assert_eq(n.inner_runs, 2)

	# Cleanups run untracked, so these effects need an owner of their own.
	outer.stop()
	for inner: ReactiveEffect in inners:
		inner.stop()

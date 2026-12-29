extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/batching.ts.
##
## Writes inside a batch are deferred: effects and computeds only re-evaluate
## once, when the outermost batch completes. Effects never observe intermediate
## values, and a value that ends up unchanged still counts as unchanged.
##
## In the graphs: S signal (ref), C computed, E effect, → is read by.


func test_66_nested_batches_outer_completion_triggers_propagation() -> void:
	# S(a) → E(eff)
	# The inner batch completes while the outer one is still open.
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		a.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	Reactive.batch(func() -> void:
		a.value = 1
		Reactive.batch(func() -> void:
			a.value = 2)
		# Inner batch complete but outer still open
		assert_eq(n.runs, 1)
		a.value = 3)
	assert_eq(n.runs, 2)
	assert_eq(a.value, 3)


func test_67_signals_readable_with_updated_value_inside_batch() -> void:
	var a: ReactiveRef = Reactive.ref(0)
	Reactive.batch(func() -> void:
		a.value = 1
		assert_eq(a.value, 1)
		a.value = 2
		assert_eq(a.value, 2))


func test_69_pending_effects_run_even_if_batch_callback_throws() -> void:
	# S(a) → E(eff)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		a.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	attempt(func() -> void:
		Reactive.batch(func() -> void:
			a.value = 1
			assert(raise("batch error"))))

	# Effect should still have run with the updated value
	assert_eq(n.runs, 2)
	assert_eq(a.value, 1)


func test_70_effect_first_run_is_immediate_even_inside_batch() -> void:
	# S(a) → E(eff)  [created inside batch]
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}

	Reactive.batch(func() -> void:
		Reactive.effect(func() -> void:
			a.value
			n.runs += 1)
		assert_eq(n.runs, 1))


func test_72_intermediate_values_skipped_only_final_value_observed() -> void:
	# S(a) → E(eff)
	var a: ReactiveRef = Reactive.ref(0)
	var values: Array[int] = []
	Reactive.effect(func() -> void:
		values.push_back(a.value))
	assert_eq(values, [0])

	Reactive.batch(func() -> void:
		a.value = 1
		a.value = 2
		a.value = 3)
	assert_eq(values, [0, 3])


func test_119_batch_computed_same_result_despite_source_change_no_effect_run() -> void:
	# S(a) ─→ C(c) → E(eff)
	# S(b) ─→ /
	# c = a + b is still 0 after the batch, so the effect must not re-run.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return a.value + b.value)
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		c.value
		n.runs += 1)
	assert_eq(n.runs, 1)
	assert_eq(c.value, 0)

	Reactive.batch(func() -> void:
		a.value = 1
		b.value = -1)

	assert_eq(c.value, 0)
	assert_eq(n.runs, 1)


func test_120_cleanup_writes_inside_effect_are_implicitly_batched() -> void:
	# S(a) → E(eff1)  cleanup: b = a
	# S(b) → E(eff2)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var log: Array[String] = []

	Reactive.effect(func() -> Callable:
		a.value
		return func() -> void: b.value = a.value)

	Reactive.effect(func() -> void:
		log.push_back("b:%d" % b.value))

	log.clear()
	a.value = 1

	assert_gte(log.size(), 1)
	assert_eq(log.back(), "b:1")


func test_121_pending_effects_run_even_if_some_effects_throw_during_batch() -> void:
	# S(a) → E(good)
	# S(a) → E(bad)   ← throws when a > 0
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {good_runs = 0}

	Reactive.effect(func() -> void:
		a.value
		n.good_runs += 1)

	attempt(func() -> void:
		Reactive.effect(func() -> void:
			if a.value > 0:
				assert(raise("bad effect"))))

	assert_eq(n.good_runs, 1)

	attempt(func() -> void:
		Reactive.batch(func() -> void:
			a.value = 1))

	assert_gte(n.good_runs, 2)


func test_122_post_batch_writes_work_normally() -> void:
	# S(a) → E(eff)
	# One write is one effect run again: the batch state is fully reset.
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		a.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	Reactive.batch(func() -> void:
		a.value = 1)
	assert_eq(n.runs, 2)

	a.value = 2
	assert_eq(n.runs, 3)
	assert_eq(a.value, 2)


func test_123_repeated_no_op_batches_dont_re_trigger_effects() -> void:
	# S(a) → E(eff)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		a.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	Reactive.batch(func() -> void:
		a.value = 1
		a.value = 0)
	assert_eq(n.runs, 1)

	Reactive.batch(func() -> void:
		a.value = 2
		a.value = 0)
	assert_eq(n.runs, 1)

	Reactive.batch(func() -> void:
		a.value = 3
		a.value = 0)
	assert_eq(n.runs, 1)


func test_124_trigger_dispose_retrigger_in_batch_no_run() -> void:
	# S(a) → E(eff) → dispose
	# Disposed mid-batch: must not run at the end despite being queued.
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}
	var effect: ReactiveEffect = Reactive.effect(func() -> void:
		a.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	Reactive.batch(func() -> void:
		a.value = 1
		effect.stop()
		a.value = 2)
	assert_eq(n.runs, 1)


func test_125_batch_source_reverts_computed_not_notified() -> void:
	# S(a) → C(c) → E(eff)
	var a: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return a.value * 2)
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		c.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	Reactive.batch(func() -> void:
		a.value = 5
		a.value = 0)
	assert_eq(n.runs, 1)
	assert_eq(c.value, 0)


func test_126_new_effect_inside_batch_after_write_sees_updated_value() -> void:
	# S(a) → E(eff)  [created inside batch after write]
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {seen = -1}

	Reactive.batch(func() -> void:
		a.value = 42
		Reactive.effect(func() -> void:
			n.seen = a.value))

	assert_eq(n.seen, 42)


func test_127_unsubscribe_inside_batch_not_called_at_end() -> void:
	# S(a) → E(eff) → dispose
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}
	var effect: ReactiveEffect = Reactive.effect(func() -> void:
		a.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	Reactive.batch(func() -> void:
		a.value = 1
		effect.stop())
	assert_eq(n.runs, 1)


func test_128_reading_computed_in_batch_forces_upstream_evaluation() -> void:
	# S(a) → C(b) → C(c)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value + 1)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return b.value * 2)

	Reactive.batch(func() -> void:
		a.value = 5
		assert_eq(c.value, 12)
		assert_eq(b.value, 6))


func test_129_reading_one_computed_doesnt_notify_sibling_effect_early() -> void:
	#     S(a)
	#    /    \
	#  C(c1)  C(c2) → E(eff)
	# Reading c1 inside the batch must not run c2's effect before the batch ends.
	var a: ReactiveRef = Reactive.ref(0)
	var c1: ReactiveComputed = Reactive.computed(func() -> int: return a.value + 1)
	var c2: ReactiveComputed = Reactive.computed(func() -> int: return a.value * 2)
	var n: Dictionary = {c2_runs = 0}

	Reactive.effect(func() -> void:
		c2.value
		n.c2_runs += 1)
	assert_eq(n.c2_runs, 1)

	Reactive.batch(func() -> void:
		a.value = 5
		c1.value
		assert_eq(n.c2_runs, 1))
	assert_eq(n.c2_runs, 2)


func test_130_effect_inner_writes_are_implicitly_batched() -> void:
	# S(a) → E(eff1)  writes: b = a + 1, c = a + 2
	# S(b) ─→ E(eff2)
	# S(c) ─→ /
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var c: ReactiveRef = Reactive.ref(0)
	var log: Array[String] = []

	Reactive.effect(func() -> void:
		var v: int = a.value
		b.value = v + 1
		c.value = v + 2)

	Reactive.effect(func() -> void:
		log.push_back("%d,%d" % [b.value, c.value]))

	log.clear()
	a.value = 10

	assert_eq(log.back(), "11,12")


func test_131_derived_of_derived_source_reverts_in_batch() -> void:
	# S(a) → C(c1) → C(c2) → E(eff)
	# S(b) ────────→ /
	# a reverts but b changes, so c2 = c1 + b must still update.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(10)
	var c1: ReactiveComputed = Reactive.computed(func() -> int: return a.value * 2)
	var c2: ReactiveComputed = Reactive.computed(func() -> int: return c1.value + b.value)
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		c2.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	Reactive.batch(func() -> void:
		a.value = 5
		a.value = 0
		b.value = 20)

	assert_eq(c2.value, 20)
	assert_eq(n.runs, 2)


func test_132_batch_computed_not_recomputed_if_dep_reverts() -> void:
	# S(a) → C(c) → E(eff)
	# c must not recompute at all, not just produce the same value.
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {c_calls = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.c_calls += 1
		return a.value * 2)

	Reactive.effect(func() -> void: c.value)
	n.c_calls = 0

	Reactive.batch(func() -> void:
		a.value = 5
		a.value = 0)

	c.value
	assert_eq(n.c_calls, 0)


func test_74_multiple_signals_grouped_in_single_update() -> void:
	# S(a) ─→ E(eff)
	# S(b) ─→ /
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		a.value
		b.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	Reactive.batch(func() -> void:
		a.value = 1
		b.value = 1)
	assert_eq(n.runs, 2)
	assert_eq(a.value, 1)
	assert_eq(b.value, 1)

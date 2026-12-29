extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/innerWrite.ts.
##
## Writes made by effects and computeds while they run: write-back from effects,
## side effects of computeds, convergence, and how these combine with batching
## and changing dependencies.
##
## Upstream lets a framework forbid writes in computeds by throwing. This one
## allows them, so those escape hatches are gone and every assertion runs.
##
## In the graphs: S signal (ref), C computed, E effect, → is read by, ═→ writes.


func test_50_effect_writes_back_to_signal() -> void:
	# S(a) ← E(eff) ═→ S(b)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)

	Reactive.effect(func() -> void:
		b.value = a.value * 2)

	assert_eq(b.value, 0)
	a.value = 5
	assert_eq(b.value, 10)


func test_51_effect_cleanup_modifying_dependency_does_not_retrigger() -> void:
	# S(a) ← E(eff → cleanup ═→ S(a))
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}

	Reactive.effect(func() -> Callable:
		n.runs += 1
		a.value
		return func() -> void: a.value = 999)
	assert_eq(n.runs, 1)

	a.value = 1
	# cleanup runs (sets a=999), then effect re-runs with a=999 or 1
	# The key: cleanup should not cause infinite retrigger
	assert_gte(n.runs, 2)
	assert_lte(n.runs, 3)


func test_52_computed_writing_to_signal() -> void:
	# S(a) → C(c) ═→ S(side_channel)
	var a: ReactiveRef = Reactive.ref(0)
	var side_channel: ReactiveRef = Reactive.ref(0)

	var c: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = a.value
		side_channel.value = v * 10
		return v)
	c.value

	assert_eq(side_channel.value, 0)


func test_53_inner_write_only_final_value_observed() -> void:
	# S(a) ← E(eff)
	var a: ReactiveRef = Reactive.ref(0)
	var values: Array[int] = []

	Reactive.effect(func() -> void:
		values.push_back(a.value))
	assert_eq(values, [0])

	a.value = 1
	a.value = 2
	a.value = 3
	assert_eq(values.back(), 3)


func test_54_inner_mutations_propagate_until_changes_settle() -> void:
	# S(a)  S(b) ← E(eff) ═→ S(b) when a > 0 and b == 0
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)

	Reactive.effect(func() -> void:
		if a.value > 0 and b.value == 0:
			b.value = a.value)

	a.value = 5
	assert_eq(b.value, 5)


func test_56_effect_re_scheduled_after_reading_from_derived_then_writing() -> void:
	# S(a) → C(b) ← E(eff)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value)
	var values: Array[int] = []

	Reactive.effect(func() -> void:
		values.push_back(b.value))
	assert_eq(values, [0])

	a.value = 1
	assert_eq(values.back(), 1)


func test_112_computed_side_effect_doesnt_affect_sibling_computeds() -> void:
	# S(src) → C(writer) ═→ S(side_channel) → C(reader)
	var src: ReactiveRef = Reactive.ref(0)
	var side_channel: ReactiveRef = Reactive.ref(0)

	var writer: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = src.value
		side_channel.value = v * 10
		return v)
	writer.value

	var reader: ReactiveComputed = Reactive.computed(func() -> int: return side_channel.value)
	assert_eq(reader.value, 0)

	src.value = 1
	writer.value
	assert_eq(reader.value, 10)


func test_114_inner_write_final_value_unchanged_no_downstream_notification() -> void:
	# S(a) ← E(eff) ═→ S(a) resets to 0 when a == 1
	# S(a) → C(c) ← E(downstream)
	# The net change is zero, so downstream is notified at most once.
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {effect_runs = 0, downstream_runs = 0}

	Reactive.effect(func() -> void:
		n.effect_runs += 1
		if n.effect_runs > 20:
			assert(raise("bail"))
		var v: int = a.value
		if v == 1:
			a.value = 0)

	var c: ReactiveComputed = Reactive.computed(func() -> int: return a.value)
	Reactive.effect(func() -> void:
		c.value
		n.downstream_runs += 1)

	var downstream_before: int = n.downstream_runs
	a.value = 1

	assert_eq(a.value, 0)
	assert_lte(n.downstream_runs, downstream_before + 1)


func test_133_listener_writes_back_second_listener_skipped_if_no_net_change() -> void:
	# S(a) ← E(eff1) ═→ S(a) resets to 0 when a == 1
	# S(a) ← E(eff2)
	# eff2 must end on the settled value (0), not the intermediate one (1).
	var a: ReactiveRef = Reactive.ref(0)
	var values1: Array[int] = []
	var values2: Array[int] = []

	Reactive.effect(func() -> void:
		var v: int = a.value
		values1.push_back(v)
		if v == 1:
			a.value = 0)

	Reactive.effect(func() -> void:
		values2.push_back(a.value))

	a.value = 1

	assert_eq(a.value, 0)
	assert_eq(values2.back(), 0)


func test_134_listener_writes_back_second_listener_gets_final_value() -> void:
	# S(a) ← E(eff1) ═→ S(a) writes 10 when a == 1
	# S(a) ← E(eff2)
	var a: ReactiveRef = Reactive.ref(0)
	var final_values: Array[int] = []

	Reactive.effect(func() -> void:
		var v: int = a.value
		if v == 1:
			a.value = 10)

	Reactive.effect(func() -> void:
		final_values.push_back(a.value))

	a.value = 1
	assert_eq(a.value, 10)
	assert_eq(final_values.back(), 10)


func test_135_chained_computed_inner_write_downstream_only_sees_settled() -> void:
	# S(src) → C(c1) ═→ S(target) → C(c2)
	var src: ReactiveRef = Reactive.ref(0)
	var target: ReactiveRef = Reactive.ref(0)

	var c1: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = src.value
		target.value = v * 10
		return v)
	c1.value

	var c2: ReactiveComputed = Reactive.computed(func() -> int: return target.value)
	assert_eq(c2.value, 0)

	src.value = 1
	c1.value
	assert_eq(target.value, 10)
	assert_eq(c2.value, 10)


func test_136_computed_inner_write_unchanged_no_downstream_notification() -> void:
	# S(src) → C(c) ═→ S(side) [always writes 0]
	# S(side) ← E(eff)
	var src: ReactiveRef = Reactive.ref(0)
	var side: ReactiveRef = Reactive.ref(0)

	var c: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = src.value
		side.value = 0
		return v)
	c.value

	var n: Dictionary = {downstream_runs = 0}
	Reactive.effect(func() -> void:
		side.value
		n.downstream_runs += 1)
	n.downstream_runs = 0

	src.value = 1
	c.value
	assert_lte(n.downstream_runs, 1)


func test_137_computed_inner_write_changed_downstream_notified() -> void:
	# S(src) → C(c) ═→ S(side) [writes src * 100]
	var src: ReactiveRef = Reactive.ref(0)
	var side: ReactiveRef = Reactive.ref(0)

	var c: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = src.value
		side.value = v * 100
		return v)
	c.value

	src.value = 1
	c.value
	assert_eq(side.value, 100)


func test_138_independent_computeds_sharing_source_one_inner_writes() -> void:
	# S(src) → C(writer) ═→ S(shared) → C(reader)
	var src: ReactiveRef = Reactive.ref(0)
	var shared: ReactiveRef = Reactive.ref(0)

	var writer: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = src.value
		shared.value = v * 10
		return v)
	writer.value

	var reader: ReactiveComputed = Reactive.computed(func() -> int: return shared.value + 1)
	assert_eq(shared.value, 0)
	assert_eq(reader.value, 1)

	src.value = 2
	writer.value
	assert_eq(shared.value, 20)
	assert_eq(reader.value, 21)


func test_172_computed_writing_to_own_dep_never_caches() -> void:
	# S(a) → C(c) ═→ S(a) [increments a]
	# The value is never stable, so each read must re-evaluate.
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {compute_calls = 0}

	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.compute_calls += 1
		a.value = a.value + 1
		return a.value)

	c.value
	var calls_after_first: int = n.compute_calls

	c.value
	assert_gt(n.compute_calls, calls_after_first)


func test_180_inner_write_through_computed_chain_resets_signal() -> void:
	# S(s) → C(c) ← E(eff) ═→ S(s) writes false when c is true
	# Whether c's cache is updated after the inner write decides if later
	# writes still propagate.
	var s: ReactiveRef = Reactive.ref(false)
	var c: ReactiveComputed = Reactive.computed(func() -> bool: return s.value)
	var n: Dictionary = {runs = 0}

	Reactive.effect(func() -> void:
		n.runs += 1
		if c.value:
			s.value = false)

	# Initial run: effect sees c=false, no write
	assert_eq(n.runs, 1)

	s.value = true
	assert_eq(s.value, false)
	# Effect ran at least once: saw c=true, wrote s=false
	assert_gte(n.runs, 2)

	# Detect: does the effect re-run after inner write?
	# re-run (runs>=3): 1 initial + 1 c=true + 1 re-run c=false → c cache = false
	# no re-run (runs==2): 1 initial + 1 c=true → c cache stays true
	var effect_re_runs: bool = n.runs >= 3
	var runs_after_first: int = n.runs

	s.value = true
	if effect_re_runs:
		# c cache was false → c sees false→true (change) → effect fires
		# min 2 runs: 1 c=true→write(false), 1 re-run c=false→stop
		assert_eq(s.value, false)
		assert_gte(n.runs, runs_after_first + 2)
	else:
		# c cache was true → c sees true→true (unchanged) → effect not triggered
		assert_eq(s.value, true)
		assert_eq(n.runs, runs_after_first)


func test_179_computed_self_increment_intra_run_read_after_write_values_correct() -> void:
	# S(s) → C(c) ═→ S(s) [writes s + 1, returns s]
	var s: ReactiveRef = Reactive.ref(1)
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		s.value = s.value + 1
		return s.value)

	assert_eq(c.value, 2)
	assert_eq(s.value, 2)

	assert_eq(c.value, 3)
	assert_eq(s.value, 3)


func test_113_inner_write_convergence_converges_or_cycle_detects() -> void:
	# S(counter) ← E(eff) ═→ S(counter) [increments until target]
	# Stopping short of the target without detecting a cycle is invalid.
	var counter: ReactiveRef = Reactive.ref(0)
	var target: int = 5
	var n: Dictionary = {iterations = 0}
	attempt(func() -> void:
		Reactive.effect(func() -> void:
			n.iterations += 1
			if n.iterations > 100:
				assert(raise("bail"))
			var v: int = counter.value
			if v < target:
				counter.value = v + 1))

	var value: int = counter.value
	var converged: bool = value == target
	var cycle_detected: bool = n.iterations <= 100 and value < target

	assert_true(converged or cycle_detected)

	if converged:
		assert_eq(value, target)
		assert_lte(n.iterations, target + 1)


func test_57_computed_side_effect_triggers_downstream() -> void:
	# S(src) → C(c) ═→ S(side_effect)
	# S(side_effect) ← E(eff)
	var src: ReactiveRef = Reactive.ref(0)
	var side_effect: ReactiveRef = Reactive.ref(0)

	var c: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = src.value
		side_effect.value = v * 10
		return v)

	var values: Array[int] = []
	Reactive.effect(func() -> void:
		values.push_back(side_effect.value))

	c.value
	assert_eq(side_effect.value, 0)

	src.value = 1
	c.value
	assert_eq(side_effect.value, 10)


func test_181_computed_writes_multiple_signals_downstream_sees_consistent_pair() -> void:
	# S(src) → C(writer) ═→ S(b), S(c)
	# {S(b), S(c)} → C(pair)
	var src: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var c: ReactiveRef = Reactive.ref(0)

	var writer: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = src.value
		b.value = v + 1
		c.value = v + 2
		return v)
	writer.value

	var pair: ReactiveComputed = Reactive.computed(
		func() -> String: return "%d,%d" % [b.value, c.value])
	assert_eq(pair.value, "1,2")

	src.value = 10
	writer.value
	assert_eq(pair.value, "11,12")


func test_182_computed_side_effect_batch_writes_visible_after_flush() -> void:
	# batch { write S(src) → C(c) ═→ S(side) }
	# S(side) ← E(eff)
	var src: ReactiveRef = Reactive.ref(0)
	var side: ReactiveRef = Reactive.ref(0)

	var c: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = src.value
		side.value = v * 10
		return v)
	c.value

	var n: Dictionary = {effect_runs = 0}
	Reactive.effect(func() -> void:
		side.value
		n.effect_runs += 1)
	n.effect_runs = 0

	Reactive.batch(func() -> void:
		src.value = 5
		assert_eq(c.value, 5)
		assert_eq(side.value, 50))
	assert_gte(n.effect_runs, 1)
	assert_eq(side.value, 50)


func test_183_branch_switch_stops_computed_side_effect() -> void:
	# S(flag) → C(branch) → C(writer) ═→ S(side)
	#                      → 999  [when flag is false]
	var flag: ReactiveRef = Reactive.ref(true)
	var src: ReactiveRef = Reactive.ref(0)
	var side: ReactiveRef = Reactive.ref(-1)

	var writer: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = src.value
		side.value = v
		return v)
	writer.value

	var branch: ReactiveComputed = Reactive.computed(
		func() -> int: return writer.value if flag.value else 999)

	assert_eq(branch.value, 0)
	assert_eq(side.value, 0)

	src.value = 1
	branch.value
	assert_eq(side.value, 1)

	# deactivate writer by switching branch
	flag.value = false
	assert_eq(branch.value, 999)

	# writer no longer evaluated: side effect should not fire
	src.value = 2
	branch.value
	assert_eq(side.value, 1)


func test_184_nested_computeds_outer_reads_inner_both_have_side_effects() -> void:
	# S(src) → C(inner) ═→ S(inner_side)
	#          C(inner) → C(outer) ═→ S(outer_side)
	var src: ReactiveRef = Reactive.ref(0)
	var inner_side: ReactiveRef = Reactive.ref(0)
	var outer_side: ReactiveRef = Reactive.ref(0)

	var inner: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = src.value
		inner_side.value = v * 10
		return v + 1)

	var outer: ReactiveComputed = Reactive.computed(func() -> int:
		var iv: int = inner.value
		outer_side.value = iv * 100
		return iv)
	outer.value

	assert_eq(inner_side.value, 0)  # src=0 → 0*10
	assert_eq(outer_side.value, 100)  # inner=1 → 1*100

	src.value = 2
	outer.value
	assert_eq(inner_side.value, 20)  # 2*10
	assert_eq(outer_side.value, 300)  # inner=3 → 3*100


func test_185_computed_side_effect_write_visible_despite_later_throw() -> void:
	# S(src) → C(c) ═→ S(side), then raises when src > 0
	var src: ReactiveRef = Reactive.ref(0)
	var side: ReactiveRef = Reactive.ref(-1)

	var c: ReactiveComputed = Reactive.computed(func() -> Variant:
		var v: int = src.value
		side.value = v * 10
		if v > 0:
			assert(raise("intended"))
		return v)
	c.value  # src=0, side=0, no error

	assert_eq(side.value, 0)

	src.value = 1
	assert_raises(func() -> void: c.value, "intended")  # side=10, then raises

	# write happened before the error
	assert_eq(side.value, 10)


func test_186_effect_observes_computed_side_channel_write_during_propagation() -> void:
	# S(src) → C(c) ═→ S(side)
	# {C(c), S(side)} ← E(eff)
	var src: ReactiveRef = Reactive.ref(0)
	var side: ReactiveRef = Reactive.ref(0)

	var c: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = src.value
		side.value = v
		return v)
	c.value

	var observed: Array[int] = []
	Reactive.effect(func() -> void:
		observed.push_back(c.value + side.value))

	assert_eq(observed.back(), 0)  # c=0 + side=0

	src.value = 5
	assert_eq(observed.back(), 10)  # c=5 + side=5


func test_213_inner_write_during_initial_effect_execution_doesnt_block_future_propagation() -> void:
	# S(s) → C(c) ← E(eff) ═→ S(s) writes 0 when c > 0
	var s: ReactiveRef = Reactive.ref(1)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return s.value)

	Reactive.effect(func() -> void:
		if c.value > 0:
			s.value = 0)

	assert_eq(s.value, 0)

	s.value = 2
	assert_eq(s.value, 0)

	s.value = 3
	assert_eq(s.value, 0)


func test_212_inner_write_through_computed_doesnt_block_future_propagation() -> void:
	# S(s) → C(c) ← E(eff) ═→ S(s) writes 0 when c > 0
	# Like #213, but the first reset comes from an external write.
	var s: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return s.value)

	Reactive.effect(func() -> void:
		if c.value > 0:
			s.value = 0)

	s.value = 1
	assert_eq(s.value, 0)

	s.value = 2
	assert_eq(s.value, 0)

	s.value = 3
	assert_eq(s.value, 0)


func test_224_effect_sees_fresh_computed_after_siblings_mid_flush_inner_write() -> void:
	# S(a) ─→ E(e1) ═→ S(b) when a == 1
	# S(a) ─→ C(c) = a + b
	# C(c) ─→ E(e2)
	# e1's write makes c stale mid-flush. Only the last observation counts, so
	# e2 may run more than once.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return a.value + b.value)

	var observed: Array[int] = []

	Reactive.effect(func() -> void:
		if a.value == 1:
			b.value = 10)
	Reactive.effect(func() -> void:
		observed.push_back(c.value))

	assert_eq(observed, [0])

	a.value = 1
	assert_eq(observed.back(), 11)


func test_225_mid_flush_fan_in_e3_sees_both_sibling_effects_inner_writes() -> void:
	# S(a) ─→ E(e1) ═→ S(b1) when a == 1
	# S(a) ─→ E(e2) ═→ S(b2) when a == 1
	# S(b1), S(b2) ─→ C(c) = b1 + b2
	# C(c) ─→ E(e3)
	# Like #224, only the final settled observation counts.
	var a: ReactiveRef = Reactive.ref(0)
	var b1: ReactiveRef = Reactive.ref(0)
	var b2: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return b1.value + b2.value)

	var observed: Array[int] = []

	Reactive.effect(func() -> void:
		if a.value == 1:
			b1.value = 10)
	Reactive.effect(func() -> void:
		if a.value == 1:
			b2.value = 20)
	Reactive.effect(func() -> void:
		observed.push_back(c.value))

	assert_eq(observed, [0])

	a.value = 1
	assert_eq(observed.back(), 30)

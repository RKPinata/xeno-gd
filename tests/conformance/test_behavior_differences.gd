extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/behaviorDifferences.ts.
##
## Upstream's cases only describe a framework, as in "lazy" or "eager". Here they
## assert what alien-signals 3.2.1 answers, quoted in each assertion's message.
## Where GDScript makes the answer differ, a comment says so.


func test_17_computed_evaluation_timing() -> void:
	# S(a) -> C(b)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {calls = 0}
	var b: ReactiveComputed = Reactive.computed(func() -> int:
		n.calls += 1
		return a.value)
	var eager_calls: int = n.calls
	b.value
	assert_eq(eager_calls, 0, "lazy")


func test_15_unread_computed_subscription() -> void:
	# S(a) -> C(b)
	# S(a) -> C(c)   (c is never read)
	var a: ReactiveRef = Reactive.ref("a")
	var b: ReactiveComputed = Reactive.computed(func() -> String: return a.value)

	var n: Dictionary = {c_calls = 0}
	var _c: ReactiveComputed = Reactive.computed(func() -> String:
		n.c_calls += 1
		return a.value)
	# c is never read
	b.value
	var calls_before: int = n.c_calls
	a.value = "aa"
	b.value
	assert_eq(n.c_calls, calls_before, "no subscription")


func test_146_recompute_count_on_multiple_dep_changes() -> void:
	# S(a) -> C(c)
	# S(b) -> C(c)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {c_calls = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.c_calls += 1
		return a.value + b.value)
	c.value
	n.c_calls = 0
	a.value = 1
	b.value = 1
	c.value
	assert_lte(n.c_calls, 1, "single recompute")


func test_29_nan_equality_semantics() -> void:
	# S(a) -> C(c), writing NaN when a already holds NaN.
	# Upstream answers "===". is_same() considers NaN equal to itself, like Vue.
	var a: ReactiveRef = Reactive.ref(NAN)
	var n: Dictionary = {calls = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> float:
		n.calls += 1
		return a.value)
	c.value
	n.calls = 0
	a.value = NAN
	c.value
	assert_eq(n.calls, 0, "Object.is")


func test_167_computed_nan_downstream_propagation() -> void:
	# S(a) -> C(c) -> C(d), c returning NaN on consecutive evaluations.
	# Upstream answers "===", see #29.
	var a: ReactiveRef = Reactive.ref(1)
	var n: Dictionary = {value = 5.0, d_calls = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> float:
		a.value
		return n.value)
	var d: ReactiveComputed = Reactive.computed(func() -> float:
		n.d_calls += 1
		return c.value)
	d.value

	n.value = NAN
	a.value = 2
	d.value
	n.d_calls = 0

	a.value = 3
	d.value
	assert_eq(n.d_calls, 0, "Object.is")


func test_30_same_reference_signal_write() -> void:
	# S(a) -> C(c)
	var obj: Dictionary = {x = 1}
	var a: ReactiveRef = Reactive.ref(obj)
	var n: Dictionary = {calls = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> Dictionary:
		n.calls += 1
		return a.value)
	c.value
	n.calls = 0
	a.value = obj
	c.value
	assert_eq(n.calls, 0, "skips")


func test_176_batch_return_value() -> void:
	# Upstream answers "returns void", but only because its adapter wraps
	# start_batch() and end_batch(). Reactive.batch() returns the value on purpose.
	var result: Variant = Reactive.batch(func() -> int: return 42)
	assert_eq(result, 42, "returns value")


func test_173_mid_propagation_read_isolation() -> void:
	# S(a) -> E(eff1)          eff1: if a, b.write(1)
	# S(a) -> E(eff2)          eff2: if a, read b
	# S(b) -> E(eff2)
	var a: ReactiveRef = Reactive.ref(false)
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {reader_saw = null}
	Reactive.effect(func() -> void:
		if a.value:
			b.value = 1)
	Reactive.effect(func() -> void:
		if a.value:
			n.reader_saw = b.value)
	a.value = true
	assert_eq(n.reader_saw, 1, "post-write")


func test_174_intra_run_read_after_write() -> void:
	# S(a) -> E(eff)
	# S(b)
	# eff: b.write(1); then b.read()
	var a: ReactiveRef = Reactive.ref(false)
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {read_after_write = null}
	Reactive.effect(func() -> void:
		if a.value:
			b.value = 1
			n.read_after_write = b.value)
	a.value = true
	assert_eq(n.read_after_write, 1, "post-write")


func test_88_effect_subscription_after_first_run_throw() -> void:
	# S(a) -> E(eff)   (eff throws on first run)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}
	assert_raises(func() -> void:
		Reactive.effect(func() -> void:
			n.runs += 1
			a.value
			assert(raise("first run error"))), "first run error")
	n.runs = 0
	assert_raises(func() -> void: a.value = 1, "first run error")
	assert_gt(n.runs, 0, "keeps subscribed")


func test_106_effect_throw_isolation_in_flush() -> void:
	# S(a) -> E(eff1)
	# S(a) -> E(eff2)   (eff2 throws when a == 1)
	# S(a) -> E(eff3)
	#
	# Upstream answers "halts flush": the exception unwinds the flush loop. A
	# GDScript error stays inside its callback, so the other effects still run.
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs1 = 0, runs3 = 0}
	Reactive.effect(func() -> void:
		a.value
		n.runs1 += 1)
	Reactive.effect(func() -> void:
		var v: int = a.value
		if v == 1:
			assert(raise("effect2 error")))
	Reactive.effect(func() -> void:
		a.value
		n.runs3 += 1)
	n.runs1 = 0
	n.runs3 = 0
	assert_raises(func() -> void: a.value = 1, "effect2 error")
	assert_gt(n.runs1, 0, "continues")
	assert_gt(n.runs3, 0, "continues")


func test_86_computed_error_caching() -> void:
	# S(a) -> C(b)   (b throws when a == 0)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {calls = 0}
	var b: ReactiveComputed = Reactive.computed(func() -> int:
		n.calls += 1
		if a.value == 0:
			assert(raise("cached error"))
		return a.value)
	assert_raises(func() -> void: b.value, "cached error")
	var calls_after: int = n.calls
	raised.clear()
	b.value
	assert_eq(n.calls, calls_after, "returns stale: does not re-evaluate")
	assert_eq(raised, [], "returns stale: does not raise again")


func test_107_non_error_throw_caching() -> void:
	# S(a) -> C(b)   (b throws a string when a == 0)
	#
	# Same as #86 with another kind of failure. GDScript cannot throw values, so
	# a runtime error stands in for the string, next to #86's failed assertion.
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {calls = 0, nothing = null}
	var b: ReactiveComputed = Reactive.computed(func() -> int:
		n.calls += 1
		if a.value == 0:
			raise("string error")
			n.nothing.fail()
			raise("unreachable")
		return a.value)
	assert_raises(func() -> void: b.value, "string error")
	assert_does_not_have(raised, "unreachable", "The runtime error aborts the getter")
	var calls_after: int = n.calls
	raised.clear()
	b.value
	assert_eq(n.calls, calls_after, "returns stale: does not re-evaluate")
	assert_eq(raised, [], "returns stale: does not raise again")


func test_49_inner_write_re_run_through_computed_chain() -> void:
	# S(s) -> C(c) -> E(eff)
	# eff: if c > 0, s.write(0)   (self-correcting write)
	var s: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return s.value)
	var n: Dictionary = {runs = 0}

	Reactive.effect(func() -> void:
		n.runs += 1
		if n.runs > 20:
			assert(raise("bail"))
		if c.value > 0:
			s.value = 0)

	n.runs = 0
	s.value = 1
	var run1: int = n.runs
	var val1: int = s.value

	n.runs = 0
	s.value = 2
	var run2: int = n.runs
	var val2: int = s.value

	assert_eq(run1, 1, "runs 1x per write")
	assert_eq(val1, 0, "not broken")
	assert_eq(val2, 0, "does not block later writes")
	assert_ne(run2, 0, "does not block later writes")


func test_62_infinite_loop_in_effect() -> void:
	# S(a) -> E(eff)
	# eff: a.write(a.read() + 1)   (unconditional self-increment)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {iterations = 0}
	Reactive.effect(func() -> void:
		n.iterations += 1
		if n.iterations > 201:
			assert(raise("bail"))
		a.value = a.value + 1)
	assert_eq(raised, [], "no throw")


func test_175_effect_multi_signal_write_batching() -> void:
	# S(a) -> E(eff1)
	# eff1: b.write(a + 1); c.write(a + 2)
	# S(b) -> C(d)
	# S(c) -> C(d) -> E(eff2)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var c: ReactiveRef = Reactive.ref(0)
	Reactive.effect(func() -> void:
		var v: int = a.value
		b.value = v + 1
		c.value = v + 2)
	var d: ReactiveComputed = Reactive.computed(func() -> int: return b.value + c.value)
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		d.value
		n.runs += 1)
	n.runs = 0
	a.value = 10
	assert_eq(n.runs, 2, "unbatched (2 runs)")

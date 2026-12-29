extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/staleEvaluation.ts.
##
## Legend: S ref, C computed, -> dependency.


func test_94_stale_invocation_does_not_trigger_pending_computations() -> void:
	# S(a) -> C(b) -> C(d)
	# S(a) -> C(c) -> C(d)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {b = 0, d = 0}
	var b: ReactiveComputed = Reactive.computed(func() -> int:
		n.b += 1
		return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> String:
		a.value
		return "c")
	var d: ReactiveComputed = Reactive.computed(func() -> String:
		n.d += 1
		return str(b.value) + " " + c.value)

	assert_eq(d.value, "0 c")
	n.b = 0
	n.d = 0

	a.value = 1
	assert_eq(d.value, "1 c")
	assert_eq(n.b, 1)
	assert_eq(n.d, 1)


func test_95_stale_computations_evaluated_before_their_dependees() -> void:
	# S(a) -> C(b) -> C(c)
	var order: Array[String] = []
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int:
		order.push_back("b")
		return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		order.push_back("c")
		return b.value)

	assert_eq(c.value, 0)
	order.clear()

	a.value = 1
	assert_eq(c.value, 1)
	assert_lt(order.find("b"), order.find("c"))


func test_158_stale_chained_computed_accessed_after_update_values_fresh() -> void:
	# S(a) -> C(b) -> C(c) -> C(d)
	#          +1      +1      +1
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value + 1)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return b.value + 1)
	var d: ReactiveComputed = Reactive.computed(func() -> int: return c.value + 1)

	assert_eq(d.value, 3)

	a.value = 10

	assert_eq(b.value, 11)
	assert_eq(c.value, 12)
	assert_eq(d.value, 13)


func test_159_pending_computation_created_after_dirty_signal_still_updates() -> void:
	# S(a) -> C(b) -> C(c), where c is created after a was written
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value * 2)

	a.value = 5

	var c: ReactiveComputed = Reactive.computed(func() -> int: return b.value + 1)
	assert_eq(c.value, 11)

	a.value = 10
	assert_eq(c.value, 21)


func test_97_flags_indirectly_updated_during_dirty_checking() -> void:
	# S(a) -> C(b) -> C(c) -> C(d)
	# S(a) -----------------> C(d)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return b.value)
	var d: ReactiveComputed = Reactive.computed(func() -> int:
		# d depends on both a and c
		return a.value + c.value)

	assert_eq(d.value, 0)
	a.value = 1
	# a=1, b=1, c=1, d=1+1=2
	assert_eq(d.value, 2)

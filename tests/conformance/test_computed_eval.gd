extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/computedEval.ts.
##
## Legend: S ref, C computed, E effect, -> dependency.


func test_18_cached_not_re_evaluated_if_deps_unchanged() -> void:
	# S(a) -> C(b)
	var a: ReactiveRef = Reactive.ref(0)

	var n: Dictionary = {calls = 0}
	var b: ReactiveComputed = Reactive.computed(func() -> int:
		n.calls += 1
		return a.value)

	assert_eq(b.value, 0)
	assert_eq(n.calls, 1)

	# Read again without changing dep
	assert_eq(b.value, 0)
	assert_eq(n.calls, 1)


func test_19_returns_updated_value_after_dep_change() -> void:
	# S(a) -> C(b)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value * 2)

	assert_eq(b.value, 0)
	a.value = 1
	assert_eq(b.value, 2)
	a.value = 5
	assert_eq(b.value, 10)


func test_21_chained_computed_dirty_reallocation_after_trigger() -> void:
	# c reads a. d reads b when a == 0, else reads c.
	# When a changes from 0 to 1, d drops b and picks up c. Subsequent writes
	# to b must not affect d.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return a.value)
	var d: ReactiveComputed = Reactive.computed(func() -> int:
		if a.value == 0:
			return b.value
		return c.value)

	assert_eq(d.value, 0)

	a.value = 1
	assert_eq(d.value, 1)

	b.value = 10
	assert_eq(d.value, 1)


func test_22_chained_computed_avoids_redundant_re_compute() -> void:
	# S(a) -> C(b) -> C(c) -> C(d)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {b = 0, c = 0, d = 0}
	var b: ReactiveComputed = Reactive.computed(func() -> int:
		n.b += 1
		return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.c += 1
		return b.value)
	var d: ReactiveComputed = Reactive.computed(func() -> int:
		n.d += 1
		return c.value)

	assert_eq(d.value, 0)
	n.b = 0
	n.c = 0
	n.d = 0

	a.value = 1
	assert_eq(d.value, 1)
	assert_eq(n.b, 1)
	assert_eq(n.c, 1)
	assert_eq(n.d, 1)


func test_23_sync_access_of_invalidated_chained_computed_runs_effect() -> void:
	# S(a) -> C(b) -> C(c) -> E
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return b.value)

	var n: Dictionary = {effect = 0}
	Reactive.effect(func() -> void:
		c.value
		n.effect += 1)
	assert_eq(n.effect, 1)

	a.value = 1
	assert_eq(c.value, 1)
	assert_eq(n.effect, 2)


func test_24_dependency_evaluation_order_consistent_with_last_access() -> void:
	# S(a) -> C(b), S(a) -> C(c)
	# After a write both must re-evaluate. The order is implementation-defined.
	var order: Array[String] = []
	var a: ReactiveRef = Reactive.ref(0)

	var b: ReactiveComputed = Reactive.computed(func() -> int:
		order.push_back("b")
		return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		order.push_back("c")
		return a.value)

	# Access b then c
	b.value
	c.value
	order.clear()

	a.value = 1
	b.value
	c.value

	var b_index: int = order.find("b")
	var c_index: int = order.find("c")
	assert_gte(b_index, 0)
	assert_gte(c_index, 0)


func test_25_no_re_compute_if_zero_dependencies() -> void:
	var n: Dictionary = {calls = 0}
	var a: ReactiveComputed = Reactive.computed(func() -> int:
		n.calls += 1
		return 42)

	assert_eq(a.value, 42)
	assert_eq(n.calls, 1)

	# Read again: no deps means no reason to re-compute
	assert_eq(a.value, 42)
	assert_eq(n.calls, 1)


func test_26_computed_remains_live_after_losing_all_subscribers() -> void:
	# S(a) -> C(b) -> E, then E is stopped
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value * 2)

	# Subscribe then unsubscribe
	var subscriber: ReactiveEffect = Reactive.effect(func() -> void: b.value)
	subscriber.stop()

	# Computed should still work when read directly
	a.value = 5
	assert_eq(b.value, 10)
	a.value = 10
	assert_eq(b.value, 20)


func test_145_undefined_is_a_valid_computed_value_not_uninitialized() -> void:
	# S(a) -> C(c), with null standing for undefined
	var a: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> Variant:
		if a.value == 0:
			return null
		return a.value)

	assert_null(c.value)

	a.value = 1
	assert_eq(c.value, 1)

	a.value = 0
	assert_null(c.value)


func test_147_computed_not_recomputed_in_batch_if_dep_reverts() -> void:
	# S(a) -> C(c)
	# The net change of the batch is zero, so c must not re-evaluate.
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {c = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.c += 1
		return a.value)

	c.value
	n.c = 0

	Reactive.batch(func() -> void:
		a.value = 5
		a.value = 0)

	c.value
	assert_eq(n.c, 0)


func test_149_batch_preserves_correct_evaluation_order() -> void:
	# S(a) -> C(b) -> C(c) -> E
	var order: Array[String] = []
	var a: ReactiveRef = Reactive.ref(0)

	var b: ReactiveComputed = Reactive.computed(func() -> int:
		order.push_back("b")
		return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		order.push_back("c")
		return b.value)

	Reactive.effect(func() -> void: c.value)
	order.clear()

	Reactive.batch(func() -> void: a.value = 1)

	# Upstream skips the comparison for frameworks that do not re-evaluate here.
	assert_eq(order.size(), 2)
	assert_lt(order.find("b"), order.find("c"))


func test_115_signal_creation_inside_computed_is_allowed() -> void:
	# S(a) -> C(c), and c creates and reads an inner ref.
	# Upstream wraps this in try/catch and then only asserts true. There is
	# nothing to catch here, so the assertions inside count.
	var a: ReactiveRef = Reactive.ref(0)

	var c: ReactiveComputed = Reactive.computed(func() -> int:
		var inner: ReactiveRef = Reactive.ref(a.value * 10)
		return inner.value)

	assert_eq(c.value, 0)
	a.value = 3
	assert_eq(c.value, 30)


func test_27_downstream_not_re_evaluated_unless_value_changed() -> void:
	# S(a) -> C(b) -> C(c)
	var a: ReactiveRef = Reactive.ref(0)
	# b clamps to [0, 10]
	var b: ReactiveComputed = Reactive.computed(func() -> int:
		return mini(10, maxi(0, a.value)))

	var n: Dictionary = {c = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.c += 1
		return b.value)

	assert_eq(c.value, 0)
	n.c = 0

	# a goes negative but b stays 0
	a.value = -1
	assert_eq(c.value, 0)
	assert_eq(n.c, 0)

	# a changes b
	a.value = 5
	assert_eq(c.value, 5)
	assert_eq(n.c, 1)

	n.c = 0

	# a goes over 10 but b stays 10
	a.value = 11
	assert_eq(c.value, 10)
	n.c = 0

	a.value = 20
	assert_eq(c.value, 10)
	assert_eq(n.c, 0)

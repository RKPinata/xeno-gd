extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/equality.ts.
##
## Propagation is skipped when a ref is written with the same value, or when a
## computed re-evaluates but returns an identical result.


func test_28_same_primitive_value_no_propagation() -> void:
	# S(a) -> C(c)
	#
	# Writing the same primitive value to a ref must not cause its
	# downstream computed to re-evaluate.
	var a: ReactiveRef = Reactive.ref(1)

	var n: Dictionary = {c = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.c += 1
		return a.value)

	assert_eq(c.value, 1)
	assert_eq(n.c, 1)

	# Write same value
	a.value = 1
	assert_eq(c.value, 1)
	assert_eq(n.c, 1)


func test_34_pruning_stops_at_first_unchanged_node() -> void:
	# S(a) -> *C(b) -> C(c) -> C(d)
	#
	# b clamps to 0 or 1. Once b stabilizes at 1, further changes to a must
	# not propagate past b: c and d stay untouched.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return 1 if a.value > 0 else 0)

	var n: Dictionary = {c = 0, d = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.c += 1
		return b.value)
	var d: ReactiveComputed = Reactive.computed(func() -> int:
		n.d += 1
		return c.value)

	assert_eq(d.value, 0)
	n.c = 0
	n.d = 0

	a.value = 1
	assert_eq(d.value, 1)
	n.c = 0
	n.d = 0

	# a changes but b still returns 1
	a.value = 2
	assert_eq(d.value, 1)
	assert_eq(n.c, 0)
	assert_eq(n.d, 0)


func test_169_live_pruning_effect_not_rerun_when_intermediate_computed_returns_same() -> void:
	# S(s) -> C(c1) -> *C(c2) -> E(eff)
	#
	# c2 always returns 5 regardless of c1. Even with an active effect
	# subscription, the effect must not re-run when s changes because c2's
	# value never changes.
	var s: ReactiveRef = Reactive.ref(0)
	var c1: ReactiveComputed = Reactive.computed(func() -> int: return s.value)
	var c2: ReactiveComputed = Reactive.computed(func() -> int:
		c1.value
		return 5)

	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		c2.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	s.value = 1
	assert_eq(n.runs, 1)

	s.value = 2
	assert_eq(n.runs, 1)


func test_220_computed_same_object_reference_no_downstream_propagation() -> void:
	# S(a) -> *C(b) -> C(c)
	#
	# b always returns the same object reference regardless of a. #28 and #34
	# use primitive values; this verifies the same value cut for reference
	# types. c must NOT re-evaluate because b's reference is unchanged.
	var obj: Dictionary = {x = 1}
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> Dictionary:
		a.value
		return obj)

	var n: Dictionary = {c = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> Dictionary:
		n.c += 1
		return b.value)

	assert_same(c.value, obj)
	n.c = 0

	a.value = 1
	assert_same(c.value, obj)
	assert_eq(n.c, 0)

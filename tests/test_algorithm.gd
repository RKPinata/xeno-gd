extends ReactivityTest
## Behaviour of the algorithm that upstream's tests take for granted. Each of
## these fails for a mutation of the runtime that every ported test survives.


func test_inner_write_deep_in_a_derived_value_chain() -> void:
	# The write propagates in the middle of the dirty check, on a shared stack.
	var a: ReactiveState = X.state(0)
	var x: ReactiveState = X.state(0)
	var xs: Array[int] = []
	var seen: Array[int] = []
	X.sync(func() -> void: xs.push_back(x.value))
	var c3: ReactiveDerived = X.derived(func() -> int:
		x.value = a.value * 10
		return a.value)
	var c2: ReactiveDerived = X.derived(func() -> int: return c3.value)
	var c1: ReactiveDerived = X.derived(func() -> int: return c2.value)
	X.sync(func() -> void: seen.push_back(c1.value))
	a.value = 1
	a.value = 2
	assert_eq(seen, [0, 1, 2])
	assert_eq(xs, [0, 10, 20])


func test_listener_keeps_a_dependency_shared_after_a_dropped_branch() -> void:
	var on: ReactiveState = X.state(true)
	var a: ReactiveState = X.state(0)
	var b: ReactiveState = X.state(0)
	var seen: Array[int] = []
	X.sync(func() -> void:
		if on.value:
			a.value
		seen.push_back(b.value))
	on.value = false
	b.value = 1
	assert_eq(seen, [0, 0, 1])


func test_derived_value_keeps_a_dependency_shared_after_a_dropped_branch() -> void:
	var on: ReactiveState = X.state(true)
	var a: ReactiveState = X.state(0)
	var b: ReactiveState = X.state(0)
	var c: ReactiveDerived = X.derived(func() -> int:
		if on.value:
			a.value
		return b.value)
	assert_eq(c.value, 0)
	on.value = false
	assert_eq(c.value, 0)
	b.value = 1
	assert_eq(c.value, 1)


func test_outer_listener_runs_before_inner_that_subscribed_first() -> void:
	var a: ReactiveState = X.state(1)
	var log: Array[String] = []
	X.sync(func() -> void:
		log.push_back("outer")
		X.sync(func() -> void: log.push_back("inner %d" % a.value))
		a.value)
	log.clear()
	a.value = 2
	assert_eq(log, ["outer", "inner 2"])


func test_listener_order_survives_a_partial_rerun() -> void:
	var a: ReactiveState = X.state(0)
	var b: ReactiveState = X.state(0)
	var log: Array[String] = []
	X.sync(func() -> void:
		a.value
		b.value
		log.push_back("e1"))
	X.sync(func() -> void:
		a.value
		log.push_back("e2"))
	b.value = 1
	log.clear()
	a.value = 1
	assert_eq(log, ["e1", "e2"])


func test_refs_read_in_a_nested_scope_belong_to_its_parent() -> void:
	var a: ReactiveState = X.state(0)
	var n: Dictionary = {runs = 0}
	X.sync(func() -> void:
		n.runs += 1
		X.scope(func() -> void: a.value))
	a.value = 1
	assert_eq(n.runs, 2)

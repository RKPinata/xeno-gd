extends ReactivityTest
## Behaviour of the algorithm that upstream's tests take for granted. Each of
## these fails for a mutation of the runtime that every ported test survives.


func test_inner_write_deep_in_a_computed_chain() -> void:
	# The write propagates in the middle of the dirty check, on a shared stack.
	var a: ReactiveRef = Reactive.ref(0)
	var x: ReactiveRef = Reactive.ref(0)
	var xs: Array[int] = []
	var seen: Array[int] = []
	Reactive.effect(func() -> void: xs.push_back(x.value))
	var c3: ReactiveComputed = Reactive.computed(func() -> int:
		x.value = a.value * 10
		return a.value)
	var c2: ReactiveComputed = Reactive.computed(func() -> int: return c3.value)
	var c1: ReactiveComputed = Reactive.computed(func() -> int: return c2.value)
	Reactive.effect(func() -> void: seen.push_back(c1.value))
	a.value = 1
	a.value = 2
	assert_eq(seen, [0, 1, 2])
	assert_eq(xs, [0, 10, 20])


func test_effect_keeps_a_dependency_shared_after_a_dropped_branch() -> void:
	var on: ReactiveRef = Reactive.ref(true)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var seen: Array[int] = []
	Reactive.effect(func() -> void:
		if on.value:
			a.value
		seen.push_back(b.value))
	on.value = false
	b.value = 1
	assert_eq(seen, [0, 0, 1])


func test_computed_keeps_a_dependency_shared_after_a_dropped_branch() -> void:
	var on: ReactiveRef = Reactive.ref(true)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		if on.value:
			a.value
		return b.value)
	assert_eq(c.value, 0)
	on.value = false
	assert_eq(c.value, 0)
	b.value = 1
	assert_eq(c.value, 1)


func test_outer_effect_runs_before_inner_that_subscribed_first() -> void:
	var a: ReactiveRef = Reactive.ref(1)
	var log: Array[String] = []
	Reactive.effect(func() -> void:
		log.push_back("outer")
		Reactive.effect(func() -> void: log.push_back("inner %d" % a.value))
		a.value)
	log.clear()
	a.value = 2
	assert_eq(log, ["outer", "inner 2"])


func test_effect_order_survives_a_partial_rerun() -> void:
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var log: Array[String] = []
	Reactive.effect(func() -> void:
		a.value
		b.value
		log.push_back("e1"))
	Reactive.effect(func() -> void:
		a.value
		log.push_back("e2"))
	b.value = 1
	log.clear()
	a.value = 1
	assert_eq(log, ["e1", "e2"])


func test_refs_read_in_a_nested_scope_belong_to_its_parent() -> void:
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		n.runs += 1
		Reactive.effect_scope(func() -> void: a.value))
	a.value = 1
	assert_eq(n.runs, 2)

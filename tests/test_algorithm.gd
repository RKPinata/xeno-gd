extends ReactivityTest
## Behaviour of the algorithm that upstream's tests take for granted. Each of
## these fails for a mutation of the runtime that every ported test survives.


func test_inner_write_deep_in_a_derived_value_chain() -> void:
	# The write propagates in the middle of the dirty check, on a shared stack.
	var a: ReactiveState = X.state(0)
	var x: ReactiveState = X.state(0)
	var xs: Array[int] = []
	var seen: Array[int] = []
	X.effect(func() -> void: xs.push_back(x.value))
	var c3: ReactiveDerived = X.derived(func() -> int:
		x.value = a.value * 10
		return a.value)
	var c2: ReactiveDerived = X.derived(func() -> int: return c3.value)
	var c1: ReactiveDerived = X.derived(func() -> int: return c2.value)
	X.effect(func() -> void: seen.push_back(c1.value))
	a.value = 1
	a.value = 2
	assert_eq(seen, [0, 1, 2])
	assert_eq(xs, [0, 10, 20])


func test_effect_keeps_a_dependency_shared_after_a_dropped_branch() -> void:
	var on: ReactiveState = X.state(true)
	var a: ReactiveState = X.state(0)
	var b: ReactiveState = X.state(0)
	var seen: Array[int] = []
	X.effect(func() -> void:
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


func test_outer_effect_runs_before_inner_that_subscribed_first() -> void:
	var a: ReactiveState = X.state(1)
	var log: Array[String] = []
	X.effect(func() -> void:
		log.push_back("outer")
		X.effect(func() -> void: log.push_back("inner %d" % a.value))
		a.value)
	log.clear()
	a.value = 2
	assert_eq(log, ["outer", "inner 2"])


func test_effect_order_survives_a_partial_rerun() -> void:
	var a: ReactiveState = X.state(0)
	var b: ReactiveState = X.state(0)
	var log: Array[String] = []
	X.effect(func() -> void:
		a.value
		b.value
		log.push_back("e1"))
	X.effect(func() -> void:
		a.value
		log.push_back("e2"))
	b.value = 1
	log.clear()
	a.value = 1
	assert_eq(log, ["e1", "e2"])


func test_refs_read_in_a_nested_scope_belong_to_its_parent() -> void:
	var a: ReactiveState = X.state(0)
	var n: Dictionary = {runs = 0}
	X.effect(func() -> void:
		n.runs += 1
		X.scope(func() -> void: a.value))
	a.value = 1
	assert_eq(n.runs, 2)


func test_a_derived_value_that_leads_back_to_itself_is_reported() -> void:
	# The scope belongs to the derived value, and reads it.
	var a: ReactiveState = X.state(1)
	var scopes: Array[ReactiveScope] = []
	var b: ReactiveDerived = X.derived(func() -> int:
		scopes.push_back(X.scope())
		return a.value)
	assert_eq(b.value, 1)
	scopes[0].run(func() -> void: assert_eq(b.value, 1))
	a.value = 2
	assert_eq(b.value, 2)
	assert_push_error("in a circle")
	a.value = 3
	assert_eq(b.value, 3)


func test_a_long_way_up_is_not_a_circle() -> void:
	# Every value is read along two ways, by a chain much longer than it is wide.
	var a: ReactiveState = X.state(1)
	var last: ReactiveDerived = X.derived(func() -> int: return a.value)
	for i: int in 70:
		var from: ReactiveDerived = last
		var side: ReactiveDerived = X.derived(func() -> int: return from.value % 7)
		last = X.derived(func() -> int: return from.value + side.value * 0)
	var seen: Array[int] = []
	X.effect(func() -> void: seen.push_back(last.value))
	a.value = 2
	a.value = 9
	assert_eq(seen, [1, 2, 9])
	assert_engine_error_count(0)


func test_effect_that_writes_what_its_derived_values_read_keeps_reacting() -> void:
	# Within one run, both reach the derived value twice: two writes, or two ways to it.
	for writes: int in [1, 2]:
		var a: ReactiveState = X.state(0)
		var b: ReactiveDerived = X.derived(func() -> int: return a.value)
		var c: ReactiveDerived = X.derived(func() -> int: return a.value + b.value)
		var from: ReactiveDerived = c if writes == 1 else b
		var seen: Array[int] = []
		X.effect(func() -> void:
			seen.push_back(from.value)
			if seen.size() == 1:
				for i: int in writes:
					a.value = i + 1)
		a.value = 50
		a.value = 60
		assert_eq(seen, [0, 100, 120] if writes == 1 else [0, 50, 60])


func test_outer_write_reaches_an_inner_effect_that_has_written() -> void:
	var a: ReactiveState = X.state(0)
	var b: ReactiveDerived = X.derived(func() -> int: return a.value)
	var seen: Array[int] = []
	X.effect(func() -> void:
		X.effect(func() -> void:
			seen.push_back(b.value)
			if seen.size() == 1:
				a.value = 1
				a.value = 2)
		a.value = 3)
	assert_eq(seen, [0, 3])


func test_inner_writes_through_many_ways_come_to_an_end() -> void:
	# There are 2 to the power of 40 ways from a to the last one.
	var a: ReactiveState = X.state(0)
	var last: ReactiveDerived = X.derived(func() -> int: return a.value)
	for i: int in 40:
		var from: ReactiveDerived = last
		var side: ReactiveDerived = X.derived(func() -> int: return from.value)
		last = X.derived(func() -> int: return maxi(from.value, side.value))
	var seen: Array[int] = []
	X.effect(func() -> void:
		seen.push_back(last.value)
		if seen.size() == 1:
			for i: int in [1, 2, 3]:
				a.value = i)
	a.value = 9
	assert_eq(seen, [0, 9])


func test_inner_writes_through_a_circle_come_to_an_end() -> void:
	var a: ReactiveState = X.state(1)
	var of: Dictionary = {}
	of.b = X.derived(func() -> int:
		var c: Variant = of.c.value
		return a.value + (0 if c == null else 0 * c))
	of.c = X.derived(func() -> Variant: return of.b.value)
	var seen: Array[int] = []
	X.effect(func() -> void:
		seen.push_back(of.b.value)
		if seen.size() == 1:
			for i: int in [2, 3, 4]:
				a.value = i)
	a.value = 9
	assert_eq(seen, [1, 9])
	assert_push_error_count(2)
	of.clear()


func test_own_writes_do_not_run_an_effect_again_after_a_nested_one() -> void:
	# The write to b runs the nested effect, whose owner is in the middle of its run.
	for a_first: bool in [true, false]:
		var a: ReactiveState = X.state(0)
		var b: ReactiveState = X.state(0)
		var runs: Array[int] = [0]
		X.effect(func() -> void:
			runs[0] += 1
			if runs[0] > 5:
				return
			X.effect(func() -> void: b.value)
			if a_first:
				a.value += 1
			b.value += 1
			if not a_first:
				a.value += 1)
		assert_eq(runs[0], 1)
		a.value = 10
		assert_eq(runs[0], 2)


func test_effect_keeps_reacting_if_it_stops_its_only_dependency() -> void:
	var a: ReactiveState = X.state(0)
	var b: ReactiveState = X.state(0)
	var seen: Array[int] = []
	X.effect(func() -> void:
		X.start_batch()
		var nested: ReactiveEffect = X.effect(func() -> void: a.value)
		a.value = seen.size() + 1
		nested.stop()
		X.end_batch()
		seen.push_back(b.value))
	b.value = 1
	b.value = 2
	assert_eq(seen, [0, 1, 2])


func test_outer_effect_runs_before_one_that_a_running_effect_owns() -> void:
	var a: ReactiveState = X.state(0)
	var b: ReactiveState = X.state(0)
	var go: ReactiveState = X.state(false)
	var seen: Array[String] = []
	X.effect(func() -> void:
		seen.push_back("outer %d" % a.value)
		X.effect(func() -> void:
			X.effect(func() -> void: seen.push_back("inner %d" % b.value))
			if go.value and seen.size() == 1:
				X.batch(func() -> void:
					b.value = 1
					a.value = 1)))
	seen.clear()
	go.value = true
	assert_eq(seen, ["inner 0", "outer 1", "inner 1"])

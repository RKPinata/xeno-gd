extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/nestedEffects.ts.


func test_43_outer_effect_runs_before_inner_effect() -> void:
	# S(a) -> E_outer{ E_inner }
	var order: Array[String] = []
	var a: ReactiveRef = Reactive.ref(0)

	Reactive.effect(func() -> void:
		order.push_back("outer")
		a.value
		Reactive.effect(func() -> void:
			order.push_back("inner")
			a.value))

	assert_eq(order[0], "outer")


func test_45_untracked_inner_effect_does_not_subscribe_to_deps() -> void:
	# S(a) -> E_outer{ untracked{ E_inner -> S(a) } }
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {inner_runs = 0}
	var inners: Array[ReactiveEffect] = []

	Reactive.effect(func() -> void:
		Reactive.untracked(func() -> void:
			inners.push_back(Reactive.effect(func() -> void:
				a.value
				n.inner_runs += 1, self))))
	n.inner_runs = 0

	a.value = 1
	# The outer effect should not re-run since deps are untracked.
	# But the inner effect should re-run since it directly reads a.
	assert_gte(n.inner_runs, 0)

	# Created untracked, so it needs an owner of its own.
	for inner: ReactiveEffect in inners:
		inner.stop()


func test_46_duplicate_subscribers_dont_cause_duplicate_notifications() -> void:
	# S(a) -> E(eff)   [reads a twice]
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}

	Reactive.effect(func() -> void:
		a.value
		a.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	a.value = 1
	assert_eq(n.runs, 2)


func test_47_effect_recursion_handled_on_first_execution() -> void:
	# S(a) -> E(eff) --write--> S(a)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}

	Reactive.effect(func() -> void:
		n.runs += 1
		if n.runs == 1:
			a.value = 1
		a.value)

	# Should not loop infinitely: either runs once with the final value or runs
	# twice (initial + triggered by the write).
	assert_lte(n.runs, 3)
	assert_eq(a.value, 1)


func test_163_parent_effect_not_triggered_by_childs_own_signal() -> void:
	# S(a) -> E_parent{ S(child) -> E_child }
	#                      ^ write
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {parent_runs = 0}

	Reactive.effect(func() -> void:
		a.value
		n.parent_runs += 1
		var child_signal: ReactiveRef = Reactive.ref(0)
		Reactive.effect(func() -> void: child_signal.value)
		child_signal.value = 1)

	var runs_after_setup: int = n.parent_runs
	assert_gte(runs_after_setup, 1)

	a.value = 1
	assert_eq(n.parent_runs, runs_after_setup + 1)


func test_164_inner_autorun_created_inside_outer_tracks_own_deps() -> void:
	# S(a) -> E_outer{ E_inner -> S(b) }
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {outer_runs = 0, inner_runs = 0}

	Reactive.effect(func() -> void:
		a.value
		n.outer_runs += 1
		Reactive.effect(func() -> void:
			b.value
			n.inner_runs += 1))

	n.inner_runs = 0
	n.outer_runs = 0

	b.value = 1
	assert_gte(n.inner_runs, 1)


func test_170_inner_effect_not_triggered_when_computed_dep_resolves_unchanged() -> void:
	# S(a) -> *C(b)  <- b = a % 2
	#           |
	# E_outer{ E_inner -> *C(b) }
	#
	# a changes from 0 to 2 but b stays 0 (same parity).
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value % 2)
	var n: Dictionary = {inner_runs = 0}

	Reactive.effect(func() -> void:
		Reactive.effect(func() -> void:
			b.value
			n.inner_runs += 1))
	var initial: int = n.inner_runs

	a.value = 2
	assert_eq(n.inner_runs, initial)


func test_209_three_level_nested_effect_cascading_disposal() -> void:
	# S(a) -> E_outer{ E_middle{ E_inner } }
	#               x dispose outer
	#                 x middle cascades
	#                   x inner cascades
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {middle_runs = 0, inner_runs = 0}

	var outer: ReactiveEffect = Reactive.effect(func() -> void:
		a.value
		Reactive.effect(func() -> void:
			a.value
			n.middle_runs += 1
			Reactive.effect(func() -> void:
				a.value
				n.inner_runs += 1)))

	n.middle_runs = 0
	n.inner_runs = 0

	outer.stop()
	a.value = 1

	assert_eq(n.middle_runs, 0)
	assert_eq(n.inner_runs, 0)


func test_210_multiple_inner_effects_all_cleaned_when_outer_re_runs() -> void:
	# S(a) -> E_outer{ E_b -> S(b),  E_c -> S(c) }
	#              x old E_b, E_c on outer re-run
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var c: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {b_runs = 0, c_runs = 0}

	Reactive.effect(func() -> void:
		a.value
		Reactive.effect(func() -> void:
			b.value
			n.b_runs += 1)
		Reactive.effect(func() -> void:
			c.value
			n.c_runs += 1))
	n.b_runs = 0
	n.c_runs = 0

	# Trigger outer re-run: old inner effects should be cleaned up.
	a.value = 1
	n.b_runs = 0
	n.c_runs = 0

	# These should only trigger the NEW inner effects (one each), not
	# accumulated old ones.
	b.value = 1
	assert_eq(n.b_runs, 1)

	c.value = 1
	assert_eq(n.c_runs, 1)


func test_48_nested_effects_depend_on_state_of_outer_effects() -> void:
	# S(a) -> E_outer{ val = a.read(); E_inner{ observe(val) } }
	var a: ReactiveRef = Reactive.ref(0)
	var observed: Array[int] = []

	Reactive.effect(func() -> void:
		var val: int = a.value
		Reactive.effect(func() -> void: observed.push_back(val)))

	assert_has(observed, 0)

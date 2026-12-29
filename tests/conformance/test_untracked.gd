extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/untracked.ts.
##
## Reads performed inside [method Reactive.untracked] must not subscribe the
## enclosing effect or computed. In the graphs, ~> is an untracked read.


func test_75_untracked_read_in_effect_does_not_create_dependency() -> void:
	# S(a) -> E(eff)
	# S(b) ~> E(eff)
	#
	# Changing b must not re-run the effect.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}

	Reactive.effect(func() -> void:
		a.value
		Reactive.untracked(func() -> int: return b.value)
		n.runs += 1)
	assert_eq(n.runs, 1)

	# a is tracked: should trigger
	a.value = 1
	assert_eq(n.runs, 2)

	# b is untracked: should NOT trigger
	b.value = 1
	assert_eq(n.runs, 2)


func test_76_untracked_read_in_computed_does_not_create_dependency() -> void:
	# S(a) -> C(c)
	# S(b) ~> C(c)
	#
	# Changing b must not invalidate c.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(10)

	var c: ReactiveComputed = Reactive.computed(func() -> int:
		return a.value + Reactive.untracked(func() -> int: return b.value))

	assert_eq(c.value, 10)

	# a is tracked
	a.value = 1
	assert_eq(c.value, 11)

	# b is untracked: c should not re-evaluate
	b.value = 20
	assert_eq(c.value, 11)


func test_117_untracked_read_of_stale_computed_returns_fresh_value() -> void:
	# After a is written, reading b untracked must still return the up-to-date
	# value (lazy re-evaluation) even though no dependency is created.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value * 2)

	assert_eq(b.value, 0)

	a.value = 5

	var result: int = Reactive.untracked(func() -> int: return b.value)
	assert_eq(result, 10)


func test_118_untracked_transitively_doesnt_track_through_nested_deps() -> void:
	# S(a) -> C(b) ~> E(eff)
	#
	# Even though b itself depends on a, the effect must not re-run when a
	# changes: untracked blocks the entire transitive chain.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value * 2)

	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		Reactive.untracked(func() -> int: return b.value)
		n.runs += 1)
	assert_eq(n.runs, 1)

	a.value = 1
	assert_eq(n.runs, 1)

	a.value = 2
	assert_eq(n.runs, 1)


func test_156_untracked_write_inside_effect_doesnt_throw() -> void:
	# S(a) -> E(eff), which writes S(b) untracked
	#
	# The write is performed but does not create a dependency back to the
	# effect. Upstream catches a throw and then skips the checks on b. Here an
	# error would abort the callback, so reaching its end is "did not throw",
	# and the checks on b always run.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {threw = true}

	Reactive.effect(func() -> void:
		a.value
		Reactive.untracked(func() -> void:
			b.value = a.value * 10
			n.threw = false))

	assert_false(n.threw)
	assert_eq(b.value, 0)
	a.value = 1
	assert_eq(b.value, 10)


func test_218_untracked_read_survives_across_batched_writes() -> void:
	# S(a) -> E(eff)
	# S(b) ~> E(eff)
	#
	# Writes are delivered via batch. Untracked reads must still not create a
	# dependency, so writing only b inside a batch must not trigger the effect.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}

	Reactive.effect(func() -> void:
		a.value
		Reactive.untracked(func() -> int: return b.value)
		n.runs += 1)
	assert_eq(n.runs, 1)

	Reactive.batch(func() -> void: b.value = 1)
	assert_eq(n.runs, 1)

	Reactive.batch(func() -> void:
		b.value = 2
		a.value = 1)
	assert_eq(n.runs, 2)


func test_219_batch_inside_untracked_still_coalesces_writes() -> void:
	# untracked { batch { S(a).write x 3 } } -> E(eff)
	#
	# A batch started inside untracked must still coalesce writes and deliver a
	# single notification to a tracked effect outside of it.
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}

	Reactive.effect(func() -> void:
		a.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	Reactive.untracked(func() -> void:
		Reactive.batch(func() -> void:
			a.value = 1
			a.value = 2
			a.value = 3))
	assert_eq(n.runs, 2)
	assert_eq(a.value, 3)

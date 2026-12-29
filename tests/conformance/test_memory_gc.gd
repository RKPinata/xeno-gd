extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/memoryGc.ts.
##
## Disposing effects and removing listeners cleans up subscriptions and
## dependency links, preventing memory leaks and stale re-executions.


func test_99_computed_collectable_by_gc_if_nothing_listening() -> void:
	# S(a) -> C(c)   (c only held via WeakRef)
	#
	# A computed with no strong references and no active subscribers should be
	# eligible for garbage collection, and the source must still work.
	#
	# Upstream cannot force a collection, so it only checks that the WeakRef
	# is still valid right after the function returns. Godot counts references,
	# so the handle is valid while held and must be gone by then. The node behind
	# it lives until the scope around the test stops, because that scope read c.
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {weak = null}

	(func() -> void:
		var c: ReactiveComputed = Reactive.computed(func() -> int: return a.value * 2)
		c.value
		n.weak = weakref(c)
		assert_not_null((n.weak as WeakRef).get_ref())).call()

	assert_not_null(n.weak)
	assert_null((n.weak as WeakRef).get_ref())

	# The ref should still work independently
	a.value = 5
	assert_eq(a.value, 5)


func test_160_consumer_links_cleaned_after_losing_all_listeners() -> void:
	# S(a) -> C(b) -> E(eff1)
	#              -> E(eff2)
	#      dispose both
	# S(a) -> C(b)   (no listeners, links cleaned)
	#
	# After disposing both effects, writes to a must not trigger the disposed
	# callbacks. b should still be readable on demand.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value * 2)
	var n: Dictionary = {runs = 0}

	var effect1: ReactiveEffect = Reactive.effect(func() -> void:
		b.value
		n.runs += 1)
	var effect2: ReactiveEffect = Reactive.effect(func() -> void: b.value)

	assert_eq(n.runs, 1)

	a.value = 1
	assert_eq(n.runs, 2)

	effect1.stop()
	effect2.stop()

	a.value = 2
	assert_eq(n.runs, 2)

	assert_eq(b.value, 4)


func test_161_multi_level_computed_cleanup_after_all_listeners_removed() -> void:
	# S(a) -> C(b) -> C(c) -> C(d) -> E(eff)
	#                                 dispose
	# S(a) -> C(b) -> C(c) -> C(d)   (no listener)
	#
	# Disposing the sole effect at the end of a multi-level computed chain must
	# clean up all intermediate links so that writes to a no longer propagate.
	# The computeds should still be readable on demand.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value + 1)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return b.value + 1)
	var d: ReactiveComputed = Reactive.computed(func() -> int: return c.value + 1)
	var n: Dictionary = {runs = 0}

	var effect: ReactiveEffect = Reactive.effect(func() -> void:
		d.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	a.value = 1
	assert_eq(n.runs, 2)

	effect.stop()

	a.value = 2
	assert_eq(n.runs, 2)

	assert_eq(d.value, 5)


func test_215_partial_dispose_sibling_effect_still_notified() -> void:
	# S(a) -> C(b) -> E(eff1)   (disposed)
	#              -> E(eff2)
	#
	# Two effects share a computed. Disposing one must keep the other's
	# subscription intact: writes still trigger eff2 but never eff1.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value * 2)
	var n: Dictionary = {e1 = 0, e2 = 0}

	var effect1: ReactiveEffect = Reactive.effect(func() -> void:
		b.value
		n.e1 += 1)
	Reactive.effect(func() -> void:
		b.value
		n.e2 += 1)
	assert_eq(n.e1, 1)
	assert_eq(n.e2, 1)

	effect1.stop()
	n.e1 = 0
	n.e2 = 0

	a.value = 1
	assert_eq(n.e1, 0)
	assert_eq(n.e2, 1)

	a.value = 2
	assert_eq(n.e1, 0)
	assert_eq(n.e2, 2)

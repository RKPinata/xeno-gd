extends ReactivityTest
## The API surface: upstream's exports (tests/build.spec.ts) and the parts that
## only exist in this port.


func test_refs_and_computeds_are_read_and_written_through_value() -> void:
	var count: ReactiveRef = Reactive.ref(1)
	var double: ReactiveComputed = Reactive.computed(func() -> int: return count.value * 2)
	assert_eq(double.value, 2)
	count.value += 1
	assert_eq(double.value, 4)
	assert_null(Reactive.ref().value, "A ref starts as null")


func test_computed_getter_receives_its_previous_value() -> void:
	var a: ReactiveRef = Reactive.ref(1)
	var sum: ReactiveComputed = Reactive.computed(func(previous: Variant) -> int:
		return a.value + (previous if previous != null else 0))
	assert_eq(sum.value, 1)
	a.value = 5
	assert_eq(sum.value, 6)


func test_computed_is_read_only() -> void:
	var c: ReactiveComputed = Reactive.computed(func() -> int: return 1)
	Engine.print_error_messages = false
	c.value = 2
	Engine.print_error_messages = true
	assert_eq(c.value, 1)


func test_type_checks() -> void:
	var a: ReactiveRef = Reactive.ref(1)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return 1)
	var e: ReactiveEffect = Reactive.effect(func() -> void: pass)
	var s: ReactiveEffectScope = Reactive.effect_scope()
	var checks: Array[Callable] = [
		Reactive.is_ref, Reactive.is_computed, Reactive.is_effect, Reactive.is_effect_scope]
	var values: Array = [a, c, e, s]
	for i: int in checks.size():
		for j: int in values.size():
			assert_eq(checks[i].call(values[j]), i == j, "check %d on value %d" % [i, j])
		assert_false(checks[i].call(null))
		assert_false(checks[i].call(1))


func test_batch_and_untracked_return_the_result() -> void:
	assert_eq(Reactive.batch(func() -> int: return 1), 1)
	assert_eq(Reactive.untracked(func() -> int: return 2), 2)


func test_start_and_end_batch() -> void:
	var a: ReactiveRef = Reactive.ref(0)
	var seen: Array[int] = []
	Reactive.effect(func() -> void: seen.push_back(a.value))
	Reactive.start_batch()
	Reactive.start_batch()
	assert_eq(Reactive.get_batch_depth(), 2)
	a.value = 1
	Reactive.end_batch()
	assert_eq(seen, [0])
	Reactive.end_batch()
	assert_eq(seen, [0, 1])


func test_set_active_sub_pauses_tracking() -> void:
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		n.runs += 1
		var previous: ReactiveNode = Reactive.set_active_sub(null)
		a.value
		Reactive.set_active_sub(previous))
	a.value = 1
	assert_eq(n.runs, 1)


func test_arrays_are_compared_by_reference() -> void:
	var a: ReactiveRef = Reactive.ref([1])
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		a.value
		n.runs += 1)
	a.value = a.value
	assert_eq(n.runs, 1, "The same array is no change")
	a.value = [1]
	assert_eq(n.runs, 2, "An equal but different array is")


func test_values_of_different_types_can_replace_each_other() -> void:
	var a: ReactiveRef = Reactive.ref(1)
	var seen: Array = []
	Reactive.effect(func() -> void: seen.push_back(a.value))
	a.value = "one"
	a.value = null
	a.value = Vector2.ONE
	assert_eq(seen, [1, "one", null, Vector2.ONE])


# --- effect scopes ---------------------------------------------------------


func test_a_scope_can_run_more_than_once() -> void:
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {first = 0, second = 0}
	var scope: ReactiveEffectScope = Reactive.effect_scope()
	scope.run(func() -> void:
		Reactive.effect(func() -> void:
			a.value
			n.first += 1))
	var result: Variant = scope.run(func() -> int:
		Reactive.effect(func() -> void:
			a.value
			n.second += 1)
		return 7)
	assert_eq(result, 7)
	a.value = 1
	assert_eq(n, {first = 2, second = 2})
	scope.stop()
	a.value = 2
	assert_eq(n, {first = 2, second = 2})


func test_a_stopped_scope_does_not_run() -> void:
	var n: Dictionary = {runs = 0}
	var scope: ReactiveEffectScope = Reactive.effect_scope()
	scope.stop()
	assert_false(scope.active)
	scope.run(func() -> void: n.runs += 1)
	assert_eq(n.runs, 0)
	assert_push_warning("stopped effect scope")


# --- the algorithm on its own ----------------------------------------------


## The smallest possible system: nodes hold no value, only staleness.
class CountingSystem extends ReactiveSystem:
	var updated: int = 0
	var notified: int = 0
	var unwatched: int = 0

	func _update(node: ReactiveNode) -> bool:
		updated += 1
		node.flags = MUTABLE
		return true

	func _notify(_node: ReactiveNode) -> void:
		notified += 1

	func _unwatched(_node: ReactiveNode) -> void:
		unwatched += 1


func test_the_system_can_be_used_to_build_other_primitives() -> void:
	var system: CountingSystem = CountingSystem.new()
	var source: ReactiveNode = ReactiveNode.new()
	var derived: ReactiveNode = ReactiveNode.new()
	var watcher: ReactiveNode = ReactiveNode.new()
	source.flags = ReactiveNode.Flags.MUTABLE
	derived.flags = ReactiveNode.Flags.MUTABLE
	watcher.flags = ReactiveNode.Flags.WATCHING
	system.link(source, derived, 1)
	system.link(derived, watcher, 1)

	source.flags |= ReactiveNode.Flags.DIRTY
	system.propagate(source.subs, false)
	assert_eq(system.notified, 1)
	assert_eq(system.updated, 0, "Propagation only marks")

	assert_true(system.check_dirty(watcher.deps, watcher))
	assert_eq(system.updated, 2, "source, then derived")

	system.unlink(watcher.deps, watcher)
	system.unlink(derived.deps, derived)
	assert_eq(system.unwatched, 2)

extends ReactivityTest
## The API surface: upstream's exports (tests/build.spec.ts) and the parts that
## only exist in this port.

signal _picked


func test_state_and_derived_values_are_read_and_written_through_value() -> void:
	var count: ReactiveState = X.state(1)
	var double: ReactiveDerived = X.derived(func() -> int: return count.value * 2)
	assert_eq(double.value, 2)
	count.value += 1
	assert_eq(double.value, 4)
	assert_null(X.state().value, "State starts as null")


func test_derived_value_getter_receives_its_previous_value() -> void:
	var a: ReactiveState = X.state(1)
	var sum: ReactiveDerived = X.derived(func(previous: Variant) -> int:
		return a.value + (previous if previous != null else 0))
	assert_eq(sum.value, 1)
	a.value = 5
	assert_eq(sum.value, 6)


func test_derived_value_gives_a_vararg_getter_only_its_bound_arguments() -> void:
	var seen: Array[Array] = []
	_picked.connect(func(...args: Array) -> void: seen.push_back(args))
	for count: int in 4:
		var bound: Array[String] = ["a", "b", "c"]
		X.derived(_picked.emit.bindv(bound.slice(0, count))).value
	assert_eq(seen, [[], ["a"], ["a", "b"], ["a", "b", "c"]])
	assert_engine_error_count(0)


func test_derived_value_is_read_only() -> void:
	var c: ReactiveDerived = X.derived(func() -> int: return 1)
	Engine.print_error_messages = false
	c.value = 2
	Engine.print_error_messages = true
	assert_eq(c.value, 1)


func test_printing_shows_that_value_was_forgotten() -> void:
	var a: ReactiveState = X.state(100)
	var n: Dictionary = {computed = 0, runs = 0}
	var double: ReactiveDerived = X.derived(func() -> int:
		n.computed += 1
		return a.value * 2)
	assert_eq(str(a), "<ReactiveState: 100>")
	assert_eq(str(double), "<ReactiveDerived: read it with .value>")
	assert_eq(n.computed, 0, "Printing does not run the getter")
	X.effect(func() -> void:
		str(a)
		n.runs += 1)
	a.value = 50
	assert_eq(str(a), "<ReactiveState: 50>")
	assert_eq(n.runs, 1, "Printing is not a read")


func test_type_checks() -> void:
	var a: ReactiveState = X.state(1)
	var c: ReactiveDerived = X.derived(func() -> int: return 1)
	var e: ReactiveEffect = X.effect(func() -> void: pass)
	var s: ReactiveScope = X.scope()
	var checks: Array[Callable] = [
		X.is_state, X.is_derived, X.is_effect, X.is_scope]
	var values: Array = [a, c, e, s]
	for i: int in checks.size():
		for j: int in values.size():
			assert_eq(checks[i].call(values[j]), i == j, "check %d on value %d" % [i, j])
		assert_false(checks[i].call(null))
		assert_false(checks[i].call(1))


func test_batch_and_untracked_return_the_result() -> void:
	assert_eq(X.batch(func() -> int: return 1), 1)
	assert_eq(X.untracked(func() -> int: return 2), 2)


func test_start_and_end_batch() -> void:
	var a: ReactiveState = X.state(0)
	var seen: Array[int] = []
	X.effect(func() -> void: seen.push_back(a.value))
	X.start_batch()
	X.start_batch()
	assert_eq(X.get_batch_depth(), 2)
	a.value = 1
	X.end_batch()
	assert_eq(seen, [0])
	X.end_batch()
	assert_eq(seen, [0, 1])


func test_set_active_sub_pauses_tracking() -> void:
	var a: ReactiveState = X.state(0)
	var n: Dictionary = {runs = 0}
	X.effect(func() -> void:
		n.runs += 1
		var previous: ReactiveNode = X.set_active_sub(null)
		a.value
		X.set_active_sub(previous))
	a.value = 1
	assert_eq(n.runs, 1)


func test_arrays_are_compared_by_reference() -> void:
	var a: ReactiveState = X.state([1])
	var n: Dictionary = {runs = 0}
	X.effect(func() -> void:
		a.value
		n.runs += 1)
	a.value = a.value
	assert_eq(n.runs, 1, "The same array is no change")
	a.value = [1]
	assert_eq(n.runs, 2, "An equal but different array is")


func test_values_of_different_types_can_replace_each_other() -> void:
	var a: ReactiveState = X.state()
	var seen: Array = []
	X.effect(func() -> void: seen.push_back(a.value))
	a.value = 1
	a.value = "one"
	a.value = null
	a.value = Vector2.ONE
	assert_eq(seen, [null, 1, "one", null, Vector2.ONE])


# --- scopes ----------------------------------------------------------------


func test_a_scope_can_run_more_than_once() -> void:
	var a: ReactiveState = X.state(0)
	var n: Dictionary = {first = 0, second = 0}
	var scope: ReactiveScope = X.scope()
	scope.run(func() -> void:
		X.effect(func() -> void:
			a.value
			n.first += 1))
	var result: Variant = scope.run(func() -> int:
		X.effect(func() -> void:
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
	var scope: ReactiveScope = X.scope()
	scope.stop()
	assert_false(scope.active)
	scope.run(func() -> void: n.runs += 1)
	assert_eq(n.runs, 0)
	assert_push_warning("stopped scope")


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


## Writes to `source` whenever a node is notified.
class WritingSystem extends CountingSystem:
	var source: ReactiveNode

	func _notify(node: ReactiveNode) -> void:
		super(node)
		if notified < 100:
			propagate(source.subs, true)


func test_a_system_that_writes_when_it_is_notified_comes_to_an_end() -> void:
	var system: WritingSystem = WritingSystem.new()
	var nodes: Array[ReactiveNode] = []
	for i: int in 4:
		nodes.push_back(ReactiveNode.new())
		nodes[i].flags = ReactiveNode.Flags.MUTABLE
	nodes[3].flags = ReactiveNode.Flags.WATCHING
	system.source = nodes[0]
	system.link(nodes[0], nodes[1], 1)
	system.link(nodes[1], nodes[3], 1)
	system.link(nodes[1], nodes[2], 1)
	system.link(nodes[2], nodes[1], 1)  # In a circle.
	system.propagate(nodes[0].subs, true)
	assert_eq(system.notified, 2)
	for node: ReactiveNode in nodes:
		while node.deps != null:
			system.unlink(node.deps, node)

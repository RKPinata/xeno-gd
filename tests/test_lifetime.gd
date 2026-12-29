extends ReactivityTest
## Who stops an effect, and what is left in memory afterwards. Upstream leaves
## the latter to the garbage collector, which Godot does not have.


class Counter extends Node:
	var count: ReactiveRef
	var seen: Array[int]
	var log: Array[String]
	var bind_on: StringName

	func _init(source: ReactiveRef = null, target: Array[int] = [], on: StringName = &"") -> void:
		count = source
		seen = target
		bind_on = on

	func observe() -> void:
		seen.push_back(count.value)

	func bind() -> void:
		Reactive.effect(func() -> Callable:
			observe()
			return func() -> void: log.push_back("cleanup of %s" % name))

	func _enter_tree() -> void:
		if bind_on == &"enter_tree":
			bind()

	func _ready() -> void:
		if bind_on == &"ready":
			bind()
		elif bind_on == &"parent":
			Reactive.effect(observe, get_parent())


## Counts reports instead of printing them.
class CountingRuntime extends ReactiveRuntime:
	var unowned: int = 0

	func _report_unowned() -> void:
		unowned += 1


class Listener extends RefCounted:
	var count: ReactiveRef
	var seen: Array[int]

	func observe() -> void:
		seen.push_back(count.value)


var _count: ReactiveRef
var _seen: Array[int]


func before_each() -> void:
	super()
	_count = Reactive.ref(0)
	_seen = []


# Runs outside the scope of the test, like code in a game would.
func _at_root(fn: Callable) -> void:
	Reactive.set_active_sub(null)
	fn.call()
	Reactive.set_active_sub(_scope)


# --- owner nodes -----------------------------------------------------------


func test_effect_is_stopped_when_the_node_of_its_callback_is_freed() -> void:
	var node: Counter = Counter.new(_count, _seen)
	add_child(node)
	_at_root(node.bind)
	_count.value = 1
	assert_eq(_seen, [0, 1])
	node.free()
	_count.value = 2
	assert_eq(_seen, [0, 1])
	assert_null(_count.subs, "Nothing is subscribed any more")


func test_cleanup_runs_while_the_owner_is_intact_however_it_goes() -> void:
	for how: String in ["free", "queue_free", "parent", "outside"]:
		var parent: Node = Node.new()
		var node: Counter = Counter.new(_count, _seen)
		var log: Array[String] = node.log
		node.name = "Owner"
		if how != "outside":
			add_child(parent)
			parent.add_child(node)
		_at_root(node.bind)
		match how:
			"free", "outside":
				node.free()
			"queue_free":
				node.queue_free()
				await wait_process_frames(2)
			"parent":
				parent.free()
		assert_eq(log, ["cleanup of Owner"], how)
		if is_instance_valid(parent):
			parent.free()


func test_effect_survives_reparenting() -> void:
	var node: Counter = Counter.new(_count, _seen)
	var new_parent: Node = add_child_autofree(Node.new())
	add_child(node)
	_at_root(node.bind)
	node.reparent(new_parent)
	new_parent.remove_child(node)
	_count.value = 1
	assert_eq(_seen, [0, 1])
	node.free()


func test_effect_can_be_created_while_the_tree_is_being_set_up() -> void:
	for on: StringName in [&"enter_tree", &"ready", &"parent"]:
		var parent: Node = Node.new()
		var seen: Array[int] = []
		parent.add_child(Counter.new(_count, seen, on))
		_at_root(add_child.bind(parent))
		await wait_process_frames(1)
		_count.value = 1
		assert_eq(seen, [0, 1], on)
		parent.free()
		assert_null(_count.subs, on)
		_count.value = 0


func test_owner_freed_before_setup_is_over() -> void:
	var node: Counter = Counter.new(_count, _seen, &"enter_tree")
	_at_root(add_child.bind(node))
	node.name = "Owner"
	var log: Array[String] = node.log
	node.free()
	assert_null(_count.subs)
	assert_eq(log, ["cleanup of Owner"])


func test_explicit_owner_takes_precedence_over_the_running_effect() -> void:
	var node: Node = Node.new()
	var rerun: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {spawned = false}
	Reactive.effect(func() -> void:
		rerun.value
		if not n.spawned:
			n.spawned = true
			Reactive.effect(func() -> void: _seen.push_back(_count.value), node))
	rerun.value = 1
	_count.value = 1
	assert_eq(_seen, [0, 1], "Not stopped along with the effect that created it")
	node.free()
	_count.value = 2
	assert_eq(_seen, [0, 1])


func test_scope_and_watch_accept_an_owner() -> void:
	var node: Node = Node.new()
	var scope: ReactiveEffectScope = Reactive.effect_scope(Callable(), node)
	var watcher: ReactiveEffect = Reactive.watch(_count, func() -> void: pass, false, node)
	node.free()
	assert_false(scope.active)
	assert_false(watcher.active)


func test_watch_belongs_to_the_node_of_its_callback() -> void:
	var node: Counter = Counter.new(_count, _seen)
	_at_root(func() -> void: Reactive.watch(_count, node.observe))
	_count.value = 1
	assert_eq(_seen, [1])
	node.free()
	assert_null(_count.subs)


func test_lambda_that_does_not_use_self_belongs_to_no_node() -> void:
	# Godot does not record where such a lambda was made, hence `owner`.
	var count: ReactiveRef = _count
	assert_same((func() -> void: _count.value).get_object(), self)
	assert_false((func() -> void: count.value).get_object() is Node)


func test_only_an_effect_without_an_owner_is_reported() -> void:
	var original: ReactiveRuntime = Reactive.runtime
	var runtime: CountingRuntime = CountingRuntime.new()
	Reactive.runtime = runtime
	var node: Counter = autofree(Counter.new(_count, _seen))
	var count: ReactiveRef = _count
	var read: Callable = func() -> void: count.value

	Reactive.effect(read, node)
	Reactive.effect(node.observe)
	Reactive.watch(count, node.observe)
	Reactive.effect(func() -> void: Reactive.effect(read), node)
	var scope: ReactiveEffectScope = Reactive.effect_scope()
	scope.run(func() -> void: Reactive.effect(read))
	scope.stop()
	assert_eq(runtime.unowned, 0)

	var effect: ReactiveEffect = Reactive.effect(read)
	assert_eq(runtime.unowned, 1, "effect")
	var watcher: ReactiveEffect = Reactive.watch(count, func() -> void: pass)
	assert_eq(runtime.unowned, 2, "watch")
	assert_true(effect.active, "Reported, but it works")

	effect.stop()
	watcher.stop()
	node.free()
	assert_null(count.subs)
	Reactive.runtime = original


func test_watch_inside_an_effect_belongs_to_that_effect() -> void:
	var a: ReactiveRef = Reactive.ref(0)
	var rerun: ReactiveRef = Reactive.ref(0)
	var w: Counter = autofree(Counter.new(a, _seen))
	Reactive.effect(func() -> void:
		rerun.value
		Reactive.watch(a, w.observe))
	rerun.value = 1
	a.value = 1
	assert_eq(_seen, [1])


func test_owner_keeps_no_trace_of_stopped_effects() -> void:
	var node: Node = Node.new()
	var before: int = Reactive.runtime._owner_scopes.size()
	var effect: ReactiveEffect = Reactive.effect(func() -> void: pass, node)
	assert_eq(node.get_child_count(), 0, "The guard is hidden")
	effect.stop()
	assert_null(Reactive.runtime._owner_scopes[node.get_instance_id()].deps)
	node.free()
	assert_eq(Reactive.runtime._owner_scopes.size(), before)


func test_owner_that_is_busy_with_its_children() -> void:
	# Re-entering the tree, a node is ready but still refuses new children.
	var parent: Node = Node.new()
	var seen: Array[int] = []
	var child: Counter = Counter.new(_count, seen)
	parent.add_child(child)
	add_child(parent)
	remove_child(parent)
	child.tree_entered.connect(func() -> void: Reactive.effect(child.observe, parent))
	add_child(parent)
	await wait_process_frames(1)
	parent.free()
	assert_null(_count.subs)
	assert_engine_error_count(0)


func test_duplicating_an_owner_does_not_share_its_effects() -> void:
	var node: Counter = Counter.new(_count, _seen)
	_at_root(node.bind)
	var copy: Node = node.duplicate()
	node.free()
	assert_null(_count.subs)
	copy.free()


func test_effect_stops_when_the_object_behind_its_callback_is_gone() -> void:
	var listener: Listener = Listener.new()
	listener.count = _count
	listener.seen = _seen
	var effect: ReactiveEffect = Reactive.effect(listener.observe)
	var watcher: ReactiveEffect = Reactive.watch(_count, listener.observe)
	listener = null
	_count.value = 1
	assert_eq(_seen, [0])
	assert_false(effect.active)
	assert_false(watcher.active)


# --- stopping at awkward moments -------------------------------------------


func test_effect_stopped_by_its_own_run_leaves_nothing_behind() -> void:
	var log: Array[String] = []
	var n: Dictionary = {}
	n.effect = Reactive.effect(func() -> Callable:
		if _count.value == 1:
			n.effect.stop()
			_count.value
			Reactive.effect(func() -> Callable:
				return func() -> void: log.push_back("late child"))
		return func() -> void: log.push_back("cleanup %d" % _count.value))
	_count.value = 1
	assert_eq(log, ["cleanup 1", "late child", "cleanup 1"])
	assert_null(_count.subs)


func test_effect_stopped_by_its_childs_cleanup_does_not_run_again() -> void:
	var n: Dictionary = {runs = 0}
	n.outer = Reactive.effect(func() -> void:
		_count.value
		n.runs += 1
		Reactive.effect(func() -> Callable:
			return func() -> void: n.outer.stop()))
	_count.value = 1
	assert_eq(n.runs, 1)
	assert_null(_count.subs)


func test_cleanup_may_stop_a_sibling() -> void:
	var n: Dictionary = {stopped = 0}
	var scope: ReactiveEffectScope = Reactive.effect_scope(func() -> void:
		n.first = Reactive.effect(func() -> Callable:
			_count.value
			return func() -> void: n.stopped += 1)
		Reactive.effect(func() -> Callable:
			_count.value
			return func() -> void: n.first.stop()))
	scope.stop()
	assert_eq(n.stopped, 1)
	assert_null(_count.subs)


func test_computed_stays_fresh_when_a_nested_cleanup_writes_during_teardown() -> void:
	# Found by fuzzing.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return b.value)
	Reactive.effect(func() -> void:
		b.value = a.value
		Reactive.effect(func() -> void:
			a.value
			b.value
			Reactive.effect(func() -> Callable:
				return func() -> void:
					b.value = 0
					c.value)
			c.value))
	for value: int in [4, 1, 3]:
		a.value = value
		assert_eq(b.value, value)
		assert_eq(c.value, value)


func test_pending_computed_survives_losing_its_only_dependency() -> void:
	# Found by fuzzing: upstream crashes on the second read.
	var n: Dictionary = {}
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.scope = Reactive.effect_scope(func() -> void:
			_count.value
			_count.value = 1)
		return 5)
	assert_eq(c.value, 5)
	n.scope.stop()
	assert_eq(c.value, 5)


func test_effect_created_during_a_teardown_that_revisits_a_link_keeps_reacting() -> void:
	# The cleanup makes the computed drop links that its teardown has yet to
	# reach. Removing them twice would corrupt the subscribers of b.
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {first = true}
	var seen: Array[int] = []
	n.c = Reactive.computed(func() -> int:
		if n.first:
			n.first = false
			b.value
			Reactive.effect(func() -> Callable: return func() -> void:
				n.c.value
				n.late = Reactive.effect(func() -> void: seen.push_back(b.value), self))
		return 1)
	var e: ReactiveEffect = Reactive.effect(func() -> void: n.c.value)
	e.stop()
	b.value = 1
	b.value = 2
	assert_eq(seen, [0, 1, 2])
	n.late.stop()
	n.erase("c")  # It refers to itself through n.


func test_scope_stopped_by_its_own_run_leaves_nothing_behind() -> void:
	var a: ReactiveRef = Reactive.ref(0)
	var seen: Array[int] = []
	var s: ReactiveEffectScope = Reactive.effect_scope()
	s.run(func() -> void:
		s.stop()
		Reactive.effect(func() -> void: seen.push_back(a.value)))
	a.value = 1
	assert_eq(seen, [0])


func test_computed_read_by_a_cleanup_during_its_own_teardown_stays_fresh() -> void:
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {on = true}
	n.c = Reactive.computed(func() -> int:
		var r: int = a.value
		Reactive.effect(func() -> Callable: return func() -> void:
			if n.on:
				n.c.value)
		return r)
	var e: ReactiveEffect = Reactive.effect(func() -> void: n.c.value)
	e.stop()
	a.value = 1
	assert_eq(n.c.value, 1)
	a.value = 2
	assert_eq(n.c.value, 2)
	n.on = false
	n.erase("c")  # It refers to itself through n.


func test_effect_stopped_by_a_computed_it_is_waiting_for() -> void:
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {}
	var seen: Array[int] = []
	var c2: ReactiveComputed = Reactive.computed(func() -> int:
		if a.value == 1:
			n.e.stop()
		return a.value)
	var c1: ReactiveComputed = Reactive.computed(func() -> int: return c2.value)
	n.e = Reactive.effect(func() -> void: seen.push_back(c1.value))
	a.value = 1
	assert_eq(seen, [0])
	assert_eq(c1.value, 1)


func test_pending_computed_that_lost_its_dependencies_under_an_effect() -> void:
	var x: ReactiveRef = Reactive.ref(0)
	var u: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {}
	var seen: Array[int] = []
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.s = Reactive.effect_scope(func() -> void: x.value)
		return 5)
	Reactive.effect(func() -> void: seen.push_back(c.value + u.value))
	Reactive.batch(func() -> void:
		x.value = 1
		n.s.stop())
	u.value = 1
	assert_eq(seen, [5, 6])


# --- memory ----------------------------------------------------------------


func test_dropping_a_computed_detaches_it() -> void:
	_at_root(func() -> void:
		var c: ReactiveComputed = Reactive.computed(func() -> int: return _count.value)
		c.value
		assert_not_null(_count.subs))
	assert_null(_count.subs)


func test_dropped_computed_lives_on_while_something_depends_on_it() -> void:
	var held: Array[ReactiveComputed] = [
		Reactive.computed(func() -> int: return _count.value * 2)]
	var effect: ReactiveEffect = Reactive.effect(func() -> void:
		if held.is_empty():
			_seen.push_back(-1)
		else:
			_seen.push_back(held[0].value))
	held.clear()
	assert_not_null(_count.subs)
	_count.value = 1
	assert_eq(_seen, [0, -1])
	assert_null(_count.subs, "Detached once its last subscriber moved on")
	effect.stop()


func test_nothing_is_leaked() -> void:
	var refs: Array[WeakRef] = []
	_at_root(_build_and_drop_a_graph.bind(refs))
	for i: int in refs.size():
		assert_null(refs[i].get_ref(), "object %d" % i)


func _build_and_drop_a_graph(refs: Array[WeakRef]) -> void:
	var n: Dictionary = {}
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value)
	# Unsubscribed in the middle of its own evaluation, by the effect that the
	# batch flushes.
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		Reactive.batch(func() -> void: a.value)
		return b.value)
	n.effect = Reactive.effect(func() -> void:
		n.runs = n.get("runs", 0) + 1  # The effect refers to itself through n.
		if a.value % 2 == 0:
			c.value
			a.value = 1, self)
	c.value
	for object: RefCounted in [a, b, b.node, c, c.node, n.effect]:
		refs.push_back(weakref(object))
	n.effect.stop()


func _stop_reader_mid_run(a: ReactiveRef, b: ReactiveRef, d: ReactiveRef) -> WeakRef:
	var n: Dictionary = {}
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		if a.value == 1:
			n.e.stop()
			return d.value
		return b.value)
	n.e = Reactive.effect(func() -> void: c.value)
	a.value = 1
	return weakref(c.node)


func test_computed_unsubscribed_mid_run_is_not_leaked() -> void:
	# What it reads afterwards must not be chained onto a removed link.
	assert_null(_stop_reader_mid_run(Reactive.ref(0), Reactive.ref(0), Reactive.ref(0)).get_ref())


func _drop_and_stop_reader_mid_run(a: ReactiveRef, b: ReactiveRef) -> WeakRef:
	var n: Dictionary = {}
	var held: Array[ReactiveComputed] = [Reactive.computed(func() -> int:
		if a.value == 1:
			n.e.stop()
		return b.value)]
	var w: WeakRef = weakref(held[0].node)
	n.e = Reactive.effect(func() -> void:
		if not held.is_empty():
			held[0].value)
	held.clear()
	a.value = 1
	return w


func test_dropped_computed_unsubscribed_mid_run_is_not_leaked() -> void:
	var b: ReactiveRef = Reactive.ref(0)
	assert_null(_drop_and_stop_reader_mid_run(Reactive.ref(0), b).get_ref())
	assert_null(b.subs)

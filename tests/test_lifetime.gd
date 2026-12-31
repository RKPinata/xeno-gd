extends ReactivityTest
## Who stops an effect, and what is left in memory afterwards. Upstream leaves
## the latter to the garbage collector, which Godot does not have.


class Counter extends Node:
	var count: ReactiveState
	var seen: Array[int]
	var log: Array[String]
	var bind_on: StringName

	func _init(source: ReactiveState = null, target: Array[int] = [], on: StringName = &"") -> void:
		count = source
		seen = target
		bind_on = on

	func observe() -> void:
		seen.push_back(count.value)

	func bind() -> void:
		X.effect(func() -> Callable:
			observe()
			return func() -> void: log.push_back("cleanup of %s" % name))

	func bind_in_an_effect(rerun: ReactiveState) -> void:
		X.effect(func() -> void:
			rerun.value
			bind())

	func _enter_tree() -> void:
		if bind_on == &"enter_tree":
			bind()

	func _ready() -> void:
		if bind_on == &"ready":
			bind()
		elif bind_on == &"parent":
			X.effect(observe, get_parent())


## Counts reports instead of printing them.
class CountingRuntime extends ReactiveRuntime:
	var unowned: int = 0

	func _report_unowned() -> void:
		unowned += 1


## Something to undo, whose method does not keep it alive.
class Buff extends RefCounted:
	var log: Array[String]

	func _init(to: Array[String]) -> void:
		log = to

	func undo() -> void:
		log.push_back("undo")


class Observer extends RefCounted:
	var count: ReactiveState
	var seen: Array[int]

	func observe() -> void:
		seen.push_back(count.value)


signal _pressed

var _count: ReactiveState
var _seen: Array[int]


func before_each() -> void:
	super()
	_count = X.state(0)
	_seen = []


# Runs outside the scope of the test, like code in a game would.
func _at_root(fn: Callable) -> void:
	X.set_active_sub(null)
	fn.call()
	X.set_active_sub(_scope)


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
	var rerun: ReactiveState = X.state(0)
	var n: Dictionary = {spawned = false}
	X.effect(func() -> void:
		rerun.value
		if not n.spawned:
			n.spawned = true
			X.effect(func() -> void: _seen.push_back(_count.value), node))
	rerun.value = 1
	_count.value = 1
	assert_eq(_seen, [0, 1], "Not stopped along with the effect that created it")
	node.free()
	_count.value = 2
	assert_eq(_seen, [0, 1])


func test_scope_and_on_change_accept_an_owner() -> void:
	var node: Node = Node.new()
	var scope: ReactiveScope = X.scope(Callable(), node)
	var on_change: ReactiveEffect = X.on_change(_count, func() -> void: pass, node)
	node.free()
	assert_false(scope.active)
	assert_false(on_change.active)


func test_on_change_belongs_to_the_node_of_its_callback() -> void:
	var node: Counter = Counter.new(_count, _seen)
	_at_root(func() -> void: X.on_change(_count, node.observe))
	_count.value = 1
	assert_eq(_seen, [1])
	node.free()
	assert_null(_count.subs)


func test_lambda_that_does_not_use_self_belongs_to_no_node() -> void:
	# Godot does not record where such a lambda was made, hence `owner`.
	var count: ReactiveState = _count
	assert_same((func() -> void: _count.value).get_object(), self)
	assert_false((func() -> void: count.value).get_object() is Node)


func test_only_an_effect_without_an_owner_is_reported() -> void:
	var original: ReactiveRuntime = X.runtime
	var runtime: CountingRuntime = CountingRuntime.new()
	X.runtime = runtime
	var node: Counter = autofree(Counter.new(_count, _seen))
	var count: ReactiveState = _count
	var read: Callable = func() -> void: count.value

	X.effect(read, node)
	X.effect(node.observe)
	X.on_change(count, node.observe)
	X.effect(func() -> void: X.effect(read), node)
	var scope: ReactiveScope = X.scope()
	scope.run(func() -> void: X.effect(read))
	scope.stop()
	assert_eq(runtime.unowned, 0)

	var effect: ReactiveEffect = X.effect(read)
	assert_eq(runtime.unowned, 1, "effect")
	var on_change: ReactiveEffect = X.on_change(count, func() -> void: pass)
	assert_eq(runtime.unowned, 2, "on_change")
	assert_true(effect.active, "Reported, but it works")

	effect.stop()
	on_change.stop()
	node.free()
	assert_null(count.subs)
	X.runtime = original


func test_node_spawned_in_an_effect_keeps_its_own_effects() -> void:
	for on: StringName in [&"enter_tree", &"ready"]:
		var wave: ReactiveState = X.state(1)
		var count: ReactiveState = X.state(0)
		var seen: Array[int] = []
		var enemies: Array[Counter] = []
		var spawner: ReactiveEffect = X.effect(func() -> void:
			for i: int in wave.value:
				enemies.push_back(Counter.new(count, seen, on))
				add_child(enemies.back()))
		wave.value = 2
		seen.clear()
		count.value = 1
		assert_eq(seen, [1, 1, 1], "Also the one from the first wave, %s" % on)
		spawner.stop()
		count.value = 2
		assert_eq(seen, [1, 1, 1, 2, 2, 2], "They outlive the spawner, %s" % on)
		for enemy: Counter in enemies:
			enemy.free()
		assert_null(count.subs)


func test_scope_and_on_change_of_a_spawned_node_belong_to_it() -> void:
	var rerun: ReactiveState = X.state(0)
	var node: Counter = Counter.new(_count, _seen)
	var made: Array = []
	X.effect(func() -> void:
		rerun.value
		if made.is_empty():
			made.push_back(X.scope(node.observe))
			made.push_back(X.on_change(_count, node.observe)))
	rerun.value = 1
	assert_true(made[0].active)
	assert_true(made[1].active)
	node.free()
	assert_false(made[0].active)
	assert_false(made[1].active)


func test_effect_of_the_same_node_belongs_to_the_one_that_is_running() -> void:
	var rerun: ReactiveState = X.state(0)
	var node: Counter = autofree(Counter.new(_count, _seen))
	node.bind_in_an_effect(rerun)
	rerun.value = 1
	rerun.value = 2
	_seen.clear()
	_count.value = 1
	assert_eq(_seen, [1], "Each run stops the one from the run before")


func test_running_scope_owns_the_effects_of_any_node() -> void:
	var node: Counter = autofree(Counter.new(_count, _seen))
	var scope: ReactiveScope = X.scope(node.bind)
	scope.stop()
	assert_null(_count.subs)


func test_effect_that_another_node_makes_in_an_effect_is_made_again_by_each_run() -> void:
	# The price of the rule above, which is why the docs say to create them in _ready().
	var a: ReactiveState = X.state(0)
	var rerun: ReactiveState = X.state(0)
	var node: Counter = Counter.new(a, _seen)
	X.effect(func() -> void:
		rerun.value
		X.on_change(a, node.observe))
	rerun.value = 1
	a.value = 1
	assert_eq(_seen, [1, 1])
	node.free()
	assert_null(a.subs)


func test_owner_keeps_no_trace_of_stopped_effects() -> void:
	var node: Node = Node.new()
	var before: int = X.runtime._owner_scopes.size()
	var effect: ReactiveEffect = X.effect(func() -> void: pass, node)
	assert_eq(node.get_child_count(), 0, "The guard is hidden")
	effect.stop()
	assert_null(X.runtime._owner_scopes[node.get_instance_id()].deps)
	node.free()
	assert_eq(X.runtime._owner_scopes.size(), before)


func test_owner_that_is_busy_with_its_children() -> void:
	# Re-entering the tree, a node is ready but still refuses new children.
	var parent: Node = Node.new()
	var seen: Array[int] = []
	var child: Counter = Counter.new(_count, seen)
	parent.add_child(child)
	add_child(parent)
	remove_child(parent)
	child.tree_entered.connect(func() -> void: X.effect(child.observe, parent))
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
	var observer: Observer = Observer.new()
	observer.count = _count
	observer.seen = _seen
	var effect: ReactiveEffect = X.effect(observer.observe)
	var on_change: ReactiveEffect = X.on_change(_count, observer.observe)
	observer = null
	_count.value = 1
	assert_eq(_seen, [0])
	assert_false(effect.active)
	assert_false(on_change.active)


func test_cleanup_of_an_object_that_only_the_callback_holds() -> void:
	for is_on_change: bool in [false, true]:
		for how: String in ["stop", "scope", "owner"]:
			var log: Array[String] = []
			var node: Node = Node.new()
			var scope: ReactiveScope = X.scope(Callable(), node)
			var refs: Array[WeakRef] = _follow_with_a_buff(log, scope, is_on_change)
			_count.value += 1
			assert_eq(log, [])
			match how:
				"stop": refs[0].get_ref().stop()
				"scope": scope.stop()
				"owner": node.free()
			assert_eq(log, ["undo"], how)
			assert_null(refs[1].get_ref(), "The callback is let go of")
			if how != "owner":
				node.free()


# In a function of its own, so that no local variable is left that holds the buff.
func _follow_with_a_buff(
	log: Array[String], scope: ReactiveScope, is_on_change: bool
) -> Array[WeakRef]:
	var buff: Buff = Buff.new(log)
	X.set_active_sub(scope)
	var run: Callable = func() -> Callable: return buff.undo
	var effect: ReactiveEffect = X.on_change(_count, run) if is_on_change else X.effect(run)
	X.set_active_sub(_scope)
	return [weakref(effect), weakref(buff)]


# A Callable does not keep its object alive, so whatever links to it has to.
func test_stop_works_when_nothing_else_holds_the_effect_or_scope() -> void:
	var node: Node = Node.new()
	var makers: Dictionary[String, Callable] = {
		"effect": func() -> Callable: return X.effect(_observe, node).stop,
		"on_change": func() -> Callable:
			return X.on_change(_count, func(new: int) -> void: _seen.push_back(new), node).stop,
		"scope": func() -> Callable: return X.scope(X.effect.bind(_observe), node).stop,
		"scope without an owner": func() -> Callable:
			var scope: ReactiveScope = X.scope()
			scope.run(X.effect.bind(_observe))
			return scope.stop,
		"scope that was made active": func() -> Callable:
			X.set_active_sub(X.scope())
			X.effect(_observe)
			return X.set_active_sub(null).stop,
		"scope that was made active and let go of": func() -> Callable:
			var scopes: Array[ReactiveScope] = [X.scope()]
			var stop: Callable = scopes[0].stop
			X.set_active_sub(scopes[0])
			scopes.clear()
			X.effect(_observe)
			X.set_active_sub(null)
			return stop,
		"scope that is let go of while it runs": func() -> Callable:
			var scopes: Array[ReactiveScope] = [X.scope()]
			var stop: Callable = scopes[0].stop
			scopes[0].run(func() -> void:
				scopes.clear()
				X.effect(_observe))
			return stop,
		"from within": func() -> Callable:
			var stop: Array[Callable] = []
			X.effect(func() -> void:
				_observe()
				if stop.is_empty():
					stop.push_back(X.get_active_sub().stop), node)
			return stop[0],
	}
	for kind: String in makers:
		_at_root(func() -> void:
			var stop: Callable = makers[kind].call()
			var ref: WeakRef = weakref(stop.get_object())
			_pressed.connect(stop)
			_count.value += 1
			assert_eq(_seen.back(), _count.value, kind)
			_seen.clear()
			_pressed.emit()
			_count.value += 1
			assert_eq(_seen, [], kind)
			assert_null(_count.subs, kind)
			assert_null(ref.get_ref(), "%s is let go of" % kind))
	node.free()


func _observe() -> void:
	_seen.push_back(_count.value)


func test_stop_works_for_a_scope_that_only_read_a_state() -> void:
	_at_root(func() -> void:
		var count: ReactiveState = _count
		var make: Callable = func() -> Callable:
			return X.scope(func() -> void: count.value).stop
		var stop: Callable = make.call()
		assert_true(stop.is_valid())
		assert_not_null(count.subs)
		stop.call()
		assert_null(count.subs))


func test_stop_works_for_an_unowned_effect_that_had_only_children() -> void:
	var before: ReactiveRuntime = X.runtime
	X.runtime = CountingRuntime.new()
	var count: ReactiveState = _count
	var seen: Array[int] = []
	var make: Callable = func() -> Callable:
		return X.effect(func() -> void:
			if count.pending_value == 0:
				X.scope(func() -> void: count.value)
			else:
				seen.push_back(count.value)).stop
	var stop: Callable = make.call()
	count.value = 1
	assert_eq(seen, [1])
	assert_true(stop.is_valid())
	stop.call()
	count.value = 2
	assert_eq(seen, [1])
	assert_null(count.subs)
	X.runtime = before


func test_cleanup_that_stops_a_scope_of_another_owner() -> void:
	var node: Node = Node.new()
	var effect: ReactiveEffect = X.effect(func() -> Callable:
		return X.scope(X.effect.bind(_observe), node).stop)
	effect.stop()
	_count.value = 1
	assert_eq(_seen, [0])
	node.free()


func test_scope_that_has_nothing_left_is_let_go_of() -> void:
	var refs: Array[WeakRef] = []
	_at_root(func() -> void:
		var scope: ReactiveScope = X.scope()
		refs.push_back(weakref(scope))
		var made: Array[ReactiveEffect] = []
		for i: int in 2:
			scope.run(func() -> void: made.push_back(X.effect(_observe)))
		for effect: ReactiveEffect in made:
			effect.stop())
	assert_null(refs[0].get_ref())


func test_stop_works_when_only_what_it_reads_holds_it() -> void:
	var count: ReactiveState = _count
	var read: Callable = func() -> void: count.value
	var makers: Dictionary[String, Callable] = {
		"effect": func() -> Callable: return X.effect(read).stop,
		"on_change": func() -> Callable: return X.on_change(count, read).stop,
		"scope": func() -> Callable: return X.scope(read).stop,
		"scope that was made active": func() -> Callable:
			X.set_active_sub(X.scope())
			count.value
			return X.set_active_sub(null).stop,
	}
	for kind: String in makers:
		_at_root(func() -> void: _pressed.connect(makers[kind].call()))
		assert_not_null(count.subs, kind)
		_pressed.emit()
		assert_null(count.subs, kind)
	assert_push_error_count(2, "The effects have no owner")


func test_forgotten_effect_or_scope_works_on_after_it_has_lost_a_link() -> void:
	var node: Node = Node.new()
	var on: ReactiveState = X.state(true)
	var extra: ReactiveState = X.state(0)
	var makers: Dictionary[String, Callable] = {
		"effect that reads less": func() -> Callable:
			var stop: Callable = X.effect(func() -> void:
				if on.value:
					extra.value
				_observe(), node).stop
			on.value = false
			return stop,
		"scope that lost an effect": func() -> Callable:
			var scope: ReactiveScope = X.scope()
			scope.run(X.effect.bind(_observe))
			scope.run(X.effect.bind(func() -> void: pass)).stop()
			return scope.stop,
	}
	for kind: String in makers:
		_at_root(func() -> void: _pressed.connect(makers[kind].call()))
		_pressed.emit()
		assert_null(_count.subs, kind)
	node.free()


func test_empty_scope_that_only_its_owner_holds_can_run() -> void:
	var node: Node = Node.new()
	_at_root(func() -> void:
		_pressed.connect(X.scope(Callable(), node).run.bind(X.effect.bind(_observe)), CONNECT_ONE_SHOT)
		_pressed.emit())
	_count.value = 1
	assert_eq(_seen, [0, 1])
	node.free()
	assert_null(_count.subs)


func test_effect_that_its_first_run_stopped_is_let_go_of() -> void:
	var refs: Array[WeakRef] = []
	_at_root(func() -> void:
		refs.push_back(weakref(X.effect(func() -> void:
			_count.value
			X.get_active_sub().stop()))))
	assert_null(refs[0].get_ref())


# --- stopping at awkward moments -------------------------------------------


func test_effect_stopped_by_its_own_run_leaves_nothing_behind() -> void:
	var log: Array[String] = []
	var n: Dictionary = {}
	n.effect = X.effect(func() -> Callable:
		if _count.value == 1:
			n.effect.stop()
			_count.value
			X.effect(func() -> Callable:
				return func() -> void: log.push_back("late child"))
		return func() -> void: log.push_back("cleanup %d" % _count.value))
	_count.value = 1
	assert_eq(log, ["cleanup 1", "late child", "cleanup 1"])
	assert_null(_count.subs)


func test_effect_stopped_by_its_childs_cleanup_does_not_run_again() -> void:
	var n: Dictionary = {runs = 0}
	n.outer = X.effect(func() -> void:
		_count.value
		n.runs += 1
		X.effect(func() -> Callable:
			return func() -> void: n.outer.stop()))
	_count.value = 1
	assert_eq(n.runs, 1)
	assert_null(_count.subs)


func test_cleanup_may_stop_a_sibling() -> void:
	var n: Dictionary = {stopped = 0}
	var scope: ReactiveScope = X.scope(func() -> void:
		n.first = X.effect(func() -> Callable:
			_count.value
			return func() -> void: n.stopped += 1)
		X.effect(func() -> Callable:
			_count.value
			return func() -> void: n.first.stop()))
	scope.stop()
	assert_eq(n.stopped, 1)
	assert_null(_count.subs)


func test_derived_value_stays_fresh_when_a_nested_cleanup_writes_during_teardown() -> void:
	# Found by fuzzing.
	var a: ReactiveState = X.state(0)
	var b: ReactiveState = X.state(0)
	var c: ReactiveDerived = X.derived(func() -> int: return b.value)
	X.effect(func() -> void:
		b.value = a.value
		X.effect(func() -> void:
			a.value
			b.value
			X.effect(func() -> Callable:
				return func() -> void:
					b.value = 0
					c.value)
			c.value))
	for value: int in [4, 1, 3]:
		a.value = value
		assert_eq(b.value, value)
		assert_eq(c.value, value)


func test_pending_derived_value_survives_losing_its_only_dependency() -> void:
	# Found by fuzzing: upstream crashes on the second read.
	var n: Dictionary = {}
	var c: ReactiveDerived = X.derived(func() -> int:
		n.scope = X.scope(func() -> void:
			_count.value
			_count.value = 1)
		return 5)
	assert_eq(c.value, 5)
	n.scope.stop()
	assert_eq(c.value, 5)


func test_effect_created_during_a_teardown_that_revisits_a_link_keeps_reacting() -> void:
	# The cleanup makes the derived value drop links that its teardown has yet to
	# reach. Removing them twice would corrupt the subscribers of b.
	var b: ReactiveState = X.state(0)
	var n: Dictionary = {first = true}
	var seen: Array[int] = []
	n.c = X.derived(func() -> int:
		if n.first:
			n.first = false
			b.value
			X.effect(func() -> Callable: return func() -> void:
				n.c.value
				n.late = X.effect(func() -> void: seen.push_back(b.value), self))
		return 1)
	var e: ReactiveEffect = X.effect(func() -> void: n.c.value)
	e.stop()
	b.value = 1
	b.value = 2
	assert_eq(seen, [0, 1, 2])
	n.late.stop()
	n.erase("c")  # It refers to itself through n.


func test_scope_stopped_by_its_own_run_leaves_nothing_behind() -> void:
	var a: ReactiveState = X.state(0)
	var seen: Array[int] = []
	var s: ReactiveScope = X.scope()
	s.run(func() -> void:
		s.stop()
		X.effect(func() -> void: seen.push_back(a.value)))
	a.value = 1
	assert_eq(seen, [0])


func test_derived_value_read_by_a_cleanup_during_its_own_teardown_stays_fresh() -> void:
	var a: ReactiveState = X.state(0)
	var n: Dictionary = {on = true}
	n.c = X.derived(func() -> int:
		var r: int = a.value
		X.effect(func() -> Callable: return func() -> void:
			if n.on:
				n.c.value)
		return r)
	var e: ReactiveEffect = X.effect(func() -> void: n.c.value)
	e.stop()
	a.value = 1
	assert_eq(n.c.value, 1)
	a.value = 2
	assert_eq(n.c.value, 2)
	n.on = false
	n.erase("c")  # It refers to itself through n.


func test_effect_stopped_by_a_derived_value_it_is_waiting_for() -> void:
	var a: ReactiveState = X.state(0)
	var n: Dictionary = {}
	var seen: Array[int] = []
	var c2: ReactiveDerived = X.derived(func() -> int:
		if a.value == 1:
			n.e.stop()
		return a.value)
	var c1: ReactiveDerived = X.derived(func() -> int: return c2.value)
	n.e = X.effect(func() -> void: seen.push_back(c1.value))
	a.value = 1
	assert_eq(seen, [0])
	assert_eq(c1.value, 1)


func test_pending_derived_value_that_lost_its_dependencies_under_an_effect() -> void:
	var x: ReactiveState = X.state(0)
	var u: ReactiveState = X.state(0)
	var n: Dictionary = {}
	var seen: Array[int] = []
	var c: ReactiveDerived = X.derived(func() -> int:
		n.s = X.scope(func() -> void: x.value)
		return 5)
	X.effect(func() -> void: seen.push_back(c.value + u.value))
	X.batch(func() -> void:
		x.value = 1
		n.s.stop())
	u.value = 1
	assert_eq(seen, [5, 6])


# --- memory ----------------------------------------------------------------


func test_dropping_a_derived_value_detaches_it() -> void:
	_at_root(func() -> void:
		var c: ReactiveDerived = X.derived(func() -> int: return _count.value)
		c.value
		assert_not_null(_count.subs))
	assert_null(_count.subs)


func test_dropped_derived_value_lives_on_while_something_depends_on_it() -> void:
	var held: Array[ReactiveDerived] = [
		X.derived(func() -> int: return _count.value * 2)]
	var effect: ReactiveEffect = X.effect(func() -> void:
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
	var a: ReactiveState = X.state(0)
	var b: ReactiveDerived = X.derived(func() -> int: return a.value)
	# Unsubscribed in the middle of its own evaluation, by the effect that the
	# batch flushes.
	var c: ReactiveDerived = X.derived(func() -> int:
		X.batch(func() -> void: a.value)
		return b.value)
	n.effect = X.effect(func() -> void:
		n.runs = n.get("runs", 0) + 1  # The effect refers to itself through n.
		if a.value % 2 == 0:
			c.value
			a.value = 1, self)
	c.value
	for object: RefCounted in [a, b, b.node, c, c.node, n.effect]:
		refs.push_back(weakref(object))
	n.effect.stop()


func _stop_reader_mid_run(a: ReactiveState, b: ReactiveState, d: ReactiveState) -> WeakRef:
	var n: Dictionary = {}
	var c: ReactiveDerived = X.derived(func() -> int:
		if a.value == 1:
			n.e.stop()
			return d.value
		return b.value)
	n.e = X.effect(func() -> void: c.value)
	a.value = 1
	return weakref(c.node)


func test_derived_value_unsubscribed_mid_run_is_not_leaked() -> void:
	# What it reads afterwards must not be chained onto a removed link.
	assert_null(_stop_reader_mid_run(X.state(0), X.state(0), X.state(0)).get_ref())


func _drop_and_stop_reader_mid_run(a: ReactiveState, b: ReactiveState) -> WeakRef:
	var n: Dictionary = {}
	var held: Array[ReactiveDerived] = [X.derived(func() -> int:
		if a.value == 1:
			n.e.stop()
		return b.value)]
	var w: WeakRef = weakref(held[0].node)
	n.e = X.effect(func() -> void:
		if not held.is_empty():
			held[0].value)
	held.clear()
	a.value = 1
	return w


func test_dropped_derived_value_unsubscribed_mid_run_is_not_leaked() -> void:
	var b: ReactiveState = X.state(0)
	assert_null(_drop_and_stop_reader_mid_run(X.state(0), b).get_ref())
	assert_null(b.subs)

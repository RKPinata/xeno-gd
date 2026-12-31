extends ReactivityTest
## What a node does in its _ready() is its own business, also when an effect adds it.


## Reads its health once, as a health bar does for its maximum, and follows it.
class Brute extends Node:
	var hp: ReactiveState = X.state(3)
	var full: int = 0
	var seen: Array[int] = []

	func _ready() -> void:
		full = hp.value
		X.effect(func() -> void: seen.push_back(hp.value))


## Does what it is told in its _ready().
class Doer extends Node:
	var on_ready: Callable

	func _init(fn: Callable) -> void:
		on_ready = fn

	func _ready() -> void:
		on_ready.call(self)


var _again: ReactiveState
var _after: ReactiveState
var _runs: int = 0
var _world: Node


func before_each() -> void:
	super()
	_again = X.state(0)
	_after = X.state(0)
	_runs = 0
	_world = Node.new()
	add_child(_world)


func after_each() -> void:
	super()
	_world.free()


# An effect that adds nodes, and reads a state before and after it.
func _add_in_an_effect(add: Callable) -> ReactiveEffect:
	return X.effect(func() -> void:
		_again.value
		_runs += 1
		add.call()
		_after.value)


# The effect still follows both states, and nothing else counts as running.
func _assert_goes_on(what: String = "") -> void:
	assert_same(X.get_active_sub(), _scope, what)
	var runs: int = _runs
	_after.value += 1
	assert_eq(_runs, runs + 1, "It follows what it reads after adding the node. " + what)
	_again.value += 1
	assert_eq(_runs, runs + 2, "And what it reads before. " + what)
	assert_same(X.get_active_sub(), _scope, what)


func _everything_in(node: Node) -> int:
	var count: int = 1
	for child: Node in node.get_children(true):
		count += _everything_in(child)
	return count


func test_what_a_new_node_reads_does_not_run_the_effect_again() -> void:
	var brutes: Array[Brute] = []
	_add_in_an_effect(func() -> void:
		brutes.push_back(Brute.new())
		_world.add_child(brutes.back()))
	brutes[0].hp.value = 1
	assert_eq(brutes.size(), 1)
	assert_eq(brutes[0].full, 3)
	assert_eq(brutes[0].seen, [3, 1])
	_assert_goes_on()
	brutes[0].hp.value = 0
	assert_eq(brutes[0].seen, [3, 1, 0], "It outlives the run that added it")


func test_the_same_for_the_children_of_a_new_node() -> void:
	var brutes: Array[Brute] = []
	_add_in_an_effect(func() -> void:
		if brutes.is_empty():
			var room: Node = Node.new()
			for i: int in 3:
				var corner: Node = Node.new()
				room.add_child(corner)
				brutes.push_back(Brute.new())
				corner.add_child(brutes.back())
			_world.add_child(room))
	for brute: Brute in brutes:
		brute.hp.value = 1
		assert_eq(brute.seen, [3, 1])
	assert_eq(_runs, 1)
	_assert_goes_on()


func test_a_branch_that_was_put_together_before() -> void:
	var brute: Brute = Brute.new()
	_add_in_an_effect(func() -> void:
		if brute.get_parent() == null:
			var room: Node = Node.new()
			room.add_child(brute)
			var house: Node = Node.new()
			house.add_child(room)
			_world.add_child(house))
	brute.hp.value = 1
	assert_eq(_runs, 1)
	_assert_goes_on()


func test_a_scope_does_not_own_what_a_new_node_makes() -> void:
	var brute: Brute = Brute.new()
	var scope: ReactiveScope = X.scope(func() -> void: _world.add_child(brute))
	scope.stop()
	brute.hp.value = 1
	assert_eq(brute.seen, [3, 1])


func test_a_new_node_that_makes_an_effect_for_nobody() -> void:
	# As if the node had been placed by hand.
	_add_in_an_effect(func() -> void:
		_world.add_child(Doer.new(func(_node: Node) -> void: X.effect(_do_nothing.bind()).stop())))
	assert_push_error_count(0)
	_add_in_an_effect(func() -> void:
		var hp: ReactiveState = X.state(1)
		_world.add_child(Doer.new(func(_node: Node) -> void: X.effect(func() -> void: hp.value).stop())))
	assert_push_error("This effect has no owner")


func _do_nothing() -> void:
	pass


func test_new_nodes_that_change_the_tree_in_their_ready() -> void:
	var kinds: Dictionary[String, Callable] = {
		"nothing": func(_node: Node) -> void: pass,
		"adds a node": func(node: Node) -> void: node.add_child(Brute.new()),
		"adds a node that adds one": func(node: Node) -> void:
			node.add_child(Doer.new(func(inner: Node) -> void: inner.add_child(Brute.new()))),
		"adds a node in an effect": func(node: Node) -> void:
			X.effect(func() -> void: node.add_child(Brute.new()), node),
		"frees its children": func(node: Node) -> void:
			for child: Node in node.get_children(true):
				child.free(),
		"frees itself": func(node: Node) -> void: node.queue_free(),
		"waits": func(node: Node) -> void: await node.get_tree().process_frame,
	}
	for kind: String in kinds:
		for has_child: bool in [false, true]:
			var node: Node = Doer.new(kinds[kind])
			if has_child:
				node.add_child(Brute.new())
			var is_added: Array[bool] = [false]
			var effect: ReactiveEffect = _add_in_an_effect(func() -> void:
				if not is_added[0]:
					is_added[0] = true
					_world.add_child(node))
			_assert_goes_on("%s, %s" % [kind, has_child])
			effect.stop()
	await wait_process_frames(2)
	assert_engine_error_count(0)


func test_a_child_that_takes_its_parent_out_of_the_tree() -> void:
	var node: Node = autofree(Node.new())
	node.tree_entered.connect(func() -> void: _world.remove_child.call_deferred(node))
	node.add_child(Brute.new())
	_add_in_an_effect(func() -> void:
		if _runs == 1:
			_world.add_child(node))
	_assert_goes_on()
	await wait_process_frames(1)
	assert_false(node.is_inside_tree())
	_assert_goes_on()


## A state machine often waits for the node that it belongs to.
class Waiter extends Node:
	var hp: ReactiveState
	var how: String

	func _init(of: ReactiveState, by: String) -> void:
		hp = of
		how = by

	func _ready() -> void:
		var top: Node = get_parent().get_parent()
		if how == "await":
			await top.ready
			hp.value
		elif how == "signal":
			top.ready.connect(func() -> void: hp.value)
		else:
			hp.value


# Only the children that get ready before the new node does.
func test_children_that_wait_for_the_new_node() -> void:
	for how: String in ["await", "signal"]:
		var hp: ReactiveState = X.state(1)
		var effect: ReactiveEffect = _add_in_an_effect(func() -> void:
			var top: Node = Node.new()
			for i: int in 2:
				var middle: Node = Node.new()
				top.add_child(middle)
				middle.add_child(Waiter.new(hp, how))
			_world.add_child(top))
		var runs: int = _runs
		hp.value = 2
		assert_eq(_runs, runs, how)
		_assert_goes_on(how)
		effect.stop()


# Godot goes by the order in which they were added, and not by their places.
func test_children_that_were_moved_or_are_internal() -> void:
	for kind: String in ["moved", "internal"]:
		var hp: ReactiveState = X.state(1)
		var effect: ReactiveEffect = _add_in_an_effect(func() -> void:
			var top: Node = Node.new()
			var middle: Node = Node.new()
			middle.add_child(Waiter.new(hp, "now"))
			top.add_child(middle, false,
					Node.INTERNAL_MODE_FRONT if kind == "internal" else Node.INTERNAL_MODE_DISABLED)
			top.add_child(Node.new())
			top.move_child(top.get_child(-1), 0)
			_world.add_child(top))
		var runs: int = _runs
		hp.value = 2
		assert_eq(_runs, runs, kind)
		_assert_goes_on(kind)
		effect.stop()


func test_a_handler_that_moves_the_new_node_to_another_parent() -> void:
	var inbox: Node = Node.new()
	_world.add_child(inbox)
	var box: Node = Node.new()
	_world.add_child(box)
	inbox.child_entered_tree.connect(func(node: Node) -> void:
		inbox.remove_child(node)
		box.add_child(node))
	var brutes: Array[Brute] = []
	_add_in_an_effect(func() -> void:
		brutes.push_back(Brute.new())
		inbox.add_child(brutes.back()))
	_assert_goes_on()
	var runs: int = _runs
	brutes[0].hp.value = 1
	assert_eq(_runs, runs)
	assert_eq(inbox.child_entered_tree.get_connections().size(), 1)


# X.from runs effects as soon as a node of the group has entered the tree.
func test_a_new_node_that_makes_another_effect_add_one_next_to_it() -> void:
	var group: String = "brutes of this test"
	var brute: ReactiveDerived = X.from(group, func(node: Node) -> Node: return node, null)
	var marks: Array[int] = [0]
	X.effect(func() -> void:
		if brute.value != null:
			marks[0] += 1
			_world.add_child(Node.new()))
	var brutes: Array[Brute] = []
	_add_in_an_effect(func() -> void:
		brutes.push_back(Brute.new())
		brutes.back().add_to_group(group)
		_world.add_child(brutes.back()))
	brutes[0].hp.value = 1
	assert_eq(_runs, 1)
	assert_eq(marks[0], 1)
	_assert_goes_on()
	assert_engine_error_count(0)


# As a list does with the row that it was given as a template.
func test_a_child_that_is_taken_out_before_it_is_ready() -> void:
	var template: Node = autofree(Node.new())
	_add_in_an_effect(func() -> void:
		if _runs == 1:
			var list: Node = Node.new()
			list.add_child(template)
			list.add_child(Brute.new())
			list.tree_entered.connect(func() -> void: list.remove_child(template))
			_world.add_child(list)
		elif template.get_parent() == null:
			_world.add_child(template))
	_assert_goes_on()


# A room that counts its enemies must not count anything of xeno.
func test_a_new_node_sees_nothing_of_this() -> void:
	var changes: Array[int] = [0]
	_add_in_an_effect(func() -> void:
		_world.add_child(Doer.new(func(node: Node) -> void:
			assert_eq(node.get_child_count(true), 0)
			node.child_order_changed.connect(func() -> void: changes[0] += 1))))
	await wait_process_frames(2)
	assert_eq(changes[0], 0)


func test_a_node_that_comes_back_is_not_new() -> void:
	var brute: Brute = Brute.new()
	_world.add_child(brute)
	_add_in_an_effect(func() -> void:
		_world.remove_child(brute)
		_world.add_child(brute)
		_world.add_child(Node.new()))
	_assert_goes_on()
	assert_eq(brute.seen, [3])


# A node that comes back is ready, but Godot makes what is added to it on the way ready later.
func test_a_parent_that_is_on_its_way_back_into_the_tree() -> void:
	var room: Node = Node.new()
	_world.add_child(room)
	var brutes: Array[Brute] = []
	room.tree_entered.connect(func() -> void: _again.value += 1)
	_add_in_an_effect(func() -> void:
		brutes.push_back(Brute.new())
		room.add_child(brutes.back()))
	_world.remove_child(room)
	_world.add_child(room)
	assert_eq(brutes.size(), 2)
	_assert_goes_on()
	assert_eq(brutes[1].seen, [3])
	assert_eq(room.child_order_changed.get_connections().size(), 0)


func test_a_new_node_that_adds_others_next_to_it() -> void:
	var hp: ReactiveState = X.state(1)
	for is_in_effect: bool in [false, true]:
		var effect: ReactiveEffect = _add_in_an_effect(func() -> void:
			_world.add_child(Doer.new(func(node: Node) -> void:
				if is_in_effect:
					X.effect(func() -> void: node.get_parent().add_child(Brute.new()), node)
				else:
					node.get_parent().add_child(Node.new())
				hp.value)))
		var runs: int = _runs
		hp.value += 1
		assert_eq(_runs, runs)
		_assert_goes_on()
		effect.stop()
	assert_engine_error_count(0)
	assert_eq(_world.child_order_changed.get_connections().size(), 0)


func test_nothing_is_left_on_a_new_node() -> void:
	_add_in_an_effect(func() -> void:
		var node: Node = Node.new()
		node.add_child(Node.new())
		_world.add_child(node))
	await wait_process_frames(1)
	assert_eq(_everything_in(_world), 3)
	assert_eq(_world.child_entered_tree.get_connections().size(), 0)


func test_a_new_node_in_a_derived_value() -> void:
	# Not a good idea, but what it returns is still followed.
	var brute: Brute = Brute.new()
	var derived: ReactiveDerived = X.derived(func() -> int:
		if brute.get_parent() == null:
			_world.add_child(brute)
		return _again.value)
	X.effect(func() -> void: _runs = derived.value)
	_again.value = 5
	assert_eq(_runs, 5)
	brute.hp.value = 1
	assert_eq(brute.seen, [3, 1])

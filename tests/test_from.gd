extends ReactivityTest
## X.from().

const GROUP: StringName = &"xeno_test_player"


class Player extends Node:
	var health: ReactiveState = X.state(100)
	var late_group: StringName

	func _init(start: int = 100, group: StringName = &"") -> void:
		health.value = start
		if not group.is_empty():
			add_to_group(group)

	func _ready() -> void:
		if not late_group.is_empty():
			add_to_group(late_group)


## The example of the spec: takes what it needs, and has a rule of its own.
class Monster extends Node:
	var player_health: ReactiveDerived = X.from(
			GROUP, func(p: Player) -> int: return p.health.value, 100)
	var is_enraged: ReactiveDerived = X.derived(func() -> bool: return player_health.value < 30)
	var speed: float = 50.0

	func _ready() -> void:
		X.effect(func() -> void: speed = 120.0 if is_enraged.value else 50.0)


## Follows one node, which is set before it enters the tree, like an exported one.
class Bar extends Node:
	var player: Player
	@onready var health: ReactiveDerived = X.from(
			player, func(p: Player) -> int: return p.health.value, -1)


var _seen: Array = []
var _reads: Array[Player] = []
var _follower: ReactiveEffect


func before_each() -> void:
	super()
	_seen = []
	_reads = []
	_follower = null
	# As if no group had been used yet.
	if get_tree().node_added.is_connected(ReactiveFrom._on_node_added):
		get_tree().node_added.disconnect(ReactiveFrom._on_node_added)
	ReactiveFrom._groups.clear()


func after_each() -> void:
	super()
	for player: Node in get_tree().get_nodes_in_group(GROUP):
		player.free()


func _read(player: Player) -> int:
	_reads.push_back(player)
	return player.health.value


func _add_player(health: int = 100) -> Player:
	var player: Player = Player.new(health, GROUP)
	add_child(player)
	return player


# Follows the value of a group or a node, and returns it. Only the latest one is seen.
func _follow(who: Variant, fallback: Variant = -1) -> ReactiveDerived:
	if _follower != null:
		_follower.stop()
	_seen.clear()
	var value: ReactiveDerived = X.from(who, _read, fallback)
	_follower = X.effect(func() -> void: _seen.push_back(value.value))
	return value


func test_the_example_of_the_spec() -> void:
	var monster: Monster = Monster.new()
	add_child(monster)
	assert_eq(monster.speed, 50.0, "No player yet")
	var player: Player = _add_player(100)
	player.health.value = 20
	assert_eq(monster.speed, 120.0)
	player.free()
	assert_eq(monster.speed, 50.0, "The player is gone")
	_add_player(10)
	assert_eq(monster.speed, 120.0, "Another one took its place")
	monster.free()


# --- F1: a derived value ---------------------------------------------------


func test_it_is_read_only() -> void:
	_add_player(80)
	var value: ReactiveDerived = X.from(GROUP, _read, -1)
	assert_true(X.is_derived(value))
	value.value = 5
	assert_push_error("A derived value is read-only")
	assert_eq(value.value, 80)


func test_it_is_worked_out_when_it_is_read_and_then_cached() -> void:
	var player: Player = _add_player(80)
	var value: ReactiveDerived = X.from(GROUP, _read, -1)
	assert_eq(_reads.size(), 0, "Not before the first read")
	assert_eq(value.value, 80)
	assert_eq(value.value, 80)
	assert_eq(_reads.size(), 1)
	player.health.value = 70
	assert_eq(_reads.size(), 1, "Nobody asked yet")
	assert_eq(value.value, 70)
	assert_eq(_reads.size(), 2)


# --- F2: what it depends on ------------------------------------------------


func test_it_follows_what_read_reads() -> void:
	var player: Player = _add_player(80)
	_follow(GROUP)
	player.health.value = 70
	player.health.value = 70
	assert_eq(_seen, [80, 70])


func test_it_follows_whether_the_node_is_there() -> void:
	_follow(GROUP)
	var player: Player = _add_player(80)
	player.free()
	assert_eq(_seen, [-1, 80, -1])


func test_an_unchanged_result_updates_nothing() -> void:
	_follow(GROUP, 80)
	_add_player(80).free()
	assert_eq(_seen, [80])
	assert_eq(_reads.size(), 1)


# --- F3: the fallback ------------------------------------------------------


func test_without_a_node_read_is_not_called() -> void:
	var box: Array = []
	for who: Variant in [GROUP, "no such group", "", autofree(Player.new())]:
		assert_same(X.from(who, _read, box).value, box)
		assert_null(X.from(who, _read, null).value)
	assert_eq(_reads, [] as Array[Player])


# --- F4: leaving and entering the tree -------------------------------------


func test_a_node_is_gone_while_it_is_outside_the_tree() -> void:
	for is_group: bool in [true, false]:
		var player: Player = _add_player(80)
		_follow(GROUP if is_group else player)
		remove_child(player)
		player.health.value = 70
		add_child(player)
		player.health.value = 60
		player.free()
		assert_eq(_seen, [80, -1, 70, 60, -1])
		assert_eq(get_tree().get_nodes_in_group(GROUP).size(), 0)


func test_a_node_that_is_not_in_the_tree_yet() -> void:
	var player: Player = Player.new(80)
	_follow(player)
	add_child(player)
	assert_eq(_seen, [-1, 80])
	player.free()


func test_a_node_that_goes_with_its_parent() -> void:
	for is_group: bool in [true, false]:
		for how: String in ["free", "queue_free", "remove"]:
			var parent: Node = Node.new()
			var player: Player = Player.new(80, GROUP)
			parent.add_child(player)
			add_child(parent)
			_follow(GROUP if is_group else player)
			match how:
				"free":
					parent.free()
				"queue_free":
					parent.queue_free()
					await wait_process_frames(2)
				"remove":
					remove_child(parent)
			assert_eq(_seen, [80, -1], how)
			if how == "remove":
				parent.free()


func test_a_node_that_is_reparented() -> void:
	for is_group: bool in [true, false]:
		var other: Node = Node.new()
		add_child(other)
		var player: Player = _add_player(80)
		var value: ReactiveDerived = _follow(GROUP if is_group else player)
		player.reparent(other)
		assert_eq(value.value, 80)
		assert_eq(_seen.back(), 80)
		player.health.value = 70
		assert_eq(_seen.back(), 70)
		other.free()


func test_it_can_be_used_when_the_node_leaves_the_tree() -> void:
	# SceneTree.node_removed would be too early: the node is still there then.
	var player: Player = _add_player(80)
	var value: ReactiveDerived = X.from(GROUP, _read, -1)
	var n: Dictionary = {}
	X.effect(func() -> void:
		if value.value == -1:
			n.was_inside = player.is_inside_tree())
	player.free()
	assert_false(n.was_inside)


# --- F5: several nodes in a group ------------------------------------------


func test_it_takes_the_one_that_joined_first() -> void:
	_follow(GROUP)
	var first: Player = _add_player(1)
	var second: Player = Player.new(2, GROUP)
	add_child(second)
	move_child(second, 0)  # First in the tree, but not the first to join.
	_add_player(3)
	assert_eq(_seen, [-1, 1])
	assert_eq(_reads, [first] as Array[Player], "Another one that joins changes nothing")
	assert_eq(X.from(GROUP, _read, -1).value, 1)


func test_it_passes_over_nodes_that_wait_for_queue_free() -> void:
	var first: Player = _add_player(1)
	var value: ReactiveDerived = _follow(GROUP)
	first.queue_free()
	assert_eq(value.value, 1, "Nothing says so, and it is still there")
	_add_player(2)
	assert_eq(_seen, [1, 2], "Replaced in the same frame")
	await wait_process_frames(2)
	assert_eq(_seen, [1, 2])


func test_a_read_passes_over_nodes_that_wait_for_queue_free() -> void:
	var first: Player = _add_player(1)
	var second: Player = _add_player(2)
	assert_eq(X.from(GROUP, _read, -1).value, 1)
	first.queue_free()
	var late: ReactiveDerived = _follow(GROUP)
	assert_eq(late.value, 2)
	second.free()
	assert_eq(late.value, -1, "Only the one that waits is left")
	await wait_process_frames(2)
	assert_eq(_seen, [2, -1])


# --- F6: moving on ---------------------------------------------------------


func test_it_moves_on_to_the_next_one_and_then_to_the_fallback() -> void:
	var players: Array[Player] = [_add_player(1), _add_player(2), _add_player(3)]
	_follow(GROUP)
	players[1].free()
	assert_eq(_seen, [1], "Not the one it takes the value from")
	players[0].free()
	assert_eq(_seen, [1, 3])
	players[2].free()
	assert_eq(_seen, [1, 3, -1])


func test_one_that_comes_back_is_the_last() -> void:
	var first: Player = _add_player(1)
	_add_player(2)
	_follow(GROUP)
	remove_child(first)
	add_child(first)
	assert_eq(_seen, [1, 2])


func test_a_branch_with_several_goes_at_once() -> void:
	# Nodes leave in the opposite order, so the first to join is the first to leave here.
	_follow(GROUP)
	var branch: Node = Node.new()
	branch.add_child(Player.new(1))
	branch.add_child(Player.new(2, GROUP))
	(branch.get_child(0) as Player).late_group = GROUP
	add_child(branch)
	await get_tree().process_frame
	branch.free()
	assert_eq(_seen, [-1, 2, -1], "Not through the other one, which has left the tree as well")


# --- F7: joining late ------------------------------------------------------


func test_a_node_that_joins_in_ready_is_noticed_by_the_next_frame() -> void:
	_follow(GROUP)
	var player: Player = Player.new(80)
	player.late_group = GROUP
	add_child(player)
	await get_tree().process_frame
	assert_eq(_seen, [-1, 80])
	player.free()
	assert_eq(_seen, [-1, 80, -1])


func test_a_node_that_joins_in_ready_when_another_leaves_the_group() -> void:
	var first: Player = _add_player(1)
	_follow(GROUP)
	first.remove_from_group(GROUP)  # There are as many as before.
	var second: Player = Player.new(2)
	second.late_group = GROUP
	add_child(second)
	await get_tree().process_frame
	assert_eq(_seen, [1, 2])
	first.free()
	assert_eq(_seen, [1, 2])


func test_a_node_that_leaves_the_group_and_joins_again() -> void:
	var player: Player = _add_player(1)
	_follow(GROUP)
	for i: int in 3:
		player.remove_from_group(GROUP)
		add_child(autofree(Node.new()))  # Any node will do.
		await get_tree().process_frame
		assert_eq(_seen.back(), -1)
		player.add_to_group(GROUP)
		add_child(autofree(Node.new()))
		await get_tree().process_frame
		assert_eq(_seen.back(), 1)
	assert_eq(player.tree_exited.get_connections().size(), 1)
	player.free()
	assert_eq(_seen, [1, -1, 1, -1, 1, -1, 1, -1])
	assert_engine_error_count(0)


func test_a_node_is_not_counted_twice() -> void:
	# The group is used for the first time while the node is on its way in.
	var player: Player = Player.new(80, GROUP)
	player.tree_entered.connect(_follow.bind(GROUP), CONNECT_ONE_SHOT)
	add_child(player)
	await get_tree().process_frame
	player.free()
	assert_eq(_seen, [80, -1])
	assert_engine_error_count(0)


# --- F8: no node -----------------------------------------------------------


func test_no_node_is_an_error_that_mentions_onready() -> void:
	var freed: Node = Node.new()
	freed.free()
	for who: Variant in [null, freed, 5, RefCounted.new()]:
		var value: ReactiveDerived = X.from(who, _read, 7)
		assert_eq(value.value, 7)
	assert_push_error("given null. A variable that uses an exported node or a child has to be @onready.")
	for given: String in ["a freed object", "5", "<RefCounted"]:
		assert_push_error("given %s" % given)
	assert_push_error_count(4)


func test_an_exported_node_with_onready() -> void:
	var player: Player = _add_player(80)
	var bar: Bar = Bar.new()
	bar.player = player
	add_child(bar)
	assert_eq(bar.health.value, 80)
	player.health.value = 70
	assert_eq(bar.health.value, 70)
	player.free()
	assert_eq(bar.health.value, -1)
	bar.free()
	assert_push_error_count(0)


# --- F9: what is watched ---------------------------------------------------


func test_nothing_is_watched_until_a_group_is_read() -> void:
	var added: Signal = get_tree().node_added
	var before: int = added.get_connections().size()
	var player: Player = _add_player(80)
	assert_eq(X.from(player, _read, -1).value, 80)
	var value: ReactiveDerived = X.from(GROUP, _read, -1)
	assert_eq(added.get_connections().size(), before, "Only made, or used with a node")
	assert_eq(value.value, 80)
	assert_eq(added.get_connections().size(), before + 1)
	X.from("another group", _read, -1).value
	assert_eq(added.get_connections().size(), before + 1, "One for all groups")


# --- code of the game that runs in the middle ------------------------------


func test_an_effect_that_brings_back_the_player() -> void:
	var value: ReactiveDerived = _follow(GROUP)
	X.effect(func() -> void:
		if value.value == -1:
			X.untracked(_add_player.bind(_seen.size())))
	assert_eq(_seen, [-1, 1])
	for i: int in 2:
		get_tree().get_nodes_in_group(GROUP)[0].free()
	assert_eq(_seen, [-1, 1, -1, 3, -1, 5])
	assert_eq(value.value, 5)
	assert_engine_error_count(0)


func test_an_effect_that_frees_the_other_members() -> void:
	var value: ReactiveDerived = _follow(GROUP)
	var players: Array[Player] = [_add_player(1), _add_player(2), _add_player(3), _add_player(4)]
	X.effect(func() -> void:
		if value.value == 2:
			players[1].free()
			players[2].free())
	players[0].free()
	assert_eq(value.value, 4)
	assert_eq(_seen.back(), 4)
	assert_eq(ReactiveFrom._groups[GROUP]._members.size(), 1)
	assert_engine_error_count(0)


func test_an_effect_that_removes_the_node_that_has_just_joined() -> void:
	var other: ReactiveDerived = X.from("another group", _read, -1)
	var value: ReactiveDerived = X.from(GROUP, _read, -1)
	var holder: Node = add_child_autofree(Node.new())
	var player: Player = Player.new(80, GROUP)
	player.add_to_group("another group")
	X.effect(func() -> void:
		if other.value == 80:
			holder.remove_child(player))
	assert_eq(value.value, -1)
	holder.add_child(player)
	assert_false(player.is_inside_tree())
	assert_eq(value.value, -1)
	assert_eq(ReactiveFrom._groups[GROUP]._members.size(), 0, "It left before this group heard of it")
	add_child(player)
	assert_eq(value.value, 80)
	player.free()
	assert_eq(value.value, -1)
	assert_engine_error_count(0)


func test_an_effect_that_uses_another_group_for_the_first_time() -> void:
	var value: ReactiveDerived = X.from(GROUP, _read, -1)
	X.effect(func() -> void:
		if value.value == 80:
			_seen.push_back(X.from("another group", _read, -1).value))
	var player: Player = Player.new(80, GROUP)
	player.add_to_group("another group")
	add_child(player)
	assert_eq(_seen, [80])
	player.free()
	assert_engine_error_count(0)


# --- memory ----------------------------------------------------------------


func test_nothing_is_left_on_a_node_that_many_have_followed() -> void:
	var player: Player = _add_player(80)
	for i: int in 1000:
		var bar: Bar = Bar.new()
		bar.player = player
		add_child(bar)
		X.effect(func() -> void: bar.health.value, bar)
		if i == 0:
			assert_gt(player.tree_exited.get_connections().size(), 0)
		bar.free()
	assert_eq(player.tree_entered.get_connections().size(), 0)
	assert_eq(player.tree_exited.get_connections().size(), 0)
	assert_null(player.health.subs)
	player.free()


func test_what_follows_a_group_is_let_go_of() -> void:
	var player: Player = _add_player(80)
	var refs: Array[WeakRef] = []
	var make: Callable = func() -> void:
		var held: RefCounted = RefCounted.new()
		var value: ReactiveDerived = X.from(GROUP, func(p: Player) -> int:
			held.get_reference_count()
			return p.health.value, -1)
		assert_eq(value.value, 80)
		refs.push_back(weakref(value))
		refs.push_back(weakref(value.node))
		refs.push_back(weakref(held))
	X.set_active_sub(null)  # The scope of the test would depend on what is read here.
	make.call()
	X.set_active_sub(_scope)
	for i: int in refs.size():
		assert_null(refs[i].get_ref(), "object %d" % i)
	assert_null(player.health.subs)
	assert_eq(player.tree_exited.get_connections().size(), 1, "The group is still followed")


func test_an_effect_keeps_a_value_that_nothing_else_holds() -> void:
	var held: Array[ReactiveDerived] = [X.from(_add_player(80), _read, -1)]
	var effect: ReactiveEffect = X.effect(func() -> void:
		if not held.is_empty():
			_seen.push_back(held[0].value))
	get_tree().get_nodes_in_group(GROUP)[0].free()
	assert_eq(_seen, [80, -1])
	effect.stop()

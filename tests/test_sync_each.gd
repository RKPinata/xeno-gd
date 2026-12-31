extends ReactivityTest
## X.sync_each().


class Tower:
	var title: String
	var level: ReactiveState = X.state()  # Some tests sort by other things than numbers.
	var hidden: ReactiveState = X.state(false)

	func _init(tower_title: String, tower_level: Variant = 0) -> void:
		title = tower_title
		level.value = tower_level

	func _to_string() -> String:
		return title


## A panel that fills a container which is not its own.
class Screen extends Node:
	var items: ReactiveState
	var rows: Node

	func _ready() -> void:
		X.sync_each(items, rows, _build)

	func _build(item: Variant) -> Node:
		return Rows.row_of(item)


## A panel whose rows follow a state of the panel, with functions that use the panel.
class Shop extends Node:
	var items: ReactiveState
	var gold: ReactiveState = X.state(0)
	var seen: Array = []

	func _ready() -> void:
		X.sync_each(items, self, _build, _sort_key)

	func _build(item: Variant) -> Node:
		X.effect(func() -> void: seen.push_back([item, gold.value]))
		return Rows.row_of(item)

	func _sort_key(item: Variant) -> Variant:
		X.effect(func() -> void: seen.push_back(["key", item, gold.value]))
		return item


## Something with functions that can go away.
class Maker extends RefCounted:
	var list: ReactiveState

	func items() -> Array:
		return list.value

	func build(item: Variant) -> Node:
		return Rows.row_of(item)

	func sort_key(item: Variant) -> Variant:
		return item


## Here, because the classes above need it too.
class Rows:
	static func row_of(item: Variant) -> Node:
		var row: Node = Node.new()
		row.set_meta("item", item)
		return row


var _box: Node
var _list: ReactiveState
var _built: Array = []


func before_each() -> void:
	super()
	_box = Node.new()
	add_child(_box)
	_list = X.state([])
	_built = []


func after_each() -> void:
	super()
	if is_instance_valid(_box):
		_box.free()
	assert_null(_list.subs, "Nothing follows the list any more")


func _build(item: Variant) -> Node:
	_built.push_back(item)
	return Rows.row_of(item)


# As many as asked for, named a, b, c and so on.
func _towers(count: int) -> Array:
	return range(count).map(func(i: int) -> Tower: return Tower.new(char(97 + i)))


func _by_level(tower: Tower) -> Variant:
	return tower.level.value


# The rows that are not on their way out.
func _rows(box: Node = _box) -> Array[Node]:
	return box.get_children().filter(
			func(row: Node) -> bool: return not row.is_queued_for_deletion())


func _shown(box: Node = _box) -> Array:
	return _rows(box).map(func(row: Node) -> Variant: return row.get_meta("item"))


func _titles(box: Node = _box) -> String:
	return " ".join(_shown(box).map(str))


# Runs outside the scope of the test, like code in a game would.
func _at_root(fn: Callable) -> void:
	X.set_active_sub(null)
	fn.call()
	X.set_active_sub(_scope)


# --- the list --------------------------------------------------------------


func test_makes_a_row_for_each_item() -> void:
	_list.value = ["a", "b"]
	X.sync_each(_list, _box, _build)
	assert_eq(_shown(), ["a", "b"])


func test_keeps_the_rows_of_items_that_stay() -> void:
	_list.value = ["a", "b", "c", "d"]
	X.sync_each(_list, _box, _build)
	var rows: Array[Node] = _rows()
	_built.clear()
	_list.value = ["d", "x", "a", "c"]
	assert_eq(_shown(), ["d", "x", "a", "c"])
	assert_eq(_built, ["x"])
	assert_same(_rows()[0], rows[3])
	assert_same(_rows()[2], rows[0])
	assert_same(_rows()[3], rows[2])
	assert_true(rows[1].is_queued_for_deletion())


func test_source_can_be_a_derived_value_or_a_function() -> void:
	var limit: ReactiveState = X.state(2)
	var few: Callable = func() -> Array: return _list.value.slice(0, limit.value)
	var other: Node = Node.new()
	add_child_autofree(other)
	_list.value = [1, 2, 3]
	X.sync_each(X.derived(few), _box, _build)
	X.sync_each(few, other, _build)
	assert_eq(_shown(), [1, 2])
	assert_eq(_shown(other), [1, 2])
	limit.value = 3
	assert_eq(_shown(), [1, 2, 3])
	assert_eq(_shown(other), [1, 2, 3])


func test_mark_changed_picks_up_an_item_added_in_place() -> void:
	X.sync_each(_list, _box, _build)
	_list.value.append("a")
	assert_eq(_shown(), [])
	X.mark_changed(_list)
	assert_eq(_shown(), ["a"])


func test_null_is_an_empty_list() -> void:
	_list.value = ["a"]
	X.sync_each(_list, _box, _build)
	_list.value = null
	assert_eq(_shown(), [])
	assert_engine_error_count(0)


func test_packed_and_typed_arrays() -> void:
	_list.value = PackedStringArray(["a", "b"])
	X.sync_each(_list, _box, _build)
	var typed: Array[String] = ["b", "c"]
	_list.value = typed
	assert_eq(_shown(), ["b", "c"])
	assert_eq(_built, ["a", "b", "c"])


func test_items_are_told_apart_like_values_of_a_state() -> void:
	var sword: Dictionary = {title = "sword"}
	var twin: Dictionary = {title = "sword"}
	var items: Array = [1, 1.0, NAN, null, null, "a", "a", sword, twin, [1], [1], Vector2.ONE]
	_list.value = items
	X.sync_each(_list, _box, _build)
	var rows: Array[Node] = _rows()
	_built.clear()
	_list.value = [twin, sword] + items.slice(0, 7) + items.slice(9)
	assert_eq(_built, [])
	assert_same(_rows()[0], rows[8])
	assert_same(_rows()[1], rows[7])
	assert_same(_rows()[2], rows[0])
	assert_same(_rows()[3], rows[1])


func test_items_that_contain_themselves() -> void:
	var bag: Dictionary = {}
	bag.owner = {bag = bag}
	_list.value = [bag, {}]
	X.sync_each(_list, _box, _build)
	_list.value = [{}, bag]
	assert_true(is_same(_shown()[1], bag))  # Printing it goes round in circles.
	assert_eq(_built.size(), 3)
	bag.clear()


func test_a_batch_updates_once() -> void:
	X.sync_each(_list, _box, _build)
	X.batch(func() -> void:
		_list.value = ["a"]
		_list.value = ["b"])
	assert_eq(_built, ["b"])


# --- the rows --------------------------------------------------------------


func test_state_read_by_build_builds_only_that_row_again() -> void:
	var a: Tower = Tower.new("a")
	var b: Tower = Tower.new("b")
	_list.value = [a, b]
	X.sync_each(_list, _box, func(tower: Tower) -> Node:
		tower.level.value
		return _build(tower))
	_built.clear()
	a.level.value = 1
	assert_eq(_built, [a])
	assert_eq(_titles(), "a b")


func test_state_read_in_ready_does_not_build_the_row_again() -> void:
	var level: ReactiveState = X.state(1)
	_list.value = ["a"]
	X.sync_each(_list, _box, func(item: String) -> Node:
		var row: Node = _build(item)
		row.ready.connect(func() -> void: row.set_meta("level", level.value))
		return row)
	level.value = 2
	assert_eq(_built, ["a"])


func test_no_row_for_null_until_there_is_one() -> void:
	var b: Tower = Tower.new("b")
	_list.value = [Tower.new("a"), b, Tower.new("c")]
	b.hidden.value = true
	X.sync_each(_list, _box, func(tower: Tower) -> Node:
		return null if tower.hidden.value else _build(tower))
	assert_eq(_titles(), "a c")
	b.hidden.value = false
	assert_eq(_titles(), "a b c")


func test_what_build_creates_stops_with_its_row() -> void:
	var level: ReactiveState = X.state(1)
	var log: Array[String] = []
	_list.value = ["a", "b"]
	X.sync_each(_list, _box, func(item: String) -> Node:
		X.effect(func() -> Callable:
			log.push_back("%s %d" % [item, level.value])
			return func() -> void: log.push_back("end of %s" % item))
		return _build(item))
	log.clear()
	_list.value = ["b"]
	level.value = 2
	assert_eq(log, ["end of a", "end of b", "b 2"])


func test_what_build_creates_with_functions_of_the_panel_stops_with_its_row() -> void:
	var shop: Shop = Shop.new()
	shop.items = _list
	_list.value = ["a", "b"]
	_box.add_child(shop)
	_list.value = ["b"]
	shop.seen.clear()
	shop.gold.value = 1
	shop.seen.sort_custom(func(a: Array, b: Array) -> bool: return a.size() < b.size())
	assert_eq(shop.seen, [["b", 1], ["key", "b", 1]])


func test_effects_of_a_row_survive_changes_of_the_list() -> void:
	var level: ReactiveState = X.state(1)
	var seen: Array[int] = []
	_list.value = ["a"]
	X.sync_each(_list, _box, func(item: String) -> Node:
		var row: Node = _build(item)
		row.ready.connect(func() -> void:
			X.effect(func() -> void: seen.push_back(level.value), row))
		return row)
	_list.value = ["b", "a"]
	seen.clear()
	level.value = 2
	assert_eq(seen, [2, 2])


func test_a_row_that_was_taken_out_does_not_disturb_the_others() -> void:
	for sort_key: Callable in [Callable(), func(item: String) -> String: return item]:
		var hand: Node = Node.new()
		add_child(hand)
		for i: int in 5:  # So that its index there says nothing about its old place.
			hand.add_child(Rows.row_of("card"))
		_list.value = ["b", "c", "e"]
		var scope: ReactiveScope = X.sync_each(_list, _box, _build, sort_key)
		var row: Node = _rows()[1]
		row.reparent(hand)
		_list.value = ["b", "c", "d", "e"]
		assert_eq(_shown(), ["b", "d", "e"])
		assert_eq(_shown(hand).back(), "c")
		_list.value = ["e", "c", "d", "b"]
		assert_eq(_shown(), ["e", "d", "b"] if sort_key.is_null() else ["b", "d", "e"])
		_list.value = ["b", "d", "e"]
		assert_true(row.is_queued_for_deletion())
		scope.stop()
		await wait_process_frames(1)
		hand.free()
	assert_engine_error_count(0)


func test_a_row_that_was_taken_out_and_put_back() -> void:
	var hand: Node = Node.new()
	add_child_autofree(hand)
	_list.value = ["a", "b", "c"]
	X.sync_each(_list, _box, _build)
	var row: Node = _rows()[0]
	row.reparent(hand)
	row.reparent(_box)
	assert_eq(_shown(), ["b", "c", "a"], "Godot adds it at the end")
	_list.value = ["a", "c", "b"]
	assert_eq(_shown(), ["a", "c", "b"])


func test_a_row_that_the_game_frees() -> void:
	_list.value = ["a", "b", "c"]
	X.sync_each(_list, _box, _build)
	_rows()[1].free()
	_list.value = ["c", "b", "x", "a"]
	assert_eq(_shown(), ["c", "x", "a"])
	assert_engine_error_count(0)


func test_other_children_in_front_stay_there() -> void:
	var title: Node = Rows.row_of("title")
	_box.add_child(title)
	_list.value = ["a", "b"]
	X.sync_each(_list, _box, _build)
	_list.value = ["c", "b", "a"]
	assert_eq(_shown(), ["title", "c", "b", "a"])


# --- sorting ---------------------------------------------------------------


func test_sorts_and_moves_one_row() -> void:
	var a: Tower = Tower.new("a", 3)
	var b: Tower = Tower.new("b", 1)
	var c: Tower = Tower.new("c", 2)
	_list.value = [a, b, c]
	X.sync_each(_list, _box, _build, _by_level)
	assert_eq(_titles(), "b c a")
	var rows: Array[Node] = _rows()
	b.level.value = 5
	assert_eq(_titles(), "c a b")
	assert_same(_rows()[2], rows[0])
	assert_eq(_built.size(), 3)


func test_equal_keys_follow_the_list() -> void:
	var towers: Array = _towers(4)
	_list.value = towers
	X.sync_each(_list, _box, _build, _by_level)
	assert_eq(_titles(), "a b c d")
	towers[1].level.value = 1
	towers[1].level.value = 0
	assert_eq(_titles(), "a b c d")
	_list.value = [towers[3], towers[1], towers[0]]
	assert_eq(_titles(), "d b a")
	assert_eq(_built.size(), 4)


func test_rows_that_are_in_order_are_not_moved() -> void:
	var changes: Array[int] = [0]
	_box.child_order_changed.connect(func() -> void: changes[0] += 1)
	_list.value = [Tower.new("a", 3), Tower.new("b", 1), Tower.new("c", 2), Tower.new("d", 0)]
	X.sync_each(_list, _box, _build, _by_level)
	assert_eq(_titles(), "d b c a")
	assert_eq(changes[0], 4, "Once for each row that came")
	_list.value[0].level.value = 4
	assert_eq(changes[0], 4)


# Godot refuses to move children while their parent enters the tree.
func test_ready_that_changes_a_key_but_not_the_order() -> void:
	var box: Node = Node.new()
	_list.value = _towers(3)
	X.sync_each(_list, box, func(tower: Tower) -> Node:
		var row: Node = _build(tower)
		row.ready.connect(func() -> void: tower.level.value -= 0.5)
		return row, _by_level)
	_list.value[0].level.value = -1
	add_child_autofree(box)
	assert_eq(_titles(box), "a b c")
	assert_engine_error_count(0)


func test_keys_of_every_kind() -> void:
	var kinds: Dictionary[String, Array] = {
		"numbers": [0.5, 1, 1.5, 2],
		"numbers in arrays": [[0.5, "z"], [1, "a"], [1.0, "b"], [2, "a"]],
		"names": [&"amy", &"bob", &"kim", &"zed"],
		"names in arrays": [[&"amy"], ["bob"], [&"kim"], ["zed"]],
		"packed arrays": ["0.5".split("."), "1.2".split("."), "1.9".split("."), "2.0".split(".")],
		"nothing first": [null, 1, 2, 3],
		"not a number first": [NAN, 1.0, 2.0, 3.0],
		"no before yes": [false, true],
	}
	for kind: String in kinds:
		var keys: Array = kinds[kind]
		var towers: Array = range(keys.size()).map(
				func(i: int) -> Tower: return Tower.new(str(i), keys[i]))
		_list.value = [2, 0, 3, 1].filter(func(i: int) -> bool: return i < keys.size()).map(
				func(i: int) -> Tower: return towers[i])
		var scope: ReactiveScope = X.sync_each(_list, _box, _build, _by_level)
		assert_eq(_titles(), " ".join(range(keys.size()).map(str)), kind)
		scope.stop()
	assert_engine_error_count(0)


func test_sorting_by_something_else() -> void:
	var by_title: ReactiveState = X.state(false)
	_list.value = [Tower.new("b", 1), Tower.new("a", 2), Tower.new("c", 0)]
	X.sync_each(_list, _box, _build, func(tower: Tower) -> Variant:
		return tower.title if by_title.value else tower.level.value)
	assert_eq(_titles(), "c b a")
	by_title.value = true
	assert_eq(_titles(), "a b c")
	assert_eq(_built.size(), 3)
	assert_engine_error_count(0)


func test_a_key_that_is_an_array_changed_in_place() -> void:
	var a: Tower = Tower.new("a", [1])
	var b: Tower = Tower.new("b", [2])
	_list.value = [a, b]
	X.sync_each(_list, _box, _build, _by_level)
	a.level.value[0] = 3
	X.mark_changed(a.level)
	assert_eq(_titles(), "b a")


func test_a_key_that_cannot_be_sorted_is_reported() -> void:
	_list.value = [Tower.new("a", 2)]
	X.sync_each(_list, _box, _build, func(tower: Tower) -> Variant: return tower.level)
	assert_push_error("X.sync_each cannot sort by <ReactiveState: 2>.")
	assert_eq(_titles(), "a")


func test_other_keys_that_cannot_be_sorted() -> void:
	for key: Variant in [{hp = 1}, _build, _box.ready]:
		_list.value = [Tower.new("a", key), Tower.new("b", 1)]
		var scope: ReactiveScope = X.sync_each(_list, _box, _build, _by_level)
		assert_eq(_titles(), "a b")
		scope.stop()
	assert_push_error_count(3)


func test_a_sort_key_that_cannot_be_called_with_the_item() -> void:
	_list.value = ["b", 1, "a"]
	X.sync_each(_list, _box, _build, func(item: String) -> String: return item)
	assert_eq(_shown(), [1, "a", "b"])
	assert_engine_error("Cannot convert argument 1 from int to String")


func test_an_error_in_a_sort_key_leaves_the_other_rows_in_order() -> void:
	var b: Tower = Tower.new("b", {hp = 2})
	_list.value = [Tower.new("c", {hp = 3}), b, Tower.new("a", {hp = 1})]
	X.sync_each(_list, _box, _build, func(tower: Tower) -> Variant: return tower.level.value.hp)
	b.level.value = null
	assert_eq(_titles(), "b a c")
	b.level.value = {hp = 4}
	assert_eq(_titles(), "a c b")
	assert_engine_error_count(1)


# --- lifetime --------------------------------------------------------------


func test_stopping_frees_the_rows() -> void:
	_list.value = ["a", "b"]
	var scope: ReactiveScope = X.sync_each(_list, _box, _build)
	scope.stop()
	scope.stop()
	assert_eq(_shown(), [])
	_list.value = ["c"]
	assert_eq(_shown(), [])


func test_stops_when_the_container_is_freed() -> void:
	_at_root(func() -> void:
		var scope: ReactiveScope = X.sync_each(_list, _box, _build)
		_box.free()
		assert_false(scope.active)
		assert_null(_list.subs))
	_list.value = ["a"]
	assert_eq(_built, [])


func test_stops_with_what_is_running() -> void:
	var tab: ReactiveState = X.state(0)
	_list.value = ["a", "b"]
	var outer: ReactiveEffect = X.effect(func() -> void:
		var is_all: bool = tab.value == 0
		X.sync_each(func() -> Array: return _list.value if is_all else ["c"], _box, _build))
	tab.value = 1
	assert_eq(_shown(), ["c"])
	outer.stop()
	assert_eq(_shown(), [])


func test_a_freed_container_stops_it_inside_a_scope_too() -> void:
	X.sync_each(_list, _box, _build)
	_box.free()
	_list.value = ["a"]
	assert_eq(_built, [])
	assert_engine_error_count(0)


func test_a_scope_forgets_the_lists_that_ended_before_it() -> void:
	for i: int in 3:
		X.sync_each(_list, _box, _build).stop()
	assert_null(_scope.deps)


func test_stops_with_the_node_that_builds_the_rows() -> void:
	_list.value = ["a", "b"]
	_at_root(func() -> void:
		for i: int in 2:
			var screen: Screen = Screen.new()
			screen.items = _list
			screen.rows = _box
			add_child(screen)
			assert_eq(_shown(), ["a", "b"])
			screen.free()
			assert_eq(_shown(), []))


func test_stops_when_the_object_of_a_function_is_gone() -> void:
	for gone: String in ["source", "build", "sort_key"]:
		var maker: Maker = Maker.new()
		maker.list = _list
		var source: Variant = _list
		if gone == "source":
			source = maker.items
		_list.value = [1]
		var scope: ReactiveScope = X.sync_each(
				source, _box, maker.build if gone == "build" else _build,
				maker.sort_key if gone == "sort_key" else Callable())
		assert_eq(_shown(), [1], gone)
		source = null
		maker = null
		_list.value = [1, 2]
		assert_false(scope.active, gone)
		assert_eq(_shown(), [], gone)
	assert_engine_error_count(0)


func test_a_list_in_a_row_stops_with_the_row() -> void:
	var inner: ReactiveState = X.state(["x"])
	_list.value = ["a", "b"]
	X.sync_each(_list, _box, func(item: String) -> Node:
		var row: Node = _build(item)
		X.sync_each(inner, row, _build)
		return row)
	inner.value = ["y"]
	assert_eq(_shown(_rows()[1]), ["y"])
	_list.value = ["b"]
	_built.clear()
	inner.value = ["y", "z"]
	assert_eq(_built, ["z"])


func test_nothing_is_left_after_many_changes() -> void:
	var before: int = Performance.get_monitor(Performance.OBJECT_COUNT)
	for i: int in 20:
		var box: Node = Node.new()
		X.sync_each(_list, box, Rows.row_of, func(item: int) -> int: return -item)
		for size: int in [3, 0, 7, 5]:
			_list.value = range(size)
		box.free()
	await wait_process_frames(2)
	assert_almost_eq(Performance.get_monitor(Performance.OBJECT_COUNT), before, 5)


# --- changes in the middle of a change -------------------------------------


func test_ready_of_a_row_that_rebuilds_another() -> void:
	var a: Tower = Tower.new("a")
	var b: Tower = Tower.new("b")
	var c: Tower = Tower.new("c")
	_list.value = [a, c]
	X.sync_each(_list, _box, func(tower: Tower) -> Node:
		tower.level.value
		var row: Node = _build(tower)
		if tower == b:
			row.ready.connect(func() -> void: a.level.value += 1)
		return row)
	_list.value = [a, b, c]
	assert_eq(_titles(), "a b c")


func test_a_cleanup_that_rebuilds_another_row() -> void:
	var towers: Array = _towers(4)
	_list.value = towers
	X.sync_each(_list, _box, func(tower: Tower) -> Variant:
		tower.level.value
		if tower == towers[0]:
			X.effect(func() -> Callable: return func() -> void: towers[3].level.value += 1)
		return _build(tower))
	_list.value = [towers[2], towers[1], towers[3]]
	assert_eq(_titles(), "c b d")


func test_a_sort_key_that_removes_its_own_item() -> void:
	var b: Tower = Tower.new("b", 1)
	var towers: Array = [Tower.new("a", 0), b, Tower.new("c", 2)]
	_list.value = towers
	X.sync_each(_list, _box, _build, func(tower: Tower) -> int:
		if tower.level.value > 8:
			_list.value = _list.value.filter(func(other: Tower) -> bool: return other != tower)
		return tower.level.value)
	b.level.value = 9
	assert_eq(_titles(), "a c")
	towers[0].level.value = 3
	assert_eq(_titles(), "c a")


func test_stopping_in_the_middle_is_quiet() -> void:
	for where: String in ["build", "sort_key", "ready", "cleanup"]:
		var lists: Array[ReactiveScope] = []
		var stop: Callable = func(at: String) -> void:
			if at == where and not lists.is_empty():
				lists[0].stop()
		_list.value = [0]
		lists.assign([X.sync_each(_list, _box, func(item: int) -> Node:
			stop.call("build")
			X.effect(func() -> Callable: return stop.bind("cleanup"))
			var row: Node = _build(item)
			row.ready.connect(stop.bind("ready"))
			return row, func(item: int) -> int:
				stop.call("sort_key")
				return item)])
		_list.value = [1, 2, 3]
		assert_false(lists[0].active, where)
		assert_eq(_shown(), [], where)
	await wait_process_frames(1)
	assert_eq(_box.get_child_count(), 0)
	assert_no_new_orphans()
	assert_engine_error_count(0)
	assert_push_warning_count(0)


func test_a_cleanup_that_changes_the_list_on_stop() -> void:
	_list.value = ["a", "b"]
	var scope: ReactiveScope = X.sync_each(_list, _box, func(item: String) -> Node:
		X.effect(func() -> Callable: return func() -> void: _list.value = ["c"])
		return _build(item))
	scope.stop()
	assert_eq(_built, ["a", "b"])
	assert_eq(_shown(), [])


func test_a_cleanup_that_sorts_another_row_that_left() -> void:
	var towers: Array = _towers(5)
	_list.value = towers
	X.sync_each(_list, _box, func(tower: Tower) -> Node:
		if tower == towers[0]:
			X.effect(func() -> Callable: return func() -> void: towers[1].level.value = 1)
		return _build(tower), _by_level)
	_list.value = [towers[2], towers[3], towers[4]]
	_list.value = [towers[4], towers[3], towers[2]]
	towers[2].level.value = -1
	towers[3].level.value = 2
	assert_eq(_titles(), "c e d")


func test_a_build_that_removes_its_own_item() -> void:
	var a: Tower = Tower.new("a")
	var b: Tower = Tower.new("b")
	var hero: Node = Rows.row_of("hero")
	add_child_autofree(hero)
	for is_own_row: bool in [true, false]:
		a.level.value = 0
		_list.value = [a, b]
		var scope: ReactiveScope = X.sync_each(_list, _box, func(tower: Tower) -> Node:
			if tower.level.value == 1:
				_list.value = [b]
				return Rows.row_of(tower) if is_own_row else hero
			return Rows.row_of(tower), _by_level)
		a.level.value = 1
		assert_eq(_titles(), "b")
		scope.stop()
	await wait_process_frames(1)
	assert_true(is_instance_valid(hero), "It is not ours to free")
	assert_no_new_orphans()
	assert_engine_error_count(0)


func test_a_container_that_is_freed_while_its_rows_are_made() -> void:
	for where: String in ["build", "build of no row", "sort_key", "cleanup"]:
		var box: Array[Node] = [Node.new()]
		add_child(box[0])
		var is_on: Array[bool] = [false]
		var free_at: Callable = func(at: String) -> void:
			if at == where and is_on[0]:
				is_on[0] = false
				box[0].free()
		_list.value = [0]
		var scope: ReactiveScope = X.sync_each(_list, box[0], func(_item: int) -> Node:
			X.effect(func() -> Callable: return free_at.bind("cleanup"))
			free_at.call("build")
			free_at.call("build of no row")
			return null if where == "build of no row" else Node.new(), func(item: int) -> int:
				free_at.call("sort_key")
				return item)
		is_on[0] = true
		_list.value = [1, 2, 3]
		assert_false(scope.active, where)
	await wait_process_frames(1)
	assert_no_new_orphans()
	assert_engine_error_count(0)


func test_a_derived_list_that_its_new_rows_change_goes_on() -> void:
	_list.value = [1, 2]
	var all: ReactiveDerived = X.derived(func() -> Array: return _list.value)
	X.sync_each(all, _box, func(item: int) -> Node:
		if item < 3:
			_list.value += [item * 10]
		return _build(item))
	for item: int in [98, 99]:
		_list.value += [item]
		assert_eq(_shown(), _list.value)


# --- mistakes --------------------------------------------------------------


func test_no_container() -> void:
	var scope: ReactiveScope = X.sync_each(_list, null, _build)
	assert_push_error("X.sync_each needs a node")
	assert_false(scope.active)


func test_functions_that_do_not_exist() -> void:
	assert_false(X.sync_each(_list, _box, Callable(self, "_no_such_function")).active)
	assert_false(X.sync_each(_list, _box, _build, Callable(self, "_no_such_function")).active)
	assert_false(X.sync_each(Callable(self, "_no_such_function"), _box, _build).active)
	assert_push_error_count(3)


func test_a_build_that_adds_the_row_itself() -> void:
	_list.value = ["a"]
	X.sync_each(_list, _box, func(item: String) -> void: _box.add_child(_build(item)))
	assert_push_error("has to return the row, not add it")


func test_no_row_while_another_one_is_made_is_no_mistake() -> void:
	var a: Tower = Tower.new("a")
	var b: Tower = Tower.new("b")
	_list.value = [a, b]
	X.sync_each(_list, _box, func(tower: Tower) -> Node:
		if tower.level.value == 1 and tower == b:
			a.level.value = 1  # Builds the row of a again.
			return null
		return _build(tower))
	b.level.value = 1
	assert_eq(_titles(), "a")
	assert_push_error_count(0)


func test_a_build_that_returns_something_else() -> void:
	_list.value = ["a"]
	X.sync_each(_list, _box, func(item: String) -> String: return item)
	assert_push_error("has to return a node")


func test_a_build_that_returns_a_node_from_elsewhere() -> void:
	var world: Node = Node.new()
	add_child_autofree(world)
	var hero: Node = Node.new()
	world.add_child(hero)
	_list.value = ["hero"]
	X.sync_each(_list, _box, func(_item: String) -> Node: return hero)
	_list.value = []
	assert_false(hero.is_queued_for_deletion())
	assert_engine_error("already has a parent")


func test_a_container_that_is_busy() -> void:
	var box: Node = Node.new()
	var child: Node = Node.new()
	box.add_child(child)
	_list.value = ["a"]
	child.ready.connect(func() -> void: X.sync_each(_list, box, _build))
	add_child(box)
	assert_engine_error("Parent node is busy")
	box.free()
	await wait_process_frames(1)
	assert_no_new_orphans()


# --- random programs -------------------------------------------------------


# Compares the rows with a simple model after every step. Rows of items that stay
# must be the same nodes as before.
func test_random_lists() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	for program: int in 60:
		random.seed = program
		var is_sorted: bool = program % 2 == 0
		var pool: Array = _towers(8)
		_list.value = []
		var scope: ReactiveScope = X.sync_each(_list, _box, func(tower: Tower) -> Node:
			return null if tower.hidden.value else _build(tower),
			_by_level if is_sorted else Callable())
		for step: int in 25:
			var before: Dictionary = {}
			for row: Node in _rows():
				before[row.get_meta("item")] = row
			var tower: Tower = pool[random.randi() % pool.size()]
			match random.randi() % 4:
				0:
					var next: Array = pool.duplicate()
					for i: int in next.size():
						next.push_back(next.pop_at(random.randi() % (next.size() - i)))
					_list.value = next.slice(random.randi() % next.size())
				1:
					_list.value = _list.value.filter(func(other: Tower) -> bool: return other != tower)
				2:
					tower.level.value = random.randi() % 4
				3:
					tower.hidden.value = not tower.hidden.value
			var want: Array = _list.value.filter(
					func(other: Tower) -> bool: return not other.hidden.value)
			if is_sorted:
				var places: Array = want.duplicate()
				want.sort_custom(func(a: Tower, b: Tower) -> bool:
					return [a.level.value, places.find(a)] < [b.level.value, places.find(b)])
			var is_right: bool = _shown() == want
			for row: Node in _rows():
				is_right = is_right and before.get(row.get_meta("item"), row) == row
			if not is_right:
				fail_test("Program %d, step %d: %s, not %s" % [program, step, _titles(), want])
				return
		scope.stop()
	pass_test("Every step was right")

extends ReactivityTest
## X.each().


class Tower:
	var title: String
	var level: ReactiveState = X.state(0)
	var hidden: ReactiveState = X.state(false)

	func _init(tower_title: String, tower_level: int = 0) -> void:
		title = tower_title
		level.value = tower_level

	func _to_string() -> String:
		return title


## A panel that fills a container which is not its own.
class Screen extends Node:
	var items: ReactiveState
	var rows: Node

	func _ready() -> void:
		X.each(items, rows, _make)

	func _make(item: Variant) -> Node:
		return Rows.row_of(item)


## A panel whose rows follow a state of the panel, with functions that use the panel.
class Shop extends Node:
	var items: ReactiveState
	var gold: ReactiveState = X.state(0)
	var seen: Array = []

	func _ready() -> void:
		X.each(items, self, _make)

	func _make(item: Variant) -> Node:
		X.effect(func() -> void: seen.push_back([item, gold.value]))
		return Rows.row_of(item)


## Something with functions that can go away.
class Maker extends RefCounted:
	var list: ReactiveState

	func items() -> Array:
		return list.value

	func make(item: Variant) -> Node:
		return Rows.row_of(item)


## Here, because the classes above need it too.
class Rows:
	static func row_of(item: Variant) -> Node:
		var row: Node = Node.new()
		row.set_meta("item", item)
		return row


var _box: Node
var _list: ReactiveState
var _made: Array = []


func before_each() -> void:
	super()
	_box = Node.new()
	add_child(_box)
	_list = X.state([])
	_made = []


func after_each() -> void:
	super()
	if is_instance_valid(_box):
		_box.free()
	assert_null(_list.subs, "Nothing follows the list any more")


func _make(item: Variant) -> Node:
	_made.push_back(item)
	return Rows.row_of(item)


# As many as asked for, named a, b, c and so on.
func _towers(count: int) -> Array:
	return range(count).map(func(i: int) -> Tower: return Tower.new(char(97 + i)))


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
	X.each(_list, _box, _make)
	assert_eq(_shown(), ["a", "b"])


func test_keeps_the_rows_of_items_that_stay() -> void:
	_list.value = ["a", "b", "c", "d"]
	X.each(_list, _box, _make)
	var rows: Array[Node] = _rows()
	_made.clear()
	_list.value = ["d", "x", "a", "c"]
	assert_eq(_shown(), ["d", "x", "a", "c"])
	assert_eq(_made, ["x"])
	assert_same(_rows()[0], rows[3])
	assert_same(_rows()[2], rows[0])
	assert_same(_rows()[3], rows[2])
	assert_true(rows[1].is_queued_for_deletion())


func test_source_can_be_a_derived_value_or_a_function() -> void:
	var limit: ReactiveState = X.state(2)
	var few: Callable = func() -> Array: return _list.value.slice(0, limit.value)
	var other: Node = Node.new()
	add_child(other)
	_list.value = [1, 2, 3]
	X.each(X.derived(few), _box, _make)
	X.each(few, other, _make)
	assert_eq(_shown(), [1, 2])
	assert_eq(_shown(other), [1, 2])
	limit.value = 3
	assert_eq(_shown(), [1, 2, 3])
	assert_eq(_shown(other), [1, 2, 3])
	other.free()


func test_mark_changed_picks_up_an_item_added_in_place() -> void:
	X.each(_list, _box, _make)
	_list.value.append("a")
	assert_eq(_shown(), [])
	X.mark_changed(_list)
	assert_eq(_shown(), ["a"])


func test_null_is_an_empty_list() -> void:
	_list.value = ["a"]
	X.each(_list, _box, _make)
	_list.value = null
	assert_eq(_shown(), [])
	assert_engine_error_count(0)


func test_packed_and_typed_arrays() -> void:
	_list.value = PackedStringArray(["a", "b"])
	X.each(_list, _box, _make)
	var typed: Array[String] = ["b", "c"]
	_list.value = typed
	assert_eq(_shown(), ["b", "c"])
	assert_eq(_made, ["a", "b", "c"])


func test_items_are_told_apart_like_values_of_a_state() -> void:
	var sword: Dictionary = {title = "sword"}
	var twin: Dictionary = {title = "sword"}
	var items: Array = [1, 1.0, NAN, null, null, "a", "a", sword, twin, [1], [1], Vector2.ONE]
	_list.value = items
	X.each(_list, _box, _make)
	var rows: Array[Node] = _rows()
	_made.clear()
	_list.value = [twin, sword] + items.slice(0, 7) + items.slice(9)
	assert_eq(_made, [])
	assert_same(_rows()[0], rows[8])
	assert_same(_rows()[1], rows[7])
	assert_same(_rows()[2], rows[0])
	assert_same(_rows()[3], rows[1])


func test_items_that_contain_themselves() -> void:
	var bag: Dictionary = {}
	bag.owner = {bag = bag}
	_list.value = [bag, {}]
	X.each(_list, _box, _make)
	_list.value = [{}, bag]
	assert_true(is_same(_shown()[1], bag))  # Printing it goes round in circles.
	assert_eq(_made.size(), 3)
	bag.clear()


func test_a_batch_updates_once() -> void:
	X.each(_list, _box, _make)
	X.batch(func() -> void:
		_list.value = ["a"]
		_list.value = ["b"])
	assert_eq(_made, ["b"])


# --- the rows --------------------------------------------------------------


func test_state_read_by_make_does_not_make_the_row_again() -> void:
	var level: ReactiveState = X.state(1)
	var looks: Array[int] = [0]
	_list.value = ["a", "b"]
	X.each(func() -> Array:
		looks[0] += 1
		return _list.value, _box, func(item: String) -> Node:
			level.value
			var row: Node = _make(item)
			row.ready.connect(func() -> void: row.set_meta("level", level.value))
			return row)
	looks[0] = 0
	level.value = 2
	assert_eq(_made, ["a", "b"])
	assert_eq(looks[0], 0)


# The panel of the list may be a row itself, or be made in an effect.
func test_state_read_by_make_does_not_run_what_is_around_the_list() -> void:
	var level: ReactiveState = X.state(1)
	var runs: Array[int] = [0]
	_list.value = ["a"]
	X.effect(func() -> void:
		runs[0] += 1
		if runs[0] == 1:
			X.each(_list, _box, func(item: String) -> Node:
				level.value
				return _make(item)))
	level.value = 2
	_list.value = ["a", "b"]
	assert_eq(runs[0], 1)
	assert_eq(_shown(), ["a", "b"])


func test_what_make_creates_stops_with_its_row() -> void:
	var level: ReactiveState = X.state(1)
	var log: Array[String] = []
	_list.value = ["a", "b"]
	X.each(_list, _box, func(item: String) -> Node:
		X.effect(func() -> Callable:
			log.push_back("%s %d" % [item, level.value])
			return func() -> void: log.push_back("end of %s" % item))
		return _make(item))
	log.clear()
	_list.value = ["b"]
	level.value = 2
	assert_eq(log, ["end of a", "end of b", "b 2"])


func test_what_make_creates_with_functions_of_the_panel_stops_with_its_row() -> void:
	var shop: Shop = Shop.new()
	shop.items = _list
	_list.value = ["a", "b"]
	_box.add_child(shop)
	_list.value = ["b"]
	shop.seen.clear()
	shop.gold.value = 1
	assert_eq(shop.seen, [["b", 1]])


func test_effects_of_a_row_survive_changes_of_the_list() -> void:
	var level: ReactiveState = X.state(1)
	var seen: Array[int] = []
	_list.value = ["a"]
	X.each(_list, _box, func(item: String) -> Node:
		var row: Node = _make(item)
		row.ready.connect(func() -> void:
			X.effect(func() -> void: seen.push_back(level.value), row))
		return row)
	_list.value = ["b", "a"]
	seen.clear()
	level.value = 2
	assert_eq(seen, [2, 2])


func test_a_row_that_was_taken_out_does_not_disturb_the_others() -> void:
	var hand: Node = Node.new()
	add_child(hand)
	for i: int in 5:  # So that its index there says nothing about its old place.
		hand.add_child(Rows.row_of("card"))
	_list.value = ["b", "c", "e"]
	X.each(_list, _box, _make)
	var row: Node = _rows()[1]
	row.reparent(hand)
	_list.value = ["b", "c", "d", "e"]
	assert_eq(_shown(), ["b", "d", "e"])
	assert_eq(_shown(hand).back(), "c")
	_list.value = ["e", "c", "d", "b"]
	assert_eq(_shown(), ["e", "d", "b"])
	_list.value = ["b", "d", "e"]
	assert_true(row.is_queued_for_deletion())
	hand.free()
	assert_engine_error_count(0)


func test_a_row_that_was_taken_out_and_put_back() -> void:
	var hand: Node = Node.new()
	add_child_autofree(hand)
	_list.value = ["a", "b", "c"]
	X.each(_list, _box, _make)
	var row: Node = _rows()[0]
	row.reparent(hand)
	row.reparent(_box)
	assert_eq(_shown(), ["b", "c", "a"], "Godot adds it at the end")
	_list.value = ["a", "c", "b"]
	assert_eq(_shown(), ["a", "c", "b"])


func test_a_row_that_the_game_frees() -> void:
	_list.value = ["a", "b", "c"]
	X.each(_list, _box, _make)
	_rows()[1].free()
	_list.value = ["c", "b", "x", "a"]
	assert_eq(_shown(), ["c", "x", "a"])
	assert_engine_error_count(0)


func test_other_children_in_front_stay_there() -> void:
	var title: Node = Rows.row_of("title")
	_box.add_child(title)
	_list.value = ["a", "b"]
	X.each(_list, _box, _make)
	_list.value = ["c", "b", "a"]
	assert_eq(_shown(), ["title", "c", "b", "a"])


func test_rows_that_are_in_order_are_not_moved() -> void:
	var changes: Array[int] = [0]
	_box.child_order_changed.connect(func() -> void: changes[0] += 1)
	_list.value = ["a", "b", "c"]
	X.each(_list, _box, _make)
	assert_eq(changes[0], 3, "Once for each row that came")
	_list.value = ["a", "b", "c"]
	assert_eq(changes[0], 3)


func test_a_sorted_list_moves_one_row() -> void:
	var a: Tower = Tower.new("a", 3)
	var b: Tower = Tower.new("b", 1)
	var c: Tower = Tower.new("c", 2)
	_list.value = [a, b, c]
	var sorted: ReactiveDerived = X.derived(func() -> Array:
		var towers: Array = _list.value.duplicate()
		towers.sort_custom(func(x: Tower, y: Tower) -> bool: return x.level.value < y.level.value)
		return towers)
	X.each(sorted, _box, _make)
	assert_eq(_titles(), "b c a")
	var rows: Array[Node] = _rows()
	b.level.value = 5
	assert_eq(_titles(), "c a b")
	assert_same(_rows()[2], rows[0])
	assert_eq(_made.size(), 3)


func test_a_row_that_goes_up_or_down_is_the_only_one_that_moves() -> void:
	var moves: Array[int] = [0]
	_box.add_child(Rows.row_of("title"))
	var items: Array = range(20)
	_list.value = items
	X.each(_list, _box, _make)
	_box.add_child(Rows.row_of("footer"))
	_box.child_order_changed.connect(func() -> void: moves[0] += 1)
	for places: Array in [[19, 0], [0, 19], [12, 4], [4, 12], [7, 8], [8, 7]]:
		moves[0] = 0
		items = items.duplicate()
		items.insert(places[1], items.pop_at(places[0]))
		_list.value = items
		assert_eq(_shown(), ["title"] + items + ["footer"])
		assert_eq(moves[0], 1, str(places))


func test_a_function_may_add_the_row_itself() -> void:
	_list.value = ["a", "b"]
	X.each(_list, _box, func(item: String) -> Node:
		var row: Node = _make(item)
		_box.add_child(row)
		return row)
	_list.value = ["c", "a", "b"]
	assert_eq(_shown(), ["c", "a", "b"])
	_list.value = ["b"]
	assert_eq(_shown(), ["b"])
	assert_push_error_count(0)
	assert_engine_error_count(0)


# --- lifetime --------------------------------------------------------------


func test_stopping_frees_the_rows() -> void:
	_list.value = ["a", "b"]
	var scope: ReactiveScope = X.each(_list, _box, _make)
	scope.stop()
	scope.stop()
	assert_eq(_shown(), [])
	_list.value = ["c"]
	assert_eq(_shown(), [])


func test_stops_when_the_container_is_freed() -> void:
	_at_root(func() -> void:
		var scope: ReactiveScope = X.each(_list, _box, _make)
		_box.free()
		assert_false(scope.active)
		assert_null(_list.subs))
	_list.value = ["a"]
	assert_eq(_made, [])


# The container is not part of the panel, and is still there for the next one.
func test_the_parent_can_show_the_list_of_the_next_panel() -> void:
	_list.value = ["a"]
	_at_root(func() -> void:
		var last: Screen
		for how: String in ["free", "queue_free", ""]:
			var screen: Screen = Screen.new()
			screen.items = _list
			screen.rows = _box
			add_child(screen)
			assert_eq(_shown(), ["a"], how)
			last = screen
			if not how.is_empty():
				screen.call(how)
		_list.value = ["a", "b"]
		assert_eq(_shown(), ["a", "b"])
		last.free())
	assert_push_error_count(0)
	assert_engine_error_count(0)


func test_the_parent_can_show_another_list_after_the_first_one() -> void:
	_list.value = ["a"]
	for i: int in 3:
		X.each(_list, _box, _make).stop()
	X.each(func() -> Array: return ["b"], _box, _make)
	assert_eq(_shown(), ["b"])
	assert_push_error_count(0)


# It lives as long as its parent, whatever runs when it is made.
func test_goes_on_when_what_was_running_stops() -> void:
	var outer: ReactiveScope = X.scope(func() -> void: X.each(_list, _box, _make))
	outer.stop()
	_list.value = ["a"]
	assert_eq(_shown(), ["a"])


# Rows of a panel may go somewhere else. Without the panel, nobody can make more.
func test_stops_when_the_object_of_a_function_is_gone() -> void:
	for gone: String in ["list", "make"]:
		var maker: Maker = Maker.new()
		maker.list = _list
		var list: Variant = _list
		if gone == "list":
			list = maker.items
		_list.value = [1]
		var scope: ReactiveScope = X.each(list, _box, maker.make if gone == "make" else _make)
		assert_eq(_shown(), [1], gone)
		list = null
		maker = null
		_list.value = [1, 2]
		assert_false(scope.active, gone)
		assert_eq(_shown(), [], gone)
	assert_engine_error_count(0)


func test_stops_with_the_panel_at_the_next_change() -> void:
	_list.value = ["a", "b"]
	_at_root(func() -> void:
		var screen: Screen = Screen.new()
		screen.items = _list
		screen.rows = _box
		add_child(screen)
		assert_eq(_shown(), ["a", "b"])
		screen.free()
		_list.value = ["a"]
		assert_eq(_shown(), []))
	assert_engine_error_count(0)


func test_a_list_in_a_row_stops_with_the_row() -> void:
	var inner: ReactiveState = X.state(["x"])
	_list.value = ["a", "b"]
	X.each(_list, _box, func(item: String) -> Node:
		var row: Node = _make(item)
		X.each(inner, row, _make)
		return row)
	inner.value = ["y"]
	assert_eq(_shown(_rows()[1]), ["y"])
	_list.value = ["b"]
	_made.clear()
	inner.value = ["y", "z"]
	assert_eq(_made, ["z"])


# What is in a row must not look for an item that is gone.
func test_everything_in_a_row_stops_at_once() -> void:
	var squads: ReactiveState = X.state({red = ["ann"], blue = ["bo"]})
	var log: Array[String] = []
	X.each(func() -> Array: return squads.value.keys(), _box, func(squad: String) -> Node:
		var row: Node = _make(squad)
		var inner: Node = Node.new()
		row.add_child(inner)
		row.ready.connect(func() -> void:
			X.each(func() -> Array: return squads.value[squad], inner, _make)
			X.effect(func() -> Callable:
				squads.value[squad]
				return func() -> void: log.push_back(squad), inner))
		return row)
	log.clear()
	squads.value = {red = ["ann"]}
	assert_eq(log, ["blue", "red"])
	assert_eq(_shown(), ["red"])
	assert_engine_error_count(0)


func test_nothing_is_left_after_many_changes() -> void:
	await wait_process_frames(2)  # Until what the tests before it left is gone.
	var before: int = Performance.get_monitor(Performance.OBJECT_COUNT)
	for i: int in 20:
		var box: Node = Node.new()
		X.each(_list, box, Rows.row_of)
		for size: int in [3, 0, 7, 5]:
			_list.value = range(size)
		box.free()
	await wait_process_frames(2)
	assert_almost_eq(Performance.get_monitor(Performance.OBJECT_COUNT), before, 5)
	assert_eq(ReactiveEach._taken.size(), 0)


# --- changes in the middle of a change -------------------------------------


func test_stopping_in_the_middle_is_quiet() -> void:
	for where: String in ["make", "ready", "cleanup"]:
		var lists: Array[ReactiveScope] = []
		var stop: Callable = func(at: String) -> void:
			if at == where and not lists.is_empty():
				lists[0].stop()
		_list.value = [0]
		lists.assign([X.each(_list, _box, func(item: int) -> Node:
			stop.call("make")
			X.effect(func() -> Callable: return stop.bind("cleanup"))
			var row: Node = _make(item)
			row.ready.connect(stop.bind("ready"))
			return row)])
		_list.value = [1, 2, 3]
		assert_false(lists[0].active, where)
		assert_eq(_shown(), [], where)
	await wait_process_frames(1)
	assert_eq(_box.get_child_count(), 0)
	assert_no_new_orphans()
	assert_engine_error_count(0)
	assert_push_error_count(0)
	assert_push_warning_count(0)


func test_a_function_that_removes_its_own_item() -> void:
	for is_added: bool in [false, true]:
		_list.value = ["b"]
		var scope: ReactiveScope = X.each(_list, _box, func(item: String) -> Node:
			var row: Node = Rows.row_of(item)
			if item == "a":
				_list.value = ["b"]
			if is_added:
				_box.add_child(row)
			return row)
		_list.value = ["a", "b"]
		assert_eq(_shown(), ["b"])
		scope.stop()
	await wait_process_frames(1)
	assert_eq(_box.get_child_count(), 0)
	assert_no_new_orphans()
	assert_engine_error_count(0)
	assert_push_error_count(0)


func test_a_row_whose_ready_changes_the_list() -> void:
	var copy: Callable = func() -> Array: return _list.value.duplicate()
	for i: int in 12:
		var next: Array = [["b"], ["a"], ["c", "b", "a"], []][i / 3]
		_list.value = []
		var scope: ReactiveScope = X.each([_list, copy, X.derived(copy)][i % 3], _box, func(item: String) -> Node:
			var row: Node = _make(item)
			if item == "a":
				row.ready.connect(func() -> void: _list.value = next)
			return row)
		_list.value = ["a", "b"]
		assert_eq(_shown(), next)
		scope.stop()
	await wait_process_frames(1)
	assert_eq(_box.get_child_count(), 0)
	assert_no_new_orphans()


func test_a_list_of_new_items_each_time_is_made_once() -> void:
	var ids: ReactiveState = X.state([1, 2, 3])
	X.each(func() -> Array: return ids.value.map(func(id: int) -> Dictionary: return {id = id}), _box, _make)
	assert_eq(_made.size(), 3)
	ids.value += [4]
	assert_eq(_made.size(), 7)
	assert_eq(_shown().map(func(item: Dictionary) -> int: return item.id), [1, 2, 3, 4])


func test_a_row_that_makes_the_list_come_from_elsewhere() -> void:
	var other: ReactiveState = X.state(["c"])
	var source: ReactiveState = X.state(_list)
	X.each(func() -> Array: return source.value.value, _box, func(item: String) -> Node:
		var row: Node = _make(item)
		if item == "a":
			row.ready.connect(func() -> void: source.value = other)
		return row)
	_list.value = ["a"]
	assert_eq(_shown(), ["c"])
	other.value = ["c", "d"]
	assert_eq(_shown(), ["c", "d"])


func test_a_row_that_changes_the_list_in_place() -> void:
	X.each(_list, _box, func(item: String) -> Node:
		if item == "a":
			_list.value.append("b")
			X.mark_changed(_list)
		return _make(item))
	_list.value = ["a"]
	assert_eq(_shown(), ["a", "b"])


func test_a_row_that_turns_the_list_around_in_place() -> void:
	X.each(_list, _box, func(item: String) -> Node:
		if item == "c":
			_list.value.reverse()
			X.mark_changed(_list)
		return _make(item))
	_list.value = ["a", "b", "c"]
	assert_eq(_shown(), ["c", "b", "a"])


func test_a_list_that_grows_with_each_row_comes_to_an_end() -> void:
	X.each(_list, _box, func(item: int) -> Node:
		_list.value += [item + 1]
		return _make(item))
	_list.value = [1]
	assert_eq(_shown().size(), ReactiveEach.MAX_ROUNDS)
	assert_push_error("changes each time that a node is made for it")


func test_a_container_that_is_freed_while_its_rows_are_made() -> void:
	for where: String in ["make", "make no row", "cleanup"]:
		var box: Array[Node] = [Node.new()]
		add_child(box[0])
		var is_on: Array[bool] = [false]
		var free_at: Callable = func(at: String) -> void:
			if at == where and is_on[0]:
				is_on[0] = false
				box[0].free()
		_list.value = [0]
		var scope: ReactiveScope = X.each(_list, box[0], func(_item: int) -> Node:
			X.effect(func() -> Callable: return free_at.bind("cleanup"))
			free_at.call("make")
			free_at.call("make no row")
			return null if where == "make no row" and not is_on[0] and box[0] == null else Node.new())
		is_on[0] = true
		_list.value = [1, 2, 3]
		assert_false(scope.active, where)
	await wait_process_frames(1)
	assert_no_new_orphans()
	assert_engine_error_count(0)
	assert_push_error_count(0)


func test_a_cleanup_that_changes_the_list_on_stop() -> void:
	_list.value = ["a", "b"]
	var scope: ReactiveScope = X.each(_list, _box, func(item: String) -> Node:
		X.effect(func() -> Callable: return func() -> void: _list.value = ["c"])
		return _make(item))
	scope.stop()
	assert_eq(_made, ["a", "b"])
	assert_eq(_shown(), [])


func test_a_derived_list_that_its_new_rows_change_goes_on() -> void:
	_list.value = [1, 2]
	var all: ReactiveDerived = X.derived(func() -> Array: return _list.value)
	X.each(all, _box, func(item: int) -> Node:
		if item < 3:
			_list.value += [item * 10]
		return _make(item))
	for item: int in [98, 99]:
		_list.value += [item]
		assert_eq(_shown(), _list.value)


# --- mistakes --------------------------------------------------------------


func test_a_plain_array() -> void:
	_list.value = ["a"]
	for plain: Variant in [_list.value, ["a"], PackedStringArray(["a"])]:
		assert_false(X.each(plain, _box, _make).active)
	assert_push_error("Pass the state that holds it: cities, not cities.value.")
	assert_push_error_count(3)
	assert_eq(_shown(), [])


func test_something_that_is_no_list() -> void:
	for wrong: Variant in [null, 3, _box, X.scope()]:
		assert_false(X.each(wrong, _box, _make).active)
	assert_push_error("The list has to be a state")
	assert_push_error_count(4)


func test_no_parent() -> void:
	assert_false(X.each(_list, null, _make).active)
	assert_push_error("The parent is null")


func test_functions_that_do_not_exist() -> void:
	var missing: Callable = Callable(self, "_no_such_function")
	assert_false(X.each(_list, _box, missing).active)
	assert_false(X.each(missing, _box, _make).active)
	assert_push_error_count(2)


func test_a_second_list_in_the_same_parent() -> void:
	_list.value = ["a"]
	X.each(_list, _box, _make)
	assert_false(X.each(_list, _box, _make).active)
	assert_push_error("shows a list already. Call X.each once")
	_list.value = ["a", "b"]
	assert_eq(_shown(), ["a", "b"], "The first one goes on")


func test_a_function_without_a_parameter() -> void:
	assert_false(X.each(_list, _box, func() -> Node: return Node.new()).active)
	assert_push_error("has to take the item, as in func make_row(city)")


func test_a_state_that_holds_no_array() -> void:
	_list.value = {sword = 1}
	X.each(_list, _box, _make)
	assert_push_error("is not an array, but a value of type Dictionary. For a dictionary, pass a function")
	_list.value = ["a"]
	assert_eq(_shown(), ["a"], "It goes on")


func test_a_function_that_returns_no_node() -> void:
	_list.value = ["a", "b"]
	X.each(_list, _box, func(item: String) -> Variant: return null if item == "a" else item)
	assert_push_error("returned <null>. It has to return the new node.")
	assert_push_error("returned b. It has to return the new node.")
	assert_push_error_count(2)
	assert_eq(_shown(), [])


func test_a_function_that_returns_the_same_node_again() -> void:
	var row: Node = Rows.row_of("the only one")
	_list.value = ["a", "b"]
	X.each(_list, _box, func(_item: String) -> Node: return row)
	assert_push_error("returned a node that it has returned before")
	assert_push_error_count(1)
	assert_engine_error_count(0)


func test_a_function_that_keeps_its_nodes() -> void:
	var kept: Dictionary[String, Node] = {}
	X.each(_list, _box, func(item: String) -> Variant: return kept.get_or_add(item, Rows.row_of(item)))
	_list.value = ["a"]
	_list.value = []
	_list.value = ["a"]
	assert_push_error("returned a node that it has returned before")
	await wait_process_frames(1)
	_list.value = []
	_list.value = ["a"]
	assert_push_error("returned <Freed Object>. It has to return the new node.")
	assert_push_error_count(2)
	assert_engine_error_count(0)


func test_a_make_that_returns_a_node_from_elsewhere() -> void:
	var world: Node = Node.new()
	add_child_autofree(world)
	var hero: Node = Node.new()
	world.add_child(hero)
	_list.value = ["hero"]
	X.each(_list, _box, func(_item: String) -> Node: return hero)
	_list.value = []
	assert_false(hero.is_queued_for_deletion())
	assert_engine_error("already has a parent")


func test_a_container_that_is_busy() -> void:
	var box: Node = Node.new()
	var child: Node = Node.new()
	box.add_child(child)
	_list.value = ["a"]
	child.ready.connect(func() -> void: X.each(_list, box, _make))
	add_child(box)
	assert_engine_error("Parent node is busy")
	box.free()
	await wait_process_frames(1)
	assert_no_new_orphans()


# --- a list that is changed in place ----------------------------------------


func test_a_list_that_is_changed_in_place_is_reported_once() -> void:
	var count: int = 0
	for change: Callable in [
		func() -> void: _list.value.append("d"),
		func() -> void: _list.value.erase("a"),
		func() -> void: _list.value.reverse(),
		func() -> void: _list.value[2] = "x",
		func() -> void: (_list.value as PackedStringArray).append("d"),
	]:
		_list.value = ["a", "b", "c"]
		if count == 4:
			_list.value = PackedStringArray(["a", "b", "c"])
		var scope: ReactiveScope = X.each(_list, _box, _make)
		await wait_process_frames(4)
		assert_push_warning_count(count)
		change.call()
		await wait_process_frames(6)
		_list.value.append("e")
		await wait_process_frames(2)
		count += 1
		assert_push_warning("was changed in place, so nothing on screen followed")
		assert_push_warning_count(count)
		scope.stop()


func test_a_list_that_is_sorted_or_filtered_is_looked_through() -> void:
	var is_on: ReactiveState = X.state(true)
	var some: ReactiveDerived = X.derived(func() -> Array:
		return _list.value.filter(func(_item: String) -> bool: return is_on.value))
	var sorted: Callable = func() -> Array:
		var items: Array = some.value.duplicate()
		items.sort()
		return items
	_list.value = ["b", "a"]
	X.each(sorted, _box, _make)
	await wait_process_frames(4)
	_list.value += ["c"]
	is_on.value = false
	is_on.value = true
	await wait_process_frames(4)
	assert_push_warning_count(0)
	_list.value.append("d")
	await wait_process_frames(3)
	assert_push_warning("was changed in place, so nothing on screen followed")
	assert_push_warning_count(1)


func test_a_long_list_that_is_sorted_is_looked_through() -> void:
	_list.value = range(300).map(func(i: int) -> Tower: return Tower.new(str(i), i))
	X.each(func() -> Array:
		var towers: Array = _list.value.duplicate()
		towers.sort_custom(func(a: Tower, b: Tower) -> bool: return a.level.value < b.level.value)
		return towers, _box, _make)
	await wait_process_frames(3)
	_list.value.pop_back()
	await wait_process_frames(3)
	assert_push_warning_count(1)


func test_the_keys_of_a_dictionary_that_is_changed_in_place() -> void:
	_list.value = {sword = 1}
	X.each(func() -> Array: return _list.value.keys(), _box, _make)
	await wait_process_frames(3)
	_list.value.sword = 2
	await wait_process_frames(3)
	assert_push_warning_count(0)
	_list.value.bow = 1
	await wait_process_frames(3)
	assert_push_warning_count(1)


# process_frame comes between _physics_process() and _process().
func test_a_change_that_is_announced_later_in_the_frame_is_not_reported() -> void:
	X.each(_list, _box, _make)
	for i: int in 3:
		await get_tree().physics_frame
		_list.value.append(i)
		await get_tree().process_frame
		X.mark_changed(_list)
	await wait_process_frames(3)
	assert_eq(_shown(), [0, 1, 2])
	assert_push_warning_count(0)


func test_a_list_that_is_changed_the_right_way_is_not_reported() -> void:
	var items: Array = [1, 1.0, NAN, null, "a", &"a", {hp = NAN}, [NAN], Vector2(NAN, 0), _make, _box.ready]
	_list.value = items
	X.each(_list, _box, func(_item: Variant) -> Node: return Node.new())
	await wait_process_frames(items.size() + 1)
	_list.value.append("b")
	X.mark_changed(_list)
	await wait_process_frames(2)
	_list.value += ["c"]
	_list.value[6].hp = 3
	await wait_process_frames(items.size() + 3)
	_list.value = null
	await wait_process_frames(1)
	assert_push_warning_count(0)


func test_a_list_that_ended_is_not_reported() -> void:
	_list.value = ["a"]
	X.each(_list, _box, _make).stop()
	_list.value.append("b")
	await wait_process_frames(2)
	assert_push_warning_count(0)


# --- random programs -------------------------------------------------------


# Compares the rows with a simple model after every step. Rows of items that stay
# must be the same nodes as before.
func test_random_lists() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	for program: int in 60:
		random.seed = program
		var pool: Array = _towers(8)
		_list.value = []
		var wanted: Callable = func() -> Array:
			return _list.value.filter(func(tower: Tower) -> bool: return not tower.hidden.value)
		if program % 2 == 0:
			var some: Callable = wanted
			wanted = func() -> Array:
				var towers: Array = some.call()
				towers.sort_custom(func(a: Tower, b: Tower) -> bool:
					return [a.level.value, a.title] < [b.level.value, b.title])
				return towers
		var scope: ReactiveScope = X.each(X.derived(wanted) if program % 3 == 0 else wanted, _box, _make)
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
			var want: Array = X.untracked(wanted)
			var is_right: bool = _shown() == want
			for row: Node in _rows():
				is_right = is_right and before.get(row.get_meta("item"), row) == row
			if not is_right:
				fail_test("Program %d, step %d: %s, not %s" % [program, step, _titles(), want])
				return
		scope.stop()
	pass_test("Every step was right")

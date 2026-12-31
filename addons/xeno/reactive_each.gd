class_name ReactiveEach
extends RefCounted
## Keeps a node for each item of a list. The work behind [method X.each].
##
## Every item has a scope of its own, next to the effect that follows the list.
## Inside that effect, it would stop each time the list changes.
##
## Making a node, adding it to the tree and cleaning up after it all run code of the
## game, which may change the list, and so move or remove other nodes. Nothing is
## remembered across those calls that they could change.

const MAX_ROUNDS: int = 100
const MAX_SOURCES: int = 100

# Instance id of each parent -> the list that it shows.
static var _taken: Dictionary[int, ReactiveEach] = {}

var _parent: Node
var _parent_id: int
var _read: Callable
var _make: Callable
var _scope: ReactiveScope
var _items: Array = []
var _entries: Array[Entry] = []  # One for each item, in the same order.
# Debug builds only: the arrays that the list comes from, and what was in them.
var _sources: Array = []
var _contents: Array = []
var _looks: int = 0
var _is_suspect: bool = false


func _init(parent: Node, make: Callable) -> void:
	_parent = parent
	_make = make


func start(list: Variant) -> ReactiveScope:
	var mistake: String = _find_mistake(list)
	if not mistake.is_empty():
		push_error("X.each: " + mistake)
		_scope = ReactiveCore.scope(0)
		_scope.stop()
		return _scope
	var scope: ReactiveScope = X.scope(Callable(), _parent)
	_scope = scope
	_parent_id = _parent.get_instance_id()
	_taken[_parent_id] = self
	_read = list if list is Callable else X._read.bind(list)
	# In an array of its own, which is a new one whenever something that the list was worked
	# out from has changed. So it is worked out only once for each change.
	var latest: ReactiveDerived = X.derived(
			func() -> Array: return [_read.call() if _read.is_valid() else null])
	scope.run(func() -> void:
		X.effect(func() -> Callable: return _leave)
		X.effect(_follow.bind(latest)))
	if OS.is_debug_build() and scope.active and Engine.get_main_loop() is SceneTree:
		(Engine.get_main_loop() as SceneTree).process_frame.connect(_look)
	return scope


func _find_mistake(list: Variant) -> String:
	if typeof(list) >= TYPE_ARRAY:
		return ("This is a plain array, which does not say when it changes. "
				+ "Pass the state that holds it: cities, not cities.value.")
	if list is Callable:
		if not (list as Callable).is_valid():
			return "The function for the list does not exist."
	elif not (list is ReactiveState or list is ReactiveDerived):
		return ("The list has to be a state, a derived value or a function that returns an array, "
				+ "and not %s." % [list])
	if _parent == null:
		return "The parent is null. Pass the node to put the new nodes in, and call X.each in _ready()."
	if not _make.is_valid():
		return "The function that makes a node does not exist."
	if _make.get_argument_count() == 0:
		return "The function that makes a node has to take the item, as in func make_row(city)."
	var other: ReactiveEach = _taken.get(_parent.get_instance_id())
	if other != null and other._is_over():
		other._scope.stop()
	elif other != null:
		return ("%s shows a list already. Call X.each once, in _ready(): " % _parent.name
				+ "the nodes follow the list by themselves. To show another list there later, "
				+ "pass a function that returns the one to show now.")
	return ""


# The object behind one of the functions was freed, or is about to be.
func _is_over() -> bool:
	if not _read.is_valid() or not _make.is_valid():
		return true
	var maker: Node = _make.get_object() as Node
	return maker != null and maker.is_queued_for_deletion()


func _follow(latest: ReactiveDerived) -> void:
	# An effect does not run again for what it changes itself. So if the code of a node has
	# changed the list during an update, this goes through it once more.
	var before: Array = []
	for i: int in MAX_ROUNDS:
		if _is_over():
			_scope.stop()
			return
		var now: Array = latest.value
		if is_same(now, before):
			return
		before = now
		var found: Variant = now[0]
		if found != null and typeof(found) < TYPE_ARRAY:
			push_error("X.each: The list of %s is not an array, but a value of type %s. "
					% [_parent.name, type_string(typeof(found))]
					+ "For a dictionary, pass a function: func(): return items.value.keys()")
			return
		var items: Array = [] if found == null else found  # Nothing to show yet.
		if OS.is_debug_build():
			_remember(items)
		if not X.untracked(_update.bind(items.duplicate())) or not _scope.active:
			return
	push_error("X.each: The list of %s changes each time that a node is made for it, " % _parent.name
			+ "so this has stopped after %d rounds." % MAX_ROUNDS)


# Returns whether this has run code of the game.
func _update(items: Array) -> bool:
	if not _scope.active:
		return false  # A cleanup changed the list while it was being stopped.
	# Most changes leave the start and the end of the list alone.
	var old_end: int = _items.size()
	var end: int = items.size()
	var start_at: int = 0
	while start_at < old_end and start_at < end and is_same(_items[start_at], items[start_at]):
		start_at += 1
	while old_end > start_at and end > start_at and is_same(_items[old_end - 1], items[end - 1]):
		old_end -= 1
		end -= 1
	var left: Leftovers = Leftovers.new(_entries.slice(start_at, old_end))
	var middle: Array[Entry] = []
	var added: Array[Entry] = []
	for i: int in range(start_at, end):
		var entry: Entry = left.take(items[i])
		if entry == null:
			entry = Entry.new()
			entry.item = items[i]
			added.push_back(entry)
		middle.push_back(entry)
	var tail: Array[Entry] = _entries.slice(old_end)
	_entries.resize(start_at)
	_entries.append_array(middle)
	_entries.append_array(tail)
	_items = items
	var removed: Array[Entry] = left.all()
	for entry: Entry in removed:
		entry.place = -1
	for i: int in range(start_at, _entries.size()):
		_entries[i].place = i
	# First put the nodes that stay in order, then run code of the game.
	_line_up(start_at, end)
	for entry: Entry in removed:
		entry.leave()
	for entry: Entry in added:
		_enter(entry)
	return not (removed.is_empty() and added.is_empty())


# Puts the nodes in a range in order. When one node goes down the list, that is one move from the
# front, and when one goes up, it is one from the back. So this takes the way with fewer moves.
func _line_up(from: int, to: int) -> void:
	var nodes: Array[Node] = []
	for i: int in range(from, to):
		if _is_placed(_entries[i]):
			nodes.push_back(_entries[i].node)
	var places: Array[int] = []
	places.assign(nodes.map(func(node: Node) -> int: return node.get_index()))
	var from_front: int = 0
	var from_back: int = 0
	var highest: int = -1
	var lowest: int = _parent.get_child_count()
	for i: int in places.size():
		from_front += int(places[i] < highest)
		highest = maxi(highest, places[i])
		from_back += int(places[-1 - i] > lowest)
		lowest = mini(lowest, places[-1 - i])
	if from_front <= from_back:
		var last: Node = _node_before(from)
		for node: Node in nodes:
			if last != null and node.get_index() < last.get_index():
				_parent.move_child(node, last.get_index())
			last = node
	else:
		var next: Node = _node_from(to)
		nodes.reverse()
		for node: Node in nodes:
			if next != null and node.get_index() > next.get_index():
				_parent.move_child(node, next.get_index())
			next = node


# The game may have freed the node, or taken it out of the parent.
func _is_placed(entry: Entry) -> bool:
	return is_instance_valid(entry.node) and entry.node.get_parent() == _parent


func _node_before(place: int) -> Node:
	for i: int in range(place - 1, -1, -1):
		if _is_placed(_entries[i]):
			return _entries[i].node
	return null


func _node_from(place: int) -> Node:
	for i: int in range(place, _entries.size()):
		if _is_placed(_entries[i]):
			return _entries[i].node
	return null


# Puts a node behind the one before it, else in front of the one after it.
func _put_in_place(entry: Entry) -> void:
	var other: Node = _node_before(entry.place)
	var offset: int = 1
	if other == null:
		offset = 0
		other = _node_from(entry.place + 1)
	if other == null:
		return
	var to: int = other.get_index() + offset
	var from: int = entry.node.get_index()
	if from < to:
		to -= 1  # Taking the node out moves the others up.
	if from != to:
		_parent.move_child(entry.node, to)


func _enter(entry: Entry) -> void:
	if not _is_wanted(entry):
		return  # Taken out, or stopped, by the code of another node.
	_scope.run(func() -> void: entry.scope = X.scope())
	var made: Array = [null]
	entry.scope.run(func() -> void: made[0] = _make.call(entry.item))
	if not is_instance_valid(made[0]) or not made[0] is Node:
		if _is_wanted(entry):
			push_error("X.each: %s returned %s. It has to return the new node. " % [_make, made[0]]
					+ "If there is an error above this one, start with that.")
		return
	var node: Node = made[0]
	var is_there: bool = node.get_parent() == _parent
	if _is_wanted(entry) and (node.is_queued_for_deletion()
			or is_there and _entries.any(func(other: Entry) -> bool: return other.node == node)):
		push_error("X.each: %s returned a node that it has returned before. " % _make
				+ "It has to return a new one each time, because X.each frees the node of an item "
				+ "that leaves the list.")
		return
	if _is_wanted(entry) and not is_there:
		_parent.add_child(node)
	if node.get_parent() != null and node.get_parent() != _parent:
		return  # Godot has reported it. It belongs to another node, so it is not ours to free.
	if not _is_wanted(entry):
		node.queue_free()
		return
	entry.node = node  # Not before: _ready may move other nodes, which are placed next to this one.
	if _is_placed(entry):
		_put_in_place(entry)


func _is_wanted(entry: Entry) -> bool:
	return entry.place >= 0 and _scope.active


func _leave() -> void:
	_taken.erase(_parent_id)
	for entry: Entry in _entries:
		entry.leave()


# --- a list that was changed in place --------------------------------------


# An array does not say that it was changed in place. So in a debug build, this keeps a copy
# to compare it with. The list may be sorted or filtered, and then it is a new array each time.
# So this also goes through the states that it was worked out from.
func _remember(items: Array) -> void:
	_is_suspect = false
	_sources = [items]
	var left: Array[ReactiveNode] = [ReactiveCore.get_active()]
	for i: int in MAX_SOURCES:
		if left.is_empty():
			break
		# In the order in which they were read. The list comes before what is in its items.
		var node: ReactiveNode = left.pop_front()
		if node is ReactiveState:
			var value: Variant = (node as ReactiveState).pending_value
			if typeof(value) >= TYPE_DICTIONARY and not is_same(value, items):
				_sources.push_back(value)
			continue
		var link: Variant = node.deps
		while link != null and left.size() < MAX_SOURCES:
			left.push_back(ReactiveCore.node_of(ReactiveCore.link_node(link)))
			link = ReactiveCore.link_next(link)
	_contents = _sources.map(func(source: Variant) -> Variant: return source.duplicate())


# In every frame, the size of each, and one item of an array after the other. A frame begins
# between _physics_process() and _process(), and the change may be announced in the second. So
# this says something only if it is still so in the next frame.
func _look() -> void:
	if _scope.active:
		var was_suspect: bool = _is_suspect
		_is_suspect = not range(_sources.size()).all(_is_untouched)
		if not _is_suspect:
			_looks += 1
		if not _is_suspect or not was_suspect:
			return
		push_warning("The list that %s shows was changed in place, so nothing on screen followed. "
				% (str(_parent.get_path()) if _parent.is_inside_tree() else str(_parent.name))
				+ "Change a copy and assign that: cities.value += [city], not cities.value.append(city). "
				+ "To sort it in a derived value, sort cities.value.duplicate().")
	(Engine.get_main_loop() as SceneTree).process_frame.disconnect(_look)


func _is_untouched(i: int) -> bool:
	var size: int = _contents[i].size()
	if _sources[i].size() != size or size == 0 or _sources[i] is Dictionary:
		return _sources[i].size() == size
	return is_same(_sources[i][_looks % size], _contents[i][_looks % size])


class Entry:
	var item: Variant
	var place: int = -1  # In the list. Below 0 once the item has left it.
	var scope: ReactiveScope
	var node: Node

	func leave() -> void:
		if scope != null:
			scope.stop()
		if is_instance_valid(node):
			X.runtime.release(node)  # Else it would react to the change that takes it out.
		if is_instance_valid(node):
			node.queue_free()
		node = null


## Entries that still have to be matched. Equal items are taken first to first.
class Leftovers:
	var _by_hash: Dictionary[int, Array] = {}

	func _init(entries: Array[Entry]) -> void:
		for entry: Entry in entries:
			_by_hash.get_or_add(_hash(entry.item), []).push_back(entry)

	func take(item: Variant) -> Entry:
		var alike: Array = _by_hash.get(_hash(item), [])
		for i: int in alike.size():
			if is_same(alike[i].item, item):
				return alike.pop_at(i)
		return null

	func all() -> Array[Entry]:
		var result: Array[Entry] = []
		for entries: Array in _by_hash.values():
			result.append_array(entries)
		return result

	# Arrays and dictionaries are told apart by what lies directly in them. Following
	# that further takes long, and could go round in circles.
	static func _hash(item: Variant) -> int:
		if not (item is Array or item is Dictionary):
			return hash(item)
		var values: Array = item.values() if item is Dictionary else item
		return hash(values.filter(func(value: Variant) -> bool: return typeof(value) < TYPE_CALLABLE))

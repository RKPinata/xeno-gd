class_name ReactiveEach
extends RefCounted
## Keeps one row per item of a list. The work behind [method X.sync_each].
##
## Every item has a scope of its own, next to the effect that follows the list.
## Inside it, the scope would stop each time that effect runs again.
##
## Building a row, sorting it, adding it to the tree and cleaning up after it all
## run code of the game, which may write state, and so move, rebuild or remove
## other rows. Nothing is remembered across those calls that they could change.

var _parent: Node
var _build: Callable
var _sort_key: Callable
var _is_sorted: bool
var _scope: ReactiveScope
var _items: Array = []
var _entries: Array[Entry] = []  # In the order of the list.
var _shown: Array[Entry] = []  # In the order of the rows.
var _keys: Array = []  # What _shown is sorted by.
var _added: int = 0  # How many rows this has ever put in the container.


func _init(parent: Node, build: Callable, sort_key: Callable) -> void:
	_parent = parent
	_build = build
	_sort_key = sort_key
	_is_sorted = not sort_key.is_null()


func start(source: Variant) -> ReactiveScope:
	var scope: ReactiveScope = X.scope(Callable(), _parent)
	_scope = scope
	var read: Callable = source if source is Callable else X._read.bind(source)
	if (_parent == null or not read.is_valid() or not _build.is_valid()
			or (_is_sorted and not _sort_key.is_valid())):
		push_error("X.sync_each needs a node to put the rows in, and functions that it can call.")
		scope.stop()
		return scope
	# The container stops the list. So does what an X.effect in the same place would belong to.
	var is_nested: bool = X.get_active_sub() != null
	var owner: Node = null if is_nested else _build.get_object() as Node
	if is_nested or (owner != null and owner != _parent):
		var link: ReactiveEffect = X.effect(
				func() -> Callable: return func() -> void: scope.stop(), owner)
		# An owner that outlives many lists does not keep the links to them.
		scope.run(func() -> void:
			X.effect(func() -> Callable: return func() -> void: link.stop()))
	scope.run(func() -> void:
		X.effect(func() -> void:
			if not read.is_valid():
				scope.stop()  # The object behind it was freed.
				return
			var list: Variant = read.call()
			var items: Array = [] if list == null else list  # Nothing to show yet.
			X.untracked(_update.bind(items.duplicate()))))
	return scope


func _update(items: Array) -> void:
	if not _scope.active:
		return  # A cleanup changed the list while it was being stopped.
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
		if _is_sorted:
			_forget(entry)
		entry.place = -1
	for i: int in range(start_at, _entries.size()):
		_entries[i].place = i
		_entries[i].key[1] = i  # Also changes it in _keys.
	# First put the rows that stay in order, then run code of the game.
	if not _is_sorted:
		_shown = _entries
		_line_up(start_at, end)
	elif middle.size() > added.size():  # Rows with equal keys may have changed places.
		_keys.sort()
		_shown.assign(_keys.map(func(key: Array) -> Entry: return _entries[key[1]]))
		_line_up(0, _shown.size())
	for entry: Entry in removed:
		entry.scope.stop()
	for entry: Entry in added:
		_open(entry)
	if _is_sorted and added.size() > 1:  # In the order of the rows, so that each goes last.
		added.assign(_shown.filter(func(entry: Entry) -> bool: return not entry.built))
	for entry: Entry in added:
		_enter(entry)


# Puts the rows in a range in order, each behind the one before it.
func _line_up(from: int, to: int) -> void:
	var before: Node = _row_before(from)
	for i: int in range(from, to):
		if _is_placed(_shown[i]):
			var row: Node = _shown[i].row
			if before != null and row.get_index() < before.get_index():
				_parent.move_child(row, before.get_index())
			before = row


# Gives an item its scope, and its place among the sorted ones.
func _open(entry: Entry) -> void:
	if not _scope.active:
		return  # Stopped by the code of another row.
	_scope.run(func() -> void: entry.scope = X.scope())
	if not _is_sorted:
		return
	entry.scope.run(func() -> void:
		X.effect(func() -> void:
			if not _sort_key.is_valid():
				_scope.stop()  # The object behind it was freed.
				return
			var key: Variant = _sortable(_call(_sort_key, entry.item))
			X.untracked(_arrange.bind(entry, key))))


# Moves one row to where its new sort key belongs.
func _arrange(entry: Entry, sort_key: Variant) -> void:
	if entry.place < 0:
		return
	var key: Array = [sort_key, entry.place]
	if entry.sorted:
		if entry.key == key:
			return
		_forget(entry)
	entry.key = key
	entry.sorted = true
	var at: int = _keys.bsearch(key)
	_keys.insert(at, key)
	_shown.insert(at, entry)
	if _is_placed(entry):
		_place(entry)


func _forget(entry: Entry) -> void:
	var at: int = _find(entry)
	if at >= 0:
		_keys.remove_at(at)
		_shown.remove_at(at)


# Where it is in the order of the rows, or below 0 once its item has left the list.
func _find(entry: Entry) -> int:
	if not _is_sorted:
		return entry.place
	var at: int = _keys.bsearch(entry.key)
	if at < _shown.size() and _shown[at] == entry:
		return at
	return _shown.find(entry)  # Some keys have no order, such as a vector with NAN.


# The game may have freed the row, or taken it out of the container.
func _is_placed(entry: Entry) -> bool:
	return is_instance_valid(entry.row) and entry.row.get_parent() == _parent


func _row_before(index: int) -> Node:
	for i: int in range(index - 1, -1, -1):
		if _is_placed(_shown[i]):
			return _shown[i].row
	return null


# Puts a row behind the one before it, else in front of the one after it.
func _place(entry: Entry) -> void:
	var index: int = _find(entry)
	if index < 0:
		return
	var other: Node = _row_before(index)
	var offset: int = 1
	if other == null:
		offset = 0
		for i: int in range(index + 1, _shown.size()):
			if _is_placed(_shown[i]):
				other = _shown[i].row
				break
	if other == null:
		return
	var to: int = other.get_index() + offset
	var from: int = entry.row.get_index()
	if from < to:
		to -= 1  # Taking the row out moves the others up.
	if from != to:
		_parent.move_child(entry.row, to)


func _enter(entry: Entry) -> void:
	if not _scope.active:
		return
	entry.built = true
	entry.scope.run(func() -> void:
		X.effect(func() -> Callable:
			if not _build.is_valid():
				_scope.stop()  # The object behind it was freed.
				return Callable()
			var others: int = _parent.get_child_count() - _added
			var row: Variant = _build.call(entry.item)
			if row is Node:
				# Untracked: what the row does in _ready is its own business.
				X.untracked(_add.bind(entry, row))
			elif row != null:
				push_error("The function given to X.sync_each has to return a node, or null for no row.")
			elif _scope.active and _parent.get_child_count() - _added > others:
				push_error("The function given to X.sync_each has to return the row, not add it.")
			return entry.leave))


func _add(entry: Entry, row: Node) -> void:
	if entry.place < 0 or not _scope.active:  # Building it took its item out, or stopped the list.
		if row.get_parent() == null:
			row.queue_free()
		return
	_added += 1
	_parent.add_child(row)
	if row.get_parent() != null and row.get_parent() != _parent:
		return  # Godot has reported it. The row belongs to another node, so it is not ours to free.
	entry.row = row  # Not before: _ready may change other rows, which are placed next to this one.
	if _is_placed(entry):
		_place(entry)


# An error in the call aborts only this function, so the row still gets a place.
static func _call(fn: Callable, item: Variant) -> Variant:
	return fn.call(item)


# Inside an array, Godot compares any two values without an error, but by type first.
# So numbers all become floats. NAN breaks any order, and a StringName has a random one.
static func _sortable(key: Variant) -> Variant:
	match typeof(key):
		TYPE_INT:
			return float(key)
		TYPE_FLOAT:
			return null if is_nan(key) else key
		TYPE_STRING_NAME:
			return String(key)
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_DICTIONARY:
			push_error("X.sync_each cannot sort by %s." % [key])
			return null
	return Array(key).map(_sortable) if typeof(key) >= TYPE_ARRAY else key


class Entry:
	var item: Variant
	var place: int = -1  # In the list. Below 0 once the item has left it.
	var key: Array = [null, -1]  # What to sort by, and then the place, for equal ones.
	var scope: ReactiveScope
	var row: Node
	var sorted: bool = false
	var built: bool = false

	func leave() -> void:
		if is_instance_valid(row):
			row.queue_free()
		row = null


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

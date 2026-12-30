class_name ReactiveEach
extends RefCounted
## Keeps one row per item of a list. The work behind [method X.sync_each].
##
## Every item has a scope of its own, next to the listener that follows the list.
## Inside it, the scope would stop each time that listener runs again.

var _parent: Node
var _build: Callable
var _sort_key: Callable
var _scope: ReactiveScope
var _items: Array = []
var _entries: Array[Entry] = []  # In the order of the list.
var _shown: Array[Entry] = []  # In the order of the rows.
var _keys: Array = []  # What _shown is sorted by.


func _init(parent: Node, build: Callable, sort_key: Callable) -> void:
	_parent = parent
	_build = build
	_sort_key = sort_key


func start(source: Variant) -> ReactiveScope:
	_scope = X.scope(Callable(), _parent)
	var scope: ReactiveScope = _scope
	scope.run(func() -> void:
		X.sync(func() -> void:
			var items: Array = X._read(source)
			X.untracked(_update.bind(items.duplicate()))))
	return scope


func _update(items: Array) -> void:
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
	for entry: Entry in left.all():
		if _sort_key.is_valid():
			_forget(entry)
		entry.scope.stop()
	for entry: Entry in added:
		_open(entry)
	if _sort_key.is_valid():
		if added.size() > 1:  # In the order of the rows, so that each goes last.
			added.assign(_shown.filter(func(entry: Entry) -> bool: return not entry.built))
		for entry: Entry in added:
			_enter(entry)
		return
	_shown = _entries
	var before: Node = _row_before(start_at)
	for i: int in range(start_at, end):
		var entry: Entry = _shown[i]
		entry.hint = i
		if not entry.built:
			_enter(entry)
		elif entry.has_row() and before != null and entry.row.get_index() < before.get_index():
			_parent.move_child(entry.row, before.get_index())
		if entry.has_row():
			before = entry.row


func _open(entry: Entry) -> void:
	_scope.run(func() -> void: entry.scope = X.scope())
	if not _sort_key.is_valid():
		return
	var sort_key: Callable = _sort_key
	var arrange: Callable = _arrange.bind(entry)
	entry.scope.run(func() -> void:
		X.sync(func() -> void:
			entry.next_key = sort_key.call(entry.item)
			X.untracked(arrange)))


# Moves one row to where its new sort key belongs.
func _arrange(entry: Entry) -> void:
	if entry.sorted:
		if entry.key == entry.next_key:
			return
		_forget(entry)
	entry.key = entry.next_key
	entry.sorted = true
	var at: int = _keys.bsearch(entry.key, false)
	_keys.insert(at, entry.key)
	_shown.insert(at, entry)
	entry.hint = at
	if entry.has_row():
		_place(entry)


func _forget(entry: Entry) -> void:
	var at: int = _find(entry)
	_keys.remove_at(at)
	_shown.remove_at(at)


func _find(entry: Entry) -> int:
	var hint: int = entry.hint
	if hint < _shown.size() and _shown[hint] == entry:
		return hint
	return _shown.find(entry)


func _row_before(index: int) -> Node:
	for i: int in range(index - 1, -1, -1):
		if _shown[i].has_row():
			return _shown[i].row
	return null


# Puts a row behind the one before it, else in front of the one after it.
func _place(entry: Entry) -> void:
	var row: Node = entry.row
	var index: int = _find(entry)
	var other: Node = _row_before(index)
	var offset: int = 1
	if other == null:
		offset = 0
		for i: int in range(index + 1, _shown.size()):
			if _shown[i].has_row():
				other = _shown[i].row
				break
	if other == null:
		return
	var to: int = other.get_index() + offset
	var from: int = row.get_index()
	if from < to:
		to -= 1  # Taking the row out moves the others up.
	if from != to:
		_parent.move_child(row, to)


func _add(entry: Entry) -> void:
	_parent.add_child(entry.row)
	_place(entry)


func _enter(entry: Entry) -> void:
	entry.built = true
	var build: Callable = _build
	var add: Callable = _add.bind(entry)
	entry.scope.run(func() -> void:
		X.sync(func() -> Callable:
			var row: Variant = build.call(entry.item)
			if row is Node:
				entry.row = row
				# Untracked: what the row does in _ready is its own business.
				X.untracked(add)
			elif row != null:
				push_error("The function given to X.sync_each has to return a node, or null for no row.")
			return entry.leave))


class Entry:
	var item: Variant
	var scope: ReactiveScope
	var row: Node
	var hint: int = 0  # Where it was last seen in the order of the rows.
	var built: bool = false
	var sorted: bool = false
	var key: Variant
	var next_key: Variant

	func has_row() -> bool:
		return is_instance_valid(row)

	func leave() -> void:
		if has_row():
			row.queue_free()
		row = null


## Entries that still have to be matched. Equal items are taken first to first.
class Leftovers:
	var _by_item: Dictionary[Variant, Array] = {}
	var _by_identity: Array[Entry] = []  # Arrays and dictionaries hash by content.

	func _init(entries: Array[Entry]) -> void:
		for entry: Entry in entries:
			if entry.item is Array or entry.item is Dictionary:
				_by_identity.push_back(entry)
			else:
				_by_item.get_or_add(entry.item, []).push_back(entry)

	func take(item: Variant) -> Entry:
		if item is Array or item is Dictionary:
			for i: int in _by_identity.size():
				if is_same(_by_identity[i].item, item):
					return _by_identity.pop_at(i)
			return null
		var found: Array = _by_item.get(item, [])
		return found.pop_front() if not found.is_empty() else null

	func all() -> Array[Entry]:
		var result: Array[Entry] = _by_identity.duplicate()
		for entries: Array in _by_item.values():
			result.append_array(entries)
		return result

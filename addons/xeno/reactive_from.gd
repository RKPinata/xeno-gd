class_name ReactiveFrom
extends RefCounted
## Finds the node that a value is taken from, and notices when it comes and goes.
## The work behind [method X.from].

# By name, from the first time that a value is read from that group. Never emptied:
# a game has a handful of these.
static var _groups: Dictionary[StringName, Group] = {}
static var _is_catching_up: bool = false

var _group_name: StringName
var _group: Group
# Holds the node while it is in the tree. Null if it is a group, or if there was no node.
var _here: ReactiveState


func _init(who: Variant) -> void:
	if who is String or who is StringName:
		_group_name = who
	elif is_instance_valid(who) and who is Node:
		var node: Node = who
		_here = X.state(node if node.is_inside_tree() else null)
		# Godot drops these two along with the state, so nothing is left on the node.
		node.tree_entered.connect(_here.write.bind(node))
		node.tree_exited.connect(_here.write.bind(null))
	else:
		push_error("X.from needs a node, or the name of a group, and was given %s. " % _name_of(who)
				+ "A variable that uses an exported node or a child has to be @onready.")


## The node, or null while it is not in the tree. Whatever is running depends on
## which node that is.
func find() -> Node:
	if _here != null:
		var node: Variant = _here.read()
		return node if _is_there(node) else null
	if _group_name.is_empty():
		return null
	if _group == null:
		# Not before the first read: a scene can be made on another thread, where the
		# tree must not be used.
		_group = _follow(_group_name)
	return _group.find()


# While a branch is taken out of the tree, its nodes have left it before each of them says so.
static func _is_there(node: Variant) -> bool:
	return is_instance_valid(node) and (node as Node).is_inside_tree()


static func _name_of(who: Variant) -> String:
	if typeof(who) == TYPE_OBJECT and not is_instance_valid(who):
		return "a freed object"
	return "null" if who == null else str(who)


# --- groups ----------------------------------------------------------------


static func _follow(group_name: StringName) -> Group:
	if not _groups.has(group_name):
		if _groups.is_empty():
			(Engine.get_main_loop() as SceneTree).node_added.connect(_on_node_added)
		_groups[group_name] = Group.new(group_name)
	return _groups[group_name]


# Runs for every node in the game that enters the tree, so most of them have to be quick.
static func _on_node_added(node: Node) -> void:
	if not _is_catching_up:
		_is_catching_up = true
		_catch_up.call_deferred()
	for group_name: StringName in _groups:
		if node.is_in_group(group_name):
			_join(node)
			return


# Every one that joins can run code of the game, which may free the node or follow more groups.
static func _join(node: Node) -> void:
	for group: Group in _groups.values():
		if _is_there(node) and node.is_in_group(group.name):
			group.join(node)


# For add_to_group() in _ready(), which comes after node_added.
static func _catch_up() -> void:
	_is_catching_up = false
	for group: Group in _groups.values():
		group.catch_up()


## The nodes of one group. Everything that follows the group shares it.
class Group:
	var name: StringName
	# Only the node that values are taken from, so that nothing runs when others join.
	var _chosen: ReactiveState = X.state()
	# Instance ids, in the order in which the nodes joined.
	var _members: Dictionary[int, bool] = {}

	func _init(group_name: StringName) -> void:
		name = group_name
		catch_up()

	func find() -> Node:
		_chosen.read()
		return _first()  # The chosen one may be waiting for queue_free() by now.

	func join(node: Node) -> void:
		if not _members.has(node.get_instance_id()):
			_add(node)
			_choose()

	## Compares with the group itself, because Godot does not say when a node that is
	## in the tree already joins or leaves.
	func catch_up() -> void:
		var now: Array[Node] = (Engine.get_main_loop() as SceneTree).get_nodes_in_group(name)
		var is_right: bool = now.size() == _members.size()
		for node: Node in now:
			is_right = is_right and _members.has(node.get_instance_id())
		if is_right:
			return
		var left: Dictionary[int, bool] = _members.duplicate()
		for node: Node in now:
			if not left.erase(node.get_instance_id()):
				_add(node)
		for id: int in left:
			_members.erase(id)
			var node: Node = instance_from_id(id)
			if node != null and node.tree_exited.is_connected(_on_exited):
				node.tree_exited.disconnect(_on_exited)
		_choose()

	func _add(node: Node) -> void:
		_members[node.get_instance_id()] = true
		# Not SceneTree.node_removed, which comes while the node is still in the tree.
		node.tree_exited.connect(_on_exited.bind(node.get_instance_id()), CONNECT_ONE_SHOT)

	func _on_exited(id: int) -> void:
		_members.erase(id)
		_choose()

	# Runs code of the game, so this always comes last.
	func _choose() -> void:
		_chosen.write(_first())

	func _first() -> Node:
		for id: int in _members:
			var node: Node = instance_from_id(id)
			if ReactiveFrom._is_there(node) and not node.is_queued_for_deletion():
				return node
		return null

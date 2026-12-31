class_name ReactiveRuntime
extends RefCounted
## Decides who owns a new effect or scope, and stops what a node owns when the
## node goes. The rest of xeno is in the native [ReactiveCore].

# Instance id of an owner node -> the scope that is stopped along with it.
var _owner_scopes: Dictionary[int, ReactiveScope] = {}
# The same for the ids of those scopes, which are all that a new effect needs.
var _scope_ids: Dictionary[int, int] = {}
var _paused: ReactiveNode
var _is_watching: bool = false

var _run_depth: int:
	get:
		return ReactiveCore.get_run_depth()


## The id of what will stop a new effect or scope: the scope of the node passed
## in or of the node that [method maker_of] finds, else whatever is running. 0 if
## there is none of these.
func parent_of(owner: Node, callback: Callable, report: bool) -> int:
	if not _is_watching:
		_watch()
	if owner == null:
		owner = maker_of(callback)
	if owner != null:
		var scope: int = _scope_ids.get(owner.get_instance_id(), 0)
		return scope if scope != 0 else _add_scope(owner).id
	var active: int = ReactiveCore.get_active_id()
	if active == 0 and report:
		_report_unowned()
	return active


## The node whose script made [param callback], if that should own what is made with
## it. Null if whatever is running should: a scope, a derived value, or an effect
## of the same node. An effect of another node should not, because it is most likely
## spawning this one, which has to go on when that effect runs again.
func maker_of(callback: Callable) -> Node:
	var maker: Node = callback.get_object() as Node
	if maker == null or ReactiveCore.get_active_id() == 0:
		return maker
	var running: Variant = ReactiveCore.get_active_fn()
	if running == null:
		return null
	return null if (running as Callable).get_object() == maker else maker


# X.runtime can be replaced, for tests. Each one remembers what was tracking.
func pause() -> void:
	_paused = ReactiveCore.set_active(0)


func resume() -> void:
	_go_on(_paused)
	_paused = null


static func _go_on(running: ReactiveNode) -> void:
	ReactiveCore.set_active(running.id if running != null else 0)


# --- nodes that arrive -----------------------------------------------------


# An effect may add a node to the tree. What the node does in its _ready() is its own business:
# what it reads there must not run that effect again, and what it makes there belongs to it.
func _watch() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	# Else the next effect tries again. Godot 4.5 has no Thread.is_main_thread().
	if tree != null and OS.get_thread_caller_id() == OS.get_main_thread_id():
		_is_watching = true
		tree.node_added.connect(_on_node_added)


# Runs for every node in the game that enters the tree, so most of them have to be quick.
func _on_node_added(node: Node) -> void:
	if ReactiveCore.get_active_id() == 0 or node.is_node_ready():
		return
	var parent: Node = node.get_parent()
	if parent != null and parent.is_node_ready():  # Else it gets ready along with its parent.
		_wait_for(node.get_instance_id(), parent)


# Until all handlers of the parent have run, since one can take the node out again, and then it
# does not get ready. With a lambda, because Godot takes two connections of one method for the
# same, and a handler can add another node to this parent.
func _wait_for(id: int, parent: Node) -> void:
	var own: Array[Callable] = []
	own.push_back(func(entered: Node) -> void:
		var node: Node = instance_from_id(id)
		if node == null or node == entered or node.get_parent() != parent:
			parent.child_entered_tree.disconnect(own.pop_back())
		if node != null and node == entered and node.is_inside_tree() and not node.is_node_ready():
			_set_apart(node))
	parent.child_entered_tree.connect(own[0])


# From here until the node and all that is in it are ready, nothing counts as running.
func _set_apart(node: Node) -> void:
	var id: int = node.get_instance_id()
	var go_on: Callable = _go_on.bind(ReactiveCore.set_active(0))
	node.ready.connect(go_on, CONNECT_ONE_SHOT)
	for child: Node in node.get_children(true):
		if not child.is_node_ready():
			child.ready.connect(_put_last.bind(id, go_on), CONNECT_ONE_SHOT)
	# Godot sends this at the end of add_child(). If the parent is on its way back into the tree,
	# the node is not ready by then, and gets ready later along with it.
	node.get_parent().child_order_changed.connect(func() -> void:
		var late: Node = instance_from_id(id)
		if late != null and not late.is_node_ready() and late.ready.is_connected(go_on):
			late.ready.disconnect(go_on)
			go_on.call(), CONNECT_ONE_SHOT)


# Something in the child may wait for the same signal, as with await owner.ready.
static func _put_last(id: int, go_on: Callable) -> void:
	var node: Node = instance_from_id(id)
	if node != null and node.ready.is_connected(go_on):
		node.ready.disconnect(go_on)
		node.ready.connect(go_on, CONNECT_ONE_SHOT)


# --- owners ----------------------------------------------------------------


# The effect still runs: a leak is better than a missing feature.
func _report_unowned() -> void:
	push_error("This effect has no owner, so nothing stops it automatically. "
			+ "Pass a node as its owner, or create it in a scope.")


func _add_scope(owner: Node) -> ReactiveScope:
	var id: int = owner.get_instance_id()
	var scope: ReactiveScope = ReactiveCore.scope(0)
	_owner_scopes[id] = scope
	_scope_ids[id] = scope.id
	var guard: OwnerGuard = OwnerGuard.new()
	guard.owner_id = id
	if owner.is_inside_tree():
		# A node in the tree may be busy with its children, in which case it
		# refuses new ones. Wait for idle, or for it to leave the tree.
		owner.tree_exiting.connect(guard.attach, CONNECT_ONE_SHOT)
		guard.attach.call_deferred()
	else:
		guard.attach()
	return scope


## Stops now what this node and all that is in it own. For a node that waits for
## [method Node.queue_free].
func release(node: Node) -> void:
	var ids: Array[int] = []
	_find_owners(node, ids)
	for id: int in ids:
		_release_owner(id)


func _find_owners(node: Node, ids: Array[int]) -> void:
	if _owner_scopes.has(node.get_instance_id()):
		ids.push_back(node.get_instance_id())
	for child: Node in node.get_children(true):
		_find_owners(child, ids)


func _release_owner(id: int) -> void:
	var scope: ReactiveScope = _owner_scopes.get(id)
	if scope != null:
		_owner_scopes.erase(id)
		_scope_ids.erase(id)
		scope.stop()


## Hidden child of an owner node. Godot deletes children while their parent still
## works, whichever way the parent goes, but never on reparenting, which makes
## this the one reliable moment to stop the owner's effects.
class OwnerGuard extends Node:
	var owner_id: int

	func attach() -> void:
		if get_parent() == null:
			# In front: with an internal child at the back, Godot goes through all the
			# children again after each one that is added.
			(instance_from_id(owner_id) as Node).add_child(self, false, Node.INTERNAL_MODE_FRONT)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			X.runtime._release_owner(owner_id)

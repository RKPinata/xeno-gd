class_name ReactiveRuntime
extends RefCounted
## Decides who owns a new listener or scope, and stops what a node owns when the
## node goes. The rest of xeno is in the native [ReactiveCore].

# Instance id of an owner node -> the scope that is stopped along with it.
var _owner_scopes: Dictionary[int, ReactiveScope] = {}
# The same for the ids of those scopes, which are all that a new listener needs.
var _scope_ids: Dictionary[int, int] = {}
var _paused: ReactiveNode

var _run_depth: int:
	get:
		return ReactiveCore.get_run_depth()


## The id of what will stop a new listener or scope: the scope of the node passed
## in or of the node that [method maker_of] finds, else whatever is running. 0 if
## there is none of these.
func parent_of(owner: Node, callback: Callable, report: bool) -> int:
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
## it. Null if whatever is running should: a scope, a derived value, or a listener
## of the same node. A listener of another node should not, because it is most likely
## spawning this one, which has to go on when that listener runs again.
func maker_of(callback: Callable) -> Node:
	var maker: Node = callback.get_object() as Node
	if maker == null or ReactiveCore.get_active_id() == 0:
		return maker
	var running: Variant = ReactiveCore.get_active_fn()
	if running == null:
		return null
	var by: Object = (running as Callable).get_object()
	# X.sync_each runs its functions in listeners of its own. What they make belongs to the row.
	return null if by == maker or by is ReactiveEach else maker


# X.runtime can be replaced, for tests. Each one remembers what was tracking.
func pause() -> void:
	_paused = ReactiveCore.set_active(0)


func resume() -> void:
	ReactiveCore.set_active(_paused.id if _paused != null else 0)
	_paused = null


# The listener still runs: a leak is better than a missing feature.
func _report_unowned() -> void:
	push_error("This listener has no owner, so nothing stops it automatically. "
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


func _release_owner(id: int) -> void:
	var scope: ReactiveScope = _owner_scopes.get(id)
	if scope != null:
		_owner_scopes.erase(id)
		_scope_ids.erase(id)
		scope.stop()


## Hidden child of an owner node. Godot deletes children while their parent still
## works, whichever way the parent goes, but never on reparenting, which makes
## this the one reliable moment to stop the owner's listeners.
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

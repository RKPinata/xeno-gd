class_name ReactiveRuntime
extends ReactiveSystem
## The state and scheduling behind [X]: what is being tracked, how deep the
## current batch is, and which listeners are waiting to run.
##
## A GDScript error only aborts the function it happens in. Callbacks are called
## through [method invoke], so that this is never one of the functions here, which
## have state to restore.

# Marks a node that has listeners or scopes among its dependencies, so that leaf
# listeners can skip looking for children to stop.
const HAS_CHILD_LISTENER: int = 64
# The flags of a listener that is running.
const RUNNING: int = WATCHING | RECURSED_CHECK

var active_sub: ReactiveNode
var batch_depth: int = 0

var _cycle: int = 0
var _notify_index: int = 0
var _queued_length: int = 0
var _queued: Array[ReactiveNode] = []
# Instance id of an owner node -> the scope that is stopped along with it.
var _owner_scopes: Dictionary[int, ReactiveScope] = {}


## Calls user code. A callback that cannot be called (wrong arguments, a freed
## object, an [code]await[/code]) fails in the function that calls it, not in its
## own. This one has nothing to restore, so the caller always gets to.
static func invoke(fn: Callable) -> Variant:
	return fn.call()


func start_batch() -> void:
	batch_depth += 1


func end_batch() -> void:
	batch_depth -= 1
	if batch_depth == 0:
		_flush()


# --- state and derived values ----------------------------------------------


func read_state(state: ReactiveState) -> Variant:
	if state.flags & DIRTY and _update_state(state) and state.subs != null:
		shallow_propagate(state.subs)
	if active_sub != null:
		link(state, active_sub, _cycle)
	return state.current_value


func write_state(state: ReactiveState, value: Variant) -> void:
	if is_same(state.pending_value, value):
		return
	state.pending_value = value
	state.flags = MUTABLE | DIRTY
	if state.subs != null:
		propagate(state.subs, _run_depth > 0)
		if batch_depth == 0:
			_flush()


func read_derived(node: ReactiveDerived.DerivedNode) -> Variant:
	var flags: int = node.flags
	if flags & DIRTY or (flags & PENDING and check_dirty(node.deps, node)):
		if _update_derived(node) and node.subs != null:
			shallow_propagate(node.subs)
	elif flags & PENDING:
		node.flags = flags & ~PENDING
	elif flags == 0:
		node.flags = MUTABLE | RECURSED_CHECK
		var prev_sub: ReactiveNode = active_sub
		active_sub = node
		node.value = node.evaluate()
		active_sub = prev_sub
		node.flags &= ~RECURSED_CHECK
	if active_sub != null:
		link(node, active_sub, _cycle)
	return node.value


## Detaches a derived value whose handle is gone, now or once it loses its last
## subscriber.
func release_derived(node: ReactiveDerived.DerivedNode) -> void:
	node.released = true
	if node.subs == null:
		_unwatched(node)


func mark_changed(read: Callable) -> void:
	var sub: ReactiveNode = ReactiveNode.new()
	# Not WATCHING: notified listeners created by read() would
	# queue it as their parent.
	sub.flags = RECURSED_CHECK
	var prev_sub: ReactiveNode = active_sub
	active_sub = sub
	batch_depth += 1
	invoke(read)
	active_sub = prev_sub
	sub.flags = 0
	var current: ReactiveLink = sub.deps
	while current != null:
		var dep: ReactiveNode = current.dep
		current = unlink(current, sub)
		if dep.subs != null:
			propagate(dep.subs, _run_depth > 0)
			shallow_propagate(dep.subs)
	end_batch()


# --- listeners and scopes --------------------------------------------------


func start_listener(listener: ReactiveListener, owner: Node) -> void:
	_adopt(listener, owner, listener.fn)
	if listener.subs == null:
		_report_unowned()
	_execute(listener)


func stop_listener(listener: ReactiveListener) -> void:
	if not listener.active:
		return
	listener.active = false
	_detach(listener)
	_run_cleanup(listener)
	# Not before the cleanup, which may belong to an object that only this holds. And
	# not never: it may capture the listener itself, which is a reference cycle.
	listener.fn = Callable()


func start_scope(scope: ReactiveScope, fn: Callable, owner: Node) -> void:
	_adopt(scope, owner, fn)
	if fn.is_valid():
		run_in_scope(scope, fn)


func run_in_scope(scope: ReactiveScope, fn: Callable) -> Variant:
	if not scope.active:
		push_warning("Cannot run in a stopped scope.")
		return null
	var prev_sub: ReactiveNode = active_sub
	active_sub = scope
	var result: Variant = invoke(fn)
	active_sub = prev_sub
	if not scope.active:
		_dispose_deps(scope)
	return result


func stop_scope(scope: ReactiveScope) -> void:
	if scope.active:
		scope.active = false
		_detach(scope)


# Gives a new listener or scope exactly one owner that will stop it: the node
# passed in, else whatever is running, else the node its callback belongs to.
func _adopt(child: ReactiveNode, owner: Node, callback: Callable) -> void:
	var parent: ReactiveNode = active_sub
	if owner == null and parent == null:
		owner = callback.get_object() as Node
	if owner != null:
		parent = _scope_of(owner)
	if parent != null:
		link(child, parent, 0)
		parent.flags |= HAS_CHILD_LISTENER


# The listener still runs: a leak is better than a missing feature.
func _report_unowned() -> void:
	push_error("This listener has no owner, so nothing stops it automatically. "
			+ "Pass a node as its owner, or create it in a scope.")


func _scope_of(owner: Node) -> ReactiveScope:
	var id: int = owner.get_instance_id()
	var scope: ReactiveScope = _owner_scopes.get(id)
	if scope == null:
		scope = ReactiveScope.new()
		_owner_scopes[id] = scope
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
		stop_scope(scope)


# --- ReactiveSystem --------------------------------------------------------


func _update(node: ReactiveNode) -> bool:
	if node is ReactiveDerived.DerivedNode:
		return _update_derived(node as ReactiveDerived.DerivedNode)
	if node is ReactiveState:
		return _update_state(node as ReactiveState)
	node.flags = MUTABLE
	return true


# Queues a listener behind its not yet queued ancestors: outer before inner. Not one
# that is running, or it would run again in the middle of its run.
func _notify(node: ReactiveNode) -> void:
	var first: int = _queued_length
	var last: int = first
	while true:
		if last < _queued.size():
			_queued[last] = node
		else:
			_queued.push_back(node)
		last += 1
		node.flags &= ~WATCHING
		while node.subs != null:
			node = node.subs.sub
			if (node.flags & RUNNING) != RUNNING:
				break
		if (node.flags & RUNNING) != WATCHING:
			break
	_queued_length = last
	last -= 1
	while first < last:
		var swapped: ReactiveNode = _queued[first]
		_queued[first] = _queued[last]
		_queued[last] = swapped
		first += 1
		last -= 1


func _unwatched(node: ReactiveNode) -> void:
	if node is ReactiveDerived.DerivedNode:
		if node.deps_tail != null:
			node.flags = MUTABLE | DIRTY
			_dispose_deps(node)
			node.flags = MUTABLE | DIRTY  # A cleanup may have read it meanwhile.
	elif node is ReactiveListener:
		stop_listener(node as ReactiveListener)
	elif node is ReactiveScope:
		stop_scope(node as ReactiveScope)


# --- internals -------------------------------------------------------------


func _update_state(state: ReactiveState) -> bool:
	state.flags = MUTABLE
	var changed: bool = not is_same(state.current_value, state.pending_value)
	state.current_value = state.pending_value
	return changed


func _update_derived(node: ReactiveDerived.DerivedNode) -> bool:
	if node.flags & HAS_CHILD_LISTENER:
		_stop_children(node)
	node.deps_tail = null
	node.flags = MUTABLE | RECURSED_CHECK
	var prev_sub: ReactiveNode = active_sub
	active_sub = node
	_cycle += 1
	var old_value: Variant = node.value
	node.value = node.evaluate()
	active_sub = prev_sub
	node.flags &= ~RECURSED_CHECK
	_purge_deps(node)
	if node.released and node.subs == null:
		_unwatched(node)
	return not is_same(old_value, node.value)


func _flush() -> void:
	while _notify_index < _queued_length:
		var listener: ReactiveListener = _queued[_notify_index]
		_queued[_notify_index] = null
		_notify_index += 1
		_run_if_dirty(listener)
	_notify_index = 0
	_queued_length = 0


func _run_if_dirty(listener: ReactiveListener) -> void:
	var flags: int = listener.flags
	if flags & DIRTY or (flags & PENDING and check_dirty(listener.deps, listener)):
		if listener.active and not listener.fn.is_valid():
			stop_listener(listener)  # The object behind the callback was freed.
		if listener.active and flags & HAS_CHILD_LISTENER:
			_stop_children(listener)
		if listener.active:
			_run_cleanup(listener)
		if not listener.active:
			return
		listener.deps_tail = null
		listener.flags = RUNNING
		_cycle += 1
		_execute(listener)
		_purge_deps(listener)
	elif listener.deps != null:
		listener.flags = WATCHING | (flags & HAS_CHILD_LISTENER)


func _execute(listener: ReactiveListener) -> void:
	var prev_sub: ReactiveNode = active_sub
	active_sub = listener
	_run_depth += 1
	var fn: Callable = listener.fn  # Outlives a stop() from within.
	var result: Variant = invoke(fn)
	_run_depth -= 1
	active_sub = prev_sub
	listener.flags &= ~RECURSED_CHECK
	if not _passed.is_empty():
		_let_through()
	if result is Callable:
		listener.cleanup = result
	if not listener.active:
		# Stopped by its own run: let go of what it has read and created since.
		_dispose_deps(listener)
		_run_cleanup(listener)


func _run_cleanup(listener: ReactiveListener) -> void:
	var cleanup: Callable = listener.cleanup
	listener.cleanup = Callable()
	if cleanup.is_valid():
		var prev_sub: ReactiveNode = active_sub
		active_sub = null
		invoke(cleanup)
		active_sub = prev_sub


func _stop_children(parent: ReactiveNode) -> void:
	var current: ReactiveLink = parent.deps_tail
	while current != null:
		var prev: ReactiveLink = current.prev_dep
		if current.dep is ReactiveListener or current.dep is ReactiveScope:
			unlink(current, parent)
		current = prev


func _detach(node: ReactiveNode) -> void:
	node.flags = 0
	_dispose_deps(node)
	if node.subs != null:
		unlink(node.subs, node.subs.sub)


# Newest first, so that nested listeners are stopped in reverse creation order.
func _dispose_deps(sub: ReactiveNode) -> void:
	var current: ReactiveLink = sub.deps_tail
	while current != null:
		var prev: ReactiveLink = current.prev_dep
		unlink(current, sub)
		current = prev


# Drops the dependencies that the latest run did not read again.
func _purge_deps(sub: ReactiveNode) -> void:
	var current: ReactiveLink = sub.deps_tail.next_dep if sub.deps_tail != null else sub.deps
	while current != null:
		current = unlink(current, sub)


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

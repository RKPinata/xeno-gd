class_name ReactiveRuntime
extends ReactiveSystem
## The state and scheduling behind [Reactive]: what is being tracked, how deep
## the current batch is, and which effects are waiting to run.
##
## Port of alien-signals 3.2.1 [code]src/index.ts[/code]. Upstream's
## [code]try/finally[/code] blocks become plain sequences because a GDScript
## error only aborts the function it happens in, which [method invoke] makes sure
## is never one of these. The differences that follow from
## that are listed in docs/upstream.md in the repository.

# Marks a node that has effects or scopes among its dependencies, so that leaf
# effects can skip looking for children to stop.
const HAS_CHILD_EFFECT: int = 64

var active_sub: ReactiveNode
var batch_depth: int = 0

var _cycle: int = 0
var _run_depth: int = 0
var _notify_index: int = 0
var _queued_length: int = 0
var _queued: Array[ReactiveNode] = []
# Instance id of an owner node -> the scope that is stopped along with it.
var _owner_scopes: Dictionary[int, ReactiveEffectScope] = {}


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


# --- refs and computeds ----------------------------------------------------


func read_ref(ref: ReactiveRef) -> Variant:
	if ref.flags & DIRTY and _update_ref(ref) and ref.subs != null:
		shallow_propagate(ref.subs)
	if active_sub != null:
		link(ref, active_sub, _cycle)
	return ref.current_value


func write_ref(ref: ReactiveRef, value: Variant) -> void:
	if is_same(ref.pending_value, value):
		return
	ref.pending_value = value
	ref.flags = MUTABLE | DIRTY
	if ref.subs != null:
		propagate(ref.subs, _run_depth > 0)
		if batch_depth == 0:
			_flush()


func read_computed(node: ReactiveComputed.ComputedNode) -> Variant:
	var flags: int = node.flags
	if flags & DIRTY or (flags & PENDING and check_dirty(node.deps, node)):
		if _update_computed(node) and node.subs != null:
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


## Detaches a computed whose handle is gone, now or once it loses its last
## subscriber. Upstream leaves this to the garbage collector.
func release_computed(node: ReactiveComputed.ComputedNode) -> void:
	node.released = true
	if node.subs == null:
		_unwatched(node)


func trigger(read: Callable) -> void:
	var sub: ReactiveNode = ReactiveNode.new()
	# Not WATCHING, unlike upstream: notified effects created by read() would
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


# --- effects and scopes ----------------------------------------------------


func start_effect(effect: ReactiveEffect, owner: Node) -> void:
	_adopt(effect, owner, effect.fn)
	if effect.subs == null:
		_report_unowned()
	_execute(effect)


func stop_effect(effect: ReactiveEffect) -> void:
	if not effect.active:
		return
	effect.active = false
	effect.fn = Callable()  # It may capture the effect itself: a reference cycle.
	_detach(effect)
	_run_cleanup(effect)


func start_scope(scope: ReactiveEffectScope, fn: Callable, owner: Node) -> void:
	_adopt(scope, owner, fn)
	if fn.is_valid():
		run_in_scope(scope, fn)


func run_in_scope(scope: ReactiveEffectScope, fn: Callable) -> Variant:
	if not scope.active:
		push_warning("Cannot run in a stopped effect scope.")
		return null
	var prev_sub: ReactiveNode = active_sub
	active_sub = scope
	var result: Variant = invoke(fn)
	active_sub = prev_sub
	if not scope.active:
		_dispose_deps(scope)
	return result


func stop_scope(scope: ReactiveEffectScope) -> void:
	if scope.active:
		scope.active = false
		_detach(scope)


# Gives a new effect or scope exactly one owner that will stop it: the node
# passed in, else whatever is running, else the node its callback belongs to.
func _adopt(child: ReactiveNode, owner: Node, callback: Callable) -> void:
	var parent: ReactiveNode = active_sub
	if owner == null and parent == null:
		owner = callback.get_object() as Node
	if owner != null:
		parent = _scope_of(owner)
	if parent != null:
		link(child, parent, 0)
		parent.flags |= HAS_CHILD_EFFECT


# The effect still runs: a leak is better than a missing feature.
func _report_unowned() -> void:
	push_error("This effect has no owner, so nothing stops it automatically. "
			+ "Pass a node as its owner, or create it in an effect scope.")


func _scope_of(owner: Node) -> ReactiveEffectScope:
	var id: int = owner.get_instance_id()
	var scope: ReactiveEffectScope = _owner_scopes.get(id)
	if scope == null:
		scope = ReactiveEffectScope.new()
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
	var scope: ReactiveEffectScope = _owner_scopes.get(id)
	if scope != null:
		_owner_scopes.erase(id)
		stop_scope(scope)


# --- ReactiveSystem --------------------------------------------------------


func _update(node: ReactiveNode) -> bool:
	if node is ReactiveComputed.ComputedNode:
		return _update_computed(node as ReactiveComputed.ComputedNode)
	if node is ReactiveRef:
		return _update_ref(node as ReactiveRef)
	node.flags = MUTABLE
	return true


# Queues an effect behind its not yet queued ancestors: outer before inner.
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
		if node.subs == null:
			break
		node = node.subs.sub
		if not (node.flags & WATCHING):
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
	if node is ReactiveComputed.ComputedNode:
		if node.deps_tail != null:
			node.flags = MUTABLE | DIRTY
			_dispose_deps(node)
			node.flags = MUTABLE | DIRTY  # A cleanup may have read it meanwhile.
	elif node is ReactiveEffect:
		stop_effect(node as ReactiveEffect)
	elif node is ReactiveEffectScope:
		stop_scope(node as ReactiveEffectScope)


# --- internals -------------------------------------------------------------


func _update_ref(ref: ReactiveRef) -> bool:
	ref.flags = MUTABLE
	var changed: bool = not is_same(ref.current_value, ref.pending_value)
	ref.current_value = ref.pending_value
	return changed


func _update_computed(node: ReactiveComputed.ComputedNode) -> bool:
	if node.flags & HAS_CHILD_EFFECT:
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
		var effect: ReactiveEffect = _queued[_notify_index]
		_queued[_notify_index] = null
		_notify_index += 1
		_run_if_dirty(effect)
	_notify_index = 0
	_queued_length = 0


func _run_if_dirty(effect: ReactiveEffect) -> void:
	var flags: int = effect.flags
	if flags & DIRTY or (flags & PENDING and check_dirty(effect.deps, effect)):
		if effect.active and not effect.fn.is_valid():
			stop_effect(effect)  # The object behind the callback was freed.
		if effect.active and flags & HAS_CHILD_EFFECT:
			_stop_children(effect)
		if effect.active:
			_run_cleanup(effect)
		if not effect.active:
			return
		effect.deps_tail = null
		effect.flags = WATCHING | RECURSED_CHECK
		_cycle += 1
		_execute(effect)
		_purge_deps(effect)
	elif effect.deps != null:
		effect.flags = WATCHING | (flags & HAS_CHILD_EFFECT)


func _execute(effect: ReactiveEffect) -> void:
	var prev_sub: ReactiveNode = active_sub
	active_sub = effect
	_run_depth += 1
	var fn: Callable = effect.fn  # Outlives a stop() from within.
	var result: Variant = invoke(fn)
	_run_depth -= 1
	active_sub = prev_sub
	effect.flags &= ~RECURSED_CHECK
	if result is Callable:
		effect.cleanup = result
	if not effect.active:
		# Stopped by its own run: let go of what it has read and created since.
		_dispose_deps(effect)
		_run_cleanup(effect)


func _run_cleanup(effect: ReactiveEffect) -> void:
	var cleanup: Callable = effect.cleanup
	effect.cleanup = Callable()
	if cleanup.is_valid():
		var prev_sub: ReactiveNode = active_sub
		active_sub = null
		invoke(cleanup)
		active_sub = prev_sub


func _stop_children(parent: ReactiveNode) -> void:
	var current: ReactiveLink = parent.deps_tail
	while current != null:
		var prev: ReactiveLink = current.prev_dep
		if current.dep is ReactiveEffect or current.dep is ReactiveEffectScope:
			unlink(current, parent)
		current = prev


func _detach(node: ReactiveNode) -> void:
	node.flags = 0
	_dispose_deps(node)
	if node.subs != null:
		unlink(node.subs, node.subs.sub)


# Newest first, so that nested effects are stopped in reverse creation order.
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
## this the one reliable moment to stop the owner's effects.
class OwnerGuard extends Node:
	var owner_id: int

	func attach() -> void:
		if get_parent() == null:
			(instance_from_id(owner_id) as Node).add_child(self, false, Node.INTERNAL_MODE_BACK)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			Reactive.runtime._release_owner(owner_id)

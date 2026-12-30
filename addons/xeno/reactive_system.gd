@abstract
class_name ReactiveSystem
extends RefCounted
## The push-pull propagation algorithm, independent of what the nodes mean.
##
## What the nodes mean is left to three abstract methods: [method _update],
## [method _notify] and [method _unwatched]. [ReactiveRuntime] is the
## implementation behind [X]. Extend this class only to build a different set of
## primitives on the same algorithm.

const MUTABLE: int = ReactiveNode.Flags.MUTABLE
const WATCHING: int = ReactiveNode.Flags.WATCHING
const RECURSED_CHECK: int = ReactiveNode.Flags.RECURSED_CHECK
const RECURSED: int = ReactiveNode.Flags.RECURSED
const DIRTY: int = ReactiveNode.Flags.DIRTY
const PENDING: int = ReactiveNode.Flags.PENDING

# Suspended traversals. Shared by every (possibly re-entrant) traversal, each of
# which pops exactly what it pushed, so walking the graph allocates nothing.
var _stack: Array[ReactiveLink] = []
# How many listeners are running, one inside the other. Only ReactiveRuntime counts
# them, and only it empties _passed. In any other system both stay as they are.
var _run_depth: int = 0
# Pending nodes that writes of the running listeners went through. See _let_through().
var _passed: Array[ReactiveNode] = []


## Re-evaluates a stale dependency. Returns whether its value changed.
@abstract func _update(node: ReactiveNode) -> bool


## Called when a watching node may need to run.
@abstract func _notify(node: ReactiveNode) -> void


## Called when a node has lost its last subscriber.
@abstract func _unwatched(node: ReactiveNode) -> void


## Records that [param sub] read [param dep]. Reuses the link of the previous
## run when dependencies are read in the same order.
func link(dep: ReactiveNode, sub: ReactiveNode, version: int) -> void:
	var prev_dep: ReactiveLink = sub.deps_tail
	if prev_dep != null and prev_dep.dep == dep:
		return
	var next_dep: ReactiveLink = prev_dep.next_dep if prev_dep != null else sub.deps
	if next_dep != null and next_dep.dep == dep:
		next_dep.version = version
		sub.deps_tail = next_dep
		return
	var prev_sub: ReactiveLink = dep.subs_tail
	if prev_sub != null and prev_sub.version == version and prev_sub.sub == sub:
		return
	var new_link: ReactiveLink = ReactiveLink.new()
	new_link.version = version
	new_link.dep = dep
	new_link.sub = sub
	new_link.prev_dep = prev_dep
	new_link.next_dep = next_dep
	new_link.prev_sub = prev_sub
	sub.deps_tail = new_link
	dep.subs_tail = new_link
	if next_dep != null:
		next_dep.prev_dep = new_link
	if prev_dep != null:
		prev_dep.next_dep = new_link
	else:
		sub.deps = new_link
	if prev_sub != null:
		prev_sub.next_sub = new_link
	else:
		dep.subs = new_link


## Removes a link from both of its lists and returns the subscriber's next one.
## Does nothing to a link that is already removed: stopping a listener runs user
## code, which may stop the very listeners that a caller is iterating over.
func unlink(old_link: ReactiveLink, sub: ReactiveNode) -> ReactiveLink:
	if old_link.version == ReactiveLink.REMOVED:
		return old_link.next_dep
	old_link.version = ReactiveLink.REMOVED
	var dep: ReactiveNode = old_link.dep
	var prev_dep: ReactiveLink = old_link.prev_dep
	var next_dep: ReactiveLink = old_link.next_dep
	var next_sub: ReactiveLink = old_link.next_sub
	var prev_sub: ReactiveLink = old_link.prev_sub
	if next_dep != null:
		next_dep.prev_dep = prev_dep
	# In the middle of a run the tail is not the last link, but how far it got.
	if sub.deps_tail == old_link:
		sub.deps_tail = prev_dep
	if prev_dep != null:
		prev_dep.next_dep = next_dep
	else:
		sub.deps = next_dep
	if next_sub != null:
		next_sub.prev_sub = prev_sub
	else:
		dep.subs_tail = prev_sub
	if prev_sub != null:
		prev_sub.next_sub = next_sub
	else:
		dep.subs = next_sub
		if next_sub == null:
			_unwatched(dep)
	return next_dep


## Push phase: marks everything downstream of [param from] as pending and
## notifies the listeners it reaches. Nothing is evaluated.
func propagate(from: ReactiveLink, inner_write: bool) -> void:
	var current: ReactiveLink = from
	var next: ReactiveLink = current.next_sub
	var base: int = _stack.size()

	while true:
		var sub: ReactiveNode = current.sub
		var flags: int = sub.flags

		if not (flags & (RECURSED_CHECK | RECURSED | DIRTY | PENDING)):
			sub.flags = flags | PENDING
			if inner_write:
				sub.flags |= RECURSED
		elif not (flags & (RECURSED_CHECK | RECURSED)):
			flags = 0
		elif not (flags & RECURSED_CHECK):
			sub.flags = (flags & ~RECURSED) | PENDING
			if _run_depth > 0:
				_passed.push_back(sub)
		elif not (flags & (DIRTY | PENDING)) and _is_valid_link(current, sub):
			sub.flags = flags | RECURSED | PENDING
			flags &= MUTABLE
		else:
			flags = 0

		if flags & WATCHING:
			_notify(sub)

		if flags & MUTABLE:
			var sub_subs: ReactiveLink = sub.subs
			if sub_subs != null:
				current = sub_subs
				if current.next_sub != null:
					_stack.push_back(next)
					next = current.next_sub
				continue

		current = next
		while current == null and _stack.size() > base:
			current = _stack.pop_back()
		if current == null:
			return
		next = current.next_sub


## Pull phase: walks upstream from a pending [param sub], updating stale
## dependencies in order. Returns whether [param sub] really has to run.
##
## An update runs user code that may detach the very nodes being walked, hence
## the null checks.
func check_dirty(from: ReactiveLink, sub: ReactiveNode) -> bool:
	if from == null:
		return false
	var current: ReactiveLink = from
	var depth: int = 0
	var dirty: bool = false
	var mark: ReactiveNode = null

	while true:
		var dep: ReactiveNode = current.dep
		var flags: int = dep.flags

		if sub.flags & DIRTY:
			dirty = true
		elif (flags & (MUTABLE | DIRTY)) == (MUTABLE | DIRTY):
			var subs: ReactiveLink = dep.subs
			if _update(dep):
				if subs != null and subs.next_sub != null:
					shallow_propagate(subs)
				dirty = true
		elif (flags & (MUTABLE | PENDING)) == (MUTABLE | PENDING) and dep.deps != null:
			_stack.push_back(current)
			current = dep.deps
			sub = dep
			depth += 1
			# Going in a circle passes the same node again. The mark moves up at
			# depths 1, 2, 4, 8 and so on, so in the end it is on the circle.
			if dep == mark and _is_circle(dep, depth):
				_stack.resize(_stack.size() - depth)
				push_error("Derived values read each other in a circle. "
						+ "One of them gets the previous value of another.")
				# Running the getters gets out of it: one that is running already
				# gives its previous value.
				return true
			if depth & (depth - 1) == 0:
				mark = dep
			continue

		if not dirty and current.next_dep != null:
			current = current.next_dep
			continue

		var descend: bool = false
		while depth > 0:
			depth -= 1
			current = _stack.pop_back()
			if dirty:
				var subs: ReactiveLink = sub.subs
				if _update(sub):
					if subs != null and subs.next_sub != null:
						shallow_propagate(subs)
					sub = current.sub
					continue
				dirty = false
			else:
				sub.flags &= ~PENDING
			sub = current.sub
			if current.next_dep != null:
				current = current.next_dep
				descend = true
				break

		if not descend:
			return dirty and sub.flags != 0
	return false


## Turns the pending direct subscribers of a changed node into dirty ones.
func shallow_propagate(from: ReactiveLink) -> void:
	var current: ReactiveLink = from
	while current != null:
		var sub: ReactiveNode = current.sub
		var flags: int = sub.flags
		if (flags & (PENDING | DIRTY)) == PENDING:
			sub.flags = flags | DIRTY
			if (flags & (WATCHING | RECURSED_CHECK)) == WATCHING:
				_notify(sub)
		current = current.next_sub


# To call when a listener has run. Without the flag, the next write would stop at these
# nodes, and never get through to that listener. During the run nothing needs it:
# all that is behind them is queued already, or running.
func _let_through() -> void:
	var passed: Array[ReactiveNode] = _passed
	_passed = []  # Letting go of a node can run a destructor that writes.
	for node: ReactiveNode in passed:
		if node.flags & PENDING:
			node.flags |= RECURSED


# Whether the way up to the node, the last [param depth] links, went through it before.
func _is_circle(node: ReactiveNode, depth: int) -> bool:
	for i: int in range(_stack.size() - depth, _stack.size() - 1):
		if _stack[i].dep == node:
			return true
	return false


# Whether the link was (re)confirmed by the run that is still in progress.
func _is_valid_link(check: ReactiveLink, sub: ReactiveNode) -> bool:
	var current: ReactiveLink = sub.deps_tail
	while current != null:
		if current == check:
			return true
		current = current.prev_dep
	return false

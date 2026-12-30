extends "run.gd"
## run.gd with actions for what alien-signals does not have (see more.py): dropping handles, scopes
## that run again, owner nodes, on_change, callbacks that fail or are freed. It only compares the
## native core with the GDScript addon.

const NO_LIMIT: int = 1 << 40
const FIRST_MADE: int = 100

# Derived values made by the program. One may only read older ones, and the program's computeds are
# older than all of these: they must not depend on each other in a circle. `_limit` is the first one
# that the running callback may not read.
var _made: Dictionary[int, ReactiveDerived]
var _made_count: int = FIRST_MADE
var _limit: int = NO_LIMIT
var _limits: Dictionary[int, int]  # Of handles, by instance id.
var _targets: Array[Target]
var _owners: Array[Node]
var _opened: int
var _closing: bool
var _failing: bool
var _held: ReactiveDerived  # The next callback captures this and nothing else keeps it.
var _held_id: int


## Its methods are callbacks, until it is freed.
class Target extends Object:
	var play: Callable
	var running: int = 0

	func react() -> Variant:
		running += 1
		var result: Variant = play.call()
		running -= 1
		return result


func _after_step() -> void:
	_limit = NO_LIMIT
	_failing = false
	if _program.look:
		for handle: Variant in _handles:
			var node: ReactiveNode = handle
			_log.push_back("%d%s%s%s" % [node.flags, "d" if node.deps != null else "", "s" if node.subs != null else "", "a" if handle.active else ""])
		for id: int in _made:
			var node: ReactiveNode = _made[id].node
			_log.push_back("%d:%d%s%s" % [id, node.flags, "d" if node.deps != null else "", "s" if node.subs != null else ""])
		for ref: ReactiveState in _refs:
			_log.push_back("%d%s%d" % [ref.flags, "s" if ref.subs != null else "", _unwrap(ref.pending_value)])


func _before_check() -> void:
	_fuel = FUEL
	_closing = true
	while _opened > 0:
		_opened -= 1
		X.end_batch()
	_log.push_back("|")


func _clear() -> void:
	for owner: Node in _owners:
		owner.free()
	for target: Target in _targets:
		target.free()
	_owners.clear()
	_targets.clear()
	_made.clear()
	_held = null
	_limits.clear()
	_made_count = FIRST_MADE
	_opened = 0
	_closing = false
	_limit = NO_LIMIT
	_failing = false


func _create_computed(definition: Dictionary, index: int) -> ReactiveDerived:
	return X.derived(_getter(definition, "c%d" % index, index))


func _getter(definition: Dictionary, label: String, limit: int) -> Callable:
	var canary: Canary = Canary.new()
	var held: ReactiveDerived = _held if _held_id < limit else null
	_held = null
	var body: Callable = func(previous: Variant) -> Variant:
		canary.sing()
		var outer: int = _limit
		var outer_failing: bool = _failing
		_limit = limit
		_failing = false
		var sum: Array[int] = [_unwrap(previous) if definition.previous else 0]
		_read_held(held, sum)
		_log.push_back("<" + label)
		_run(definition.body, sum)
		_log.push_back("%s:%d" % [label, sum[0]])
		_limit = outer
		var fails: bool = _failing
		_failing = outer_failing
		if fails:  # An error aborts the function it happens in, which then returns null.
			var nothing: Variant = null
			nothing.fail()
		return _wrap(sum[0] % int(definition.modulo))
	match definition.get("shape", ""):
		"plain":
			return func() -> Variant: return body.call(null)
		"optional":
			return func(previous: Variant = null) -> Variant: return body.call(previous)
		"wrong":
			return func(a: Variant, _b: Variant) -> Variant: return body.call(a)
	return body


func _create_effect(body: Array, cleanup: Variant) -> ReactiveListener:
	return _keep(X.sync(_callback(body, cleanup)))


func _read_held(held: ReactiveDerived, sum: Array[int]) -> void:
	if held != null:
		sum[0] += _unwrap(held.value if _effects % 2 else X.untracked(func() -> Variant: return held.value))


func _keep(handle: Variant) -> Variant:
	_limits[handle.get_instance_id()] = _limit
	return handle


func _callback(body: Array, cleanup: Variant) -> Callable:
	var id: int = _effects
	_effects += 1
	var canary: Canary = Canary.new()
	var limit: int = _limit
	var held: ReactiveDerived = _held if _held_id < limit else null
	_held = null
	return func() -> Variant:
		canary.sing()
		var outer: int = _limit
		var outer_failing: bool = _failing
		_limit = limit
		_failing = false
		var sum: Array[int] = [0]
		_read_held(held, sum)
		_log.push_back("<e%d" % id)
		_run(body, sum)
		_log.push_back("e%d:%d" % [id, sum[0]])
		_limit = outer
		var fails: bool = _failing
		_failing = outer_failing
		if fails:
			var nothing: Variant = null
			nothing.fail()
		if cleanup == null:
			return null
		var second: Canary = Canary.new()
		return func() -> void:
			second.sing()
			var around: int = _limit
			var around_failing: bool = _failing
			_limit = limit
			_failing = false
			_log.push_back("x%d" % id)
			_run(cleanup, [sum[0]] as Array[int])
			_limit = around
			_failing = around_failing


func _run(body: Array, sum: Array[int]) -> void:
	for action: Array in body:
		if _failing:
			return
		_act(action, sum)


func _pick(count: float, size: int) -> int:
	return int(count) % size if size > 0 else -1


func _act(action: Array, sum: Array[int]) -> void:
	if _fuel <= 0:
		super._act(action, sum)
		return
	match action[0]:
		"make":
			_made_count += 1
			var limit: int = mini(_limit, _made_count)
			_made[_made_count] = X.derived(_getter(action[1], "m%d" % _made_count, limit))
		"computed":
			if action[1] >= _limit:
				_fuel -= 1
				return
			super._act(action, sum)
			return
		"made":
			var ids: Array = _made.keys().filter(func(id: int) -> bool: return id < _limit)
			var index: int = _pick(action[1], ids.size())
			if index >= 0:
				sum[0] += _unwrap(_made[ids[index]].value)
		"drop_made":
			var index: int = _pick(action[1], _made.size())
			if index >= 0:
				_made.erase(_made.keys()[index])
		"hold":
			var ids: Array = _made.keys().filter(func(id: int) -> bool: return id < _limit)
			var index: int = _pick(action[1], ids.size())
			if index >= 0:
				_held = _made[ids[index]]
				_held_id = ids[index]
				_made.erase(ids[index])
		"drop_ref":
			_starved = true  # Computeds may go on with the old one.
			_refs[action[1]] = X.state(_wrap((sum[0] + int(action[2])) % 7))
		"drop_handle":
			var index: int = _pick(action[1], _handles.size())
			if index >= 0 and (_handles[index].subs != null or not _handles[index].active):
				_handles.remove_at(index)
		"run_scope":
			var scopes: Array = _handles.filter(func(handle: Variant) -> bool: return handle is ReactiveScope)
			var index: int = _pick(action[1], scopes.size())
			if index >= 0:
				var outer: int = _limit
				_limit = _limits.get(scopes[index].get_instance_id(), 0)
				_log.push_back("run")
				scopes[index].run(_run.bind(action[2], sum))
				_limit = outer
		"open":
			if _closing:
				return
			_opened += 1
			X.start_batch()
		"close":
			if _opened > 0:
				_opened -= 1
				X.end_batch()
		"active":
			var index: int = _pick(action[1], _handles.size())
			var sub: ReactiveNode = _handles[index] if index >= 0 and _handles[index].active else null
			var before: ReactiveNode = X.set_active_sub(sub)
			for ref: float in action[2]:
				sum[0] += _unwrap(_refs[int(ref)].value)
			_log.push_back("same" if X.get_active_sub() == sub else "other")
			X.set_active_sub(before)
		"mark":
			X.mark_changed(_refs[action[1]])
		"mark_made":
			var ids: Array = _made.keys().filter(func(id: int) -> bool: return id < _limit)
			var index: int = _pick(action[1], ids.size())
			if index >= 0:
				X.mark_changed(_made[ids[index]])
		"on_change":
			_handles.push_back(_keep(_watch(action)))
		"target":
			var target: Target = Target.new()
			target.play = _callback(action[1], action[2])
			_targets.push_back(target)
			_handles.push_back(_keep(X.sync(target.react)))
		"free_target":
			var index: int = _pick(action[1], _targets.size())
			if index >= 0 and _targets[index].running == 0:  # Else Godot itself crashes.
				_targets.pop_at(index).free()
		"owned":
			if _owners.size() < 3:
				_owners.push_back(Node.new())
			_handles.push_back(_keep(X.sync(_callback(action[2], action[3]), _owners[_pick(action[1], _owners.size())])))
		"free_owner":
			var index: int = _pick(action[1], _owners.size())
			if index >= 0:
				var owner: Node = _owners[index]
				_owners.remove_at(index)
				_log.push_back("free")
				owner.free()
		"fail":
			_failing = true
		"bad_sync":
			var callback: Callable = [Callable(), func(_a: Variant) -> void: pass, Callable(self, "no_such_method")][int(action[1])]
			_handles.push_back(_keep(X.sync(callback)))
		_:
			super._act(action, sum)
			return
	_fuel -= 1


func _watch(action: Array) -> ReactiveListener:
	var source: Variant
	match action[1]:
		"ref":
			source = _refs[action[2]]
		"computed":
			source = _computeds[action[2]] if action[2] < _limit else _refs[0]
		"getter":
			source = _getter(action[2], "g", _limit)
	var id: int = _effects
	_effects += 1
	var body: Callable = _callback(action[4], action[5])
	var log_change: Callable = func(now: Variant, before: Variant) -> void:
		_log.push_back("change%d %s %s" % [id, _show(now), _show(before)])
	match int(action[3]):
		0:
			return X.on_change(source, body)
		1:
			return X.on_change(source, func(now: Variant) -> Variant:
				log_change.call(now, null)
				return body.call())
	return X.on_change(source, func(now: Variant, before: Variant) -> Variant:
		log_change.call(now, before)
		return body.call())


func _show(value: Variant) -> String:
	return "null" if value == null else str(_unwrap(value))

extends SceneTree
## Runs programs (see generate.py) on this port and records what they do.
## Keep in step with run.mjs: both must write the same trace.
##   godot --headless --path . -s res://tools/fuzz/run.gd -- PROGRAMS TRACES
##
## Also checks what JavaScript cannot: that nothing leaks, and that pure
## computeds equal what a naive evaluation of the program gives.
##
## This version is for the native core. Its graph is shared by all runtimes, so a
## new one does not start afresh: after each program, everything has to be back to
## what it was before. XENO_FUZZ_VALUES chooses what the refs and computeds hold:
## "int" (default), or the same numbers as "string" or "object", which the core has
## to copy and free.

const FUEL: int = 60
const Usage: GDScript = preload("usage.gd")  # Differs between the native and the GDScript addon.

var _program: Dictionary
var _log: PackedStringArray
var _fuel: int
var _starved: bool
var _effects: int
var _refs: Array[ReactiveState]
var _computeds: Array[ReactiveDerived]
var _handles: Array
var _values: String = OS.get_environment("XENO_FUZZ_VALUES")
var _boxes: Array[Box]


# The same number is always the same object, so they compare like numbers.
class Box:
	var number: int


# Captured by every callback, so that one that is never freed shows up as a leaked object.
class Canary:
	func sing() -> void:
		pass


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var programs: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var traces: Array[Dictionary] = []
	for i: int in 7:
		_boxes.push_back(Box.new())
		_boxes[i].number = i
	Engine.print_error_messages = false  # Programs create effects without owners.
	_trace(programs[0])  # The first run creates objects that stay.
	for program: Dictionary in programs:
		traces.push_back(_trace(program))
	Engine.print_error_messages = true
	FileAccess.open(args[1], FileAccess.WRITE).store_string(JSON.stringify(traces))
	quit()


func _trace(program: Dictionary) -> Dictionary:
	X.runtime = ReactiveRuntime.new()
	var objects: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var nodes: int = Usage.nodes()
	var links: int = Usage.links()
	var problems: PackedStringArray = []
	_program = program
	_log = []
	_starved = false
	_effects = 0
	for i: int in int(program.refs):
		_refs.push_back(X.state(_wrap(0)))
	for i: int in (program.computeds as Array).size():
		_computeds.push_back(_create_computed(program.computeds[i], i))

	for step: Array in program.steps:
		_fuel = FUEL
		var sum: Array[int] = [0]
		_act(step, sum)
		_log.push_back("=%d |" % sum[0])
		_after_step()
	_before_check()
	_fuel = FUEL
	for i: int in _computeds.size():
		_log.push_back("C%d=%d" % [i, _value_of(i)])
	for i: int in _refs.size():
		_log.push_back("R%d=%d" % [i, _unwrap(_refs[i].value)])
	var trace: String = " ".join(_log)

	for i: int in _computeds.size():
		if not _starved and _is_pure(program.computeds[i]):
			_fuel = 1_000_000
			if _value_of(i) != _expected(i):
				problems.push_back("computed %d is stale" % i)
	_check_idle(problems, "after the steps")
	var queued: int = Usage.queued()

	_fuel = 0
	while not _handles.is_empty():
		_handles.pop_back().stop()
	_refs.clear()
	_computeds.clear()
	_clear()
	# A listener can be queued by a read, and then waits for the next write. That is
	# how it is upstream too. What is stopped has to stay quiet.
	var entries: int = _log.size()
	X.batch(func() -> void: pass)
	if _log.size() != entries:
		problems.push_back("something ran after it was stopped")
	if Usage.queued() != 0:
		problems.push_back("something is still queued")
	_check_idle(problems, "after stopping everything")
	if Usage.nodes() != nodes:
		problems.push_back("%d nodes leaked" % (Usage.nodes() - nodes))
	if Usage.links() != links:
		problems.push_back("%d links leaked" % (Usage.links() - links))
	for box: Box in _boxes:
		if box.get_reference_count() != 2:  # The array and `box`.
			problems.push_back("value %d has %d references too many" % [box.number, box.get_reference_count() - 2])
	X.runtime = ReactiveRuntime.new()
	var leaked: int = int(Performance.get_monitor(Performance.OBJECT_COUNT)) - objects
	if leaked != 0:
		problems.push_back("%d objects leaked" % leaked)
	return {log = trace, problems = problems, queued = queued}


# For more.gd.
func _after_step() -> void:
	pass


func _before_check() -> void:
	pass


func _clear() -> void:
	pass


func _check_idle(problems: PackedStringArray, when: String) -> void:
	if X.get_active_sub() != null or X.get_batch_depth() != 0:
		problems.push_back("tracking or batching was not restored " + when)
	if Usage.running() != 0:
		problems.push_back("something is still running " + when)


func _wrap(number: int) -> Variant:
	match _values:
		"string":
			return "number %d" % number
		"object":
			return _boxes[number]
	return number


func _unwrap(value: Variant) -> int:
	if value is String:
		return int((value as String).trim_prefix("number "))
	if value is Box:
		return (value as Box).number
	return value if value != null else 0


func _value_of(index: int) -> int:
	# Null while the computed is in the middle of its first evaluation.
	return _unwrap(_computeds[index].value)


func _create_computed(definition: Dictionary, index: int) -> ReactiveDerived:
	var canary: Canary = Canary.new()
	return X.derived(func(previous: Variant) -> Variant:
		canary.sing()
		var sum: Array[int] = [_unwrap(previous) if definition.previous else 0]
		_log.push_back("<c%d" % index)
		_run(definition.body, sum)
		_log.push_back("c%d:%d" % [index, sum[0]])
		return _wrap(sum[0] % int(definition.modulo)))


func _create_effect(body: Array, cleanup: Variant) -> ReactiveListener:
	var id: int = _effects
	_effects += 1
	var canary: Canary = Canary.new()
	return X.sync(func() -> Variant:
		canary.sing()
		var sum: Array[int] = [0]
		_log.push_back("<e%d" % id)
		_run(body, sum)
		_log.push_back("e%d:%d" % [id, sum[0]])
		if cleanup == null:
			return null
		var second: Canary = Canary.new()
		return func() -> void:
			second.sing()
			_log.push_back("x%d" % id)
			_run(cleanup, [sum[0]] as Array[int]))


func _run(body: Array, sum: Array[int]) -> void:
	for action: Array in body:
		_act(action, sum)


func _act(action: Array, sum: Array[int]) -> void:
	_fuel -= 1
	if _fuel < 0:
		_starved = true
		return
	match action[0]:
		"read":
			sum[0] += _unwrap(_refs[action[1]].value)
		"computed":
			sum[0] += _value_of(action[1])
		"if":
			_run(action[2] if _unwrap(_refs[action[1]].value) % 2 else action[3], sum)
		"write":
			_refs[action[1]].value = _wrap((sum[0] + int(action[2])) % 7)
		"effect":
			_handles.push_back(_create_effect(action[1], action[2]))
		"scope":
			_handles.push_back(X.scope(_run.bind(action[1], sum)))
		"batch":
			X.batch(_run.bind(action[1], sum))
		"untracked":
			X.untracked(_run.bind(action[1], sum))
		"trigger":
			X.mark_changed(func() -> void:
				for index: float in action[1]:
					_refs[int(index)].value)
		"recurse":
			var sub: ReactiveNode = X.get_active_sub()
			if sub != null:
				sub.flags &= ~ReactiveNode.Flags.RECURSED_CHECK
		"stop":
			if not _handles.is_empty():
				var index: int = int(action[1]) % _handles.size()
				_log.push_back("stop%d" % index)
				_handles[index].stop()


# --- a naive evaluation, to compare pure computeds with --------------------


func _is_pure(definition: Dictionary) -> bool:
	return not definition.previous and (definition.body as Array).all(_is_pure_action)


func _is_pure_action(action: Array) -> bool:
	match action[0]:
		"read":
			return true
		"computed":
			return _is_pure(_program.computeds[action[1]])
		"if":
			return (action[2] as Array).all(_is_pure_action) and (action[3] as Array).all(_is_pure_action)
	return false  # Even a batch, because it lets effects run half way through.


func _expected(index: int) -> int:
	var definition: Dictionary = _program.computeds[index]
	return _sum(definition.body) % int(definition.modulo)


func _sum(body: Array) -> int:
	var sum: int = 0
	for action: Array in body:
		match action[0]:
			"read":
				sum += _unwrap(_refs[action[1]].pending_value)
			"computed":
				sum += _expected(action[1])
			"if":
				sum += _sum(action[2] if _unwrap(_refs[action[1]].pending_value) % 2 else action[3])
	return sum

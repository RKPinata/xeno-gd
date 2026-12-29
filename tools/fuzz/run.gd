extends SceneTree
## Runs programs (see generate.py) on this port and records what they do.
## Keep in step with run.mjs: both must write the same trace.
##   godot --headless --path . -s res://tools/fuzz/run.gd -- PROGRAMS TRACES
##
## Also checks what JavaScript cannot: that nothing leaks, and that pure
## computeds equal what a naive evaluation of the program gives.

const FUEL: int = 60

var _program: Dictionary
var _log: PackedStringArray
var _fuel: int
var _starved: bool
var _effects: int
var _refs: Array[ReactiveRef]
var _computeds: Array[ReactiveComputed]
var _handles: Array


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var programs: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var traces: Array[Dictionary] = []
	Engine.print_error_messages = false  # Programs create effects without owners.
	_trace(programs[0])  # The first run creates objects that stay.
	for program: Dictionary in programs:
		traces.push_back(_trace(program))
	Engine.print_error_messages = true
	FileAccess.open(args[1], FileAccess.WRITE).store_string(JSON.stringify(traces))
	quit()


func _trace(program: Dictionary) -> Dictionary:
	Reactive.runtime = ReactiveRuntime.new()
	var objects: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var problems: PackedStringArray = []
	_program = program
	_log = []
	_starved = false
	_effects = 0
	for i: int in int(program.refs):
		_refs.push_back(Reactive.ref(0))
	for i: int in (program.computeds as Array).size():
		_computeds.push_back(_create_computed(program.computeds[i], i))

	for step: Array in program.steps:
		_fuel = FUEL
		var sum: Array[int] = [0]
		_act(step, sum)
		_log.push_back("=%d |" % sum[0])
	_fuel = FUEL
	for i: int in _computeds.size():
		_log.push_back("C%d=%d" % [i, _value_of(i)])
	for i: int in _refs.size():
		_log.push_back("R%d=%d" % [i, _refs[i].value])
	var trace: String = " ".join(_log)

	for i: int in _computeds.size():
		if not _starved and _is_pure(program.computeds[i]):
			_fuel = 1_000_000
			if _value_of(i) != _expected(i):
				problems.push_back("computed %d is stale" % i)
	if Reactive.get_active_sub() != null or Reactive.get_batch_depth() != 0:
		problems.push_back("tracking or batching was not restored")

	_fuel = 0
	while not _handles.is_empty():
		_handles.pop_back().stop()
	_refs.clear()
	_computeds.clear()
	Reactive.runtime = ReactiveRuntime.new()
	var leaked: int = int(Performance.get_monitor(Performance.OBJECT_COUNT)) - objects
	if leaked != 0:
		problems.push_back("%d objects leaked" % leaked)
	return {log = trace, problems = problems}


func _value_of(index: int) -> int:
	# Null while the computed is in the middle of its first evaluation.
	var value: Variant = _computeds[index].value
	return value if value != null else 0


func _create_computed(definition: Dictionary, index: int) -> ReactiveComputed:
	return Reactive.computed(func(previous: Variant) -> int:
		var sum: Array[int] = [previous if definition.previous and previous != null else 0]
		_log.push_back("<c%d" % index)
		_run(definition.body, sum)
		_log.push_back("c%d:%d" % [index, sum[0]])
		return sum[0] % int(definition.modulo))


func _create_effect(body: Array, cleanup: Variant) -> ReactiveEffect:
	var id: int = _effects
	_effects += 1
	return Reactive.effect(func() -> Variant:
		var sum: Array[int] = [0]
		_log.push_back("<e%d" % id)
		_run(body, sum)
		_log.push_back("e%d:%d" % [id, sum[0]])
		if cleanup == null:
			return null
		return func() -> void:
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
			sum[0] += _refs[action[1]].value
		"computed":
			sum[0] += _value_of(action[1])
		"if":
			_run(action[2] if _refs[action[1]].value % 2 else action[3], sum)
		"write":
			_refs[action[1]].value = (sum[0] + int(action[2])) % 7
		"effect":
			_handles.push_back(_create_effect(action[1], action[2]))
		"scope":
			_handles.push_back(Reactive.effect_scope(_run.bind(action[1], sum)))
		"batch":
			Reactive.batch(_run.bind(action[1], sum))
		"untracked":
			Reactive.untracked(_run.bind(action[1], sum))
		"trigger":
			Reactive.trigger(func() -> void:
				for index: float in action[1]:
					_refs[int(index)].value)
		"recurse":
			var sub: ReactiveNode = Reactive.get_active_sub()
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
				sum += _refs[action[1]].pending_value
			"computed":
				sum += _expected(action[1])
			"if":
				sum += _sum(action[2] if _refs[action[1]].pending_value % 2 else action[3])
	return sum

extends SceneTree
## Measures what the basic operations cost.
##   godot --headless --path . -s res://tools/bench/bench.gd
##
## Each number is the median of several rounds, minus an empty loop. The effects
## and derived values only read one value each, so this is the cost of the graph.

const ROUNDS: int = 15
const ROUND_USEC: float = 30_000.0

var _empty_loop: float = 0.0


class Plain:
	var value: int = 1

	func get_value() -> int:
		return value


func _initialize() -> void:
	print("Godot %s, %s build, %s" % [Engine.get_version_info().string,
			"editor" if OS.has_feature("editor") else "exported", OS.get_processor_name()])
	_empty_loop = _measure(func(count: int) -> void:
		for i: int in count:
			pass)
	var plain: Plain = Plain.new()
	_report("read a plain member variable", func(count: int) -> void:
		for i: int in count:
			var _value: int = plain.value)
	_report("call a plain method", func(count: int) -> void:
		for i: int in count:
			var _value: int = plain.get_value())

	var source: ReactiveState = X.state(-1)
	var doubled: ReactiveDerived = X.derived(func() -> int: return source.value * 2)
	_report("read state", func(count: int) -> void:
		for i: int in count:
			var _value: int = source.value)
	_report("read a clean derived value", func(count: int) -> void:
		for i: int in count:
			var _value: int = doubled.value)
	_report_writes("write, no effects", func(_state: ReactiveState) -> void: pass)
	_report_writes("write, 1 effect", _add_effects.bind(1))
	_report_writes("write, 1 derived value, 1 effect", _add_chain.bind(1))
	_report_writes("write, 100 effects", _add_effects.bind(100))
	_report_writes("write, chain of 100 derived values, 1 effect", _add_chain.bind(100))
	quit()


func _add_effects(state: ReactiveState, count: int) -> void:
	for i: int in count:
		X.effect(func() -> void: var _value: int = state.value)


func _add_chain(state: ReactiveState, length: int) -> void:
	var last: ReactiveDerived = X.derived(func() -> int: return state.value + 1)
	for i: int in length - 1:
		var previous: ReactiveDerived = last
		last = X.derived(func() -> int: return previous.value + 1)
	X.effect(func() -> void: var _value: int = last.value)


func _report_writes(title: String, subscribe: Callable) -> void:
	var state: ReactiveState = X.state(-1)
	var scope: ReactiveScope = X.scope(subscribe.bind(state))
	_report(title, func(count: int) -> void:
		for i: int in count:
			state.value = i)
	scope.stop()


func _report(title: String, loop: Callable) -> void:
	print("%-42s %9.2f us" % [title, _measure(loop) - _empty_loop])


## Median time of one iteration, in microseconds.
func _measure(loop: Callable) -> float:
	var count: int = 1
	while _time(loop, count) < ROUND_USEC:
		count *= 2
	var times: Array[float] = []
	for i: int in ROUNDS:
		times.push_back(_time(loop, count) / count)
	times.sort()
	return times[ROUNDS >> 1]


func _time(loop: Callable, count: int) -> float:
	var start: int = Time.get_ticks_usec()
	loop.call(count)
	return Time.get_ticks_usec() - start

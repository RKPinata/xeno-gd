extends SceneTree
## Measures what the basic operations cost.
##   godot --headless --path . -s res://tools/bench/bench.gd
##
## Each number is the median of several rounds, minus an empty loop. The effects
## and computeds only read one value each, so this is the cost of the graph.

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

	var source: ReactiveRef = X.ref(-1)
	var doubled: ReactiveComputed = X.computed(func() -> int: return source.value * 2)
	_report("read a ref", func(count: int) -> void:
		for i: int in count:
			var _value: int = source.value)
	_report("read a clean computed", func(count: int) -> void:
		for i: int in count:
			var _value: int = doubled.value)
	_report_writes("write, no subscribers", func(_ref: ReactiveRef) -> void: pass)
	_report_writes("write, 1 effect", _add_effects.bind(1))
	_report_writes("write, 1 computed, 1 effect", _add_chain.bind(1))
	_report_writes("write, 100 effects", _add_effects.bind(100))
	_report_writes("write, chain of 100 computeds, 1 effect", _add_chain.bind(100))
	quit()


func _add_effects(ref: ReactiveRef, count: int) -> void:
	for i: int in count:
		X.effect(func() -> void: var _value: int = ref.value)


func _add_chain(ref: ReactiveRef, length: int) -> void:
	var last: ReactiveComputed = X.computed(func() -> int: return ref.value + 1)
	for i: int in length - 1:
		var previous: ReactiveComputed = last
		last = X.computed(func() -> int: return previous.value + 1)
	X.effect(func() -> void: var _value: int = last.value)


func _report_writes(title: String, subscribe: Callable) -> void:
	var ref: ReactiveRef = X.ref(-1)
	var scope: ReactiveEffectScope = X.effect_scope(subscribe.bind(ref))
	_report(title, func(count: int) -> void:
		for i: int in count:
			ref.value = i)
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

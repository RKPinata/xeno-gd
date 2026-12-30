extends SceneTree
## Cases that the fuzzers cannot express: a handle that goes away while it is being used.
##   godot --headless --path DIR -s res://tools/fuzz/lifetime.gd

const Usage: GDScript = preload("usage.gd")

var _derived: ReactiveDerived
var _any: ReactiveState
var _scope: ReactiveScope
var _failed: int = 0


func _initialize() -> void:
	_run()
	var before: Array[int] = _in_use()
	_run()
	_expect("nothing leaks", _in_use(), before)
	print("lifetime: %d failed" % _failed)
	quit(1 if _failed else 0)


func _in_use() -> Array[int]:
	return [int(Performance.get_monitor(Performance.OBJECT_COUNT)), Usage.nodes(), Usage.links()]


func _run() -> void:
	var state: ReactiveState = X.state(1)
	var runs: Array[int] = [0]

	# The first evaluation drops the only handle.
	_derived = X.derived(func() -> int:
		_derived = null
		return state.value + 10)
	_expect("dropped by its first run", _derived.value, 11)

	# The same, while a listener reads it.
	_derived = X.derived(func() -> int:
		_derived = null
		return state.value + 10)
	var seen: Array = []
	var scope: ReactiveScope = X.scope(func() -> void:
		X.sync(func() -> void:
			if _derived != null:
				seen.push_back(_derived.value)))
	_expect("dropped while a listener reads it", seen, [11])
	state.value = 2
	_expect("no error after that", seen, [11])
	scope.stop()

	# Dropped by a later run, while its first listener reads it.
	var drop: Array[bool] = [false]
	_derived = X.derived(func() -> int:
		var value: int = state.value
		if drop[0]:
			_derived = null
		return value)
	_expect("before it is dropped", _derived.value, 2)
	seen.clear()
	drop[0] = true
	state.value = 3
	scope = X.scope(func() -> void:
		X.sync(func() -> void:
			seen.push_back(_derived.value if _derived != null else state.value)))
	state.value = 4
	_expect("the listener goes on", seen, [3, 4])
	scope.stop()
	state.value = 2

	# Dropped by something it depends on, before it runs itself.
	var inner: ReactiveDerived = X.derived(func() -> int:
		if runs[0] > 0:
			_derived = null
		runs[0] += 1
		return state.value)
	_derived = X.derived(func() -> int: return inner.value + 100)
	_expect("first read", _derived.value, 102)
	state.value = 3
	_expect("dropped by a dependency", _derived.value, 103)

	# The other kinds of handle.
	_any = X.state(1)
	var written: ReactiveState = _any
	seen.clear()
	_scope = X.scope()
	var kept: Array[ReactiveScope] = [_scope]
	_scope.run(func() -> void:
		X.sync(func() -> Callable:
			seen.push_back(written.value)
			_any = null
			return func() -> void:
				_scope = null
				seen.push_back("end")))
	_any = written
	written = null
	_any.value = 2
	_expect("a state and a scope", seen, [1, "end", 2])
	_scope = X.scope()
	kept.push_back(_scope)
	var result: Variant = _scope.run(func() -> int:
		_scope = null
		X.sync(func() -> void: seen.push_back(state.value))
		return 5)
	state.value = 7
	_expect("a scope that is dropped while it runs", [result, seen.back()], [5, 7])
	for one: ReactiveScope in kept:
		one.stop()


func _expect(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failed += 1
		print("%s: got %s, expected %s" % [what, got, want])

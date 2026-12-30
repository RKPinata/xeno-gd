extends SceneTree
## Makes and drops many of everything, inside and outside callbacks, with heavy values. Memory must level off.
var N := int(OS.get_environment("N")) if OS.get_environment("N") else 20000  # of each kind, five times

class Heavy extends RefCounted:
	static var alive := 0
	var text := "some text ".repeat(20)
	func _init() -> void: alive += 1
	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE: alive -= 1

func heavy(i: int) -> Variant:
	match i % 5:
		0: return "text %d " % i + "x".repeat(100)
		1: return range(20)
		2: return {"a": i, "b": [i]}
		3: return PackedByteArray([1, 2, 3, i % 256])
		_: return Heavy.new()

# A state that starts as text would keep that type.
func any(value: Variant) -> ReactiveState:
	var s := X.state()
	s.value = value
	return s

func states() -> void:
	for i in N:
		var s := any(heavy(i))
		s.value = heavy(i + 1)
		s.value = heavy(i + 2)
		var _v: Variant = s.value

func deriveds() -> void:
	for i in N:
		var s := any(heavy(i))
		var d := X.derived(func(): return [s.value])
		var e := X.derived(func(): return [d.value])
		var _v: Variant = e.value
		if i % 2: s.value = heavy(i + 1)
		_v = e.value

func previous() -> void:
	var s := X.state(0)
	for i in N / 10:
		var d := X.derived(func(old): s.value; return heavy(i))
		for j in 5:
			s.value += 1
			var _v: Variant = d.value

func listeners() -> void:
	var s := X.state(0)
	var root := X.scope()
	for i in N:
		var l: ReactiveListener = root.run(func(): return X.sync(func():
			s.value
			var h: Variant = heavy(i)
			return func(): h = null))
		if i % 7 == 0: s.value += 1
		l.stop()
	root.stop()

func scopes() -> void:
	for i in N:
		var s := any(heavy(i))
		var scope := X.scope(func(): X.scope(func(): X.sync(func(): s.value)))
		s.value = heavy(i + 1)
		scope.stop()

func nested() -> void:
	# Everything again, while a callback runs, so that nothing can be reused before it is done.
	var s := X.state(0)
	var scope := X.scope()
	scope.run(func(): X.sync(func():
		s.value
		for i in 50:
			var t := any(heavy(i))
			var d := X.derived(func(): return t.value)
			X.sync(func(): d.value)
			t.value = heavy(i + 1)))
	for i in N / 50: s.value += 1
	scope.stop()

func handles() -> void:
	var s := X.state(0)
	var scope := X.scope()
	scope.run(func():
		X.sync(func(): s.value; X.get_active_sub(); X.get_active_sub())
		var d := X.derived(func(): s.value; return X.get_active_sub())
		X.sync(func(): d.value))
	for i in N: s.value += 1
	scope.stop()

func rss() -> int:
	var file := FileAccess.open("/proc/self/statm", FileAccess.READ)
	return int(file.get_buffer(200).get_string_from_ascii().split(" ")[1]) * 4

func usage() -> Array:
	if not ClassDB.class_exists("ReactiveCore"): return []
	return range(4).map(func(what): return ClassDB.class_call_static("ReactiveCore", "get_usage", what))

func _init() -> void:
	var failed := false
	for part: Callable in [states, deriveds, previous, listeners, scopes, nested, handles]:
		var sizes: Array[int] = []
		var objects: Array[int] = []
		for round in 5:
			part.call()
			sizes.append(rss())
			objects.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
		var ok := sizes[0] > 0 and sizes[4] - sizes[1] < 1500 and objects[4] == objects[1] and Heavy.alive == 0 and usage().all(func(n): return n == 0)
		failed = failed or not ok
		print("%s %s: KB %s, objects %s, heavy %d, usage %s" % ["ok  " if ok else "FAIL", part.get_method(), sizes, objects, Heavy.alive, usage()])
	print("FAILED" if failed else "passed")
	quit(1 if failed else 0)

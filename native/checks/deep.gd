extends "res://checks/lib/check.gd"
## Chains far deeper than GDScript can recurse. DEEP="part count" runs one of them. The GDScript addon needs a count below 500.
var count := 0

func chain(warm: bool) -> Array:
	var first := X.state(1)
	var all: Array[ReactiveDerived] = [X.derived(func(): return first.value)]
	for i in count:
		var before: ReactiveDerived = all[-1]
		all.append(X.derived(func(): return before.value))
		if warm: all[-1].value
	return [first, all]

## Each one is read as soon as it is made, so nothing recurses. Then writes and reads go through all of it.
func write_and_read() -> void:
	var made := chain(true)
	var seen := []
	var scope := X.scope(func(): X.sync(func(): seen.append(made[1][-1].value)))
	made[0].value = 2
	check("listener at the end", seen, [1, 2])
	scope.stop()
	made[0].value = 3
	# Detached, so this is a first read again, which GDScript may refuse.
	made[1][-1].value
	while made[1].size() > 1: made[1].pop_back()

func drop_warm() -> void:
	var last: ReactiveDerived = chain(true)[1][-1]
	check("value", last.value, 1)

func drop_cold() -> void:
	var last: ReactiveDerived = chain(false)[1][-1]
	last = null

func read_cold() -> void:
	var last: ReactiveDerived = chain(false)[1][-1]
	last.value

func watched() -> void:
	var last: ReactiveDerived = chain(true)[1][-1]
	var scope := X.scope(func(): X.sync(func(): last.value))
	last = null
	scope.stop()

func scopes() -> void:
	var log := []
	var root := X.scope()
	var at := root
	for i in count:
		at = at.run(func():
			if i % (count / 5) == 0: X.sync(func(): return func(): log.append(i / (count / 5)))
			return X.scope())
	root.stop()
	log.sort()
	check("all cleaned up", log, [0, 1, 2, 3, 4])
	check("last scope", at.active, false)

func listeners() -> void:
	# Every listener makes the next one: only this deep because GDScript recurses.
	var s := X.state(0)
	var made := [0]
	var grow := [null]
	grow[0] = func(): X.sync(func(): s.value; made[0] += 1; if made[0] % 200: grow[0].call())
	var scope := X.scope(func(): grow[0].call())
	s.value = 1
	scope.stop()
	grow.clear()

func held_by_listeners() -> void:
	# Each listener's callback holds the derived value that owns the next listener.
	var before := usage()
	held()
	check("nothing left", usage(), before)

func held() -> void:
	var last: ReactiveDerived = X.derived(func(): return 1)
	for i in count:
		var box := [last]
		last = X.derived(func():
			var next: ReactiveDerived = box.pop_back()
			X.sync(func(): next.value)
			return i)
		last.value
		box = []

func nested_values() -> void:
	var at := X.state(null)
	for i in count: at = X.state(at)

func chained_destructors() -> void:
	var at: Node_ = null
	for i in count: at = Node_.new(at)

class Node_ extends RefCounted:
	var state: ReactiveState
	func _init(next: Node_) -> void: state = X.state(next)

func _init() -> void:
	var parts := ["write_and_read", "drop_warm", "drop_cold", "read_cold", "watched", "scopes", "listeners", "held_by_listeners", "nested_values", "chained_destructors"]
	var asked := OS.get_environment("DEEP").split(" ")
	count = int(asked[1]) if asked.size() > 1 else 20000
	if asked[0]: parts = [asked[0]]
	for part: String in parts:
		call(part)
		healthy(part)
	done()

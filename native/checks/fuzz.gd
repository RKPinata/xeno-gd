extends "res://checks/lib/check.gd"
## Random calls from everywhere: callbacks, destructors, texts, other threads, with flags written and
## anything made to track. No result is checked, only that the core survives it and lets go of all.
## SEEDS="first last"
var rng := RandomNumberGenerator.new()
var things: Array = []
var depth := 0
var steps := 0

class Loud extends RefCounted:
	static var alive := 0
	var act: Callable
	func _init(fn: Callable) -> void: act = fn; alive += 1
	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE: alive -= 1; act.call()
	func _to_string() -> String: act.call(); return "loud"

func some() -> Variant: return things[rng.randi() % things.size()] if things else null
# Godot's arrays do not survive a destructor that changes them, so what goes is held until after that.
func keep(it: Variant) -> void:
	if things.size() < 30: things.append(it); return
	var i := rng.randi() % 30
	var _gone: Variant = things[i]
	things[i] = it
func lose() -> void:
	things.shuffle()
	var _gone: Variant = things.pop_back()

func value() -> Variant:
	match rng.randi() % 8:
		0: return "text %d" % rng.randi()
		1: return [rng.randi()]
		2: return Loud.new(act)
		3: return null
		4: return some()
		5: return act
		_: return rng.randi() % 3

func act(_a: Variant = null) -> Variant:
	if depth > 6 or steps <= 0: return null
	depth += 1
	for i in 1 + rng.randi() % 4: step()
	depth -= 1
	return value()

func plain() -> Variant: return act()

func step() -> void:
	steps -= 1
	var it: Variant = some()
	match rng.randi() % 30:
		0, 1:
			it = X.state()  # One that starts as text would keep that type.
			it.value = value()
			keep(it)
		2, 3: keep(X.derived(plain))
		4: keep(X.derived(act))
		5, 6: X.scope(func(): keep(X.effect(plain)))
		7: keep(X.scope(plain))
		8: X.batch(plain)
		9: X.untracked(plain)
		10: X.mark_changed(plain)
		11: lose()
		12: if it is ReactiveEffect or it is ReactiveScope: it.stop()
		13: if it is ReactiveScope: it.run(plain)
		14: if it is ReactiveNode and OS.get_environment("FLAGS"): it.flags = rng.randi() % 128
		15: if it is ReactiveNode and not OS.get_environment("TAME"): X.set_active_sub(it)
		16: X.set_active_sub(null)
		17: X.start_batch()
		18: X.end_batch()
		19: str(it).left(10)
		20: keep(X.get_active_sub()) if X.get_active_sub() else null
		21: if it is ReactiveDerived: keep(it.node)
		22: if it is ReactiveState or it is ReactiveDerived: X.scope(func(): X.effect(func(): it.value; return X.untracked(plain)))
		23: if it is ReactiveState: X.mark_changed(it)
		_:
			if it is ReactiveState: it.value = value() if rng.randi() % 2 else it.value
			elif it is ReactiveDerived: it.value

func _init() -> void:
	var seeds := (OS.get_environment("SEEDS") if OS.get_environment("SEEDS") else "1 400").split(" ")
	for at in range(int(seeds[0]), int(seeds[1]) + 1):
		rng.seed = at
		if OS.get_environment("LOUD"): print("seed ", at)
		for i in 40:
			steps = 200
			act()
		steps = 0
		X.set_active_sub(null)
		while X.get_batch_depth() < 0: X.start_batch()
		while X.get_batch_depth() > 0: X.end_batch()
		var all := things
		things = []
		for it in all:
			if it is ReactiveEffect or it is ReactiveScope: it.stop()
			if it is ReactiveState: it.value = 0; it.value
		all.clear()
		var late := things
		things = []
		late.clear()
		things = []
		var a := X.state(0)
		var seen := []
		var scope := X.scope(func(): X.effect(func(): seen.append(a.value)))
		a.value = 1
		scope.stop()
		if seen != [0, 1] or X.get_active_sub() != null: check("healthy after seed %d" % at, seen, [0, 1]); break
	print("alive ", Loud.alive, " objects ", Performance.get_monitor(Performance.OBJECT_COUNT))
	done()

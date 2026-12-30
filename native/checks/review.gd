extends "res://checks/lib/check.gd"
## What an independent review found wrong in an earlier, smaller core.
class Told extends RefCounted:
	var seen := []
	func _notification(what: int) -> void: seen.append(what)

func _init() -> void:
	# Listeners that write to what the other one reads stop.
	var x := X.state(0); var y := X.state(0)
	var runs := [0]
	var scope := X.scope(func():
		X.sync(func(): runs[0] += 1; if runs[0] < 60: y.value = x.value + 1)
		X.sync(func(): runs[0] += 1; if runs[0] < 60: x.value = y.value + 1))
	check("ping-pong", [runs[0], x.value, y.value], [3, 2, 3])
	scope.stop()
	# A listener whose inner listener writes to what it read does not run again without end.
	var a := X.state(0)
	runs[0] = 0
	scope = X.scope(func(): X.sync(func(): a.value; runs[0] += 1; if runs[0] < 25: X.sync(func(): a.value = a.value + 1)))
	check("an inner write", [runs[0], a.value], [1, 1])
	scope.stop()
	# After a write inside a listener, the others are up to date.
	var level := X.state(1); var gold := X.state(10); var doubled := X.state(0)
	var log := []
	scope = X.scope(func():
		X.sync(func(): doubled.value = gold.value * 2)
		X.sync(func(): gold.value = level.value * 10; log.append([gold.value, doubled.value])))
	level.value = 2
	level.value = 3
	check("no stale values", log, [[10, 20], [20, 40], [30, 60]])
	scope.stop()
	# Stopping many listeners of one state takes time in proportion.
	var times := []
	for n: int in [10000, 40000]:
		var s := X.state(0)
		var many := X.scope(func(): for i in n: X.sync(func(): s.value))
		var start := Time.get_ticks_usec()
		many.stop()
		times.append(Time.get_ticks_usec() - start)
	print("     stopping 10,000 and 40,000: ", times, " us")
	check("not quadratic", times[1] < times[0] * 10, true)
	# A script on a system hears the same as one on any other object.
	if ClassDB.class_exists("ReactiveCore"):
		var script := GDScript.new()
		script.source_code = "extends ReactiveSystem\nvar seen = []\nfunc _notification(what): seen.append(what)\nfunc _update(_n): return false\nfunc _notify(_n): pass\nfunc _unwatched(_n): pass\n"
		script.reload()
		check("notifications", script.new().seen, Told.new().seen)
	healthy("the review")
	done()

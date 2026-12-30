extends "res://checks/lib/check.gd"
## What users see after a check failed inside the core. Needs a core that fails on purpose when 424242 is
## written: in engine.blood, start write_state with
##     if v.kind == 2 && v.a == 424242 { let _ = g.nodes[g.nodes.len() + 5].flags }
## Without that, nothing here fails. WHERE=thread fails on another thread.
var errors: Array[String] = []

class Listener_ extends Logger:
	var to: Array[String]
	func _log_error(_f, _file, _line, code, rationale, _n, _t, _b) -> void: to.append(rationale if rationale else code)

func _init() -> void:
	var logger := Listener_.new()
	logger.to = errors
	OS.add_logger(logger)
	var s := X.state(1)
	var fail := func(): s.value = 424242
	if OS.get_environment("WHERE") == "thread":
		var t := Thread.new()
		t.start(fail)
		t.wait_to_finish()
	else: fail.call()
	if s.value == 424242:
		print("this core does not fail on purpose")
		quit(); return
	var start := Time.get_ticks_msec()
	for i in 1000: s.value
	print("1000 reads after that: %d ms, %d errors" % [Time.get_ticks_msec() - start, errors.size()])
	print("the error: ", errors[0])
	check("says so", errors.all(func(e): return "xeno itself has failed" in e), true)
	check("every time", errors.size() >= 1001, true)
	errors.clear()
	var t := Thread.new()
	t.start(func(): return s.value)
	check("null on another thread", t.wait_to_finish(), null)
	check("says so there", "xeno itself has failed" in errors[0], true)
	OS.remove_logger(logger)
	print("FAILED" if failures else "passed")
	quit()

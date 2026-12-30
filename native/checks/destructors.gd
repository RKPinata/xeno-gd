extends "res://checks/lib/check.gd"
## Values whose destructors, _to_string and scripts use xeno while the core is letting go of them.
class Loud extends RefCounted:
	var act: Callable
	func _init(fn: Callable) -> void: act = fn
	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and act.is_valid(): act.call()
	func _to_string() -> String:
		return "loud %s" % act.call() if act.is_valid() else "quiet"

func acts(a: ReactiveState, d: ReactiveDerived, log: Array) -> Dictionary:
	return {
		"reads": func(): log.append(a.value),
		"reads derived": func(): log.append(d.value),
		"writes": func(): a.value += 1,
		"makes": func(): for i in 5: X.state(Loud.new(Callable())).value = i,
		"listens": func(): X.scope(func(): X.sync(func(): log.append(a.value))).stop(),
		"batches": func(): X.batch(func(): a.value += 1; a.value += 1),
		"marks": func(): X.mark_changed(a),
		"asks": func(): log.append(X.get_active_sub()),
		"makes more like itself": func(): var s := X.state(Loud.new(func(): X.state(Loud.new(func(): a.value += 1)))); s.value = 0,
		"end_batch": func(): X.start_batch(); X.end_batch(),
	}

func everywhere() -> void:
	for what: String in acts(X.state(0), null, []):
		var counted := [0]
		one(what, counted)
		check(what + ": everything let go of", counted[0], 16)
		healthy(what)

func one(what: String, counted: Array) -> void:
	var a := X.state(0)
	var d := X.derived(func(): return a.value * 2)
	var act: Callable = acts(a, d, [])[what]
	var loud := func(): return Loud.new(func(): counted[0] += 1; act.call())
	# A state's value: replaced, replaced twice before a read, inside a batch, dropped with the state.
	var s := X.state(loud.call())
	s.value = loud.call(); s.value = loud.call(); s.value
	X.batch(func(): s.value = loud.call(); s.value = 0)
	s.value = loud.call()
	s = null
	# A derived value: replaced, dropped, given its previous value.
	var t := X.state(0)
	var e := X.derived(func(): t.value; return loud.call())
	e.value; t.value = 1; e.value
	var g := X.derived(func(_old): t.value; return loud.call())
	g.value; t.value = 2; g.value
	e = null; g = null
	# What a listener, batch, scope and cleanup return, and what they capture.
	var scope := X.scope()
	scope.run(func(): X.sync(func(): t.value; return loud.call()))
	t.value = 3
	X.batch(func(): return loud.call())
	X.untracked(func(): return loud.call())
	scope.run(func(): return loud.call())
	scope.run(func(): var l: Variant = loud.call(); X.sync(func(): t.value; return func(): l.get_class(); return loud.call()))
	scope.stop()
	scope = null
	# While a listener that depends on everything runs, and stops itself.
	var before: int = counted[0]
	var watch := X.scope(func(): X.sync(func():
		t.value; a.value
		if t.value > 3 and t.value < 6: Loud.new(act)
		var u := X.state(Loud.new(act))
		u.value = 1
		if t.value == 5: X.get_active_sub().stop()))
	t.value = 4
	t.value = 5
	watch.stop()
	check(what + ": the listener's own", counted[0], before)

func in_text() -> void:
	var a := X.state(1)
	var d := X.derived(func(): return a.value)
	var log := []
	var all := acts(a, d, log)
	for what: String in all:
		var s := X.state(null)
		s.value = Loud.new(func(): all[what].call(); s.value; return what)
		check("text of one that " + what, str(s), "<ReactiveState: loud %s>" % what)
		s.value = 0
		s.value
	var s := X.state(null)
	s.value = Loud.new(func(): s.value = "gone"; return "changed")
	check("text of one that replaces itself", str(s), "<ReactiveState: loud changed>")
	check("replaced", s.value, "gone")
	var me := X.state(null)
	me.value = [me]
	check("text of one that holds itself", str(me).left(17), "<ReactiveState: [")
	if ClassDB.class_exists("ReactiveCore"):  # The GDScript addon needs forever for this one.
		me.value = [me, me, me]
		str(me)
	me.value = null
	me.value
	var deep := X.state(0)
	for i in 5000: deep = X.state(deep)
	str(deep)
	me.value = null
	healthy("_to_string")

func replaces_itself() -> void:
	# The value being replaced writes to the very state that lets go of it.
	var s := X.state(null)
	var times := [0]
	var again := [null]
	again[0] = func(): times[0] += 1; if times[0] < 50: s.value = Loud.new(again[0])
	s.value = Loud.new(again[0])
	for i in 60: s.value = null; s.value
	check("ends", times[0], 50)
	again.clear()
	healthy("a value that replaces itself")

func flags_written() -> void:
	# A script that clears DIRTY hides the previous value, which still has to be let go of.
	var gone := [0]
	var loud := func(): gone[0] -= 1; return Loud.new(func(): gone[0] += 1)
	for flags in [0, 1, 16, 17, 32, 127]:
		gone[0] = 0
		write_with(flags, loud)
		check("all let go of with flags %d" % flags, gone[0], 0)

func write_with(flags: int, loud: Callable) -> void:
	var s := X.state(loud.call())
	s.value = loud.call()
	s.flags = flags
	s.value = loud.call()
	s.flags = flags
	s.value
	s.value = loud.call()
	var d := X.derived(func(): s.value; return loud.call())
	d.value
	d.node.flags = flags
	d.value
	s.value = loud.call()

func attached_script() -> void:
	# A script put on a handle hears about its own end, when nothing may find the handle any more.
	if not ClassDB.class_exists("ReactiveCore"): return
	var script := GDScript.new()
	script.source_code = "extends ReactiveState\nstatic var seen = []\nfunc _notification(what):\n\tif what == NOTIFICATION_PREDELETE:\n\t\tseen.append(X.get_active_sub())\n\t\tid\n\t\tpending_value\n"
	script.reload()
	var state := X.state()
	state.set_script(script)
	X.set_active_sub(state)
	state = null
	check("nothing", script.seen, [null])
	check("asked for again", X.get_active_sub() is ReactiveState, true)
	X.set_active_sub(null)
	healthy("a script on a handle")

func _init() -> void:
	everywhere(); in_text(); replaces_itself(); flags_written(); attached_script()
	done()

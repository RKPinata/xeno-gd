extends "res://checks/lib/check.gd"
## Callbacks that fail, odd calls at odd moments, and errors that must reach the user.
var errors: Array[String] = []

class Listener_ extends Logger:
	var to: Array[String]
	func _log_error(_f, _file, _line, code, rationale, _notify, _type, _traces) -> void:
		to.append(rationale if rationale else code)

func reported(what: String, part: String) -> void:
	var found := errors.any(func(e): return part in e)
	check("%s says '%s'" % [what, part], [found, errors.size()] if not found else [true], [true])
	errors.clear()

func method_with_one(_a: int) -> void: pass

func callbacks() -> void:
	var freed := Node.new()
	var on_freed := Callable(freed, "get_name")
	var lambda_of_freed := func(): return freed.name
	freed.free()
	var bad := {
		"one argument": [func(_a): pass, "xpected 1 argument"],
		"three arguments": [func(_a, _b, _c): pass, "xpected 3 argument"],
		"typed argument": [func(_a: Node): pass, "xpected 1 argument"],
		"bound too many": [(func(): pass).bind(1), "xpected 0 argument"],
		"null callable": [Callable(), "on a null instance"],
		"missing method": [Callable(self, "nope"), "Nonexistent function 'SceneTree(misuse.gd)::nope (Callable)'"],
		"freed object": [on_freed, "null::get_name (Callable)' on a null instance"],
		"freed capture": [lambda_of_freed, "Lambda capture at index 0 was freed"],
		"script error": [func(): var n: Variant = null; return n.nope, "nope"],
		"await": [func(): await process_frame, "async"],
	}
	for kind: String in bad:
		var fn: Callable = bad[kind][0]
		var s := X.state(0)
		var uses := {
			"sync": func(): X.scope().run(func(): X.sync(fn)),
			"scope": func(): X.scope().run(fn),
			"batch": func(): X.batch(fn),
			"untracked": func(): X.untracked(fn),
			"mark_changed": func(): X.mark_changed(fn),
			"derived": func(): X.derived(fn).value,
			"derived twice": func(): var d := X.derived(fn); d.value; s.value += 1; d.value,
			"cleanup": func(): X.scope(func(): X.sync(func(): return fn)).stop(),
			"on_change": func(): X.scope(func(): X.on_change(s, fn)); s.value += 1,
		}
		for use: String in uses:
			errors.clear()
			uses[use].call()
			# Exactly what the GDScript addon says.
			if use in ["sync", "scope", "batch", "untracked", "mark_changed", "cleanup"] and not (use == "cleanup" and not fn.is_valid()):
				check("%s given %s reports it" % [use, kind], [errors.size(), errors.size() > 0 and bad[kind][1] in errors[0]], [2 if kind == "freed capture" else 1, true])
			print("     %s given %s: %s" % [use, kind, errors])
			errors.clear()
			healthy("%s given %s" % [use, kind])

func odd_calls() -> void:
	X.end_batch()
	check("depth after end_batch alone", X.get_batch_depth(), -1)
	var s := X.state(0)
	var seen := []
	var scope := X.scope(func(): X.sync(func(): seen.append(s.value)))
	s.value = 1
	X.start_batch()
	check("depth after start_batch", X.get_batch_depth(), 0)
	s.value = 2
	check("and it works", seen, [0, 2])
	scope.stop()
	healthy("end_batch alone")

	var d := [null]
	d[0] = X.derived(func(): return [d[0].value])
	check("reads itself", d[0].value, [null])
	s.value += 1
	d[0].value
	d.clear()
	var e := [null, null]
	e[0] = X.derived(func(): s.value; return e[1].value)
	e[1] = X.derived(func(): s.value; return e[0].value)
	e[0].value
	s.value += 1
	e[1].value
	e.clear()
	# This one would be walked for ever. The GDScript addon hangs.
	var before := usage()
	if ClassDB.class_exists("ReactiveCore"):
		e = [null, null]
		var open := [false]
		e[0] = X.derived(func(): return null if open[0] else [e[1].value is Array, s.value])
		e[1] = X.derived(func(): return null if open[0] else [e[0].value is Array, s.value])
		e[0].value
		var circle := X.scope(func(): X.sync(func(): e[0].value))
		errors.clear()
		s.value += 1
		check("a new value", e[0].value[1], s.value)
		reported("a circle", "in a circle")
		circle.stop()
		circle = null
		# A circle keeps itself alive, so it has to be opened first.
		for at in 2: X.set_active_sub(e[at].node); X.set_active_sub(null); e[at].node.flags = 17
		open[0] = true
		e[0].value; e[1].value
		e.clear()
		check("nothing left of it", usage(), before)
	healthy("a circle of derived values")

	errors.clear()
	var ro := X.derived(func(): return 1)
	ro.value = 5
	reported("writing a derived value", "read-only")
	scope.run(func(): pass)
	reported("running a stopped scope", "stopped scope")
	X.sync(func(): pass).stop()
	reported("a listener without an owner", "no owner")

	for flags in range(0, 130):
		var a := X.state(0)
		var b := X.derived(func(): return a.value)
		var c: ReactiveListener
		var sc := X.scope(func(): c = X.sync(func(): b.value; a.value))
		b.node.flags = flags
		c.flags = flags
		a.value = 1
		a.flags = flags
		sc.flags = flags
		a.value = 2
		b.value
		a.value = 3
		sc.stop()
	healthy("writing flags")

func odd_moments() -> void:
	# Stops one thing at each point where user code runs.
	for victim in 6:
		for moment in 7:
			var a := X.state(0)
			var it := []
			var hit := func(at: int) -> void:
				if at == moment and it.size() > victim and it[victim] != null:
					var target: Variant = it[victim]
					if target is ReactiveDerived: it[victim] = null
					else: target.stop()
			it.append(X.scope())
			it[0].run(func():
				it.append(X.sync(func(): hit.call(0); a.value; hit.call(1); X.sync(func(): a.value; hit.call(2)); return func(): hit.call(3)))
				it.append(X.derived(func(): hit.call(4); X.sync(func(): a.value; return func(): hit.call(5)); return a.value))
				it.append(X.sync(func(): if it.size() > 2 and it[2]: it[2].value; hit.call(6)))
				it.append(X.scope(func(): X.sync(func(): a.value; X.scope(func(): X.sync(func(): a.value; hit.call(2))))))
				it.append(X.on_change(a, func(): hit.call(4))))
			for i in 4: a.value += 1
			X.batch(func(): a.value += 1; hit.call(moment); a.value += 1)
			it[0].stop()
			it.clear()
	healthy("stopping at odd moments")

func odd_active() -> void:
	# Anything can be told to track, even things that never do.
	var a := X.state(0)
	var b := X.derived(func(): return a.value)
	for sub: ReactiveNode in [X.state(1), X.scope(), b.node, X.sync(func(): pass, root)]:
		var before := X.set_active_sub(sub)
		a.value; b.value
		check("active", X.get_active_sub(), sub)
		X.set_active_sub(before)
		a.value += 1
		b.value
		if sub is ReactiveState: sub.value += 1; sub.value
	X.set_active_sub(X.scope())
	a.value
	X.set_active_sub(null)
	# A stopped one.
	var gone := X.scope()
	gone.stop()
	X.set_active_sub(gone)
	a.value
	X.sync(func(): a.value)
	X.set_active_sub(null)
	healthy("odd active subscribers")

func forever() -> void:
	# Endless recursion: GDScript gives up, the core has to be whole after that.
	var s := X.state(0)
	var f := [null]
	f[0] = func(): X.scope(func(): f[0].call())
	f[0].call()
	healthy("endless scopes")
	f[0] = func(): X.sync(func(): s.value; f[0].call(), root)
	f[0].call()
	healthy("endless listeners")
	f[0] = func(): X.batch(func(): X.untracked(func(): f[0].call()))
	f[0].call()
	healthy("endless batches")
	f[0] = func(): return X.derived(func(): return f[0].call()).value
	f[0].call()
	healthy("endless derived values")
	f.clear()

func raw() -> void:
	# x.gd is typed, but anyone can call the core with anything.
	if not ClassDB.class_exists("ReactiveCore"): return
	var core: Variant = ClassDB
	for args: Array in [[], [1], [null], ["a", "b"], [Callable()], [Callable(), -5], [Callable(), 1 << 40], [{}, {}, {}], [self], [-1], [1 << 62]]:
		for m in ["state", "derived", "sync", "scope", "batch", "untracked", "get_batch_depth", "get_run_depth", "get_active", "set_active", "mark_changed", "link_node", "link_next", "link_version"]:
			core.callv("class_call_static", ["ReactiveCore", m] + args)
			ClassDB.class_call_static("ReactiveCore", "set_active", 0)
	healthy("wrong arguments")
	var s := X.state(0)
	var l := X.scope()
	for m in ["get_flags", "set_flags", "get_deps", "get_subs", "get_id", "get_value", "set_value", "read", "write", "get_pending_value"]:
		for args: Array in [[], [null], ["x"], [1, 2], [self]]: s.callv(m, args)
	for m in ["run", "stop", "is_active"]:
		for args: Array in [[], [null], ["x"], [1, 2], [self], [Callable()]]: l.callv(m, args)
	healthy("wrong arguments to methods")
	for c in ["ReactiveAny", "ReactiveInt", "ReactiveFloat", "ReactiveBool", "ReactiveString", "ReactiveDerived", "ReactiveListener", "ReactiveScope", "ReactiveCore", "ReactiveDerivedNode"]:
		check(c + " cannot be made", ClassDB.can_instantiate(c), false)
		check(c + " gives null", ClassDB.instantiate(c), null)

func systems() -> void:
	# ReactiveSystem takes numbers and nodes from scripts.
	if not ClassDB.class_exists("ReactiveCore"): return
	var script := GDScript.new()
	script.source_code = """extends ReactiveSystem
var odd: Callable
func _update(node): odd.call(node); node.flags = 1; return true
func _notify(node): odd.call(node)
func _unwatched(node): odd.call(node)
"""
	script.reload()
	var one: Variant = script.new()
	var two: Variant = script.new()
	for system: Variant in [one, two]: system.odd = func(_n): pass
	var nodes := []
	for i in 6: nodes.append(ReactiveNode.new())
	var ours: Array = nodes + [X.state(1), X.scope(), X.derived(func(): return 1).node, null, self, 5, {}, "x"]
	for a: Variant in ours: for b: Variant in ours:
		one.callv("link", [a, b, 0])
		two.callv("link", [a, b, 1])
	for l: Variant in [0, 1, 2, 3, -1, 1 << 40, null, "x", self]:
		for n: Variant in [nodes[0], nodes[1], null, 7, X.state(0)]:
			for m in ["unlink", "propagate", "check_dirty"]: one.callv(m, [l, n]); two.callv(m, [l, n])
		one.callv("shallow_propagate", [l])
	healthy("a system given anything")
	# Callbacks that pull the graph from under the walk.
	for moment in 40:
		var some := []
		for i in 6: some.append(ReactiveNode.new()); some[i].flags = [1, 1, 1, 1, 2, 2][i]
		var calls := [0]
		one.odd = func(node: ReactiveNode):
			calls[0] += 1
			if calls[0] == moment % 8:
				match moment / 8:
					0: while node.deps: one.unlink(node.deps, node)
					1: for n: ReactiveNode in some: while n.deps: one.unlink(n.deps, n)
					2: one.link(some[0], node, 99)
					3: some.clear()
					4: one.odd = func(_n): pass; one.propagate(node.subs, false) if node.subs else null
		for e: Array in [[0, 1], [0, 2], [1, 3], [2, 3], [3, 4], [1, 5], [3, 5]]:
			if some: one.link(some[e[0]], some[e[1]], moment)
		if some: some[0].flags = 17
		if some and some[0].subs: one.propagate(some[0].subs, false)
		if some and some[4].deps: one.check_dirty(some[4].deps, some[4])
		if some and some[5].deps: one.check_dirty(some[5].deps, some[5])
		for n: ReactiveNode in some.duplicate(): while n.deps: one.unlink(n.deps, n)
		one.odd = func(_n): pass
	healthy("a system whose callbacks change it")
	# The system goes while its nodes are linked.
	var third: Variant = script.new()
	third.odd = func(_n): pass
	third.link(nodes[4], nodes[5], 0)
	third = null
	nodes.clear()
	healthy("a system that is gone")

func logger_uses_xeno() -> void:
	# A Logger is user code too, and runs when the core reports something.
	var s := X.state(0)
	var spy := Spy.new()
	spy.state = s
	OS.add_logger(spy)
	X.derived(func(): return 1).value = 5
	var sc := X.scope()
	sc.stop()
	sc.run(func(): pass)
	X.batch(func(_a): pass)
	OS.remove_logger(spy)
	check("logger could use xeno", s.value, spy.calls)
	healthy("a logger that uses xeno")

class Spy extends Logger:
	var state: ReactiveState
	var calls := 0
	func _log_error(_f, _file, _line, _c, _r, _n, _t, _b) -> void:
		calls += 1
		state.value += 1

func _init() -> void:
	var logger := Listener_.new()
	logger.to = errors
	OS.add_logger(logger)
	var only := OS.get_environment("PART")
	for part in ["callbacks", "odd_calls", "odd_moments", "odd_active", "raw", "systems", "logger_uses_xeno", "forever"]:
		if only and part != only: continue
		print("-- ", part)
		call(part)
	OS.remove_logger(logger)
	done()

extends "res://checks/lib/check.gd"
## Handles that are dropped and asked for again, and the ones that outlive what they stand for.
func active() -> void:
	var s := X.state(0)
	var same := []
	var l := [null]
	var scope := X.scope(func():
		l[0] = X.effect(func():
			s.value
			var me := X.get_active_sub()
			same.append(me == X.get_active_sub() and me is ReactiveEffect)
			if l[0]: same.append(me == l[0])))
	s.value = 1
	check("an effect finds itself", same, [true, true, true])
	l[0] = null
	s.value = 2
	check("without a handle too", same, [true, true, true, true])
	var kept := []
	scope.run(func(): X.effect(func(): s.value; kept.append(X.get_active_sub())))
	s.value = 3
	check("a kept one is the same", kept[0] == kept[1], true)
	kept[0].stop()
	s.value = 4
	check("and stops it", [kept.size(), kept[0].active], [2, false])
	kept.clear()
	scope.run(func(): check("a scope finds itself", X.get_active_sub() == scope, true))
	var d := X.derived(func(): s.value; kept.append(X.get_active_sub()); return 1)
	d.value
	check("a derived value finds its node", kept[0] == d.node, true)
	check("the node stays the same", d.node == d.node, true)
	scope.stop()
	kept.clear()
	# A scope that only its parent keeps.
	var outer := X.scope()
	outer.run(func(): X.scope(func(): X.effect(func(): s.value)))
	check("dropped handles", outer.active, true)
	s.value = 5
	outer.stop()
	healthy("handles")

func old_nodes() -> void:
	var s := X.state(0)
	var d := X.derived(func(): return s.value)
	d.value
	var node: ReactiveNode = d.node
	d = null
	# Its slot gets used again, more than once.
	var more := []
	for i in 100: more.append(X.derived(func(): return i)); more[-1].value; more[-1].node
	more.clear()
	for i in 100: more.append(X.scope()); more.append(X.state(i))
	var before: Array = more.filter(func(m): return m is ReactiveState).map(func(m): return m.value)
	print("     flags %s deps %s subs %s" % [node.flags, node.deps, node.subs])
	node.flags = 255
	X.set_active_sub(node)
	s.value
	X.set_active_sub(null)
	s.value = 1
	check("the others are untouched", more.filter(func(m): return m is ReactiveState).map(func(m): return m.value), before)
	check("scopes too", more.filter(func(m): return m is ReactiveScope).all(func(m): return m.active and m.flags == 1), true)
	node = null
	more.clear()
	# The node of one that only an effect still uses.
	var scope := X.scope()
	var runs := [0]
	node = [null, scope.run(func():
		var e := X.derived(func(): return s.value)
		X.effect(func(): e.value; runs[0] += 1)
		return e.node)][1]
	s.value = 2
	check("still in use", runs[0], 2)
	scope.stop()
	node.flags
	node = null
	healthy("nodes that outlive their derived value")

func old_node_in_callback() -> void:
	# The derived value goes while something runs, so its slot is still there, but not for long.
	var s := X.state(0)
	for i in 20:
		X.batch(func():
			var d := X.derived(func(): return s.value)
			d.value
			var node: ReactiveNode = d.node
			d = null
			node.flags = 17
			X.set_active_sub(node)
			s.value
			check("tracks nothing", X.get_active_sub(), null) if i == 0 else null)
		X.set_active_sub(null)
		var kinds := []
		for j in 5: kinds.append(X.scope()); kinds.append(X.state(j)); kinds.append(X.scope(func(): X.effect(func(): s.value)))
		for j in 5:
			if not (kinds[j * 3] is ReactiveScope and kinds[j * 3 + 1] is ReactiveState and kinds[j * 3 + 1].value == j):
				check("each has its own slot", false, true); return
		s.value += 1
		for k in kinds: if k is ReactiveScope: k.stop()
	healthy("old nodes in a callback")

func keep_values() -> void:
	# States and derived values as values and keys.
	var s := X.state(1)
	var by := {s: "s"}
	check("as a key", by[s], "s")
	var holder := X.state(s)
	s = null
	by.clear()
	check("held by a state", holder.value.value, 1)
	var other := X.state(holder.value)
	holder.value = null
	check("handed on", other.value.value, 1)
	healthy("states in states")

func _init() -> void:
	active(); old_nodes(); old_node_in_callback(); keep_values()
	done()

extends SceneTree
var bad := 0
class Holder extends RefCounted:
	var log: Array
	func _init(l: Array) -> void: log = l
	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE: log.push_back("freed")
func ok(c: bool, what: String) -> void:
	if not c: bad += 1; print("FAIL ", what)
func _initialize() -> void:
	# every kind of value survives the trip, typed and untyped access
	var values: Array = [null, true, false, 0, -5, 1 << 62, 1.5, -0.0, "", "text", &"name", ^"a/b", Vector2(1, 2), Vector3(1, 2, 3), Color.RED, Transform3D.IDENTITY, Projection.IDENTITY, [1, [2]], {"a": 1}, PackedStringArray(["x", "y"]), RefCounted.new(), Callable(self, "ok"), RID()]
	for v: Variant in values:
		var typed := NX.state(v); var loose: Variant = NX.state(null); loose.value = v
		ok(typeof(typed.value) == typeof(v) and typed.value == v, "typed %s" % [v])
		ok(typeof(loose.value) == typeof(v) and loose.value == v, "loose %s" % [v])
		ok(typed.get_value() == v and loose.get_value() == v, "getter"); loose.set_value(5); ok(loose.value == 5, "setter")
	# type changes that are "equal" still count as a change, like Rust
	var n := NX.state(1); var runs: Array = [0]; var l1 := NX.sync(func() -> void: runs[0] += 1; n.value)
	n.value = 1.0; ok(runs[0] == 2 and typeof(n.value) == TYPE_FLOAT, "int to float"); n.value = 1.0; ok(runs[0] == 2, "same float"); n.value = NAN; n.value = NAN; ok(runs[0] == 3, "nan is the same as nan")
	n.value = [1]; n.value = [1]; ok(runs[0] == 5, "a new array is a change"); var arr: Array = [1]; n.value = arr; n.value = arr; ok(runs[0] == 6, "the same array is not"); n.value = "a"; n.value = "a"; ok(runs[0] == 7, "equal strings"); l1.stop(); l1.stop()
	# values are freed: when replaced and with their state. No leaks of strings/objects
	var log: Array = []; replaced(log); ok(log == ["freed"], "freed when replaced"); log.clear(); dropped(log); ok(log == ["freed"], "freed with state")
	# a destructor that writes to a state while another state is being written
	var h2 := NX.state(1); var got: Array = []; var trip := NX.state(0); var l2 := NX.sync(func() -> void: got.push_back(trip.value))
	fill(h2, trip); h2.value = 2; ok(trip.value == 99 and got == [0, 99], "destructor writes state")
	# nesting
	var a := NX.state(1); var b := NX.state(0); var c: Array = []
	NX.sync(func() -> void: b.value = a.value * 2); NX.sync(func() -> void: c.push_back(b.value)); a.value = 5; ok(c == [2, 10], "listener writes state %s" % [c])
	var inner: Array = []; var o := NX.state(0); var i := NX.state(0); var keep: Array = []
	NX.sync(func() -> void: o.value; keep.push_back(NX.sync(func() -> void: inner.push_back(i.value)))); i.value = 1; ok(inner == [0, 1], "nested %s" % [inner])
	NX.batch(func() -> void: NX.batch(func() -> void: a.value = 6); ok(b.value == 10, "still batching")); ok(b.value == 12, "batched")
	var self_w := NX.state(0); NX.sync(func() -> void: if self_w.value < 5: self_w.value += 1); ok(self_w.value == 1, "own write does not loop (as Rust)")
	var sl: Array = []; var ss := NX.state(0); var me: Array = [null]
	me[0] = NX.sync(func() -> void: ss.value; sl.push_back(1); if me[0]: me[0].stop())
	ss.value = 1; ss.value = 2; ok(sl.size() == 2, "stops itself %s" % [sl.size()])
	# wide: many states in one listener, order reversed halfway
	var many: Array = []; for k: int in 300: many.push_back(NX.state(k))
	var flip := NX.state(false); var sum: Array = [0]
	NX.sync(func() -> void:
		var t: int = 0
		if flip.value: for k: int in range(299, 149, -1): t += many[k].value
		else: for k: int in 300: t += many[k].value
		sum[0] = t)
	ok(sum[0] == 44850, "sum"); flip.value = true; ok(sum[0] == 33675, "half"); many[0].value = 1000; ok(sum[0] == 33675, "dropped"); many[200].value = 0; ok(sum[0] == 33475, "kept")
	# reset while listeners are running, then keep using states
	var rr := NX.state(0); NX.sync(func() -> void: if rr.value == 1: NX.reset()); rr.value = 1; rr.value = 2; ok(rr.value == 2, "usable after reset")
	var after: Array = []; NX.sync(func() -> void: after.push_back(rr.value)); rr.value = 3; ok(after == [2, 3], "sync after reset")
	# memory: a million string writes and short lived states must not grow
	var st := NX.state(""); for k: int in 1000: st.value = "warm %d" % k
	var m: int = OS.get_static_memory_usage(); for k: int in 200000: st.value = "value %d" % k; st.value
	ok(OS.get_static_memory_usage() - m < 10000, "string leak %d" % (OS.get_static_memory_usage() - m))
	print("edge cases, failures ", bad); NX.reset(); quit()
class Evil extends RefCounted:
	var target: Variant
	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and target: target.value = 99
func replaced(log: Array) -> void: var h := NX.state(Holder.new(log)); h.value = 1
func dropped(log: Array) -> void: var h := NX.state(Holder.new(log)); h.value
func fill(s: NativeState, t: NativeState) -> void: var e := Evil.new(); e.target = t; s.value = e

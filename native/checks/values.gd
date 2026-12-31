extends "res://checks/lib/check.gd"
## Every type a Variant can hold, through every way in and out, compared with what is_same says.
func samples() -> Array:
	var node := Node.new()
	node.name = "it"
	var gone := Node.new()
	var out := [null, false, true, 0, -1, 1 << 62, 0.0, -0.0, 1.5, INF, NAN, "", "text", "x".repeat(5000), &"name", &"", ^"a/b", ^"",
		Vector2(1, 2), Vector2(NAN, 0), Vector2i(1, 2), Vector3(1, 2, 3), Vector3i(1, 2, 3), Vector4(1, 2, 3, 4), Vector4i(1, 2, 3, 4),
		Rect2(1, 2, 3, 4), Rect2i(1, 2, 3, 4), Transform2D(), Transform3D(), Basis(), Projection(), Plane(1, 2, 3, 4), Quaternion(), AABB(), Color.RED,
		RID(), node, gone, RefCounted.new(), Resource.new(), Callable(), Callable(node, "get_name"), func(): return 1, node.get_name.bind(1), Signal(), node.renamed,
		{}, {"a": [1]}, [], [1, [2]], ([1, 2] as Array[int]), ({"a": 1} as Dictionary[String, int]),
		PackedByteArray([1]), PackedInt32Array([1]), PackedInt64Array([1]), PackedFloat32Array([1]), PackedFloat64Array([1]), PackedStringArray(["a"]),
		PackedVector2Array([Vector2()]), PackedVector3Array([Vector3()]), PackedColorArray([Color()]), PackedVector4Array([Vector4()]),
		X.state(1), X.derived(func(): return 1)]
	gone.free()
	root.add_child(node)
	return out

func shown(v: Variant) -> String: return "%s %s" % [type_string(typeof(v)), str(v).left(30)]

func _init() -> void:
	var all := samples()
	var types := {}
	for v in all: types[typeof(v)] = true
	for t in TYPE_MAX:
		if not types.has(t): check("a sample of " + type_string(t), false, true)
	var bad := []
	for v in all:
		var s := X.state(v)
		var typed := X.state()
		typed.value = v
		var d := X.derived(func(): return s.value)
		var p := X.derived(func(_old): return s.value)
		var runs := [0]
		var scope := X.scope(func(): X.effect(func(): d.value; p.value; runs[0] += 1))
		for got: Variant in [s.value, s.get_value() if s.has_method("get_value") else v, typed.value, s.pending_value, d.value, p.value, X.batch(func(): return s.value), X.untracked(func(): return s.value), scope.run(func(): return s.value)]:
			# A freed object may also come back as null.
			if not is_same(got, v) and is_instance_valid(v) == (typeof(v) == TYPE_OBJECT): bad.append(["comes back different", shown(v), shown(got)])
		s.value = v
		s.value = s.value
		if runs[0] != 1: bad.append(["rewriting the same reruns", shown(v), runs[0]])
		s.set("value", v); s.set_deferred("value", v)
		if not is_same(s.get("value"), v): bad.append(["get", shown(v)])
		scope.stop()
	for a in all: for b in all:
		var s := X.state()  # Holds anything, whatever `a` is.
		s.value = a
		var runs := [0]
		var scope := X.scope(func(): X.effect(func(): s.value; runs[0] += 1))
		s.value = b
		if (runs[0] == 1) != is_same(a, b): bad.append(["changed", shown(a), shown(b), runs[0]])
		if not is_same(s.value, b): bad.append(["written", shown(a), shown(b), shown(s.value)])
		scope.stop()
	check("nothing odd", bad, [])
	# An object that is freed while a state holds it, and one that a callback frees and returns.
	var n := Node.new()
	var held := X.state(n)
	n.free()
	check("freed meanwhile", is_instance_valid(held.value), false)
	held.value = 1
	var freed: Variant = X.batch(func(): var m := Node.new(); m.free(); return m)
	check("freed and returned", is_instance_valid(freed), false)
	root.get_child(0).free()
	healthy("all types")
	done()

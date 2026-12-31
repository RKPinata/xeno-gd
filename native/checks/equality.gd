extends SceneTree
## Checks that a change is a change exactly when is_same() says so, for every pair of many values
## of every type.
##   godot --headless --path DIR -s res://checks/equality.gd


func _initialize() -> void:
	var object: RefCounted = RefCounted.new()
	var node: Node = Node.new()
	var freed: Object = Object.new()
	var values: Array = [
		null, false, true, 0, 1, -1, 1 << 62, 0.0, -0.0, 1.0, NAN, -NAN, INF, -INF, "", "a", "b", "a" + str(1), "a1", &"", &"a",
		^"", ^"a", ^"a:b", Vector2(0, 0), Vector2(-0.0, 0), Vector2(NAN, 1), Vector2(NAN, 1), Vector2(1, 0), Vector2i(1, 0), Vector3(1, 0, 0),
		Vector3(1, 0, NAN), Vector3i(1, 0, 0), Vector4(1, 0, 0, 0), Vector4i(1, 0, 0, 0), Rect2(0, 0, 1, 1), Rect2i(0, 0, 1, 1),
		Transform2D(), Transform2D(1, Vector2.ONE), Plane(), Plane(1, 0, 0, 2), Quaternion(), AABB(), Basis(), Basis(Vector3.UP, 1), Transform3D(),
		Transform3D(Basis(), Vector3.ONE), Projection(), Color.RED, Color.BLUE, RID(), object, RefCounted.new(), node, freed,
		Callable(), _initialize, quit, node.get_name, _initialize.bind(1), _initialize.bind(1), func() -> void: pass, func() -> void: pass,
		Signal(), node.renamed, node.ready, {}, {}, {a = 1}, [], [], [1], [1], [1] as Array[int],
	]
	for packed: Variant in [PackedByteArray([1]), PackedInt32Array([1]), PackedInt64Array([1]), PackedFloat32Array([1]), PackedFloat64Array([1]),
			PackedStringArray(["a"]), PackedVector2Array([Vector2.ONE]), PackedVector3Array([Vector3.ONE]), PackedColorArray([Color.RED]),
			PackedVector4Array([Vector4.ONE])]:
		values.append_array([packed, packed.duplicate()])
	freed.free()
	var wrong: int = 0
	for a: Variant in values:
		for b: Variant in values:
			var expected: int = 1 if is_same(a, b) else 2
			for derived: bool in [false, true]:
				var runs: Array[int] = [0]
				var state: ReactiveAny = X.state()  # Holds any type.
				state.value = [a] if derived else a
				var source: Variant = X.derived(func() -> Variant: return state.value[0]) if derived else state
				var scope: ReactiveScope = X.scope(func() -> void:
					X.effect(func() -> void:
						runs[0] += 1
						source.value))
				state.value = [b] if derived else b
				if runs[0] != expected or not is_same(source.value, b):
					wrong += 1
					print("%s %s -> %s %s, derived=%s: %d runs, expected %d" % [type_string(typeof(a)), a, type_string(typeof(b)), b, derived, runs[0], expected])
				scope.stop()
	node.free()
	print("equality: %d pairs, %d wrong" % [2 * values.size() * values.size(), wrong])
	quit(1 if wrong else 0)

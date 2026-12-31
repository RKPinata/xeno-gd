extends "res://checks/lib/check.gd"
# States that hold one type. Scripts trust that type without looking, so nothing else may get in, whichever way it is tried.
class Enemy:
	var title := "Slime"
class EnemyState extends ReactiveState:
	var value: Enemy:
		get: return read()
		set(new_value): write(new_value)

# What Godot itself makes of a value that a script writes to a variable with a type.
class Typed:
	var a: int = 100
	var b: float = 1.5
	var c: bool = true
	var d: String = "s"
	var e: Vector2 = Vector2.ONE
	var f: Vector2i = Vector2i.ONE
	var g: Vector3 = Vector3.ONE
	var h: Vector3i = Vector3i.ONE
	var i: Color = Color.RED
	var j: StringName = &"s"
	var k: NodePath = ^"s"

func _initialize() -> void:
	await process_frame  # The autoload makes listeners of its own.
	compile_direct()
	var before := usage()
	run()
	for i in 2: await process_frame
	check("nothing is left", usage(), before)
	healthy("typed states")
	done()

func run() -> void:
	# The compiler knows what these are. As Variants, `:=` would not compile.
	var health: ReactiveInt = X.state(100)
	var title: ReactiveString = X.state("Slime")
	var target := EnemyState.new()
	var hp := health.value; var text := title.value; var enemy := target.value
	check("inferred", [hp, text, enemy], [100, "Slime", null])

	var texts := ["7", "hello", &"name", ^"A/B"]
	var others := [null, Vector2.ONE, [1], {}, PackedByteArray([1]), Callable(), self, RefCounted.new(), &"name", 1, 2.5, true,
		Vector2(-2.7, 2.7), Vector2i(3, -4), Vector3(-2.7, 2.7, 9.9), Vector3i(3, -4, 5), Vector4(1, 2, 3, 4), Vector4i(1, 2, 3, 4), Rect2(1, 2, 3, 4),
		Quaternion(), Basis(), Transform3D(), RID(), Signal(), Color.BLUE, "red", &"red", ^"red", "#00ff0080", "", 0x00ff00ff, -1, [1.0, 2.0],
		PackedFloat32Array([1, 2]), PackedStringArray(["red"]), X.state(1)]
	for name in "abcdefghijk":
		var first: Variant = Typed.new().get(name)
		var state: ReactiveState = X.state(first)
		var kind := typeof(first)
		check("%s has a class" % type_string(kind), state.get_class(), "Reactive" + type_string(kind).capitalize().replace(" ", ""))
		var odd := []
		for given in texts + others:
			state.value = first
			var twin := Typed.new()
			quietly(func(): state.value = given)
			quietly(func(): twin.set(name, given))
			var want: Variant = twin.get(name)
			# Two differences: a number takes no text at all, and a color none that Godot cannot read, where Godot itself takes black.
			if typeof(given) in [TYPE_STRING, TYPE_STRING_NAME, TYPE_NODE_PATH]:
				if kind in [TYPE_INT, TYPE_FLOAT] or kind == TYPE_COLOR and Color.from_string(str(given), Color(-1, 0, 0)).r < 0: want = first
			if not is_same(state.value, want): odd.append([var_to_str(given), state.value, want])
		check("%s converts like Godot" % type_string(kind), odd, [])
		for wrong in texts + others:
			# As a property, by name, from the message queue and as the method behind it.
			quietly(func(): state.value = wrong)
			state.set("value", wrong)
			state.set_indexed("value", wrong)
			state.set_deferred("value", wrong)
			# The same for write(), which is there for classes of your own.
			quietly(func(): state.call("write", wrong))
			quietly(func(): write_directly(state, wrong))
			quietly(func(): state.call("set_value", wrong))
			quietly(func(): direct.set_directly(state, wrong))
			if typeof(state.value) != kind or typeof(state.pending_value) != kind:
				check("%s given %s" % [type_string(kind), wrong], state.value, first)
		check("%s stays one" % type_string(kind), typeof(state.value), kind)
		quietly(func(): state.call("set_value"))
		quietly(func(): state.call("set_value", first, first))
		check("typed again after the queue", typeof(state.value), kind)

	for wrong in texts:
		quietly(func(): put(health, wrong))
	check("text is refused, not turned into 0", health.value, 100)
	# Arithmetic on what comes out, in code that was compiled for an int.
	for given in [90.9, true, 41]: put(health, given); hp = health.value; hp += 1
	check("arithmetic", hp, 42)
	health.value = 9223372036854775807; put(health, INF); put(health, NAN); hp = health.value; hp = hp & 0
	check("numbers that no int can be", hp, 0)
	for i in 1000: put(title, StringName("name %d" % i)); text = title.value; text += "!"
	check("text from names", text, "name 999!")
	var tint: ReactiveColor = X.state(Color.RED); var id: ReactiveStringName = X.state(&""); var path: ReactiveNodePath = X.state(^"")
	for i in 1000: put(tint, "#%06x" % i); put(id, "name %d" % i); put(path, "A/%d" % i); quietly(func(): put(tint, "no color %d" % i))
	check("colors, names and paths from text", [tint.value.to_html(false), id.value, path.value], ["0003e7", &"name 999", ^"A/999"])
	var cell: ReactiveVector2i = X.state(Vector2i.ZERO); put(cell, Vector2(INF, NAN)); var corner := cell.value; corner *= 0
	check("numbers that no Vector2i can be", corner, Vector2i.ZERO)

	# A refusal stops the function that wrote, here put(). The listener that called it goes on.
	var seen := []
	var speed: ReactiveState = X.state(1)
	var scope := X.scope(func(): X.sync(func():
		seen.append(speed.value)
		if speed.value == 2: put(health, null)
		seen.append("done")))
	quietly(func(): speed.value = 2)
	speed.value = 3
	check("a refusal in a listener", [seen, X.get_batch_depth(), X.runtime._run_depth], [[1, "done", 2, "done", 3, "done"], 0, 0])

	# States of a class of your own.
	scope.run(func(): X.sync(func(): seen.append(target.value.title if target.value else "nobody")))
	target.value = Enemy.new()
	check("a class of your own", seen[-1], "Slime")
	X.mark_changed(target)
	scope.stop()
	for i in 1000: EnemyState.new().value = Enemy.new()
	var bare := ReactiveState.new()
	bare.write("bare")
	check("ReactiveState itself", [bare.read(), str(bare)], ["bare", "<ReactiveState: bare>"])
	var stripped := EnemyState.new()
	stripped.value = Enemy.new()
	stripped.set_script(null)
	stripped.write(5)
	check("without its script it still works", stripped.read(), 5)

# Bound when this is compiled, to the method of the class that is written here and not of the one it is.
func write_directly(state: ReactiveState, value) -> void:
	state.write(value)

# The same for the method behind the property.
var direct: RefCounted
func compile_direct() -> void:
	var script := GDScript.new()
	script.source_code = "func set_directly(state: ReactiveAny, value):\n\tstate.set_value(value)\n"
	script.reload()
	direct = script.new()

func put(state: ReactiveState, value) -> void:
	state.value = value

func quietly(fn: Callable) -> void:
	Engine.print_error_messages = false
	fn.call()
	Engine.print_error_messages = true

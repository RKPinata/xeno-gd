extends "res://checks/lib/check.gd"
# States that hold one type. Scripts trust that type without looking, so nothing else may get in, whichever way it is tried.
class Enemy:
	var title := "Slime"
class EnemyState extends ReactiveState:
	var value: Enemy:
		get: return read()
		set(new_value): write(new_value)

func _initialize() -> void:
	var native := ClassDB.class_exists("ReactiveCore")
	await process_frame  # The autoload makes listeners of its own.
	if native: compile_direct()
	var before := usage()
	run(native)
	for i in 2: await process_frame
	check("nothing is left", usage(), before)
	healthy("typed states")
	done()

func run(native: bool) -> void:
	# The compiler knows what these are. As Variants, `:=` would not compile.
	var health: ReactiveInt = X.state(100)
	var title: ReactiveString = X.state("Slime")
	var target := EnemyState.new()
	var hp := health.value; var text := title.value; var enemy := target.value
	check("inferred", [hp, text, enemy], [100, "Slime", null])

	var texts := ["7", "hello", &"name", ^"A/B"]
	var others := [null, Vector2.ONE, [1], {}, PackedByteArray([1]), Callable(), self, RefCounted.new(), &"name", 1, 2.5, true]
	for first in [100, 1.5, true, "s"]:
		var state: ReactiveState = X.state(first)
		var kind := typeof(first)
		# Godot turns text into 0 before the GDScript addon gets to see it.
		for wrong in (texts if native else []) + others:
			# As a property, by name, from the message queue and, on the native core, as the method behind it.
			quietly(func(): state.value = wrong)
			state.set("value", wrong)
			state.set_indexed("value", wrong)
			state.set_deferred("value", wrong)
			# The same for write(), which is there for classes of your own.
			quietly(func(): state.call("write", wrong))
			quietly(func(): write_directly(state, wrong))
			if native:
				quietly(func(): state.call("set_value", wrong))
				quietly(func(): direct.set_directly(state, wrong))
			if typeof(state.value) != kind or typeof(state.pending_value) != kind:
				check("%s given %s" % [type_string(kind), wrong], state.value, first)
		check("%s stays one" % type_string(kind), typeof(state.value), kind)
		if native:
			quietly(func(): state.call("set_value"))
			quietly(func(): state.call("set_value", first, first))
		check("typed again after the queue", typeof(state.value), kind)

	if native:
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
	if native:
		var stripped := EnemyState.new()
		stripped.value = Enemy.new()
		stripped.set_script(null)
		stripped.write(5)
		check("without its script it still works", stripped.read(), 5)

# Bound when this is compiled, to the method of the class that is written here and not of the one it is.
func write_directly(state: ReactiveState, value) -> void:
	state.write(value)

# The same for a method that the GDScript addon does not have.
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

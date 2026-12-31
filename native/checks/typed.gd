extends SceneTree
# The native classes have real types, so scripts can infer them and mistakes are caught while typing.
func _initialize() -> void:
	var gold := X.state(100); var scope := X.scope()
	var l := X.effect(func() -> void: gold.value, root)
	var result: Variant = scope.run(func() -> int: X.effect(func() -> void: gold.value); return 7)
	var a := l.active; var b := scope.active; var f := l.flags; var i := gold.id
	var loose: Variant = scope; var again: Variant = loose.run(func() -> int: return 8)
	var bound: Callable = scope.run.bind(func() -> void: gold.value)
	X.on_change(gold, bound, root)  # Works only if Godot knows how many arguments run() takes.
	gold.value = 1
	loose.stop(); scope.stop(); l.stop()
	print("typed: ", a, b, " ", typeof(f) == TYPE_INT, typeof(i) == TYPE_INT, " ", result, again, " ", bound.get_argument_count(), " ", l.active, scope.active, " ", gold.subs != null)
	quit()

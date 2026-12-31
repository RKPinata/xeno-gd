extends "res://checks/lib/check.gd"
# Every main function of X once. For the oldest Godot that xeno supports, because the tests need a newer one.
class Player extends Node:
	var health := X.state(100)
class Row extends Node:
	var shown := []
	func _ready() -> void: X.effect(func(): shown.append(get_meta("item").value), self)

func _initialize() -> void:
	await process_frame
	var player := Player.new(); player.add_to_group("player")
	var hp := X.from("player", func(p): return p.health.value, -1)
	var is_low := X.derived(func(): return hp.value < 60)
	var seen := []
	var scope := X.scope(func(): X.effect(func(): seen.append([hp.value, is_low.value])))
	root.add_child(player)
	X.batch(func(): player.health.value = 80; player.health.value = 50)
	check("state, derived, from, effect, batch", seen, [[-1, true], [100, false], [50, true]])

	var rows := Node.new(); root.add_child(rows)
	var one := X.state(1); var two := X.state(2); var items := X.state([one])
	var list := X.each(items, rows, func(item): var row := Row.new(); row.set_meta("item", item); return row)
	items.value += [two]; one.value = 5
	check("each, and what a row does in _ready()", rows.get_children().map(func(row): return row.shown), [[1, 5], [2]])
	items.value.reverse(); X.mark_changed(items)
	check("mark_changed", rows.get_children().map(func(row): return row.shown), [[2], [1, 5]])

	# An effect that adds a node does not run again for what the node reads in its _ready().
	var runs := [0]; var added := X.state(3)
	scope.run(func(): X.effect(func(): runs[0] += 1; var row := Row.new(); row.set_meta("item", added); root.add_child(row)))
	added.value = 4
	check("a node that an effect adds is on its own", runs[0], 1)

	var place: ReactiveVector2 = X.state(Vector2.ZERO); place.value.x = 5; place.value = Vector2i(1, 2)
	check("types", [place.value, X.untracked(func(): return place.value)], [Vector2(1, 2), Vector2(1, 2)])
	player.free()
	check("from, when the node is gone", seen[-1], [-1, true])
	list.stop(); scope.stop()
	healthy("everything once")
	done()

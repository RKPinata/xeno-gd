extends VBoxContainer

const Row := preload("row.gd")

var game

func _ready():
	var sorted := X.derived(_sorted_towers)
	X.effect(func():
		var towers = sorted.value
		X.untracked(_rebuild.bind(towers)))

func _rebuild(towers):
	for row in get_children():
		remove_child(row)
		row.queue_free()
	for tower in towers:
		var row := Row.new()
		row.game = game
		row.tower = tower
		add_child(row)

func _sorted_towers():
	var sorted = game.towers.value.duplicate()
	sorted.sort_custom(func(a, b): return [b.level.value, a.title] < [a.level.value, b.title])
	return sorted

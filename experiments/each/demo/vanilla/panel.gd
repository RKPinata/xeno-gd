extends VBoxContainer

const Row := preload("row.gd")

var game
var rows := {}

func _ready():
	game.tower_built.connect(_on_built)
	game.tower_sold.connect(_remove_row)
	for tower in game.towers:
		_add_row(tower)
	_sort_rows()

func _on_built(tower):
	_add_row(tower)
	_sort_rows()

func _add_row(tower):
	var row := Row.new()
	row.game = game
	row.tower = tower
	rows[tower] = row
	add_child(row)
	tower.level_changed.connect(_sort_rows)

func _remove_row(tower):
	tower.level_changed.disconnect(_sort_rows)
	rows[tower].queue_free()
	rows.erase(tower)

func _sort_rows():
	var sorted = rows.keys()
	sorted.sort_custom(func(a, b): return [b.level, a.title] < [a.level, b.title])
	for i in sorted.size():
		move_child(rows[sorted[i]], i)

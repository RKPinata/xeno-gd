extends VBoxContainer

const Row := preload("row.gd")

var game
var sorted := X.derived(by_level)

func by_level():
	var keyed: Array = game.towers.value.map(func(tower): return [-tower.level.value, tower.title, tower])
	keyed.sort()
	return keyed.map(func(entry): return entry[2])

func _ready():
	X.each(sorted, self, make_row)

func make_row(tower):
	var row := Row.new()
	row.game = game
	row.tower = tower
	return row

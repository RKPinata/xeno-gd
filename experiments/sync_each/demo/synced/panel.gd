extends VBoxContainer

const Row := preload("row.gd")

var game

func _ready():
	X.sync_each(game.towers, self, func(tower):
		var row := Row.new()
		row.game = game
		row.tower = tower
		return row,
		func(tower): return [-tower.level.value, tower.title])

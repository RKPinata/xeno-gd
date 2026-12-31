extends Button

var game
var tower

func _ready():
	X.effect(func():
		text = "%s  Lv %d" % [tower.title, tower.level.value]
		disabled = game.gold.value < tower.level.value * 10)
	pressed.connect(func(): game.upgrade(tower))

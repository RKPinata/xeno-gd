extends Button

var game
var tower

func _ready():
	tower.level_changed.connect(_update)
	game.gold_changed.connect(_update)
	pressed.connect(func(): game.upgrade(tower))
	_update()

func _update():
	text = "%s  Lv %d" % [tower.title, tower.level]
	disabled = game.gold < tower.level * 10

extends Button

var item

func _ready():
	X.effect(func(): text = "%s %d" % [item.title, item.count.value])
	pressed.connect(func(): item.count.value -= 1)

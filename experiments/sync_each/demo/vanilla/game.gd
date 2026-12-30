extends RefCounted

signal gold_changed
signal tower_built(tower)
signal tower_sold(tower)

var towers := []
var gold := 100:
	set(value):
		gold = value
		gold_changed.emit()

func build(tower):
	towers.append(tower)
	tower_built.emit(tower)

func sell(tower):
	towers.erase(tower)
	tower_sold.emit(tower)

func upgrade(tower):
	gold -= tower.level * 10
	tower.level += 1

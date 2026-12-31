extends RefCounted

var towers := X.state([])
var gold := X.state(100)

func build(tower):
	towers.value += [tower]

func sell(tower):
	towers.value = towers.value.filter(func(other): return other != tower)

func upgrade(tower):
	gold.value -= tower.level.value * 10
	tower.level.value += 1

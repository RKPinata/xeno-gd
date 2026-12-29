extends RefCounted
## The state of the game, without any scene: refs, and what follows from them.
##
## The computed values are given methods, not lambdas. In a class that is itself
## reference counted, a lambda that uses a member would keep its object alive.

const CLIP := 8
const POINTS := 10

var score := X.ref(0)
var ammo := X.ref(CLIP)
var shots := X.ref(0)
var hits := X.ref(0)
var show_accuracy := X.ref(false)

var wave := X.computed(_get_wave)
var is_empty := X.computed(_get_is_empty)
var accuracy := X.computed(_get_accuracy)


## Fires one shot. The three writes are batched, so nothing runs in between.
func shoot(is_hit: bool) -> void:
	X.batch(func():
		ammo.value -= 1
		shots.value += 1
		if is_hit:
			hits.value += 1)


func reload() -> void:
	ammo.value = CLIP


func _get_wave() -> int:
	return score.value / 50 + 1


func _get_is_empty() -> bool:
	return ammo.value <= 0


func _get_accuracy() -> int:
	return roundi(100.0 * hits.value / shots.value) if shots.value > 0 else 0

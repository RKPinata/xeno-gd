extends RefCounted
## A turn-based battle of two teams on a small grid. The rules are in SPEC.md.
##
## Every action runs for real on the units. Undo puts back a snapshot taken before the
## action, and a preview is an action that is undone at once.

const FLANK_POWER := 2
const MAX_CHARGE_POWER := 3
const RAGE_POWER := 2
const RAGE_TURNS := 2
const POISON_TURNS := 2
const POISON_DAMAGE := 2
const CRASH_DAMAGE := 2
const BURST_DAMAGE := 3
const PUSH_TILES := 2
const BANNER_DISTANCE := 2
const AVENGER_DISTANCE := 2
const WARD_DISTANCE := 2
const BLAST_DISTANCE := 3
const BOMBARD_DISTANCE := 4

const NO_TILE := Vector2i(-1, -1)
const NO_WINNER := -1
const DRAW := 2
const STRIKE_VERBS := {"strike": "strikes", "overwatch": "shoots", "riposte": "ripostes"}


class Unit:
	var id := ""
	var team := 0
	var pos := Vector2i.ZERO
	var hp := 10
	var atk := 3
	var armor := 0
	var move := 4
	var reach := 1
	var traits := []
	var skills := ["strike"]
	var bond := ""

	var ward := false
	var brace := false
	var overwatch := false
	var stunned := false
	var poison := 0
	var rage := 0
	var bombard := NO_TILE

	var alive := true
	var moved := false
	var acted := false
	var steps := 0
	var dodge_ready := true
	var endure_ready := true

	## Names of all variables above. Kept, because get_property_list() is slow.
	static var _value_names := []

	func _init(values: Dictionary) -> void:
		load_values(values)

	func load_values(values: Dictionary) -> void:
		for key in values:
			set(key, values[key])

	func save_values() -> Dictionary:
		if _value_names.is_empty():
			for property in get_property_list():
				if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
					_value_names.append(property.name)
		var values := {}
		for key in _value_names:
			values[key] = get(key)
		return values.duplicate(true)

	func can_react(reaction: String) -> bool:
		return alive and not stunned and reaction in traits


var _size := Vector2i.ZERO
var _walls := []
var _units: Array[Unit] = []
var _turn := 1
var _team := 0
var _winner := NO_WINNER
var _log: Array[String] = []
var _snapshots: Array[Dictionary] = []

# About the current action only.
var _hits := []
var _deaths := []
var _riposted: Array[Unit] = []


# --- Public API ---------------------------------------------------------------

func setup(size: Vector2i, walls: Array, units: Array) -> void:
	_size = size
	_walls = walls.duplicate()
	for values: Dictionary in units:
		_units.append(Unit.new(values.duplicate(true)))


func move_unit(id: String, path: Array) -> bool:
	var unit := _find_unit(id)
	if not _can_move(unit, path):
		return false
	_begin_action()
	_move(unit, path)
	_finish_action()
	return true


func act(id: String, skill: String, target := NO_TILE) -> bool:
	var unit := _find_unit(id)
	if not _can_act(unit, skill, target):
		return false
	_begin_action()
	unit.acted = true
	match skill:
		"strike":
			_strike(unit, _unit_at(target), "strike")
		"shove":
			_shove(unit, _unit_at(target))
		"blast":
			_add_log("%s blasts %s" % [unit.id, _tile_text(target)])
			_blast(unit, target, "blast")
		"bombard":
			_add_log("%s aims at %s" % [unit.id, _tile_text(target)])
			unit.bombard = target
		"ward":
			_add_log("%s wards %s" % [unit.id, _unit_at(target).id])
			_unit_at(target).ward = true
		"overwatch":
			_add_log("%s watches" % unit.id)
			unit.overwatch = true
		"brace":
			_add_log("%s braces" % unit.id)
			unit.brace = true
	_finish_action()
	return true


func end_turn() -> bool:
	if _winner != NO_WINNER:
		return false
	_begin_action()
	for unit in _living(_team):
		unit.stunned = false
	_turn += 1
	_team = 1 - _team
	_add_log("turn %d team %d" % [_turn, _team])
	_start_turn()
	_finish_action()
	return true


func undo() -> bool:
	if _snapshots.is_empty():
		return false
	var snapshot: Dictionary = _snapshots.pop_back()
	_turn = snapshot.turn
	_team = snapshot.team
	_winner = snapshot.winner
	_log.resize(snapshot.log_size)
	for i in _units.size():
		_units[i].load_values(snapshot.units[i])
	return true


func preview(id: String, skill: String, target := NO_TILE) -> Dictionary:
	return _undone_result(act(id, skill, target))


func preview_move(id: String, path: Array) -> Dictionary:
	return _undone_result(move_unit(id, path))


func get_unit(id: String) -> Dictionary:
	var unit := _find_unit(id)
	return unit.save_values() if unit else {}


func unit_ids() -> Array:
	return _units.map(func(unit: Unit) -> String: return unit.id)


func get_log() -> Array:
	return _log.duplicate()


func get_turn() -> int:
	return _turn


func get_team() -> int:
	return _team


func get_winner() -> int:
	return _winner


# --- Actions, undo, turns -----------------------------------------------------

func _begin_action() -> void:
	_snapshots.append({
		"turn": _turn,
		"team": _team,
		"winner": _winner,
		"log_size": _log.size(),
		"units": _units.map(func(unit: Unit) -> Dictionary: return unit.save_values()),
	})
	_hits = []
	_deaths = []
	_riposted.clear()


func _finish_action() -> void:
	var teams_alive := [not _living(0).is_empty(), not _living(1).is_empty()]
	if teams_alive == [true, true]:
		return
	if teams_alive == [false, false]:
		_winner = DRAW
		_add_log("draw")
	else:
		_winner = 0 if teams_alive[0] else 1
		_add_log("team %d wins" % _winner)


## Takes back the action that was just tried for a preview and returns what it did.
func _undone_result(legal: bool) -> Dictionary:
	if not legal:
		return {"legal": false, "hits": [], "deaths": []}
	undo()
	return {"legal": true, "hits": _hits, "deaths": _deaths}


func _start_turn() -> void:
	for unit in _living(_team):
		unit.brace = false
		unit.overwatch = false
		unit.dodge_ready = true
		unit.moved = false
		unit.acted = false
		unit.steps = 0
		unit.rage = maxi(unit.rage - 1, 0)

	for unit in _living(_team):
		# An earlier bombard can have killed this one's caster, which cancels it.
		if unit.bombard != NO_TILE:
			var target := unit.bombard
			unit.bombard = NO_TILE
			_add_log("%s bombards %s" % [unit.id, _tile_text(target)])
			_blast(unit, target, "bombard")

	var poisoned: Array[Unit] = []
	var amounts: Array[int] = []
	for unit in _living(_team):
		if unit.poison > 0:
			unit.poison -= 1
			poisoned.append(unit)
			amounts.append(POISON_DAMAGE)
	_deal(poisoned, amounts, "poison")


# --- Moving -------------------------------------------------------------------

func _can_move(unit: Unit, path: Array) -> bool:
	if not _is_ready(unit) or unit.moved or path.is_empty() or path.size() > unit.move:
		return false
	var previous := unit.pos
	for tile: Vector2i in path:
		if _distance(previous, tile) != 1 or not _is_free(tile):
			return false
		previous = tile
	return true


func _move(unit: Unit, path: Array) -> void:
	unit.moved = true
	for i in path.size():
		var tile: Vector2i = path[i]
		# Checked again, because a guardian can have dodged into the path.
		if not _is_free(tile):
			_add_log("%s stops" % unit.id)
			return
		var hp_before := unit.hp
		unit.pos = tile
		unit.steps += 1
		_add_log("%s moves to %s" % [unit.id, _tile_text(tile)])
		_trigger_overwatch(unit)
		if not unit.alive:
			return
		if unit.hp < hp_before or unit.pos != tile:
			if i < path.size() - 1:
				_add_log("%s stops" % unit.id)
			return


func _trigger_overwatch(mover: Unit) -> void:
	for watcher in _living(1 - mover.team):
		if not mover.alive:
			return
		if watcher.alive and watcher.overwatch and _is_in_reach(watcher, mover.pos):
			watcher.overwatch = false
			_strike(watcher, mover, "overwatch")


# --- Skills -------------------------------------------------------------------

func _can_act(unit: Unit, skill: String, target: Vector2i) -> bool:
	if not _is_ready(unit) or skill not in unit.skills:
		return false
	var distance := _distance(unit.pos, target)
	var target_unit := _unit_at(target)
	match skill:
		"strike":
			return target_unit != null and target_unit.team != unit.team and _is_in_reach(unit, target)
		"shove":
			return target_unit != null and distance == 1
		"ward":
			return target_unit != null and target_unit.team == unit.team and distance <= WARD_DISTANCE
		"blast":
			return _is_floor(target) and distance <= BLAST_DISTANCE
		"bombard":
			return _is_floor(target) and distance <= BOMBARD_DISTANCE
		"overwatch", "brace":
			return true
	return false


## `kind` is "strike", "overwatch" or "riposte".
func _strike(attacker: Unit, target: Unit, kind: String) -> void:
	_add_log("%s %s %s" % [attacker.id, STRIKE_VERBS[kind], target.id])
	var direction := (target.pos - attacker.pos).sign()
	var power := _strike_power(attacker, target, kind)

	var victim := target
	var guardian := _find_guardian(target)
	if guardian:
		_add_log("%s guards %s" % [guardian.id, target.id])
		victim = guardian

	if victim.can_react("dodger") and victim.dodge_ready and _is_free(victim.pos + direction):
		victim.dodge_ready = false
		victim.pos += direction
		_add_log("%s dodges to %s" % [victim.id, _tile_text(victim.pos)])
		return

	var losses := _deal([victim], [_attack_damage(power, victim, 1)], kind)

	if "venomous" in attacker.traits and victim.alive and losses[0] > 0:
		victim.poison = POISON_TURNS
		_add_log("%s is poisoned" % victim.id)

	if victim.can_react("riposte") and victim not in _riposted and attacker.alive and _is_in_reach(victim, attacker.pos):
		_riposted.append(victim)
		_strike(victim, attacker, "riposte")


func _strike_power(attacker: Unit, target: Unit, kind: String) -> int:
	var power := attacker.atk
	var behind := _unit_at(target.pos + (target.pos - attacker.pos).sign())
	if behind and behind.team == attacker.team:
		power += FLANK_POWER
	if kind == "strike" and "charger" in attacker.traits:
		power += mini(attacker.steps, MAX_CHARGE_POWER)
	if attacker.rage > 0:
		power += RAGE_POWER
	return power


func _find_guardian(target: Unit) -> Unit:
	for unit in _living(target.team):
		if unit != target and unit.can_react("guardian") and _distance(unit.pos, target.pos) == 1:
			return unit
	return null


func _shove(unit: Unit, target: Unit) -> void:
	_add_log("%s shoves %s" % [unit.id, target.id])
	var direction := target.pos - unit.pos
	for i in PUSH_TILES:
		var next := target.pos + direction
		if _is_free(next):
			target.pos = next
			_add_log("%s is pushed to %s" % [target.id, _tile_text(next)])
			continue
		var crashed: Array[Unit] = [target]
		var obstacle := _unit_at(next)
		if obstacle:
			crashed.append(obstacle)
		_add_log("%s crashes into %s" % [target.id, obstacle.id if obstacle else "wall"])
		_crash(crashed)
		return


func _crash(crashed: Array[Unit]) -> void:
	var amounts: Array[int] = []
	amounts.resize(crashed.size())
	amounts.fill(CRASH_DAMAGE)
	var losses := _deal(crashed, amounts, "crash")
	for i in crashed.size():
		if losses[i] > 0 and crashed[i].alive:
			_stun(crashed[i])


func _stun(unit: Unit) -> void:
	unit.stunned = true
	unit.overwatch = false
	_add_log("%s is stunned" % unit.id)
	_cancel_bombard(unit)


func _cancel_bombard(unit: Unit) -> void:
	if unit.bombard != NO_TILE:
		unit.bombard = NO_TILE
		_add_log("%s bombard is cancelled" % unit.id)


func _blast(caster: Unit, center: Vector2i, kind: String) -> void:
	var power := caster.atk + (RAGE_POWER if caster.rage > 0 else 0)
	var victims: Array[Unit] = []
	var amounts: Array[int] = []
	for unit in _living():
		var distance := _distance(unit.pos, center)
		if distance <= 1:
			victims.append(unit)
			@warning_ignore("integer_division")
			amounts.append(_attack_damage(power if distance == 0 else power / 2, unit, 0))
	_deal(victims, amounts, kind)


# --- Damage -------------------------------------------------------------------

func _attack_damage(power: int, victim: Unit, minimum: int) -> int:
	var damage := power - victim.armor
	for unit in _living(victim.team):
		if unit != victim and "banner" in unit.traits and _distance(unit.pos, victim.pos) <= BANNER_DISTANCE:
			damage -= 1
			break
	damage = maxi(damage, minimum)
	if victim.brace:
		damage = ceili(damage / 2.0)
	return damage


## One wave: victims[i] loses amounts[i], all at the same time, and everything that
## follows from it is resolved. Returns the health each victim lost by its own amount.
func _deal(victims: Array[Unit], amounts: Array[int], kind: String) -> Array[int]:
	var losses: Array[int] = []
	for i in victims.size():
		losses.append(_lose_health(victims[i], amounts[i], kind))
	for i in victims.size():
		var bonded := _find_unit(victims[i].bond)
		if bonded and losses[i] >= 2:
			@warning_ignore("integer_division")
			_lose_health(bonded, losses[i] / 2, "bond")
	_resolve_deaths()
	return losses


## Returns the health really lost.
func _lose_health(unit: Unit, amount: int, kind: String) -> int:
	if unit.hp == 0:
		return 0
	if unit.ward and amount > 0:
		unit.ward = false
		_hits.append([unit.id, 0])
		_add_log("%s ward absorbs %s" % [unit.id, kind])
		return 0
	var lost := mini(amount, unit.hp)
	var endures := lost == unit.hp and unit.hp > 1 and unit.endure_ready and "endure" in unit.traits
	if endures:
		lost -= 1
		unit.endure_ready = false
	unit.hp -= lost
	_hits.append([unit.id, lost])
	_add_log("%s loses %d (%s) %d left" % [unit.id, lost, kind, unit.hp])
	if endures:
		_add_log("%s endures" % unit.id)
	return lost


func _resolve_deaths() -> void:
	var dead: Array[Unit] = []
	for unit in _living():
		if unit.hp == 0:
			dead.append(unit)
	# All of them are off the board before anything reacts to a death.
	for unit in dead:
		unit.alive = false
	for unit in dead:
		_deaths.append(unit.id)
		_add_log("%s dies" % unit.id)
		_cancel_bombard(unit)
	for unit in dead:
		for ally in _living(unit.team):
			if "avenger" in ally.traits and _distance(ally.pos, unit.pos) <= AVENGER_DISTANCE:
				ally.rage = RAGE_TURNS
				_add_log("%s is enraged" % ally.id)
	_burst(dead.filter(func(unit: Unit) -> bool: return "volatile" in unit.traits))


func _burst(bursting: Array[Unit]) -> void:
	var victims: Array[Unit] = []
	var amounts: Array[int] = []
	for unit in bursting:
		_add_log("%s bursts" % unit.id)
		for neighbor in _living():
			if _distance(neighbor.pos, unit.pos) == 1:
				victims.append(neighbor)
				amounts.append(BURST_DAMAGE)
	if not victims.is_empty():
		_deal(victims, amounts, "burst")


# --- Board --------------------------------------------------------------------

## Whether the unit may do anything at all right now.
func _is_ready(unit: Unit) -> bool:
	return unit != null and _winner == NO_WINNER and unit.alive and unit.team == _team and not unit.stunned and not unit.acted


func _find_unit(id: String) -> Unit:
	for unit in _units:
		if unit.id == id:
			return unit
	return null


func _unit_at(tile: Vector2i) -> Unit:
	for unit in _living():
		if unit.pos == tile:
			return unit
	return null


## The living units of a team, or of both teams, in unit order.
func _living(team := -1) -> Array[Unit]:
	return _units.filter(func(unit: Unit) -> bool: return unit.alive and team in [-1, unit.team])


func _is_floor(tile: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, _size).has_point(tile) and tile not in _walls


func _is_free(tile: Vector2i) -> bool:
	return _is_floor(tile) and _unit_at(tile) == null


func _distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _is_in_reach(unit: Unit, tile: Vector2i) -> bool:
	if unit.pos == tile or (unit.pos.x != tile.x and unit.pos.y != tile.y) or _distance(unit.pos, tile) > unit.reach:
		return false
	var direction := (tile - unit.pos).sign()
	var between := unit.pos + direction
	while between != tile:
		if between in _walls:
			return false
		between += direction
	return true


func _tile_text(tile: Vector2i) -> String:
	return "%d,%d" % [tile.x, tile.y]


func _add_log(line: String) -> void:
	_log.append(line)

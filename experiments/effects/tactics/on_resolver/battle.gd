extends RefCounted
## The skirmish of SPEC.md, on the same resolver as the card fight.

const Resolver := preload("resolver.gd")
const NO_TILE := Vector2i(-1, -1)
const SIDES: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const DEFAULTS := {
	hp = 10, atk = 3, armor = 0, move = 4, reach = 1, traits = [], skills = ["strike"], bond = "",
	ward = false, brace = false, overwatch = false, stunned = false, poison = 0, rage = 0,
	alive = true, moved = false, acted = false, steps = 0, dodge_ready = true, endure_ready = true,
	bombard = NO_TILE,
}

var r := Resolver.new()
var _size: Vector2i
var _walls: Array
var _undo: Array = []  # [state, number of events] before each action


func setup(size: Vector2i, walls: Array, units: Array) -> void:
	_size = size
	_walls = walls.duplicate()
	r.state = {units = {}, turn = 1, team = 0, winner = -1, riposted = []}
	for unit: Dictionary in units:
		r.state.units[unit.id] = unit.merged(DEFAULTS).duplicate(true)
	_init_rules()


func _init_rules() -> void:
	# Numbers, which are only asked for
	for rule in [_flank, _charge, _rage]: r.before("power", rule)
	for rule in [_armor, _brace]: r.before("damage", rule)
	# Moving
	r.effect("move", _move)
	r.before("step", _needs_free_tile)
	r.effect("step", _step)
	r.before("watcher", _needs_target_in_reach)
	r.effect("watcher", _shoot)
	r.before("go_on", _needs_unhurt_mover)
	r.effect("go_on", _next_step)
	# Strikes
	r.effect("strike", _strike)
	r.effect("dodge", _dodge)
	r.before("venom", _needs_loss)
	r.effect("venom", _poison)
	r.before("chance_to_riposte", _can_riposte)
	r.effect("chance_to_riposte", _riposte)
	# Other skills
	r.effect("shove", _shove)
	r.effect("push", _push)
	r.effect("pushed", _pushed)
	r.effect("crash", _crash)
	r.before("stun", _needs_loss)
	r.effect("stun", _stun)
	r.after("stun", _cancel_bombard)
	r.effect("blast", _blast)
	r.effect("aim", _aim)
	r.effect("status", _set_status)
	# Waves
	r.effect("wave", _wave)
	r.before("loss", _needs_health)
	r.before("loss", _ward)
	r.before("loss", _endure)
	r.effect("absorb", _use_ward)
	r.effect("loss", _loss)
	r.effect("bonds", _bonds)
	r.effect("deaths", _deaths)
	r.after("die", _cancel_bombard)
	r.effect("enrage", _enrage)
	r.effect("no_bombard", _no_bombard)
	# Turns
	r.effect("turn", _turn)
	r.before("land", _needs_bombard)
	r.effect("land", _land)
	r.effect("poison_wave", _poison_wave)
	r.effect("win", _win)


# --- numbers ---------------------------------------------------------------

func _flank(e: Dictionary) -> void:
	if e.how in ["blast", "bombard"]: return
	var ally := _unit_at(_u(e.to).pos + _direction(_u(e.by).pos, _u(e.to).pos))
	if ally != "" and ally != e.by and _u(ally).team == _u(e.by).team: e.amount += 2

func _charge(e: Dictionary) -> void:
	if e.how == "strike" and _has(e.by, "charger"): e.amount += mini(_u(e.by).steps, 3)

func _rage(e: Dictionary) -> void:
	if _u(e.by).rage > 0: e.amount += 2

func _armor(e: Dictionary) -> void:
	e.amount -= _u(e.to).armor
	if _allies(e.to).any(func(ally): return _has(ally, "banner") and _distance(ally, e.to) <= 2): e.amount -= 1
	e.amount = maxi(e.amount, e.minimum)

func _brace(e: Dictionary) -> void:
	if _u(e.to).brace: e.amount = ceili(e.amount / 2.0)

func _power(by: String, to: String, how: String) -> int:
	return r.peek("power", {by = by, to = to, how = how, amount = _u(by).atk}).amount

func _damage(to: String, power: int, minimum: int) -> int:
	return r.peek("damage", {to = to, amount = power, minimum = minimum}).amount


# --- moving ----------------------------------------------------------------

func _move(e: Dictionary) -> void:
	_u(e.by).moved = true
	r.do("step", {by = e.by, path = e.path})

func _needs_free_tile(e: Dictionary) -> void:
	if not _is_free(e.path[0]):
		r.cancel(e)
		r.do("stop", {by = e.by})

func _step(e: Dictionary) -> void:
	var mover := _u(e.by)
	mover.pos = e.path[0]
	mover.steps += 1
	for enemy in r.state.units:
		if _u(enemy).team != mover.team: r.do("watcher", {by = enemy, to = e.by})
	r.do("go_on", {by = e.by, path = e.path, hp = mover.hp})

func _needs_target_in_reach(e: Dictionary) -> void:
	if not (_u(e.by).alive and _u(e.by).overwatch and _u(e.to).alive and _in_reach(e.by, e.to)): r.cancel(e)

func _shoot(e: Dictionary) -> void:
	_u(e.by).overwatch = false
	r.do("strike", {by = e.by, to = e.to, how = "overwatch"})

func _needs_unhurt_mover(e: Dictionary) -> void:
	var mover := _u(e.by)
	if not mover.alive or mover.hp < e.hp or mover.pos != e.path[0]:
		r.cancel(e)
		if mover.alive and e.path.size() > 1: r.do("stop", {by = e.by})

func _next_step(e: Dictionary) -> void:
	if e.path.size() > 1: r.do("step", {by = e.by, path = e.path.slice(1)})


# --- strikes ---------------------------------------------------------------

func _strike(e: Dictionary) -> void:
	var direction := _direction(_u(e.by).pos, _u(e.to).pos)
	var power := _power(e.by, e.to, e.how)
	var victim: String = e.to
	for ally in _allies(e.to):
		if _has(ally, "guardian") and not _u(ally).stunned and _distance(ally, e.to) == 1:
			victim = ally
			r.do("guard", {by = victim, to = e.to})
			break
	var behind: Vector2i = _u(victim).pos + direction
	if _has(victim, "dodger") and _u(victim).dodge_ready and not _u(victim).stunned and _is_free(behind):
		r.do("dodge", {by = victim, tile = behind})
		return
	var loss := {to = victim, amount = _damage(victim, power, 1), how = e.how}
	r.do("wave", {losses = [loss]})
	if _has(e.by, "venomous"): r.do("venom", {to = victim, loss = loss})
	r.do("chance_to_riposte", {by = victim, to = e.by})

func _dodge(e: Dictionary) -> void:
	_u(e.by).dodge_ready = false
	_u(e.by).pos = e.tile

func _needs_loss(e: Dictionary) -> void:
	if not _u(e.to).alive or e.loss.get("lost", 0) == 0: r.cancel(e)

func _poison(e: Dictionary) -> void:
	_u(e.to).poison = 2

func _can_riposte(e: Dictionary) -> void:
	if not (_has(e.by, "riposte") and _u(e.by).alive and not _u(e.by).stunned and not e.by in r.state.riposted
			and _u(e.to).alive and _in_reach(e.by, e.to)): r.cancel(e)

func _riposte(e: Dictionary) -> void:
	r.state.riposted.append(e.by)
	r.do("strike", {by = e.by, to = e.to, how = "riposte"})


# --- other skills ----------------------------------------------------------

func _shove(e: Dictionary) -> void:
	r.do("push", {to = e.to, direction = _direction(_u(e.by).pos, _u(e.to).pos), left = 2})

func _push(e: Dictionary) -> void:
	var tile: Vector2i = _u(e.to).pos + e.direction
	if _is_free(tile): r.do("pushed", {to = e.to, tile = tile, direction = e.direction, left = e.left - 1})
	else: r.do("crash", {to = e.to, other = _unit_at(tile)})

func _pushed(e: Dictionary) -> void:
	_u(e.to).pos = e.tile
	if e.left > 0: r.do("push", {to = e.to, direction = e.direction, left = e.left})

func _crash(e: Dictionary) -> void:
	var losses := []
	for unit in [e.to, e.other]:
		if unit != "": losses.append({to = unit, amount = 2, how = "crash"})
	r.do("wave", {losses = losses})
	for loss in losses: r.do("stun", {to = loss.to, loss = loss})

func _stun(e: Dictionary) -> void:
	_u(e.to).stunned = true
	_u(e.to).overwatch = false

func _blast(e: Dictionary) -> void:
	var power := _power(e.by, "", e.how)
	var losses := []
	for unit in _living():
		var away := _tiles_between(_u(unit).pos, e.tile)
		if away <= 1:
			losses.append({to = unit, amount = _damage(unit, power if away == 0 else floori(power / 2.0), 0), how = e.how})
	r.do("wave", {losses = losses})

func _aim(e: Dictionary) -> void:
	_u(e.by).bombard = e.tile

func _cancel_bombard(e: Dictionary) -> void:
	if _u(e.to).bombard != NO_TILE: r.do("no_bombard", {to = e.to})

func _no_bombard(e: Dictionary) -> void:
	_u(e.to).bombard = NO_TILE

func _set_status(e: Dictionary) -> void:
	_u(e.to)[e.status] = true


# --- waves: losses that happen at the same time ----------------------------

func _wave(e: Dictionary) -> void:
	for loss in e.losses: r.do("loss", loss)
	r.do("bonds", {losses = e.losses})
	r.do("deaths")

func _needs_health(e: Dictionary) -> void:
	if _u(e.to).hp == 0: r.cancel(e)

func _ward(e: Dictionary) -> void:
	if _u(e.to).ward and e.amount > 0:
		r.cancel(e)
		r.do("absorb", {to = e.to, how = e.how})

func _endure(e: Dictionary) -> void:
	e.endures = e.amount >= _u(e.to).hp and _has(e.to, "endure") and _u(e.to).endure_ready and _u(e.to).hp > 1
	e.amount = mini(e.amount, _u(e.to).hp - (1 if e.endures else 0))

func _use_ward(e: Dictionary) -> void:
	_u(e.to).ward = false

func _loss(e: Dictionary) -> void:
	e.lost = e.amount
	_u(e.to).hp -= e.lost
	e.left = _u(e.to).hp
	if e.endures:
		_u(e.to).endure_ready = false
		r.do("endure", {to = e.to})

func _bonds(e: Dictionary) -> void:
	for loss in e.losses:
		if loss.get("lost", 0) >= 2 and _u(loss.to).bond != "":
			r.do("loss", {to = _u(loss.to).bond, amount = floori(loss.lost / 2.0), how = "bond"})

func _deaths(_e: Dictionary) -> void:
	var dead: Array = _living().filter(func(unit): return _u(unit).hp == 0)
	for unit in dead: _u(unit).alive = false
	for unit in dead: r.do("die", {to = unit})
	for unit in dead:
		for ally in _allies(unit):
			if _has(ally, "avenger") and _distance(ally, unit) <= 2: r.do("enrage", {to = ally})
	var bursting: Array = dead.filter(func(unit): return _has(unit, "volatile"))
	var losses := []
	for unit in bursting:
		r.do("burst", {to = unit})
		for other in _living():
			if _distance(unit, other) == 1: losses.append({to = other, amount = 3, how = "burst"})
	if not losses.is_empty(): r.do("wave", {losses = losses})

func _enrage(e: Dictionary) -> void:
	_u(e.to).rage = 2


# --- turns -----------------------------------------------------------------

func _turn(e: Dictionary) -> void:
	for unit in _living(r.state.team): _u(unit).stunned = false
	r.state.turn = e.turn
	r.state.team = e.team
	for unit in _living(e.team):
		_u(unit).merge({brace = false, overwatch = false, dodge_ready = true, moved = false, acted = false, steps = 0,
				rage = maxi(_u(unit).rage - 1, 0)}, true)
		r.do("land", {by = unit})
	r.do("poison_wave")

func _needs_bombard(e: Dictionary) -> void:
	if not _u(e.by).alive or _u(e.by).bombard == NO_TILE: r.cancel(e)

func _land(e: Dictionary) -> void:
	r.do("blast", {by = e.by, tile = _u(e.by).bombard, how = "bombard"})
	_u(e.by).bombard = NO_TILE

func _poison_wave(_e: Dictionary) -> void:
	var losses := []
	for unit in _living(r.state.team):
		if _u(unit).poison > 0:
			_u(unit).poison -= 1
			losses.append({to = unit, amount = 2, how = "poison"})
	r.do("wave", {losses = losses})

func _win(e: Dictionary) -> void:
	r.state.winner = e.team


# --- what the outside uses -------------------------------------------------

func move_unit(id: String, path: Array) -> bool:
	return _can_move(id, path) and _act_out("move", {by = id, path = path})

func act(id: String, skill: String, target := NO_TILE) -> bool:
	return _can_act(id, skill, target) and _act_out(skill, _action(id, skill, target))

func end_turn() -> bool:
	return r.state.winner == -1 and _act_out("turn", {turn = r.state.turn + 1, team = 1 - r.state.team})

func undo() -> bool:
	if _undo.is_empty(): return false
	var last: Array = _undo.pop_back()
	r.state = last[0]
	r.happened.resize(last[1])
	return true

func preview(id: String, skill: String, target := NO_TILE) -> Dictionary:
	return _outcome(_can_act(id, skill, target), _resolve.bind(skill, _action(id, skill, target)))

func preview_move(id: String, path: Array) -> Dictionary:
	return _outcome(_can_move(id, path), _resolve.bind("move", {by = id, path = path}))

func get_unit(id: String) -> Dictionary: return r.state.units.get(id, {}).duplicate(true)
func unit_ids() -> Array: return r.state.units.keys()
func get_log() -> Array: return r.happened.map(_tell).filter(func(line): return line != "")
func get_turn() -> int: return r.state.turn
func get_team() -> int: return r.state.team
func get_winner() -> int: return r.state.winner

func _act_out(kind: String, event: Dictionary) -> bool:
	_undo.append([r.state.duplicate(true), r.happened.size()])
	_resolve(kind, event)
	return true

func _resolve(kind: String, event: Dictionary) -> void:
	r.state.riposted = []
	if event.has("by") and kind != "move": _u(event.by).acted = true
	r.do({ward = "status", brace = "status", overwatch = "status", bombard = "aim"}.get(kind, kind), event)
	var alive := [not _living(0).is_empty(), not _living(1).is_empty()]
	if alive != [true, true]: r.do("win", {team = alive.find(true) if true in alive else 2})

func _action(id: String, skill: String, tile: Vector2i) -> Dictionary:
	match skill:
		"strike": return {by = id, to = _unit_at(tile), how = "strike"}
		"shove": return {by = id, to = _unit_at(tile)}
		"blast": return {by = id, tile = tile, how = "blast"}
		"bombard": return {by = id, tile = tile}
		"ward": return {by = id, to = _unit_at(tile), status = "ward"}
	return {by = id, to = id, status = skill}

func _outcome(legal: bool, what: Callable) -> Dictionary:
	var result := {legal = legal, hits = [], deaths = []}
	for e in r.preview(what).happened if legal else []:
		match e.kind:
			"loss": result.hits.append([e.to, e.lost])
			"absorb": result.hits.append([e.to, 0])
			"die": result.deaths.append(e.to)
	return {"legal": legal, "hits": result.hits, "deaths": result.deaths}

func _can_move(id: String, path: Array) -> bool:
	if not _is_ready(id) or _u(id).moved or path.is_empty() or path.size() > _u(id).move: return false
	var from: Vector2i = _u(id).pos
	for tile in path:
		if _tiles_between(from, tile) != 1 or not _is_free(tile): return false
		from = tile
	return true

func _can_act(id: String, skill: String, tile: Vector2i) -> bool:
	if not _is_ready(id) or not skill in _u(id).skills: return false
	var away := _tiles_between(_u(id).pos, tile)
	var other := _unit_at(tile)
	match skill:
		"strike": return other != "" and _u(other).team != _u(id).team and _in_reach(id, other)
		"shove": return other != "" and away == 1
		"blast": return _is_floor(tile) and away <= 3
		"bombard": return _is_floor(tile) and away <= 4
		"ward": return other != "" and _u(other).team == _u(id).team and away <= 2
	return true

func _is_ready(id: String) -> bool:
	return r.state.winner == -1 and r.state.units.has(id) and _u(id).alive \
			and _u(id).team == r.state.team and not _u(id).stunned and not _u(id).acted

func _tell(e: Dictionary) -> String:
	match e.kind:
		"turn": return "turn %d team %d" % [e.turn, e.team]
		"step": return "%s moves to %d,%d" % [e.by, e.path[0].x, e.path[0].y]
		"stop": return "%s stops" % e.by
		"strike": return "%s %s %s" % [e.by, {strike = "strikes", overwatch = "shoots", riposte = "ripostes"}[e.how], e.to]
		"guard": return "%s guards %s" % [e.by, e.to]
		"dodge": return "%s dodges to %d,%d" % [e.by, e.tile.x, e.tile.y]
		"shove": return "%s shoves %s" % [e.by, e.to]
		"pushed": return "%s is pushed to %d,%d" % [e.to, e.tile.x, e.tile.y]
		"crash": return "%s crashes into %s" % [e.to, e.other if e.other != "" else "wall"]
		"blast": return "%s %ss %d,%d" % [e.by, e.how, e.tile.x, e.tile.y]
		"aim": return "%s aims at %d,%d" % [e.by, e.tile.x, e.tile.y]
		"no_bombard": return "%s bombard is cancelled" % e.to
		"status": return {overwatch = "%s watches" % e.by, brace = "%s braces" % e.by, ward = "%s wards %s" % [e.by, e.to]}[e.status]
		"absorb": return "%s ward absorbs %s" % [e.to, e.how]
		"loss": return "%s loses %d (%s) %d left" % [e.to, e.lost, e.how, e.left]
		"endure", "die", "burst": return "%s %ss" % [e.to, e.kind]
		"enrage": return "%s is enraged" % e.to
		"venom": return "%s is poisoned" % e.to
		"stun": return "%s is stunned" % e.to
		"win": return "draw" if e.team == 2 else "team %d wins" % e.team
	return ""


# --- helpers ---------------------------------------------------------------

func _u(id: String) -> Dictionary:
	return r.state.units[id]

func _has(id: String, trait_name: String) -> bool:
	return trait_name in _u(id).traits

func _living(team := -1) -> Array:
	return r.state.units.keys().filter(func(id): return _u(id).alive and (team == -1 or _u(id).team == team))

func _allies(id: String) -> Array:
	return _living(_u(id).team).filter(func(other): return other != id)

func _unit_at(tile: Vector2i) -> String:
	for id in r.state.units:
		if _u(id).alive and _u(id).pos == tile: return id
	return ""

func _is_floor(tile: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, _size).has_point(tile) and not tile in _walls

func _is_free(tile: Vector2i) -> bool:
	return _is_floor(tile) and _unit_at(tile) == ""

func _tiles_between(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

func _distance(a: String, b: String) -> int:
	return _tiles_between(_u(a).pos, _u(b).pos)

func _direction(from: Vector2i, to: Vector2i) -> Vector2i:
	return (to - from).sign()

func _in_reach(by: String, to: String) -> bool:
	var from: Vector2i = _u(by).pos
	var tile: Vector2i = _u(to).pos
	if from == tile or (from.x != tile.x and from.y != tile.y) or _tiles_between(from, tile) > _u(by).reach: return false
	while from != tile:
		from += _direction(from, tile)
		if from in _walls: return false
	return true

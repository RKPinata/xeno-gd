extends RefCounted
## The rules of one card fight. One object is one fight: call setup() once.
##
## "What an event causes happens right after it" is simply a function calling another one.
## What is waiting is whatever the callers still have to do, so a unit can be dead by the time
## its turn comes: _hit, _lose, _buff and _heal therefore check _is_active first.

const BAD_BUFFS := ["exposed", "weak", "poison"]
const THORNS_DAMAGE := 3
const BOMB_DAMAGE := 3
const REBIRTH_HP := 10

## Base number of the cards that hit. "slam" is not here, see _card_base().
const CARD_BASE := {strike = 6, twin = 5, cleave = 8, bash = 8, leech = 4}


class Unit:
	var name: String
	var hp: int
	var max_hp: int
	var block: int
	var buffs: Dictionary
	# Only used by enemies.
	var attack: int
	var times: int

	func stacks(buff: String) -> int:
		return buffs.get(buff, 0)

	## Takes away one stack. False if there was none.
	func use_up(buff: String) -> bool:
		if stacks(buff) == 0:
			return false
		buffs[buff] -= 1
		return true

	func copy() -> Unit:
		var unit := Unit.new()
		unit.name = name
		unit.hp = hp
		unit.max_hp = max_hp
		unit.block = block
		unit.buffs = buffs.duplicate()
		unit.attack = attack
		unit.times = times
		return unit


var _player: Unit
var _enemies: Array[Unit] = []
var _relics: Array = []
var _draw_pile: Array = []
var _hand: Array = []
var _events: Array = []
var _has_hit_this_turn := false
## Units that parried the card that is being played.
var _parrying: Array[Unit] = []
var _is_choosing := false

signal _chosen(card: String)


func setup(data: Dictionary) -> void:
	_player = _create_unit("player", data.hp, data)
	for enemy: Dictionary in data.enemies:
		var unit := _create_unit(enemy.name, enemy.hp, data)
		unit.attack = enemy.attack
		unit.times = enemy.times
		_enemies.append(unit)
	_draw_pile = data.get("draw", []).duplicate()
	_relics = data.get("relics", []).duplicate()


func play(card: String, target := "") -> void:
	if _is_choosing or is_over() or (target != "" and hp(target) == 0):
		return
	var plays := 2 if _player.use_up("echo") else 1
	for i in plays:
		if _player.hp > 0:
			await _play_once(card, _find(target))
	_check_doom()


func end_turn() -> void:
	if _is_choosing or is_over():
		return
	_finish_turn(_player)
	for enemy in _enemies:
		if not _is_active(enemy):
			continue
		_events.append("turn " + enemy.name)
		_start_turn(enemy)
		for i in enemy.times:
			_hit(enemy, _player, enemy.attack)
		_finish_turn(enemy)
	if _player.hp > 0:
		_events.append("turn player")
		_has_hit_this_turn = false
		_start_turn(_player)
	_check_doom()


func is_choosing() -> bool:
	return _is_choosing


func choose(card: String) -> void:
	if _is_choosing and card in _hand:
		_is_choosing = false
		_chosen.emit(card)


func hp(unit: String) -> int:
	return _find(unit).hp


func block(unit: String) -> int:
	return _find(unit).block


func stacks(unit: String, buff: String) -> int:
	return _find(unit).stacks(buff)


func hand() -> Array:
	return _hand.duplicate()


func events() -> Array:
	return _events.duplicate()


func is_over() -> bool:
	return _player.hp == 0 or _enemies.all(func(enemy: Unit) -> bool: return enemy.hp == 0)


func card_number(card: String, target: String) -> int:
	var base := _card_base(card)
	return -1 if base < 0 else _hit_number(_player, _find(target), base)


func intent(enemy: String) -> int:
	var unit := _find(enemy)
	return _hit_number(unit, _player, unit.attack)


## Plays the card in a copy of the fight.
func preview(card: String, target: String) -> Dictionary:
	var trial: RefCounted = get_script().new()
	trial._player = _player.copy()
	for enemy in _enemies:
		trial._enemies.append(enemy.copy())
	trial._relics = _relics.duplicate()
	trial._draw_pile = _draw_pile.duplicate()
	trial._hand = _hand.duplicate()
	trial._has_hit_this_turn = _has_hit_this_turn
	trial.play(card, target)

	var result := {player = trial.hp("player")}
	for enemy in _enemies:
		result[enemy.name] = trial.hp(enemy.name)
	return result


func _create_unit(unit_name: String, health: int, data: Dictionary) -> Unit:
	var unit := Unit.new()
	unit.name = unit_name
	unit.hp = health
	unit.max_hp = health
	unit.block = data.get("block", {}).get(unit_name, 0)
	unit.buffs = data.get("buffs", {}).get(unit_name, {}).duplicate()
	return unit


## Null if there is no such unit, which is fine for cards without a target.
func _find(unit_name: String) -> Unit:
	if unit_name == "player":
		return _player
	for enemy in _enemies:
		if enemy.name == unit_name:
			return enemy
	return null


## Whether something can still happen to this unit: nothing does once the player is dead.
func _is_active(unit: Unit) -> bool:
	return unit.hp > 0 and _player.hp > 0


func _play_once(card: String, target: Unit) -> void:
	_events.append("play " + card)
	_parrying.clear()
	var base := _card_base(card)
	match card:
		"strike", "slam":
			_hit(_player, target, base)
		"twin":
			_hit(_player, target, base)
			_hit(_player, target, base)
		"cleave":
			for enemy in _enemies:
				_hit(_player, enemy, base)
		"bash":
			_hit(_player, target, base)
			_buff(target, "exposed", 2)
		"leech":
			var lost := _hit(_player, target, base)
			_heal(_player, lost)
		"gamble":
			await _gamble(target)
		"trip":
			_buff(target, "weak", 2)
		"toxin":
			_buff(target, "poison", 3)
		"defend":
			_player.block += 5
			_events.append("block player 5")
		"flex":
			_buff(_player, "muscle", 2)
		"windup":
			_buff(_player, "double", 1)
		"spikes":
			_buff(_player, "thorns", 1)
		"rage":
			_buff(_player, "rage", 1)
		"warding":
			_buff(_player, "ward", 1)
		"cushion":
			_buff(_player, "buffer", 1)
		"phoenix":
			_buff(_player, "rebirth", 1)
		"mist":
			_buff(_player, "ghostly", 1)
		"echo":
			_buff(_player, "echo", 1)
		_:
			push_error("Unknown card: " + card)


func _gamble(target: Unit) -> void:
	var thrown := ""
	if not _hand.is_empty():
		_is_choosing = true
		thrown = await _chosen
		_hand.erase(thrown)
		_events.append("discard " + thrown)
	_hit(_player, target, 2 * thrown.length())
	if _player.hp > 0:
		_draw_cards(1)


## -1 for cards that do not hit.
func _card_base(card: String) -> int:
	return _player.block if card == "slam" else CARD_BASE.get(card, -1)


func _start_turn(unit: Unit) -> void:
	unit.block = 0
	unit.use_up("ghostly")
	_lose(unit, unit.stacks("poison"))
	unit.use_up("poison")


func _finish_turn(unit: Unit) -> void:
	unit.use_up("exposed")
	unit.use_up("weak")


func _hit_number(attacker: Unit, target: Unit, base: int) -> int:
	var number := base + attacker.stacks("muscle")
	if attacker == _player:
		if "anvil" in _relics and not _has_hit_this_turn:
			number += 3
		if "vulture" in _relics and target.stacks("poison") > 0:
			number += 2
	if attacker.stacks("double") > 0:
		number *= 2
	if attacker.stacks("weak") > 0:
		number = floori(number * 0.75)
	if target.stacks("exposed") > 0:
		number = floori(number * 1.5)
	if target.stacks("ghostly") > 0:
		number = mini(number, 1)
	return maxi(number, 0)


## Returns the health that the target lost in the hit itself, without what that caused.
func _hit(attacker: Unit, target: Unit, base: int) -> int:
	if not _is_active(attacker) or not _is_active(target) or target in _parrying:
		return 0
	var number := _hit_number(attacker, target, base)
	attacker.use_up("double")
	if attacker == _player:
		_has_hit_this_turn = true
	_events.append("hit %s %d" % [target.name, number])

	var blocked := mini(number, target.block)
	target.block -= blocked
	var lost := _lose(target, number - blocked)
	if target.hp > 0:
		_lose(attacker, THORNS_DAMAGE * target.stacks("thorns"))
	if attacker == _player and _is_active(target) and target.use_up("parry"):
		_parrying.append(target)
		_events.append("parry " + target.name)
	return lost


## Returns the health that the unit really lost.
func _lose(unit: Unit, amount: int) -> int:
	if amount <= 0 or not _is_active(unit):
		return 0
	if unit.use_up("buffer"):
		_events.append("buffer " + unit.name)
		return 0

	var lost := mini(amount, unit.hp)
	unit.hp -= lost
	_events.append("lose %s %d" % [unit.name, lost])
	if unit.hp == 0:
		_die(unit)
	if unit.hp > 0:
		_draw_cards(unit.stacks("rage"))
	return lost


func _die(unit: Unit) -> void:
	if unit.use_up("rebirth"):
		unit.hp = REBIRTH_HP
		_events.append("rebirth " + unit.name)
		return
	_events.append("die " + unit.name)
	if unit != _player and "bomb" in _relics:
		for enemy in _enemies:
			_lose(enemy, BOMB_DAMAGE)


func _check_doom() -> void:
	for unit: Unit in _enemies + [_player]:
		if _is_active(unit) and unit.stacks("doom") >= unit.hp:
			_events.append("doom " + unit.name)
			unit.hp = 0
			_die(unit)
			_check_doom()
			return


func _draw_cards(count: int) -> void:
	for i in mini(count, _draw_pile.size()):
		var card: String = _draw_pile.pop_front()
		_hand.append(card)
		_events.append("draw " + card)


func _buff(unit: Unit, buff: String, count: int) -> void:
	if not _is_active(unit):
		return
	if buff in BAD_BUFFS and unit.use_up("ward"):
		_events.append("ward %s %s" % [unit.name, buff])
		return
	unit.buffs[buff] = unit.stacks(buff) + count
	_events.append("buff %s %s %d" % [unit.name, buff, count])


func _heal(unit: Unit, amount: int) -> void:
	if not _is_active(unit):
		return
	# Can be negative: after a rebirth, health may be above the maximum.
	var healed := mini(amount, unit.max_hp - unit.hp)
	if healed <= 0:
		return
	unit.hp += healed
	_events.append("heal %s %d" % [unit.name, healed])

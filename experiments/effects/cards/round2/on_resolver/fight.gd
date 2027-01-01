extends RefCounted
## The card fight of SPEC.md, on the resolver.

const Resolver := preload("resolver.gd")
const BAD := ["exposed", "weak", "poison"]
const HITS := {strike = 6, twin = 5, cleave = 8, bash = 8, leech = 4}
# Cards that only give a buff: who gets it, which, and how many stacks.
const BUFFS := {
	trip = ["target", "weak", 2],
	toxin = ["target", "poison", 3],
	flex = ["player", "muscle", 2],
	windup = ["player", "double", 1],
	spikes = ["player", "thorns", 1],
	rage = ["player", "rage", 1],
	warding = ["player", "ward", 1],
	cushion = ["player", "buffer", 1],
	phoenix = ["player", "rebirth", 1],
	mist = ["player", "ghostly", 1],
	echo = ["player", "echo", 1],
}

var r := Resolver.new()


func _init() -> void:
	r.is_over = _player_is_dead
	r.when_done = _check_doom
	_init_rules()


func setup(data: Dictionary) -> void:
	r.state = {lost = false, has_hit = false, units = {}, draw = data.get("draw", []).duplicate(), hand = [], relics = data.get("relics", [])}
	for unit in [{name = "player", hp = data.hp}] + data.enemies:
		r.state.units[unit.name] = {
			hp = unit.hp, max_hp = unit.hp,
			attack = unit.get("attack", 0), times = unit.get("times", 0),
			block = data.get("block", {}).get(unit.name, 0),
			buffs = data.get("buffs", {}).get(unit.name, {}).duplicate(),
		}


func _init_rules() -> void:
	# A hit
	for rule in [_needs_both, _not_parried, _muscle, _anvil, _vulture, _double, _weak, _exposed, _ghostly]:
		r.before("hit", rule)
	r.effect("hit", _hit)
	r.after("hit", _use_double)
	r.after("hit", _use_anvil)
	r.after("hit", _thorns)
	r.after("hit", _parry)
	r.before("parry", _needs_target)
	r.effect("parry", _use_parry)
	r.effect("doom", _doom)
	r.before("thorns", _needs_both)
	r.effect("thorns", _be_pricked)
	# A loss
	r.before("loss", _needs_loss)
	r.before("loss", _buffer)
	r.effect("buffer", _use_buffer)
	r.effect("loss", _loss)
	r.after("loss", _rage)
	r.effect("rebirth", _rebirth)
	r.effect("die", _die)
	r.after("die", _bomb)
	r.before("rage", _needs_target)
	r.effect("rage", _draw_in_rage)
	r.before("draw", _needs_cards)
	r.effect("draw", _draw)
	# Buffs, block and healing
	r.before("buff", _needs_target)
	r.before("buff", _ward)
	r.effect("ward", _use_ward)
	r.effect("buff", _get_buff)
	r.effect("block", _get_block)
	r.effect("fade", _fade)
	r.before("heal", _real_heal)
	r.effect("heal", _heal)
	# Cards
	r.before("card", _echo)
	r.effect("card", _card)
	r.effect("play", _play)
	r.effect("choose", _wait_for_choice)
	r.effect("discard", _discard)
	# Turns
	r.effect("end_turn", _end_turn)
	r.before("turn", _needs_target)
	r.effect("turn", _turn)
	r.before("attack", _needs_target)
	r.effect("attack", _attack)


# --- a hit -----------------------------------------------------------------

func _needs_target(e: Dictionary) -> void:
	if not _lives(e.to): r.cancel(e)

func _needs_both(e: Dictionary) -> void:
	if not _lives(e.by) or not _lives(e.to): r.cancel(e)

func _muscle(e: Dictionary) -> void:
	e.amount += stacks(e.by, "muscle")

func _double(e: Dictionary) -> void:
	if stacks(e.by, "double") > 0: e.amount *= 2

func _not_parried(e: Dictionary) -> void:
	if e.has("play") and e.to in e.play.get("parried", []): r.cancel(e)

func _anvil(e: Dictionary) -> void:
	if e.by == "player" and "anvil" in r.state.relics and not r.state.has_hit: e.amount += 3

func _use_anvil(e: Dictionary) -> void:
	if e.by == "player": r.state.has_hit = true

func _vulture(e: Dictionary) -> void:
	if e.by == "player" and "vulture" in r.state.relics and stacks(e.to, "poison") > 0: e.amount += 2

func _parry(e: Dictionary) -> void:
	if e.has("play") and stacks(e.to, "parry") > 0: r.do("parry", {to = e.to, play = e.play})

func _use_parry(e: Dictionary) -> void:
	_use(e.to, "parry")
	e.play.get_or_add("parried", []).append(e.to)

func _weak(e: Dictionary) -> void:
	if stacks(e.by, "weak") > 0: e.amount = floori(e.amount * 0.75)

func _exposed(e: Dictionary) -> void:
	if stacks(e.to, "exposed") > 0: e.amount = floori(e.amount * 1.5)

func _ghostly(e: Dictionary) -> void:
	e.amount = clampi(e.amount, 0, 1 if stacks(e.to, "ghostly") > 0 else e.amount)

func _hit(e: Dictionary) -> void:
	var unit: Dictionary = r.state.units[e.to]
	var blocked := mini(unit.block, e.amount)
	unit.block -= blocked
	e.loss = r.do("loss", {to = e.to, amount = e.amount - blocked})

func _use_double(e: Dictionary) -> void:
	_use(e.by, "double")

func _thorns(e: Dictionary) -> void:
	if stacks(e.to, "thorns") > 0: r.do("thorns", {by = e.to, to = e.by})

func _be_pricked(e: Dictionary) -> void:
	r.do("loss", {to = e.to, amount = 3 * stacks(e.by, "thorns")})


# --- a loss ----------------------------------------------------------------

func _needs_loss(e: Dictionary) -> void:
	if e.amount <= 0 or not _lives(e.to): r.cancel(e)

func _buffer(e: Dictionary) -> void:
	if stacks(e.to, "buffer") > 0:
		r.cancel(e)
		r.do("buffer", {to = e.to})

func _use_buffer(e: Dictionary) -> void:
	_use(e.to, "buffer")

func _loss(e: Dictionary) -> void:
	var unit: Dictionary = r.state.units[e.to]
	e.amount = mini(e.amount, unit.hp)
	e.lost = e.amount
	unit.hp -= e.amount
	if unit.hp == 0:
		r.do("rebirth" if stacks(e.to, "rebirth") > 0 else "die", {to = e.to})

func _check_doom() -> void:
	for unit in _living_enemies() + ["player"]:
		if _lives(unit) and stacks(unit, "doom") >= hp(unit):
			r.do("doom", {to = unit})
			return

func _doom(e: Dictionary) -> void:
	r.state.units[e.to].hp = 0
	r.do("rebirth" if stacks(e.to, "rebirth") > 0 else "die", {to = e.to})

func _rebirth(e: Dictionary) -> void:
	_use(e.to, "rebirth")
	r.state.units[e.to].hp = 10

func _die(e: Dictionary) -> void:
	if e.to == "player": r.state.lost = true

func _player_is_dead() -> bool:
	return r.state.lost

func _rage(e: Dictionary) -> void:
	r.do("rage", {to = e.to})

func _draw_in_rage(e: Dictionary) -> void:
	for i in stacks(e.to, "rage"): r.do("draw")

func _needs_cards(e: Dictionary) -> void:
	if r.state.draw.is_empty(): r.cancel(e)

func _bomb(e: Dictionary) -> void:
	if "bomb" in r.state.relics:
		for enemy in _living_enemies():
			r.do("loss", {to = enemy, amount = 3})

func _draw(e: Dictionary) -> void:
	e.card = r.state.draw.pop_front()
	r.state.hand.append(e.card)


# --- buffs and healing -----------------------------------------------------

func _ward(e: Dictionary) -> void:
	if e.buff in BAD and stacks(e.to, "ward") > 0:
		r.cancel(e)
		r.do("ward", {to = e.to, buff = e.buff})

func _use_ward(e: Dictionary) -> void:
	_use(e.to, "ward")

func _get_buff(e: Dictionary) -> void:
	r.state.units[e.to].buffs[e.buff] = stacks(e.to, e.buff) + e.amount

func _fade(e: Dictionary) -> void:
	_use(e.to, e.buff)

func _get_block(e: Dictionary) -> void:
	r.state.units[e.to].block += e.amount

func _real_heal(e: Dictionary) -> void:
	var unit: Dictionary = r.state.units[e.to]
	e.amount = mini(e.hit.get("loss", {}).get("lost", 0), unit.max_hp - unit.hp)
	if e.amount <= 0: r.cancel(e)

func _heal(e: Dictionary) -> void:
	r.state.units[e.to].hp += e.amount


# --- cards -----------------------------------------------------------------

func _echo(e: Dictionary) -> void:
	if stacks("player", "echo") > 0: e.times = 2

func _card(e: Dictionary) -> void:
	if e.times == 2: _use("player", "echo")
	for i in e.times:
		r.do("play", {card = e.card, to = e.to})

func _play(e: Dictionary) -> void:
	if e.card in BUFFS:
		var buff: Array = BUFFS[e.card]
		r.do("buff", {to = e.to if buff[0] == "target" else "player", buff = buff[1], amount = buff[2]})
		return
	match e.card:
		"strike": _player_hits(e.to, e)
		"twin":
			_player_hits(e.to, e)
			_player_hits(e.to, e)
		"cleave":
			for enemy in _living_enemies(): _player_hits(enemy, e)
		"bash":
			_player_hits(e.to, e)
			r.do("buff", {to = e.to, buff = "exposed", amount = 2})
		"slam": _player_hits(e.to, e)
		"leech": r.do("heal", {to = "player", hit = _player_hits(e.to, e)})
		"gamble": r.do("choose", {play = e})
		"defend": r.do("block", {to = "player", amount = 5})

func _player_hits(target: String, play: Dictionary, amount := -1) -> Dictionary:
	return r.do("hit", {by = "player", to = target, play = play, amount = _base(play.card) if amount < 0 else amount})

func _wait_for_choice(e: Dictionary) -> void:
	r.state.gamble = e.play
	if r.state.hand.is_empty(): _go_on_with("")
	else: r.pause()

func _go_on_with(card: String) -> void:
	var play: Dictionary = r.state.gamble
	if card != "": r.do("discard", {card = card})
	_player_hits(play.to, play, 2 * card.length())
	r.do("draw")

func _discard(e: Dictionary) -> void:
	r.state.hand.erase(e.card)

func _base(card: String) -> int:
	return block("player") if card == "slam" else HITS[card]


# --- turns -----------------------------------------------------------------

func _end_turn(_e: Dictionary) -> void:
	_fade_bad("player")
	for enemy in _living_enemies():
		r.do("turn", {to = enemy})
	r.do("turn", {to = "player"})

func _turn(e: Dictionary) -> void:
	r.state.units[e.to].block = 0
	if e.to == "player": r.state.has_hit = false
	_use(e.to, "ghostly")
	if stacks(e.to, "poison") > 0:
		r.do("loss", {to = e.to, amount = stacks(e.to, "poison")})
		r.do("fade", {to = e.to, buff = "poison"})
	if e.to != "player":
		r.do("attack", {to = e.to})

func _attack(e: Dictionary) -> void:
	var unit: Dictionary = r.state.units[e.to]
	for i in unit.times:
		r.do("hit", {by = e.to, to = "player", amount = unit.attack})
	_fade_bad(e.to, true)

func _fade_bad(unit: String, later := false) -> void:
	for buff in ["exposed", "weak"]:
		if later: r.do("fade", {to = unit, buff = buff})
		else: _use(unit, buff)


# --- what the outside uses -------------------------------------------------

func play(card: String, target := "") -> void:
	if not is_choosing() and not is_over() and (target == "" or _lives(target)):
		r.do("card", {card = card, to = target, times = 1})

func end_turn() -> void:
	if not is_choosing() and not is_over(): r.do("end_turn")

func is_choosing() -> bool: return r.is_paused()

func choose(card: String) -> void:
	if is_choosing() and card in r.state.hand: r.resume(_go_on_with.bind(card))

func hp(unit: String) -> int: return r.state.units[unit].hp
func block(unit: String) -> int: return r.state.units[unit].block
func stacks(unit: String, buff: String) -> int: return r.state.units[unit].buffs.get(buff, 0)
func hand() -> Array: return r.state.hand
func is_over() -> bool: return hp("player") <= 0 or _living_enemies().is_empty()

func card_number(card: String, target: String) -> int:
	if card != "slam" and not card in HITS: return -1
	return r.peek("hit", {by = "player", to = target, amount = _base(card)}).amount

func intent(enemy: String) -> int:
	return r.peek("hit", {by = enemy, to = "player", amount = r.state.units[enemy].attack}).amount

func preview(card: String, target: String) -> Dictionary:
	var units: Dictionary = r.preview(play.bind(card, target)).state.units
	var health := {}
	for unit in units: health[unit] = units[unit].hp
	return health

func events() -> Array:
	return r.happened.map(_tell).filter(func(line): return line != "")

func _tell(e: Dictionary) -> String:
	match e.kind:
		"play": return "play %s" % e.card
		"draw", "discard": return "%s %s" % [e.kind, e.card]
		"hit", "block", "heal", "loss": return "%s %s %d" % ["lose" if e.kind == "loss" else e.kind, e.to, e.amount]
		"buff": return "buff %s %s %d" % [e.to, e.buff, e.amount]
		"ward": return "ward %s %s" % [e.to, e.buff]
		"buffer", "rebirth", "die", "turn", "parry", "doom": return "%s %s" % [e.kind, e.to]
	return ""


# --- helpers ---------------------------------------------------------------

func _lives(unit: String) -> bool:
	return r.state.units[unit].hp > 0

func _living_enemies() -> Array:
	return r.state.units.keys().filter(func(unit): return unit != "player" and _lives(unit))

func _use(unit: String, buff: String) -> void:
	r.state.units[unit].buffs[buff] = maxi(stacks(unit, buff) - 1, 0)

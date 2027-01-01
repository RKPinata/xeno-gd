extends SceneTree
# godot --headless --path . -s res://tests.gd -- res://plain/fight.gd
var path: String
var passed := 0
var total := 0

func fight(data := {}) -> RefCounted:
	var base := {hp = 50, enemies = [{name = "ghost", hp = 30, attack = 6, times = 1}]}
	base.merge(data, true)
	var f: RefCounted = load(path).new()
	f.setup(base)
	return f

func two(a := 30, b := 30) -> Array:
	return [{name = "ghost", hp = a, attack = 6, times = 1}, {name = "bat", hp = b, attack = 3, times = 2}]

func check(title: String, got: Variant, want: Variant) -> void:
	total += 1
	if str(got) == str(want) or (got is Dictionary and got == want): passed += 1
	else: print("FAILED %s\n   want %s\n   got  %s" % [title, want, got])

func played(data: Dictionary, moves: Array) -> Array:
	var f := fight(data)
	for m in moves:
		if m == "end": f.end_turn()
		else:
			var parts: PackedStringArray = m.split(" ")
			f.play(parts[0], parts[1] if parts.size() > 1 else "")
	return f.events()

func _initialize() -> void:
	path = OS.get_cmdline_user_args()[0]
	logs()
	numbers()
	random()
	print("passed %d of %d" % [passed, total])
	quit()

func logs() -> void:
	check("strike", played({}, ["strike ghost"]), ["play strike", "hit ghost 6", "lose ghost 6"])
	check("double is used by the first hit only", played({}, ["windup", "twin ghost"]), ["play windup", "buff player double 1", "play twin", "hit ghost 10", "lose ghost 10", "hit ghost 5", "lose ghost 5"])
	check("rounds down at every step", played({buffs = {player = {muscle = 1, weak = 1}, ghost = {exposed = 1}}}, ["strike ghost"]), ["play strike", "hit ghost 7", "lose ghost 7"])
	check("weak before exposed", played({buffs = {player = {muscle = 4, weak = 1}, ghost = {exposed = 1}}}, ["strike ghost"]), ["play strike", "hit ghost 10", "lose ghost 10"])
	check("thorns between two hits", played({buffs = {ghost = {thorns = 1}}}, ["twin ghost"]), ["play twin", "hit ghost 5", "lose ghost 5", "lose player 3", "hit ghost 5", "lose ghost 5", "lose player 3"])
	check("thorns through block", played({buffs = {ghost = {thorns = 2}}, block = {ghost = 9, player = 9}}, ["strike ghost"]), ["play strike", "hit ghost 6", "lose player 6"])
	check("no thorns from the dead", played({buffs = {ghost = {thorns = 1}}, enemies = two(5)}, ["twin ghost"]), ["play twin", "hit ghost 5", "lose ghost 5", "die ghost"])
	check("bomb goes off inside cleave", played({enemies = two(8, 11), relics = ["bomb"]}, ["cleave ghost"]), ["play cleave", "hit ghost 8", "lose ghost 8", "die ghost", "lose bat 3", "hit bat 8", "lose bat 8", "die bat"])
	check("bomb kills what cleave still wanted to hit", played({enemies = two(8, 3), relics = ["bomb"]}, ["cleave ghost"]), ["play cleave", "hit ghost 8", "lose ghost 8", "die ghost", "lose bat 3", "die bat"])
	var three := [{name = "a", hp = 6, attack = 1, times = 1}, {name = "b", hp = 3, attack = 1, times = 1}, {name = "c", hp = 6, attack = 1, times = 1}]
	check("bombs in a chain", played({enemies = three, relics = ["bomb"]}, ["strike a"]), ["play strike", "hit a 6", "lose a 6", "die a", "lose b 3", "die b", "lose c 3", "lose c 3", "die c"])
	check("rebirth stops the bomb", played({enemies = two(6, 30), relics = ["bomb"], buffs = {ghost = {rebirth = 1}}}, ["strike ghost"]), ["play strike", "hit ghost 6", "lose ghost 6", "rebirth ghost"])
	check("rebirth, then rage, then the second hit", played({hp = 4, draw = ["flex"], buffs = {player = {rebirth = 1, rage = 1}}, enemies = [{name = "ghost", hp = 30, attack = 4, times = 2}]}, ["end"]), ["turn ghost", "hit player 4", "lose player 4", "rebirth player", "draw flex", "hit player 4", "lose player 4", "turn player"])
	check("buffer stops rage", played({draw = ["a", "b"], buffs = {player = {buffer = 1, rage = 2}}, enemies = [{name = "ghost", hp = 30, attack = 4, times = 2}]}, ["end"]), ["turn ghost", "hit player 4", "buffer player", "hit player 4", "lose player 4", "draw a", "draw b", "turn player"])
	check("block saves the buffer", played({block = {player = 20}, buffs = {player = {buffer = 1}}}, ["end"]), ["turn ghost", "hit player 6", "turn player"])
	check("mist caps the hit, not the poison", played({buffs = {player = {ghostly = 1, poison = 4}}}, ["end"]), ["turn ghost", "hit player 1", "lose player 1", "turn player", "lose player 4"])
	check("ward eats exposed of bash", played({buffs = {ghost = {ward = 1}}}, ["bash ghost", "bash ghost"]), ["play bash", "hit ghost 8", "lose ghost 8", "ward ghost exposed", "play bash", "hit ghost 8", "lose ghost 8", "buff ghost exposed 2"])
	check("bash does not buff the dead", played({enemies = two(8)}, ["bash ghost"]), ["play bash", "hit ghost 8", "lose ghost 8", "die ghost"])
	check("echo of echo", played({}, ["echo", "echo", "strike ghost", "strike ghost"]), ["play echo", "buff player echo 1", "play echo", "buff player echo 1", "play echo", "buff player echo 1", "play strike", "hit ghost 6", "lose ghost 6", "play strike", "hit ghost 6", "lose ghost 6", "play strike", "hit ghost 6", "lose ghost 6", "play strike", "hit ghost 6", "lose ghost 6"])
	check("echo waits for what the first one causes", played({enemies = two(6, 30), relics = ["bomb"], buffs = {player = {echo = 1}}}, ["strike ghost"]), ["play strike", "hit ghost 6", "lose ghost 6", "die ghost", "lose bat 3", "play strike"])
	check("leech heals by the real loss", played({hp = 50, block = {ghost = 3}, buffs = {player = {poison = 3}}}, ["end", "leech ghost"]), ["turn ghost", "hit player 6", "lose player 6", "turn player", "lose player 3", "play leech", "hit ghost 4", "lose ghost 4", "heal player 4"])
	check("leech, thorns first", played({buffs = {ghost = {thorns = 1}}}, ["leech ghost"]), ["play leech", "hit ghost 4", "lose ghost 4", "lose player 3", "heal player 3"])
	check("leech against a buffer", played({buffs = {ghost = {buffer = 1, thorns = 1}}}, ["leech ghost"]), ["play leech", "hit ghost 4", "buffer ghost", "lose player 3"])
	check("slam uses block at that moment", played({block = {player = 7}, buffs = {player = {echo = 1}, ghost = {thorns = 1}}}, ["slam ghost"]), ["play slam", "hit ghost 7", "lose ghost 7", "lose player 3", "play slam", "hit ghost 7", "lose ghost 7", "lose player 3"])
	check("poison kills before the attack, and the bomb goes off", played({enemies = two(3, 30), relics = ["bomb"], buffs = {ghost = {poison = 3}}}, ["end"]), ["turn ghost", "lose ghost 3", "die ghost", "lose bat 3", "turn bat", "hit player 3", "lose player 3", "hit player 3", "lose player 3", "turn player"])
	check("the player dies of thorns in the middle", played({hp = 3, buffs = {ghost = {thorns = 1}}}, ["twin ghost", "strike ghost", "end"]), ["play twin", "hit ghost 5", "lose ghost 5", "lose player 3", "die player"])
	check("the player's thorns kill the attacker between its hits", played({enemies = [{name = "ghost", hp = 3, attack = 2, times = 3}], buffs = {player = {thorns = 1}}}, ["end"]), ["turn ghost", "hit player 2", "lose player 2", "lose ghost 3", "die ghost", "turn player"])
	check("weak lasts its two turns", played({}, ["trip ghost", "end", "end", "end"]), ["play trip", "buff ghost weak 2", "turn ghost", "hit player 4", "lose player 4", "turn player", "turn ghost", "hit player 4", "lose player 4", "turn player", "turn ghost", "hit player 6", "lose player 6", "turn player"])

func numbers() -> void:
	var f := fight({buffs = {player = {muscle = 2, double = 1}, ghost = {exposed = 1, buffer = 1}}})
	check("number on the card", [f.card_number("strike", "ghost"), f.card_number("twin", "ghost"), f.card_number("defend", "")], [24, 21, -1])
	check("asking changes nothing", [f.stacks("player", "double"), f.stacks("ghost", "buffer"), f.events()], [1, 1, []])
	f = fight({buffs = {player = {exposed = 1}, ghost = {muscle = 2}}, enemies = [{name = "ghost", hp = 30, attack = 8, times = 1}]})
	check("the 14 that should be 15", f.intent("ghost"), 15)
	f = fight({enemies = two(8, 11), relics = ["bomb"]})
	check("preview sees the chain", f.preview("cleave", "ghost"), {player = 50, ghost = 0, bat = 0})
	check("preview changes nothing", [f.hp("ghost"), f.hp("bat"), f.events()], [8, 11, []])
	f = fight({draw = ["x"], buffs = {ghost = {thorns = 1}, player = {rage = 1, buffer = 1, echo = 1}}})
	check("preview with buffer, echo and rage", f.preview("strike", "ghost"), {player = 47, ghost = 18})
	check("preview draws nothing", [f.hand(), f.stacks("player", "buffer"), f.stacks("player", "echo")], [[], 1, 1])

const CARDS := ["strike", "twin", "cleave", "bash", "slam", "leech", "trip", "toxin", "defend", "flex", "windup", "spikes", "rage", "warding", "cushion", "phoenix", "mist", "echo"]
const BUFFS := ["muscle", "double", "weak", "exposed", "ghostly", "thorns", "buffer", "rebirth", "rage", "ward", "poison", "echo"]

static func random_data(rng: RandomNumberGenerator) -> Dictionary:
	var names := ["ghost", "bat", "crab"].slice(0, rng.randi_range(1, 3))
	var data := {hp = rng.randi_range(5, 60), enemies = [], buffs = {}, block = {}, draw = [], relics = ["bomb"] if rng.randi() % 2 else []}
	for i in 20: data.draw.append(CARDS[rng.randi() % CARDS.size()])
	for n in names: data.enemies.append({name = n, hp = rng.randi_range(3, 40), attack = rng.randi_range(1, 9), times = rng.randi_range(1, 3)})
	for n in names + ["player"]:
		data.block[n] = rng.randi_range(0, 8) if rng.randi() % 3 == 0 else 0
		data.buffs[n] = {}
		for i in rng.randi_range(0, 3): data.buffs[n][BUFFS[rng.randi() % (BUFFS.size() - 1)]] = rng.randi_range(1, 2)
	return data

func state(f: RefCounted, names: Array) -> Array:
	return names.map(func(n): return [n, f.hp(n), f.block(n)] + BUFFS.map(func(b): return f.stacks(n, b))) + [f.hand(), f.events()]

func random() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var bad_preview := 0; var changed := 0; var bad_number := 0; var negative := 0; var steps := 0
	for round in 400:
		var data := random_data(rng)
		var f := fight(data)
		var names: Array = data.enemies.map(func(e): return e.name) + ["player"]
		for turn in 15:
			if f.is_over(): break
			steps += 1
			if rng.randi() % 5 == 0: f.end_turn(); continue
			var living := names.filter(func(n): return n != "player" and f.hp(n) > 0)
			var target: String = living[rng.randi() % living.size()]
			var card: String = CARDS[rng.randi() % CARDS.size()]
			var before := str(state(f, names))
			var want: Dictionary = f.preview(card, target)
			var number: int = f.card_number(card, target)
			if str(state(f, names)) != before: changed += 1
			var at: int = f.events().size()
			f.play(card, target)
			for n in names:
				if want.get(n) != f.hp(n): bad_preview += 1; break
				if f.hp(n) < 0: negative += 1
			if number >= 0 and card != "cleave":
				var first: Array = f.events().slice(at).filter(func(e): return e.begins_with("hit " + target))
				if first.is_empty() or first[0] != "hit %s %d" % [target, number]: bad_number += 1
	check("random: preview wrong, asking changed something, number wrong, below 0", [bad_preview, changed, bad_number, negative], [0, 0, 0, 0])
	print("(%d random steps)" % steps)

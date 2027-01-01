extends SceneTree
func _initialize() -> void:
	var tests = load("res://tests.gd")
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var cards: Array = tests.CARDS + ["gamble", "gamble", "gamble"]
	var bad := 0; var steps := 0; var choices := 0; var previews := 0; var bad_previews := 0; var seen := {}
	for round in 3000:
		var data: Dictionary = tests.random_data(rng)
		for relic in ["anvil", "vulture"]: if rng.randi() % 2: data.relics.append(relic)
		for n in data.buffs:
			if rng.randi() % 3 == 0: data.buffs[n]["parry"] = rng.randi_range(1, 2)
			if rng.randi() % 3 == 0: data.buffs[n]["doom"] = rng.randi_range(1, 9)
			if n == "player": data.buffs[n]["rage"] = 1
		var fights := []
		for p in OS.get_cmdline_user_args(): fights.append(load(p).new()); fights[-1].setup(data.duplicate(true))
		for i in 15:
			if fights[0].is_over(): break
			steps += 1
			if fights[0].is_choosing():
				choices += 1
				var hand: Array = fights[0].hand()
				var card: String = hand[rng.randi() % hand.size()]
				for f in fights: f.choose(card)
			elif rng.randi() % 5 == 0:
				for f in fights: f.end_turn()
			else:
				var names: Array = data.enemies.map(func(e): return e.name).filter(func(n): return fights[0].hp(n) > 0)
				var card: String = cards[rng.randi() % cards.size()]
				var target: String = names[rng.randi() % names.size()]
				var want := []
				for f in fights: want.append(f.preview(card, target))
				for f in fights: f.play(card, target)
				for k in fights.size():
					previews += 1
					for n in want[k]: if want[k][n] != fights[k].hp(n): bad_previews += 1; break
			if str(fights[0].events()) != str(fights[1].events()) or str(fights[0].hand()) != str(fights[1].hand()) or fights[0].is_choosing() != fights[1].is_choosing():
				bad += 1
				if bad < 3: print("DIFFERENT\n ", data, "\n  A ", fights[0].events().slice(-16), "\n  B ", fights[1].events().slice(-16))
				break
		for e in fights[0].events(): seen[e.get_slice(" ", 0)] = seen.get(e.get_slice(" ", 0), 0) + 1
	print("%d fights differ, %d steps, %d choices, %d of %d previews wrong\n%s" % [bad, steps, choices, bad_previews, previews, seen])
	quit()

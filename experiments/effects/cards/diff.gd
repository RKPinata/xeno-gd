extends SceneTree
# Plays the same random fights in two implementations and compares what happened.
#   godot --headless --path . -s res://diff.gd -- res://plain/fight.gd res://on_resolver/fight.gd
func _initialize() -> void:
	var paths := OS.get_cmdline_user_args()
	var tests = load("res://tests.gd")
	var rng := RandomNumberGenerator.new(); rng.seed = 99
	var bad := 0; var steps := 0
	for round in 3000:
		var data: Dictionary = tests.random_data(rng)
		var fights := []
		for p in paths: fights.append(load(p).new()); fights[-1].setup(data.duplicate(true))
		var moves := []
		for i in 15:
			if fights[0].is_over(): break
			steps += 1
			var names: Array = data.enemies.map(func(e): return e.name).filter(func(n): return fights[0].hp(n) > 0)
			var card: String = tests.CARDS[rng.randi() % tests.CARDS.size()]
			var target: String = names[rng.randi() % names.size()]
			var ends := rng.randi() % 5 == 0
			moves.append("end" if ends else card + " " + target)
			for f in fights:
				if ends: f.end_turn()
				else: f.play(card, target)
			if str(fights[0].events()) != str(fights[1].events()) or str(fights[0].hand()) != str(fights[1].hand()):
				bad += 1
				if bad < 3: print("DIFFERENT\n ", data, "\n ", moves, "\n  A ", fights[0].events().slice(-14), "\n  B ", fights[1].events().slice(-14))
				break
	print("%d fights differ, %d steps" % [bad, steps])
	quit()

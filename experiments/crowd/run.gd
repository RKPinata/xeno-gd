extends SceneTree
func med(a: Array) -> int:
	a.sort(); return a[a.size() / 2]
func _initialize() -> void:
	seed(3)
	for n: int in [10000]:
		var h := Horde.new(); h.spawn(n)
		var towers: PackedVector2Array = []
		for i: int in 50: towers.push_back(Vector2(2000, 2000) + Vector2.from_angle(i * TAU / 50) * randf_range(500, 1200))
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_2D; mm.mesh = QuadMesh.new(); mm.instance_count = n
		# xeno: only what the player reads
		var gold := X.state(0); var capital := X.state(1000); var alive := X.state(n)
		var panic := X.derived(func() -> bool: return capital.value < 300)
		var labels: Array = []
		for i: int in 4:
			var l := Label.new(); root.add_child(l); labels.push_back(l)
		var runs: Array = [0]
		var sc := X.scope(func() -> void:
			X.effect(func() -> void: labels[0].text = "Gold %d" % gold.value; runs[0] += 1)
			X.effect(func() -> void: labels[1].text = "Capital %d" % capital.value; runs[0] += 1)
			X.effect(func() -> void: labels[2].text = "%d zombies" % alive.value; runs[0] += 1)
			X.effect(func() -> void: labels[3].visible = panic.value; runs[0] += 1))
		var t: Dictionary = { walk = [], shoot = [], reap = [], draw = [], xeno = [], total = [] }
		var hits: int = 0; var killed: int = 0
		for f: int in 240:
			var a: int = Time.get_ticks_usec(); h.walk(1.0 / 60)
			var b: int = Time.get_ticks_usec(); h.shoot(towers)
			var c: int = Time.get_ticks_usec(); h.reap()
			var d: int = Time.get_ticks_usec(); h.draw(mm)
			var e: int = Time.get_ticks_usec()
			X.batch(func() -> void:
				gold.value += h.killed * 5; capital.value -= h.breached; alive.value = h.count)
			var g: int = Time.get_ticks_usec()
			t.walk.push_back(b - a); t.shoot.push_back(c - b); t.reap.push_back(d - c); t.draw.push_back(e - d); t.xeno.push_back(g - e); t.total.push_back(g - a)
			hits += h.hits; killed += h.killed
			h.spawn(n - h.count)     # keep the swarm at full size
		print("%d zombies, %d hits/frame, %.1f deaths/frame, HUD effect runs/frame %.1f" % [n, hits / 240, killed / 240.0, runs[0] / 240.0])
		for k: String in t: print("  %-6s %6d us" % [k, med(t[k])])
		sc.stop()
	quit()

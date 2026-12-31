extends SceneTree
func look(p: Node) -> Array:
	var out: Array = []
	for r: Variant in p.get_children(): if not r.is_queued_for_deletion(): out.push_back([r.text, r.disabled])
	return out
func _initialize() -> void:
	await process_frame
	var bad: int = 0; var steps: int = 0; var grey: int = 0; var last: Array = []
	for sd: int in 60:
		seed(sd); var g: Array = []; var p: Array = []
		for k: String in ["vanilla", "synced"]:
			g.push_back(load("res://demo/%s/game.gd" % k).new()); p.push_back(load("res://demo/%s/panel.gd" % k).new()); p[-1].game = g[-1]
			var t0: Variant = load("res://demo/%s/tower.gd" % k).new(); t0.title = "Archer"; g[-1].build(t0); root.add_child(p[-1])
		for s: int in 30:
			steps += 1
			var op: int = randi() % 4; var n: int = g[0].towers.size(); var i: int = randi() % maxi(n, 1)
			var tv: Variant = g[0].towers[i] if n else null; var tx: Variant = g[1].towers.value[i] if n else null
			if op == 0 or n == 0:
				var a: Variant = load("res://demo/vanilla/tower.gd").new(); a.title = "T%02d" % s; var b: Variant = load("res://demo/synced/tower.gd").new(); b.title = a.title
				g[0].build(a); g[1].build(b)
			elif op == 1: g[0].sell(tv); g[1].sell(tx)
			elif op == 2: g[0].upgrade(tv); g[1].upgrade(tx)
			else: g[0].gold += 40; g[1].gold.value += 40
			var x: Array = look(p[0]); var y: Array = look(p[1])
			if x != y:
				bad += 1
				if bad < 3: print("vanilla ", x, "\nxeno    ", y)
			for r: Array in y: if r[1]: grey += 1
			last = y
			if s % 4 == 0: await process_frame
		p[0].free(); p[1].free()
	print("steps ", steps, " differences ", bad, " greyed rows seen ", grey, "\nexample ", last); quit()

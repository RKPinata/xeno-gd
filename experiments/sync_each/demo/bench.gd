extends SceneTree
const NAMES := { vanilla = "vanilla", rebuild = "xeno, rebuild", synced = "xeno, sync_each" }
func med(a: Array) -> float: a.sort(); return a[a.size() / 2] / 1000.0
func mk(k: String, i: int) -> Variant:
	var t: Variant = load("res://demo/%s/tower.gd" % k).new(); t.title = "T%04d" % i
	if k == "vanilla": t.level = i % 5 + 1
	else: t.level.value = i % 5 + 1
	return t
func _initialize() -> void:
	await process_frame
	print("%-16s %5s | %8s %8s %8s %8s %8s | %s" % ["ms", "rows", "upgrade", "gold", "build", "sell", "open", "KB per row"])
	for n: int in [10, 100, 500]:
		var res: Dictionary = {}
		for k: String in NAMES: res[k] = { up = [], gold = [], build = [], sell = [], open = [], mem = [] }
		for round: int in (12 if n < 500 else 5):
			for k: String in NAMES:       # interleaved, so that drift hits all three
				var r: Dictionary = res[k]; var g: Variant = load("res://demo/%s/game.gd" % k).new()
				var ts: Array = []
				for i: int in n: ts.push_back(mk(k, i))
				if k == "vanilla": g.towers = ts.duplicate(); g.gold = 100000
				else: g.towers.value = ts.duplicate(); g.gold.value = 100000
				var p: Variant = load("res://demo/%s/panel.gd" % k).new(); p.game = g
				var m: int = OS.get_static_memory_usage(); var s: int = Time.get_ticks_usec()
				root.add_child(p); r.open.push_back(Time.get_ticks_usec() - s); r.mem.push_back((OS.get_static_memory_usage() - m) / float(n))
				await process_frame; await process_frame
				for j: int in 5:
					var t: Variant = ts[(j * 7 + 3) % n]
					s = Time.get_ticks_usec(); g.upgrade(t); r.up.push_back(Time.get_ticks_usec() - s); await process_frame
					s = Time.get_ticks_usec()
					if k == "vanilla": g.gold += 5
					else: g.gold.value += 5
					r.gold.push_back(Time.get_ticks_usec() - s)
					var nt: Variant = mk(k, 5000 + j)
					s = Time.get_ticks_usec(); g.build(nt); r.build.push_back(Time.get_ticks_usec() - s); await process_frame
					s = Time.get_ticks_usec(); g.sell(nt); r.sell.push_back(Time.get_ticks_usec() - s); await process_frame
				p.free()
		for k: String in NAMES:
			var r: Dictionary = res[k]
			print("%-16s %5d | %8.2f %8.2f %8.2f %8.2f %8.2f | %.1f" % [NAMES[k], n, med(r.up), med(r.gold), med(r.build), med(r.sell), med(r.open), med(r.mem) * 1000.0 / 1024])
	quit()

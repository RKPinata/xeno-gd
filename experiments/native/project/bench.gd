extends SceneTree
class T:
	var level: Variant
	var title := "Tower"
func med(a: Array) -> float: a.sort(); return a[a.size() / 2]
func _initialize() -> void:
	await process_frame
	print("%-28s %8s %8s %8s   us per row, 500 rows" % ["", "GDScript", "native", "plain"])
	var cases: Dictionary = {
		"empty, 1 read": func(g: Variant, _b: Button, _t: T) -> void: g.value,
		"empty, 3 reads": func(g: Variant, _b: Button, t: T) -> void: g.value; t.level.value; t.level.value,
		"button disabled": func(g: Variant, b: Button, t: T) -> void: b.disabled = g.value < t.level.value * 10,
		"button text and disabled": func(g: Variant, b: Button, t: T) -> void: b.text = "%s  Lv %d" % [t.title, t.level.value]; b.disabled = g.value < t.level.value * 10 }
	for k: String in cases:
		var res: Array = []
		for native: bool in [false, true]:
			var box := VBoxContainer.new(); root.add_child(box); var gold: Variant = NX.state(100000) if native else X.state(100000); var fn: Callable = cases[k]
			for i: int in 500:
				var b := Button.new(); box.add_child(b); var t := T.new(); t.level = NX.state(3) if native else X.state(3)
				var c: Callable = fn.bind(gold, b, t)
				if native: NX.sync(c)
				else: X.effect(c, b)
			await process_frame
			var a: Array = []
			for r: int in 41:
				var s: int = Time.get_ticks_usec(); gold.value = 100000 + r + 1; a.push_back(Time.get_ticks_usec() - s)
			res.push_back(med(a) / 500.0)
			if not native: box.free()
		var bs: Array = []; var ts: Array = []; var p: Array = []
		if k.begins_with("button"):
			for i: int in 500: bs.push_back(Button.new()); ts.push_back(T.new())
			for r: int in 41:
				var s: int = Time.get_ticks_usec()
				if k == "button disabled":
					for i: int in 500: bs[i].disabled = 100000 + r < 30
				else:
					for i: int in 500: bs[i].text = "%s  Lv %d" % [ts[i].title, 3]; bs[i].disabled = 100000 + r < 30
				p.push_back(Time.get_ticks_usec() - s)
			for b: Button in bs: b.free()
		print("%-28s %8.1f %8.1f %8s" % [k, res[0], res[1], "%.1f" % (med(p) / 500.0) if p else "-"])
	for native: bool in [false, true]:
		var g: Variant = NX.state(1) if native else X.state(1); var s: int = Time.get_ticks_usec()
		for i: int in 200000: g.value
		var rd: float = (Time.get_ticks_usec() - s) / 200000.0; s = Time.get_ticks_usec()
		for i: int in 200000: g.value = i + 5
		print("%-9s read %.2f us, write with no listener %.2f us" % ["native" if native else "GDScript", rd, (Time.get_ticks_usec() - s) / 200000.0])
	NX.reset()
	quit()

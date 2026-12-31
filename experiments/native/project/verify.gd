extends SceneTree
func med(a: Array) -> float: a.sort(); return a[a.size() / 2] / 1000.0
func _initialize() -> void:
	await process_frame
	# 1. does the work really happen, for each of 500 rows, on each write?
	for native: bool in [false, true]:
		var gold: Variant = NX.state(100) if native else X.state(100); var runs: Array = [0]; var bs: Array = []; var wrong: int = 0
		for i: int in 500:
			var b := Button.new(); root.add_child(b); bs.push_back(b)
			var fn: Callable = func() -> void: runs[0] += 1; b.disabled = gold.value < i; b.text = str(gold.value + i)
			if native: NX.sync(fn)
			else: X.effect(fn, b)
		for r: int in 20:
			gold.value = randi() % 500
			for i: int in 500: if bs[i].disabled != (gold.value < i) or bs[i].text != str(gold.value + i): wrong += 1
		print("%-9s runs %d (expected at most %d), wrong buttons %d" % ["native" if native else "GDScript", runs[0], 500 * 21, wrong])
	# 2. many entities, each with a state and a listener of its own, all changing
	for n: int in [1000, 10000]:
		for native: bool in [false, true]:
			var st: Array = []; var out: Array = []; out.resize(n); var m: int = OS.get_static_memory_usage()
			var scope: ReactiveScope = X.scope(func() -> void:
				for i: int in n:
					var s: Variant = NX.state(0) if native else X.state(0); st.push_back(s)
					if native: NX.sync(func() -> void: out[i] = s.value * 2)
					else: X.effect(func() -> void: out[i] = s.value * 2))
			var a: Array = []
			for r: int in (9 if n > 1000 else 25):
				var t: int = Time.get_ticks_usec()
				for s: Variant in st: s.value = r + 1
				a.push_back(Time.get_ticks_usec() - t)
				for i: int in n: if out[i] != (r + 1) * 2: print("WRONG"); break
			print("%5d entities, all change: %-9s %7.2f ms" % [n, "native" if native else "GDScript", med(a)]); scope.stop()
	NX.reset()
	quit()

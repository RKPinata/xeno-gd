extends SceneTree
# The same random program on xeno and on the native core. Compares every run of every listener, in order.
func program(sd: int, native: bool, steps: int, undo: bool) -> Array:
	var rng := RandomNumberGenerator.new(); rng.seed = sd
	var state: Callable = func(v: Variant) -> Variant: return NX.state(v) if native else X.state(v)
	var log: Array = []; var data: Array = []; var pick: Array = []; var ls: Array = []; var out: Array = []
	for i: int in 6: data.push_back(state.call(i)); pick.push_back(state.call(rng.randi() % 6)); out.push_back(state.call(0))
	var scope: ReactiveScope = X.scope(func() -> void:
		for i: int in 6:
			var writes: bool = rng.randi() % 3 == 0
			var f: Callable = func() -> void:
				var p: int = pick[i].value
				var v: Variant = data[p].value if p % 2 else [data[p].value, data[i].value]
				log.push_back([i, v])
				if writes: out[i].value = v
			ls.push_back(NX.sync(f) if native else X.effect(f))
			var g: Callable = func() -> void: log.push_back([10 + i, out[i].value])
			ls.push_back(NX.sync(g) if native else X.effect(g)))
	var write: Callable = func() -> void:
		match rng.randi() % 4:
			0: pick[rng.randi() % 6].value = rng.randi() % 6
			1: data[rng.randi() % 6].value = "s%d" % (rng.randi() % 3)
			2: data[rng.randi() % 6].value = [rng.randi() % 2]
			_: data[rng.randi() % 6].value = rng.randi() % 4
	for k: int in steps:
		match rng.randi() % 12:
			0: ls[rng.randi() % ls.size()].stop()
			1, 2:
				# A value that changes and changes back in one batch: xeno skips the listener, the native core runs it.
				var b: Callable = func() -> void:
					if undo: for j: int in 4: write.call()
					else: for j: int in 6: if rng.randi() % 2: data[j].value = "batch %d" % rng.randi()
				if native: NX.batch(b)
				else: X.batch(b)
			_: write.call()
		log.push_back("step")
	scope.stop(); return log
# The runs of each step, sorted: what ran, whatever the order.
func unordered(log: Array) -> String:
	var steps: Array = [[]]
	for e: Variant in log:
		if e is String: steps.push_back([])
		else: steps[-1].push_back(str(e)); steps[-1].sort()
	return str(steps)
func _initialize() -> void:
	for undo: bool in [false, true]:
		var runs: int = 0; var order: int = 0; var lines: int = 0
		for sd: int in 400:
			var a: Array = program(sd, false, 40, undo); var b: Array = program(sd, true, 40, undo); lines += a.size()
			if unordered(a) != unordered(b): runs += 1
			elif str(a) != str(b): order += 1
		print("%-27s 400 random programs, %d log lines. Different from xeno: runs %d, only the order %d" % ["batches that undo a change:" if undo else "no undoing in a batch:", lines, runs, order])
	NX.reset(); quit()

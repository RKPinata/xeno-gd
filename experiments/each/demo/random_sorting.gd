extends SceneTree
class It:
	var id: int
	var k: ReactiveState = X.state(0)
	var hide: ReactiveState = X.state(false)
func _initialize() -> void:
	await process_frame
	var bad: int = 0; var steps: int = 0
	for sd: int in 200:
		seed(sd); var box := Node.new(); root.add_child(box); var list := X.state([]); var pool: Array = []
		for i: int in 9: pool.push_back(It.new()); pool[-1].id = i
		var sorted := X.derived(func() -> Array:
			var keyed: Array = list.value.filter(func(it: It) -> bool: return not it.hide.value).map(func(it: It) -> Array: return [it.k.value, it.id, it])
			keyed.sort(); return keyed.map(func(entry: Array) -> It: return entry[2]))
		X.each(sorted, box, func(it: It) -> Node:
			var r := Node.new(); r.set_meta("i", it); return r)
		for s: int in 25:
			steps += 1
			var was: Dictionary = {}
			for r: Node in box.get_children(): if not r.is_queued_for_deletion(): was[r.get_meta("i")] = r
			var op: int = randi() % 4; var it: It = pool[randi() % 9]
			if op == 0: var n: Array = pool.duplicate(); n.shuffle(); list.value = n.slice(0, randi() % 10)
			elif op == 1: it.k.value = randi() % 5
			elif op == 2: it.hide.value = not it.hide.value
			else: X.batch(func() -> void:
				var n: Array = pool.duplicate(); n.shuffle(); list.value = n.slice(0, randi() % 10)
				for j: int in 3: pool[randi() % 9].k.value = randi() % 5)
			var want: Array = list.value.filter(func(x: It) -> bool: return not x.hide.value); want.sort_custom(func(a: It, b: It) -> bool: return [a.k.value, a.id] < [b.k.value, b.id])
			var rows: Array = box.get_children().filter(func(r: Node) -> bool: return not r.is_queued_for_deletion())
			if rows.map(func(r: Node) -> It: return r.get_meta("i")) != want: bad += 1
			for r: Node in rows: if was.has(r.get_meta("i")) and was[r.get_meta("i")] != r: bad += 1
			if s % 8 == 0: await process_frame
		box.free()
	print("keyed steps ", steps, " failures ", bad); quit()

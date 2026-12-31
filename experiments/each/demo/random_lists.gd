extends SceneTree
class It:
	var v: ReactiveState = X.state(0)
	var hide: ReactiveState = X.state(false)
func _initialize() -> void:
	await process_frame
	var bad: Array = [0]; var steps: int = 0
	for sd: int in 200:
		seed(sd); var box := Node.new(); root.add_child(box)
		var head := Node.new(); box.add_child(head)
		var list := X.state([]); var stop_early: bool = sd % 10 == 0
		var sc := X.each(func() -> Array: return list.value.filter(func(x: Variant) -> bool: return not (x is It and x.hide.value) and (sd % 2 == 1 or not is_same(x, "key"))), box, func(item: Variant) -> Node:
			var row := Node.new(); row.set_meta("i", item)
			if item is It: X.effect(func() -> void: row.set_meta("v", item.v.value))
			return row)
		var pool: Array = []
		for i: int in 7: pool.push_back(It.new())
		pool.append_array(["potion", "potion", "key", 5, 5, { a = 1 }, { a = 1 }])
		for s: int in 25:
			steps += 1
			var was: Dictionary = {}; var prev: Array = list.value
			for r: Node in box.get_children(): if r.has_meta("i") and not r.is_queued_for_deletion(): was[r] = r.get_meta("i")
			var plain: bool = true
			match randi() % 4:
				0, 1:
					var next: Array = pool.duplicate(); next.shuffle(); list.value = next.slice(0, randi() % (next.size() + 1))
				2:
					if prev: var next: Array = prev.duplicate(); next.remove_at(randi() % next.size()); list.value = next
				3:
					plain = false; var it: It = pool[randi() % 7]
					if randi() % 2: it.v.value += 1
					else: it.hide.value = not it.hide.value
			var want: Array = list.value.filter(func(x: Variant) -> bool: return not (x is It and x.hide.value) and (sd % 2 == 1 or not is_same(x, "key")))
			var rows: Array = box.get_children().filter(func(r: Node) -> bool: return r.has_meta("i") and not r.is_queued_for_deletion())
			var ok: bool = rows.size() == want.size()
			for i: int in mini(rows.size(), want.size()):
				if not is_same(rows[i].get_meta("i"), want[i]) or (want[i] is It and rows[i].get_meta("v") != want[i].v.value): ok = false
			if head.get_index() != 0: ok = false
			if plain:
				var kept: int = 0; var shared: int = 0; var p2: Array = was.values()
				for r: Node in rows: if was.has(r): kept += 1
				for x: Variant in want:
					for k: int in p2.size():
						if is_same(p2[k], x): p2.remove_at(k); shared += 1; break
				if kept != shared: ok = false
			if not ok:
				bad[0] += 1
				if bad[0] < 4: print('seed %d step %d plain %s rows %d want %d head %d' % [sd, s, plain, rows.size(), want.size(), head.get_index()])
			if s % 5 == 0: await process_frame
		if stop_early:
			sc.stop(); await process_frame
			if box.get_child_count() != 1: bad[0] += 1
		box.free()
	print("steps ", steps, ", failures ", bad[0]); quit()

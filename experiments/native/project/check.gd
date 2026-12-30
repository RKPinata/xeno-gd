extends SceneTree
var bad := 0
func ok(c: bool, what: String) -> void:
	if not c: bad += 1; print("FAIL ", what)
func _initialize() -> void:
	var a := NX.state(1); var b := NX.state(10); var on := NX.state(true); var log: Array = []
	var l := NX.sync(func() -> void: log.push_back(a.value if on.value else b.value))
	ok(log == [1], "runs now"); a.value = 2; ok(log == [1, 2], "runs on change"); a.value = 2; ok(log.size() == 2, "same value")
	b.value = 11; ok(log.size() == 2, "not read"); on.value = false; ok(log[-1] == 11, "switches"); a.value = 3; ok(log.size() == 3, "old dependency dropped")
	NX.batch(func() -> void: b.value = 1; b.value = 2); ok(log.size() == 4 and log[-1] == 2, "batch"); l.stop(); b.value = 9; ok(log.size() == 4, "stop")
	# random: every listener must always hold the right sum
	for sd: int in 100:
		seed(sd); var s: Array = []; var got: Array = []; var pick: Array = []
		for i: int in 8: s.push_back(NX.state(i)); pick.push_back(NX.state(i))
		for i: int in 8:
			got.push_back(0); NX.sync(func() -> void: got[i] = s[pick[i].value].value + s[i].value)
		for k: int in 40:
			if randi() % 2: s[randi() % 8].value = randi() % 50
			else: pick[randi() % 8].value = randi() % 8
			for i: int in 8: ok(got[i] == s[pick[i].value].value + s[i].value, "sum")
	print("native checks, failures ", bad); NX.reset(); quit()

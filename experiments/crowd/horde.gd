class_name Horde
extends RefCounted
## The simulation: flat arrays, no nodes, no xeno.
const FIELD := 4000.0
const CELL := 80.0
const COLS := 50
const MAX_HP := 60
var count: int = 0
var pos: PackedVector2Array = []
var hp: PackedInt32Array = []
var buffer: PackedFloat32Array = []
var head: PackedInt32Array = []
var next: PackedInt32Array = []
var killed: int = 0       # this frame
var breached: int = 0
var hits: int = 0
func spawn(n: int) -> void:
	for i: int in n:
		pos.push_back(Vector2(FIELD, FIELD) / 2 + Vector2.from_angle(randf() * TAU) * randf_range(700, 1950))
		hp.push_back(MAX_HP); next.push_back(-1)
		buffer.append_array([1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0])
	count += n
func walk(delta: float) -> void:
	var goal: Vector2 = Vector2(FIELD, FIELD) / 2
	var step: float = 30.0 * delta
	head.resize(COLS * COLS); head.fill(-1)
	for i: int in count:
		var p: Vector2 = pos[i]
		p += (goal - p).normalized() * step
		pos[i] = p
		var c: int = int(p.y / CELL) * COLS + int(p.x / CELL)
		next[i] = head[c]
		head[c] = i
func shoot(towers: PackedVector2Array) -> void:
	hits = 0
	for t: Vector2 in towers:       # each tower splashes one 3x3 block of cells, up to 12 targets
		var left: int = 12
		var cx: int = int(t.x / CELL); var cy: int = int(t.y / CELL)
		for y: int in range(cy - 1, cy + 2):
			for x: int in range(cx - 1, cx + 2):
				var i: int = head[y * COLS + x]
				while i >= 0 and left > 0:
					hp[i] -= 10; left -= 1; hits += 1
					i = next[i]
func reap() -> void:
	killed = 0; breached = 0
	var goal: Vector2 = Vector2(FIELD, FIELD) / 2
	var i: int = 0
	while i < count:
		var gone: bool = hp[i] <= 0
		if gone: killed += 1
		elif pos[i].distance_squared_to(goal) < 900.0:
			gone = true; breached += 1
		if gone:
			count -= 1
			pos[i] = pos[count]; hp[i] = hp[count]
		else: i += 1
	pos.resize(count); hp.resize(count); next.resize(count); buffer.resize(count * 8)
func draw(mm: MultiMesh) -> void:
	var k: int = 3
	for p: Vector2 in pos:
		buffer[k] = p.x; buffer[k + 4] = p.y
		k += 8
	if mm.instance_count != count: mm.instance_count = count
	mm.buffer = buffer

extends Control
## Draws a live reactive graph. Circles are state, squares are derived values,
## hexagons are listeners, and a node lights up when it is written, recomputed or
## run.
##
## This reads the library's internals ([member ReactiveNode.deps]), which are not
## part of its public API. It never reads [code].value[/code], so watching the
## graph does not change it.

const PAPER := Color("#d7f04a")
const GROUND := Color("#10231f")
const CORAL := Color("#ff6a4d")
const FADE := 0.6
const SIZE := 13.0
const TEXT := 12

class Entry:
	var title: String
	var node: ReactiveNode
	var column: int
	var stamp: int = 0
	var value: Variant
	var heat: float = 0.0
	var at: Vector2

@export var font: Font

var _entries: Array[Entry] = []


## Shows state, a derived value or a listener under a name, until [param until] leaves the
## tree.
func track(title: String, source: RefCounted, until: Node = null) -> void:
	var entry := Entry.new()
	entry.title = title
	entry.node = (source as ReactiveDerived).node if source is ReactiveDerived else source as ReactiveNode
	entry.column = 0 if source is ReactiveState else 1 if source is ReactiveDerived else 2
	_entries.append(entry)
	if until != null:
		until.tree_exited.connect(func(): _entries.erase(entry))


func _process(delta: float) -> void:
	var rows := [0, 0, 0]
	for entry in _entries:
		rows[entry.column] += 1
	var row := [0, 0, 0]
	for entry in _entries:
		if _has_run(entry):
			entry.heat = 1.0
		entry.heat = maxf(0.0, entry.heat - delta / FADE)
		var target := Vector2(
			lerpf(82, size.x - 48, entry.column / 2.0),
			(row[entry.column] + 0.5) * size.y / rows[entry.column])
		entry.at = target if entry.at == Vector2.ZERO else entry.at.lerp(target, 1.0 - exp(-12.0 * delta))
		row[entry.column] += 1
	queue_redraw()


func _has_run(entry: Entry) -> bool:
	if entry.node is ReactiveState:
		# Not current_value, which is only updated once something reads the state.
		var value: Variant = (entry.node as ReactiveState).pending_value
		var changed := not is_same(value, entry.value)
		entry.value = value
		return changed
	# Every run stamps the links that it follows with a new version.
	var stamp := int(ReactiveCore.link_version(entry.node.deps)) if entry.node.deps != null else 0
	var ran := stamp != entry.stamp
	entry.stamp = stamp
	if entry.column == 1:
		entry.value = entry.node.pending_value
	return ran


func _draw() -> void:
	var by_node := {}
	for entry in _entries:
		by_node[entry.node.id] = entry
	for entry in _entries:
		var link = entry.node.deps
		while link != null:
			var id: int = ReactiveCore.link_node(link)
			if by_node.has(id):
				_draw_edge(by_node[id], entry)
			link = ReactiveCore.link_next(link)
	for entry in _entries:
		_draw_node(entry)


func _draw_edge(from: Entry, to: Entry) -> void:
	var bend := Vector2((to.at.x - from.at.x) * 0.5, 0)
	var curve := Curve2D.new()
	curve.add_point(from.at, Vector2.ZERO, bend)
	curve.add_point(to.at, -bend)
	var heat := minf(from.heat, to.heat)
	draw_polyline(curve.tessellate(4), Color(PAPER, 0.35).lerp(CORAL, heat), 1.5 + 2.0 * heat, true)


func _draw_node(entry: Entry) -> void:
	var points: PackedVector2Array = []
	var corners: int = [28, 4, 6][entry.column]
	var radius: float = SIZE * [1.0, 1.28, 1.12][entry.column]
	for i in corners + 1:
		points.append(entry.at + Vector2.from_angle(TAU * i / corners + (PI / 4 if corners == 4 else 0.0)) * radius)
	draw_colored_polygon(points.slice(1), GROUND.lerp(CORAL, entry.heat))
	draw_polyline(points, PAPER, 2.0, true)

	var text := entry.title
	if entry.column < 2:
		text += " " + ("?" if entry.value == null else str(entry.value))
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT).x
	draw_string(font, entry.at + Vector2(-width / 2, SIZE + 16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT, PAPER)

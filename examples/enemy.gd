extends Node2D
## An enemy with state of its own. Its effects stop when it is freed, without any
## code for that here.

signal died

const GraphView := preload("graph_view.gd")
const MAX_HEALTH := 3
const RADIUS := 62.0
const INK := Color("#10231f")
const ACID := Color("#d7f04a")
const CORAL := Color("#ff6a4d")

var health := X.state(MAX_HEALTH)
var is_dead := X.derived(func(): return health.value <= 0)

var velocity := Vector2.from_angle(randf() * TAU) * randf_range(50, 90)
var bounds: Rect2

var _hurt := 0.0:
	set(value):
		_hurt = value
		queue_redraw()
var _time := randf() * 5.0


func setup(graph: GraphView) -> void:
	graph.track("health", health, self)
	graph.track("is_dead", is_dead, self)
	graph.track("$Bar", X.effect(func(): $Bar.value = health.value), self)
	graph.track("fall()", X.effect(func(): if is_dead.value: _fall()), self)


## A dead enemy lies down, whatever killed it, so an effect sees to that. Dying gives
## points once, so it is an event, and the hit that caused it sends the signal.
func hit() -> void:
	health.value -= 1
	create_tween().tween_property(self, "_hurt", 0.0, 0.35).from(1.0)
	if is_dead.value:
		died.emit()


func _fall() -> void:
	$Bar.hide()
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "rotation", 1.4, 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	tween.tween_property(self, "scale", Vector2.ZERO, 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	tween.chain().tween_callback(queue_free)


func _process(delta: float) -> void:
	_time += delta
	position += velocity * delta
	if position.x < bounds.position.x or position.x > bounds.end.x:
		velocity.x = absf(velocity.x) * signf(bounds.get_center().x - position.x)
	if position.y < bounds.position.y or position.y > bounds.end.y:
		velocity.y = absf(velocity.y) * signf(bounds.get_center().y - position.y)
	if fmod(_time, 4.0) < 0.3:
		queue_redraw()


func _draw() -> void:
	var shake := Vector2(sin(_hurt * 25.0) * 7.0 * _hurt, 0)
	for arm: Vector2 in [Vector2(36, 36), Vector2(36, -36)]:
		draw_line(shake - arm, shake + arm, INK, 42.0, true)
		draw_circle(shake - arm, 21.0, INK, true, -1.0, true)
		draw_circle(shake + arm, 21.0, INK, true, -1.0, true)
	var eye := Curve2D.new()
	eye.add_point(Vector2(-43, -36), Vector2.ZERO, Vector2(15, -1))
	eye.add_point(Vector2(-12, -8), Vector2(-2, -18), Vector2(-16, 1))
	eye.add_point(Vector2(-43, -36), Vector2(1, 18))
	var blink := 0.12 if fmod(_time, 4.0) < 0.14 else 1.0
	for side: float in [1.0, -1.0]:
		draw_set_transform(shake + Vector2(0, -22 * (1.0 - blink)), 0, Vector2(side, blink))
		var outline := eye.tessellate(4)
		var color := ACID.lerp(CORAL, _hurt)
		draw_colored_polygon(outline.slice(1), color)
		draw_polyline(outline, color, 1.5, true)  # Polygons are not antialiased.
	draw_set_transform(Vector2.ZERO)

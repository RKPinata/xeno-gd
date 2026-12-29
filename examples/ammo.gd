@tool
extends Control
## A row of bullets. Knows nothing about xeno: the HUD sets [member loaded].

const INK := Color("#10231f")

@export var capacity := 8
@export var loaded := 8:
	set(value):
		loaded = value
		queue_redraw()


func _draw() -> void:
	for i in capacity:
		var bullet := Rect2(i * 17, 0, 11, 28)
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(5)
		style.set_border_width_all(2)
		style.border_color = INK
		style.bg_color = INK if i < loaded else Color.TRANSPARENT
		draw_style_box(style, bullet)

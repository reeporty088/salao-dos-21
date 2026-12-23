extends Control
## Ficha desenhada em código. position é o centro (pivot no meio).

var value: int = 50
var chip_color := Color(0.55, 0.25, 0.75)


func setup(p_value: int, diameter: float) -> void:
	value = p_value
	size = Vector2(diameter, diameter)
	pivot_offset = size * 0.5
	mouse_filter = MOUSE_FILTER_IGNORE
	chip_color = _color_for(value)
	queue_redraw()


func place_at(center: Vector2) -> void:
	position = center - size * 0.5


func _color_for(v: int) -> Color:
	if v >= 100:
		return Color(0.85, 0.62, 0.18)  # dourada
	if v >= 50:
		return Color(0.55, 0.25, 0.75)  # roxa
	if v >= 25:
		return Color(0.85, 0.35, 0.55)  # rosa
	return Color(0.30, 0.55, 0.75)  # azul


func _draw() -> void:
	var center := size * 0.5
	var r := size.x * 0.5
	draw_circle(center + Vector2(2, 3), r, Color(0, 0, 0, 0.35))
	draw_circle(center, r, chip_color)
	# Marcas brancas na borda
	for i in range(8):
		var angle := TAU * float(i) / 8.0
		var p := center + Vector2(cos(angle), sin(angle)) * r * 0.82
		draw_circle(p, r * 0.13, Color(0.97, 0.95, 0.90))
	draw_circle(center, r * 0.62, chip_color.lightened(0.18))
	draw_arc(center, r * 0.62, 0, TAU, 40, Color(0.97, 0.95, 0.90, 0.9), 2.0, true)
	var font := get_theme_default_font()
	var text := str(value)
	var font_size := int(size.x * 0.34)
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, center + Vector2(-text_size.x * 0.5, text_size.y * 0.36), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)

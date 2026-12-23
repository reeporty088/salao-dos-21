extends Control
## Carta desenhada em código: frente com valor/naipe, verso roxo/dourado.
## position é o CENTRO da carta (pivot no meio), o que facilita leque e flip.

var rank: int = 1
var suit: int = 0  # 0 espadas, 1 copas, 2 ouros, 3 paus
var face_up: bool = true
var interactive: bool = false  # só as cartas do jogador levantam no hover/toque

var _base_pos := Vector2.ZERO
var _hover_tween: Tween


func setup(p_rank: int, p_suit: int, p_face_up: bool, card_size: Vector2) -> void:
	rank = p_rank
	suit = p_suit
	face_up = p_face_up
	size = card_size
	pivot_offset = card_size * 0.5
	mouse_filter = MOUSE_FILTER_STOP if interactive else MOUSE_FILTER_IGNORE
	queue_redraw()


func set_interactive(value: bool) -> void:
	interactive = value
	mouse_filter = MOUSE_FILTER_STOP if interactive else MOUSE_FILTER_IGNORE


## Guarda a posição de repouso (centro) e vai para ela.
func place_at(center: Vector2, rot: float) -> void:
	_base_pos = center
	position = center - size * 0.5
	rotation = rot


func base_center() -> Vector2:
	return _base_pos


func set_base_center(center: Vector2) -> void:
	_base_pos = center


func flip_to(p_face_up: bool) -> void:
	if face_up == p_face_up:
		return
	var tween := create_tween()
	tween.tween_property(self, "scale:x", 0.02, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		face_up = p_face_up
		queue_redraw()
	)
	tween.tween_property(self, "scale:x", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tween.finished


func _ready() -> void:
	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))


func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	if event is InputEventScreenTouch and event.pressed:
		_on_hover(true)
		var timer := get_tree().create_timer(0.35)
		timer.timeout.connect(_on_hover.bind(false))


func _on_hover(on: bool) -> void:
	if not interactive:
		return
	if _hover_tween and _hover_tween.is_valid():
		_hover_tween.kill()
	var target_y := _base_pos.y - size.y * 0.5 - (18.0 if on else 0.0)
	var target_scale := Vector2(1.07, 1.07) if on else Vector2.ONE
	_hover_tween = create_tween().set_parallel(true)
	_hover_tween.tween_property(self, "position:y", target_y, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_hover_tween.tween_property(self, "scale", target_scale, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	z_index = 10 if on else 0


func _rank_text() -> String:
	match rank:
		1:
			return "A"
		11:
			return "J"
		12:
			return "Q"
		13:
			return "K"
		_:
			return str(rank)


func _suit_color() -> Color:
	return Color(0.78, 0.13, 0.22) if suit == 1 or suit == 2 else Color(0.16, 0.13, 0.24)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var radius := size.x * 0.09
	# Sombra
	draw_style_box(_box(Color(0, 0, 0, 0.35), radius), Rect2(Vector2(3, 5), size))
	if face_up:
		_draw_face(rect, radius)
	else:
		_draw_back(rect, radius)


func _box(color: Color, radius: float, border := Color.TRANSPARENT, border_w := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.corner_radius_top_left = int(radius)
	sb.corner_radius_top_right = int(radius)
	sb.corner_radius_bottom_left = int(radius)
	sb.corner_radius_bottom_right = int(radius)
	if border_w > 0:
		sb.border_color = border
		sb.set_border_width_all(border_w)
	sb.anti_aliasing = true
	return sb


func _draw_face(rect: Rect2, radius: float) -> void:
	draw_style_box(_box(Color(0.98, 0.96, 0.92), radius, Color(0.72, 0.62, 0.45), 2), rect)
	var color := _suit_color()
	var font := get_theme_default_font()
	var corner_size := int(size.x * 0.30)
	var text := _rank_text()
	# Valor + naipe no canto superior esquerdo
	draw_string(font, Vector2(size.x * 0.10, size.y * 0.24), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, corner_size, color)
	_draw_suit(Vector2(size.x * 0.20, size.y * 0.36), size.x * 0.11, color)
	# Naipe grande no centro (figuras ganham uma moldura dourada)
	if rank >= 11:
		var frame := Rect2(size * Vector2(0.24, 0.24), size * Vector2(0.52, 0.52))
		draw_style_box(_box(Color(0.96, 0.90, 0.78), radius * 0.7, Color(0.83, 0.64, 0.25), 3), frame)
		draw_string(font, Vector2(0, size.y * 0.62), text,
				HORIZONTAL_ALIGNMENT_CENTER, size.x, int(size.x * 0.52), color)
	else:
		_draw_suit(size * 0.5, size.x * 0.26, color)
	# Valor no canto inferior direito, de cabeça para baixo
	draw_set_transform(size, PI, Vector2.ONE)
	draw_string(font, Vector2(size.x * 0.10, size.y * 0.24), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, corner_size, color)
	_draw_suit(Vector2(size.x * 0.20, size.y * 0.36), size.x * 0.11, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_back(rect: Rect2, radius: float) -> void:
	draw_style_box(_box(Color(0.30, 0.13, 0.45), radius, Color(0.83, 0.64, 0.25), 3), rect)
	var inner := rect.grow(-size.x * 0.09)
	draw_style_box(_box(Color(0.38, 0.18, 0.55), radius * 0.7, Color(0.95, 0.80, 0.42), 2), inner)
	# Losangos dourados
	var gold := Color(0.95, 0.80, 0.42, 0.85)
	var step := size.x * 0.24
	var y := inner.position.y + step * 0.7
	while y < inner.position.y + inner.size.y - step * 0.4:
		var x := inner.position.x + step * 0.7
		while x < inner.position.x + inner.size.x - step * 0.4:
			var r := step * 0.26
			draw_colored_polygon(PackedVector2Array([
				Vector2(x, y - r), Vector2(x + r, y), Vector2(x, y + r), Vector2(x - r, y),
			]), gold)
			x += step
		y += step


## Desenha o naipe com formas (sem depender de fonte com símbolos).
func _draw_suit(center: Vector2, r: float, color: Color) -> void:
	match suit:
		0:  # espadas
			_draw_heart(center + Vector2(0, -r * 0.15), r, color, true)
			_draw_stem(center, r, color)
		1:  # copas
			_draw_heart(center, r, color, false)
		2:  # ouros
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -r * 1.25), center + Vector2(r * 0.8, 0),
				center + Vector2(0, r * 1.25), center + Vector2(-r * 0.8, 0),
			]), color)
		3:  # paus
			draw_circle(center + Vector2(0, -r * 0.55), r * 0.62, color)
			draw_circle(center + Vector2(-r * 0.58, r * 0.25), r * 0.62, color)
			draw_circle(center + Vector2(r * 0.58, r * 0.25), r * 0.62, color)
			_draw_stem(center, r, color)


func _draw_heart(center: Vector2, r: float, color: Color, flipped: bool) -> void:
	var dir := -1.0 if flipped else 1.0
	draw_circle(center + Vector2(-r * 0.48, -dir * r * 0.35), r * 0.55, color)
	draw_circle(center + Vector2(r * 0.48, -dir * r * 0.35), r * 0.55, color)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-r * 1.0, -dir * r * 0.15),
		center + Vector2(r * 1.0, -dir * r * 0.15),
		center + Vector2(0, dir * r * 1.15),
	]), color)


func _draw_stem(center: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-r * 0.18, r * 0.35), center + Vector2(r * 0.18, r * 0.35),
		center + Vector2(r * 0.45, r * 1.2), center + Vector2(-r * 0.45, r * 1.2),
	]), color)

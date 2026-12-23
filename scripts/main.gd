extends Control
## Salão dos 21 — base jogável da partida.
## Uma mesa: você (primeira pessoa, embaixo), dois personagens nas pontas
## e a banca no centro. Sem poderes/visual novel por enquanto; o foco é a
## partida ser responsiva e gostosa de jogar. Regras em scripts/rules.gd.

const Rules := preload("res://scripts/rules.gd")
const CardView := preload("res://scripts/card.gd")
const ChipView := preload("res://scripts/chip.gd")

enum State { IDLE, BUSY, PLAYER_TURN, CLOSED, LEFT }

const GOLD := Color(0.95, 0.80, 0.42)
const PINK := Color(0.95, 0.45, 0.65)
const CREAM := Color(0.98, 0.94, 0.86)

var state: int = State.IDLE
var deck: Array = []
var pot: int = 0
var round_number: int = 0

# kind: "left" | "player" | "right"; dealer fica separado.
var players: Array = []
var dealer_hand: Array = []
var dealer_views: Array = []
var pot_chips: Array = []

# Layout (recalculado a cada resize)
var view_size := Vector2(1280, 720)
var ui_scale := 1.0
var pos_dealer_avatar := Vector2.ZERO
var pos_left_avatar := Vector2.ZERO
var pos_right_avatar := Vector2.ZERO
var pos_dealer_hand := Vector2.ZERO
var pos_left_hand := Vector2.ZERO
var pos_right_hand := Vector2.ZERO
var pos_player_hand := Vector2.ZERO
var pos_pot := Vector2.ZERO
var pos_deck := Vector2.ZERO

var card_layer: Control
var chip_layer: Control
var status_label: Label
var round_label: Label
var pot_label: Label
var info_labels := {}  # kind -> Label ("dealer" incluso)
var banner: Panel
var banner_label: Label
var btn_start: Button
var btn_hit: Button
var btn_stand: Button
var btn_leave: Button
var btn_again: Button


func _ready() -> void:
	randomize()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed(int(arg.trim_prefix("--seed=")))
	players = [
		{"kind": "left", "name": "Vermelho", "stack": Rules.START_STACK,
			"hand": [], "views": [], "active": false},
		{"kind": "player", "name": "Você", "stack": Rules.START_STACK,
			"hand": [], "views": [], "active": false},
		{"kind": "right", "name": "Cinza", "stack": Rules.START_STACK,
			"hand": [], "views": [], "active": false},
	]
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_refresh()
	_set_status("Bem-vindo ao salão. Comece uma rodada quando estiver pronto.")
	if "--demo" in OS.get_cmdline_user_args():
		_demo.call_deferred()


## Modo de teste: começa uma rodada sozinho e, se pedido, salva um screenshot.
func _demo() -> void:
	await get_tree().create_timer(0.4).timeout
	start_round()
	var shot_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.trim_prefix("--screenshot=")
	if shot_path != "":
		await get_tree().create_timer(2.3).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png(shot_path)
		print("Screenshot salvo em ", shot_path, " (erro ", err, ", tamanho ", img.get_size(), ")")
	if "--demo-stand" in OS.get_cmdline_user_args():
		while state != State.PLAYER_TURN:
			await get_tree().create_timer(0.1).timeout
		player_stand()
		while state == State.BUSY:
			await get_tree().create_timer(0.1).timeout
		var stacks: Array = []
		for p in players:
			stacks.append("%s=%d" % [p["name"], p["stack"]])
		print("Demo: rodada completa. Pilhas: ", ", ".join(stacks),
				" | banca=", Rules.hand_value(dealer_hand), " | estado=", state)
	if "--demo-quit" in OS.get_cmdline_user_args():
		get_tree().quit()


# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	card_layer = Control.new()
	card_layer.mouse_filter = MOUSE_FILTER_PASS
	add_child(card_layer)
	chip_layer = Control.new()
	chip_layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(chip_layer)

	status_label = _make_label(25, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(status_label)
	round_label = _make_label(23, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	add_child(round_label)
	pot_label = _make_label(26, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(pot_label)

	for kind in ["dealer", "left", "right", "player"]:
		var label := _make_label(24 if kind == "player" else 22, CREAM,
				HORIZONTAL_ALIGNMENT_CENTER)
		label.add_theme_stylebox_override("normal", _pill_style())
		add_child(label)
		info_labels[kind] = label

	btn_start = _make_button("Começar rodada", Color(0.55, 0.25, 0.75))
	btn_start.pressed.connect(start_round)
	btn_hit = _make_button("Pedir carta  (H)", Color(0.75, 0.30, 0.55))
	btn_hit.pressed.connect(player_hit)
	btn_stand = _make_button("Parar  (S)", Color(0.35, 0.30, 0.65))
	btn_stand.pressed.connect(player_stand)
	btn_leave = _make_button("Sair da mesa", Color(0.30, 0.20, 0.42))
	btn_leave.pressed.connect(leave_table)
	btn_again = _make_button("Jogar de novo", Color(0.55, 0.25, 0.75))
	btn_again.pressed.connect(reset_game)
	for btn in [btn_start, btn_hit, btn_stand, btn_leave, btn_again]:
		add_child(btn)

	banner = Panel.new()
	banner.mouse_filter = MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.08, 0.26, 0.94)
	sb.border_color = GOLD
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(22)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 12
	banner.add_theme_stylebox_override("panel", sb)
	banner.visible = false
	add_child(banner)
	banner_label = _make_label(34, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner.add_child(banner_label)


func _make_label(font_size: int, color: Color, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label


func _pill_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.07, 0.22, 0.82)
	sb.border_color = Color(0.95, 0.80, 0.42, 0.55)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _make_button(text: String, color: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 25)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.45))
	for state_name in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		var c := color
		if state_name == "hover":
			c = color.lightened(0.16)
		elif state_name == "pressed":
			c = color.darkened(0.16)
		elif state_name == "disabled":
			c = Color(color, 0.45)
		sb.bg_color = c
		sb.border_color = GOLD
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(18)
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0, 3)
		btn.add_theme_stylebox_override(state_name, sb)
	btn.button_down.connect(_button_scale.bind(btn, 0.94))
	btn.button_up.connect(_button_scale.bind(btn, 1.0))
	btn.mouse_exited.connect(_button_scale.bind(btn, 1.0))
	return btn


func _button_scale(btn: Button, target: float) -> void:
	if not btn.visible:
		return
	btn.pivot_offset = btn.size * 0.5
	var tween := create_tween()
	tween.tween_property(btn, "scale", Vector2(target, target), 0.09) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _layout() -> void:
	view_size = get_viewport_rect().size
	var w := view_size.x
	var h := view_size.y
	ui_scale = clampf(minf(h / 720.0, w / 1150.0), 0.55, 1.15)
	var s := ui_scale

	pos_dealer_avatar = Vector2(w * 0.5, h * 0.165)
	pos_left_avatar = Vector2(w * 0.115, h * 0.285)
	pos_right_avatar = Vector2(w * 0.885, h * 0.285)
	pos_dealer_hand = Vector2(w * 0.5, h * 0.345)
	pos_left_hand = Vector2(w * 0.145, h * 0.53)
	pos_right_hand = Vector2(w * 0.855, h * 0.53)
	pos_player_hand = Vector2(w * 0.44, h * 0.795)
	pos_pot = Vector2(w * 0.5, h * 0.565)
	pos_deck = Vector2(w * 0.635, h * 0.345)

	card_layer.size = view_size
	chip_layer.size = view_size

	status_label.position = Vector2(w * 0.19, h * 0.012)
	status_label.size = Vector2(w * 0.62, 44 * s)
	round_label.position = Vector2(22 * s, h * 0.012)
	round_label.size = Vector2(w * 0.17, 44 * s)

	pot_label.position = pos_pot + Vector2(-130 * s, 34 * s)
	pot_label.size = Vector2(260 * s, 40 * s)

	_place_info("dealer", Vector2(w * 0.5, h * 0.462))
	_place_info("left", Vector2(pos_left_hand.x, h * 0.415))
	_place_info("right", Vector2(pos_right_hand.x, h * 0.415))
	_place_info("player", Vector2(w * 0.145, h * 0.93))

	var btn_h := 66 * s
	var bottom := h - btn_h - 20 * s
	btn_hit.position = Vector2(w - 432 * s, bottom)
	btn_hit.size = Vector2(204 * s, btn_h)
	btn_stand.position = Vector2(w - 216 * s, bottom)
	btn_stand.size = Vector2(196 * s, btn_h)
	btn_start.position = Vector2(w - 432 * s, bottom)
	btn_start.size = Vector2(412 * s, btn_h)
	btn_again.position = btn_start.position
	btn_again.size = btn_start.size
	btn_leave.position = Vector2(w - 212 * s, h * 0.012)
	btn_leave.size = Vector2(192 * s, 52 * s)

	var banner_w := minf(720 * s, w * 0.86)
	banner.size = Vector2(banner_w, 132 * s)
	banner.position = Vector2(w * 0.5, h * 0.47) - banner.size * 0.5
	banner.pivot_offset = banner.size * 0.5
	banner_label.position = Vector2(24 * s, 10 * s)
	banner_label.size = banner.size - Vector2(48 * s, 20 * s)

	queue_redraw()
	if state != State.BUSY:
		_relayout_cards(false)


func _place_info(kind: String, center: Vector2) -> void:
	var label: Label = info_labels[kind]
	var label_w := 300.0 * ui_scale if kind == "player" else 272.0 * ui_scale
	label.size = Vector2(label_w, 46 * ui_scale)
	label.position = center - label.size * 0.5
	label.pivot_offset = label.size * 0.5


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_H, KEY_SPACE:
			if state == State.PLAYER_TURN:
				player_hit()
			elif state == State.IDLE:
				start_round()
		KEY_S, KEY_ENTER, KEY_KP_ENTER:
			if state == State.PLAYER_TURN:
				player_stand()
			elif state == State.IDLE:
				start_round()


# ---------------------------------------------------------------- fluxo

func _player() -> Dictionary:
	return players[1]


func _set_status(text: String) -> void:
	status_label.text = text


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func start_round() -> void:
	if state != State.IDLE:
		return
	var able := 0
	for p in players:
		p["active"] = p["stack"] >= Rules.BET
		if p["active"]:
			able += 1
	if _player()["stack"] < Rules.BET:
		_close_table("Você ficou sem fichas para a aposta mínima de %d." % Rules.BET)
		return
	if able < 2:
		_close_table("Só restou um personagem na mesa, então ela encerra por esta noite.")
		return

	state = State.BUSY
	round_number += 1
	_clear_table()
	deck = Rules.make_deck()
	deck.shuffle()
	pot = 0
	_refresh()

	var sitting_out: Array = []
	for p in players:
		if not p["active"]:
			sitting_out.append(p["name"])
	if sitting_out.is_empty():
		_set_status("Rodada %d: todos apostam %d fichas." % [round_number, Rules.BET])
	else:
		_set_status("Rodada %d: %s fica de fora, sem fichas para apostar." % [
			round_number, ", ".join(sitting_out)])

	# Apostas: fichas deslizam de cada pilha para o pote.
	var bet_order := [players[0], players[1], players[2]]
	for i in range(bet_order.size()):
		var p: Dictionary = bet_order[i]
		if not p["active"]:
			continue
		p["stack"] -= Rules.BET
		pot += Rules.BET
		var offset := Vector2((pot_chips.size() - 1) * 46.0, 0) * ui_scale
		var chip = _spawn_chip(Rules.BET, _stack_pos(p["kind"]), pos_pot + offset, 0.42, i * 0.10)
		pot_chips.append(chip)
	_refresh()
	await _wait(0.62)

	# Distribuição: duas voltas pela mesa, banca por último em cada volta.
	for pass_i in range(2):
		var order := [players[0], players[1], players[2]]
		var dealt := 0
		for p in order:
			if not p["active"]:
				continue
			_deal_to(p, true, dealt * 0.10)
			dealt += 1
		_deal_to_dealer(pass_i == 0, dealt * 0.10)
		await _wait(0.52)
		_refresh()

	_refresh(true)
	if Rules.hand_value(_player()["hand"]) == 21:
		_set_status("21 de cara! Pare para ver o que os outros fazem.")
	else:
		_set_status("Sua vez: peça carta ou pare.")
	state = State.PLAYER_TURN
	_set_player_cards_interactive(true)
	_refresh()


func player_hit() -> void:
	if state != State.PLAYER_TURN:
		return
	state = State.BUSY
	_set_player_cards_interactive(false)
	_refresh()
	_deal_to(_player(), true, 0.0)
	await _wait(0.42)
	_refresh(true)
	var value := Rules.hand_value(_player()["hand"])
	if value > 21:
		_set_status("Você estourou com %d." % value)
		await _wait(0.55)
		_finish_round()
	elif value == 21:
		_set_status("21! Agora os outros jogam.")
		await _wait(0.45)
		_finish_round()
	else:
		_set_status("Você tem %d. Pedir mais uma ou parar?" % value)
		state = State.PLAYER_TURN
		_set_player_cards_interactive(true)
		_refresh()


func player_stand() -> void:
	if state != State.PLAYER_TURN:
		return
	state = State.BUSY
	_set_player_cards_interactive(false)
	_set_status("Você parou com %d." % Rules.hand_value(_player()["hand"]))
	_refresh()
	await _wait(0.35)
	_finish_round()


## NPCs jogam em sequência, depois a banca revela e joga.
func _finish_round() -> void:
	state = State.BUSY
	_refresh()
	# Vermelho (esquerda) é agressivo: pede até 17. Cinza é cauteloso: para no 15.
	var thresholds := {"left": 17, "right": 15}
	for p in [players[0], players[2]]:
		if not p["active"]:
			continue
		_set_status("%s está jogando..." % p["name"])
		await _wait(0.45)
		while Rules.hand_value(p["hand"]) < thresholds[p["kind"]]:
			_deal_to(p, true, 0.0)
			await _wait(0.46)
			_refresh(true)
		var value := Rules.hand_value(p["hand"])
		if value > 21:
			_set_status("%s estourou com %d." % [p["name"], value])
		else:
			_set_status("%s parou com %d." % [p["name"], value])
		await _wait(0.45)

	_set_status("A banca revela a carta...")
	await dealer_views[1].flip_to(true)
	_refresh(true)
	await _wait(0.3)
	while Rules.hand_value(dealer_hand) < 17:
		_deal_to_dealer(true, 0.0)
		await _wait(0.46)
		_refresh(true)
	var dealer_value := Rules.hand_value(dealer_hand)
	if dealer_value > 21:
		_set_status("A banca estourou com %d!" % dealer_value)
	else:
		_set_status("A banca parou com %d." % dealer_value)
	await _wait(0.5)
	_resolve_round()


func _resolve_round() -> void:
	var active_players: Array = []
	var scores: Array = []
	for p in players:
		if p["active"]:
			active_players.append(p)
			scores.append(Rules.hand_value(p["hand"]))
	var dealer_value := Rules.hand_value(dealer_hand)
	var result := Rules.resolve(scores, dealer_value, pot)
	var payouts: Array = result["payouts"]

	var banner_text := ""
	match result["type"]:
		"banca":
			banner_text = "A banca leva o pote de %d fichas." % pot
		"vitoria":
			var names: Array = []
			for idx in result["winners"]:
				names.append(active_players[idx]["name"])
			banner_text = "%s vence e recebe o pote + %d de bônus da banca!" % [
				" e ".join(names), result["bonus"]]
		"empate_banca":
			var names: Array = []
			for idx in result["winners"]:
				names.append(active_players[idx]["name"])
			banner_text = "Empate com a banca: %s divide o pote, sem bônus." % " e ".join(names)

	# Fichas voam do pote para quem ganhou (ou para a banca).
	if result["type"] == "banca":
		_spawn_chip(pot, pos_pot, pos_dealer_avatar, 0.55, 0.0, true)
	else:
		for idx in result["winners"]:
			var winner: Dictionary = active_players[idx]
			_spawn_chip(maxi(payouts[idx], 1), pos_pot, _stack_pos(winner["kind"]),
					0.55, 0.08 * idx, true)
	for chip in pot_chips:
		var tween := create_tween()
		tween.tween_property(chip, "modulate:a", 0.0, 0.35)
		tween.tween_callback(chip.queue_free)
	pot_chips.clear()

	for i in range(active_players.size()):
		active_players[i]["stack"] += payouts[i]
	pot = 0
	_refresh(true)
	_set_status(banner_text)
	await _show_banner(banner_text, 1.6)

	# A mesa continua?
	var able := 0
	for p in players:
		if p["stack"] >= Rules.BET:
			able += 1
	if _player()["stack"] < Rules.BET:
		_close_table("Você ficou sem fichas para a aposta mínima de %d." % Rules.BET)
	elif able < 2:
		_close_table("Só restou um personagem com fichas, então a mesa encerra por esta noite.")
	else:
		state = State.IDLE
		_set_status("Rodada encerrada. Comece outra ou saia da mesa quando quiser.")
		_refresh()


func leave_table() -> void:
	if state != State.IDLE:
		return
	state = State.LEFT
	var stack: int = _player()["stack"]
	var profit := maxi(stack - Rules.START_STACK, 0)
	var text := "Você saiu da mesa com %d fichas.\nLucro da noite: %d fichas." % [stack, profit]
	if profit == 0 and stack < Rules.START_STACK:
		text += "\nSem lucro desta vez, mas nada é descontado."
	_set_status("Você levantou da mesa.")
	_refresh()
	_show_banner(text, 0.0)  # fica na tela


func _close_table(reason: String) -> void:
	state = State.CLOSED
	var stack: int = _player()["stack"]
	var profit := maxi(stack - Rules.START_STACK, 0)
	_set_status(reason)
	_refresh()
	_show_banner("%s\nSuas fichas: %d  •  Lucro da noite: %d" % [reason, stack, profit], 0.0)


func reset_game() -> void:
	if state == State.BUSY or state == State.PLAYER_TURN:
		return
	for p in players:
		p["stack"] = Rules.START_STACK
		p["active"] = false
	round_number = 0
	pot = 0
	_clear_table()
	banner.visible = false
	state = State.IDLE
	_set_status("Mesa nova, fichas renovadas. Comece uma rodada quando estiver pronto.")
	_refresh()


func _clear_table() -> void:
	for p in players:
		for view in p["views"]:
			view.queue_free()
		p["views"] = []
		p["hand"] = []
	for view in dealer_views:
		view.queue_free()
	dealer_views = []
	dealer_hand = []
	for chip in pot_chips:
		chip.queue_free()
	pot_chips = []


# ---------------------------------------------------------------- cartas e fichas

func _card_size(kind: String) -> Vector2:
	match kind:
		"player":
			return Vector2(112, 156) * ui_scale
		"dealer":
			return Vector2(80, 112) * ui_scale
		_:
			return Vector2(76, 106) * ui_scale


func _hand_center(kind: String) -> Vector2:
	match kind:
		"player":
			return pos_player_hand
		"dealer":
			return pos_dealer_hand
		"left":
			return pos_left_hand
		_:
			return pos_right_hand


func _stack_pos(kind: String) -> Vector2:
	match kind:
		"player":
			return Vector2(view_size.x * 0.145, view_size.y * 0.93)
		"left":
			return pos_left_avatar + Vector2(0, 60 * ui_scale)
		_:
			return pos_right_avatar + Vector2(0, 60 * ui_scale)


## Posição/rotação da carta `index` numa mão de `count` cartas.
func _card_target(kind: String, index: int, count: int) -> Dictionary:
	var center := _hand_center(kind)
	var mid := (float(count) - 1.0) * 0.5
	var offset := float(index) - mid
	if kind == "player":
		var spacing := minf(76.0, 330.0 / maxf(float(count), 1.0)) * ui_scale
		return {
			"pos": center + Vector2(offset * spacing, absf(offset) * absf(offset) * 7.0 * ui_scale),
			"rot": deg_to_rad(offset * 6.5),
		}
	var spacing := 46.0 * ui_scale
	return {
		"pos": center + Vector2(offset * spacing, absf(offset) * 3.0 * ui_scale),
		"rot": deg_to_rad(offset * 4.0),
	}


func _deal_to(p: Dictionary, face_up: bool, delay: float) -> void:
	var card: Dictionary = deck.pop_back()
	p["hand"].append(card)
	var view = CardView.new()
	view.interactive = false
	card_layer.add_child(view)
	view.setup(card["rank"], card["suit"], face_up, _card_size(p["kind"]))
	p["views"].append(view)
	_animate_deal(p["kind"], p["views"], delay)


func _deal_to_dealer(face_up: bool, delay: float) -> void:
	var card: Dictionary = deck.pop_back()
	dealer_hand.append(card)
	var view = CardView.new()
	card_layer.add_child(view)
	view.setup(card["rank"], card["suit"], face_up, _card_size("dealer"))
	dealer_views.append(view)
	_animate_deal("dealer", dealer_views, delay)


## A carta nova sai do baralho; as que já estavam deslizam para abrir espaço.
func _animate_deal(kind: String, views: Array, delay: float) -> void:
	var count := views.size()
	for i in range(count):
		var view = views[i]
		var target := _card_target(kind, i, count)
		view.set_base_center(target["pos"])
		view.z_index = i
		if i == count - 1:
			view.place_at(pos_deck, -0.25)
			view.scale = Vector2(0.75, 0.75)
			view.modulate.a = 0.0
			var tween := create_tween()
			tween.tween_interval(delay)
			tween.set_parallel(true)
			tween.tween_property(view, "position", target["pos"] - view.size * 0.5, 0.34) \
					.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.tween_property(view, "rotation", target["rot"], 0.34) \
					.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.tween_property(view, "scale", Vector2.ONE, 0.34) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tween.tween_property(view, "modulate:a", 1.0, 0.16)
		else:
			var tween := create_tween().set_parallel(true)
			tween.tween_property(view, "position", target["pos"] - view.size * 0.5, 0.26) \
					.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tween.tween_property(view, "rotation", target["rot"], 0.26) \
					.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _relayout_cards(_animate: bool) -> void:
	for p in players:
		var views: Array = p["views"]
		for i in range(views.size()):
			views[i].setup(p["hand"][i]["rank"], p["hand"][i]["suit"],
					views[i].face_up, _card_size(p["kind"]))
			var target := _card_target(p["kind"], i, views.size())
			views[i].place_at(target["pos"], target["rot"])
	for i in range(dealer_views.size()):
		dealer_views[i].setup(dealer_hand[i]["rank"], dealer_hand[i]["suit"],
				dealer_views[i].face_up, _card_size("dealer"))
		var target := _card_target("dealer", i, dealer_views.size())
		dealer_views[i].place_at(target["pos"], target["rot"])
	for i in range(pot_chips.size()):
		pot_chips[i].place_at(pos_pot + Vector2((i - 1) * 46.0, 0) * ui_scale)


func _set_player_cards_interactive(value: bool) -> void:
	for view in _player()["views"]:
		view.set_interactive(value)


func _spawn_chip(value: int, from_pos: Vector2, to_pos: Vector2,
		duration: float, delay: float, fade_out := false):
	var chip = ChipView.new()
	chip_layer.add_child(chip)
	chip.setup(value, 54 * ui_scale)
	chip.place_at(from_pos)
	chip.scale = Vector2(0.7, 0.7)
	var tween := create_tween()
	tween.tween_interval(delay)
	tween.set_parallel(true)
	tween.tween_property(chip, "position", to_pos - chip.size * 0.5, duration) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(chip, "scale", Vector2.ONE, duration) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if fade_out:
		tween.chain().tween_interval(0.25)
		tween.tween_property(chip, "modulate:a", 0.0, 0.3)
		tween.tween_callback(chip.queue_free)
	return chip


func _pop_label(label: Label) -> void:
	label.pivot_offset = label.size * 0.5
	var tween := create_tween()
	tween.tween_property(label, "scale", Vector2(1.14, 1.14), 0.10) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.16) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _show_banner(text: String, hold_seconds: float) -> void:
	banner_label.text = text
	banner.visible = true
	banner.modulate.a = 0.0
	banner.scale = Vector2(0.85, 0.85)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(banner, "modulate:a", 1.0, 0.22)
	tween.tween_property(banner, "scale", Vector2.ONE, 0.30) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tween.finished
	if hold_seconds > 0.0:
		await _wait(hold_seconds)
		var fade := create_tween()
		fade.tween_property(banner, "modulate:a", 0.0, 0.28)
		await fade.finished
		banner.visible = false


# ---------------------------------------------------------------- placares

func _score_text(p: Dictionary) -> String:
	if p["hand"].is_empty():
		return "—"
	var value := Rules.hand_value(p["hand"])
	return "%d (estourou)" % value if value > 21 else str(value)


func _refresh(pop := false) -> void:
	round_label.text = "Rodada %d" % maxi(round_number, 1) if round_number > 0 else "Salão dos 21"
	pot_label.text = "Pote: %d" % pot if pot > 0 else ""

	var dealer_text := "Banca"
	if dealer_hand.size() >= 2 and not dealer_views[1].face_up:
		dealer_text += "  •  %d + ?" % Rules.hand_value([dealer_hand[0]])
	elif not dealer_hand.is_empty():
		var dv := Rules.hand_value(dealer_hand)
		dealer_text += "  •  %d%s" % [dv, " (estourou)" if dv > 21 else ""]
	info_labels["dealer"].text = dealer_text

	for p in players:
		var text := "%s  •  %d fichas" % [p["name"], p["stack"]]
		if not p["hand"].is_empty():
			text += "  •  %s" % _score_text(p)
		elif round_number > 0 and not p["active"] and state != State.IDLE:
			text += "  •  fora da rodada"
		info_labels[p["kind"]].text = text
	if pop:
		for kind in info_labels:
			_pop_label(info_labels[kind])

	btn_start.visible = state == State.IDLE
	btn_leave.visible = state == State.IDLE
	btn_hit.visible = state == State.PLAYER_TURN
	btn_stand.visible = state == State.PLAYER_TURN
	btn_again.visible = state == State.CLOSED or state == State.LEFT


# ---------------------------------------------------------------- cenário

func _draw() -> void:
	var w := view_size.x
	var h := view_size.y
	var s := ui_scale

	# Parede do bar em degradê roxo
	var bands := 24
	for i in range(bands):
		var t := float(i) / float(bands - 1)
		var color := Color(0.16, 0.08, 0.26).lerp(Color(0.34, 0.16, 0.42), t)
		draw_rect(Rect2(0, h * t * 0.72, w, h * 0.72 / bands + 2), color)
	draw_rect(Rect2(0, h * 0.72, w, h * 0.28), Color(0.10, 0.05, 0.16))

	# Prateleiras com garrafas nas laterais
	_draw_shelf(Vector2(w * 0.035, h * 0.10), s)
	_draw_shelf(Vector2(w * 0.825, h * 0.10), s)

	# Luminárias penduradas
	for fx in [0.24, 0.5, 0.76]:
		var lamp := Vector2(w * fx, h * 0.075)
		draw_line(Vector2(lamp.x, 0), lamp, Color(0.05, 0.03, 0.08), 3)
		draw_circle(lamp, 46 * s, Color(1.0, 0.75, 0.40, 0.10))
		draw_circle(lamp, 26 * s, Color(1.0, 0.78, 0.45, 0.16))
		draw_colored_polygon(PackedVector2Array([
			lamp + Vector2(-20, 8) * s, lamp + Vector2(20, 8) * s,
			lamp + Vector2(9, -14) * s, lamp + Vector2(-9, -14) * s,
		]), Color(0.45, 0.22, 0.55))
		draw_circle(lamp + Vector2(0, 10 * s), 7 * s, Color(1.0, 0.85, 0.55))

	# Mesa: borda dourada/madeira e feltro roxo
	var table_center := Vector2(w * 0.5, h * 0.64)
	_draw_ellipse(table_center, Vector2(w * 0.475, h * 0.425), Color(0.42, 0.26, 0.14))
	_draw_ellipse(table_center, Vector2(w * 0.46, h * 0.41), Color(0.83, 0.64, 0.25))
	_draw_ellipse(table_center, Vector2(w * 0.445, h * 0.395), Color(0.30, 0.16, 0.45))
	_draw_ellipse(table_center + Vector2(0, -h * 0.012),
			Vector2(w * 0.40, h * 0.345), Color(0.35, 0.19, 0.51))
	_draw_ellipse_outline(table_center, Vector2(w * 0.40, h * 0.345),
			Color(0.95, 0.80, 0.42, 0.35), 2.5)

	# Personagens (silhuetas estilizadas, sem nomes canônicos ainda)
	_draw_avatar(pos_left_avatar, 62 * s, "left")
	_draw_avatar(pos_right_avatar, 62 * s, "right")
	_draw_avatar(pos_dealer_avatar, 68 * s, "dealer")

	# Baralho ao lado da banca
	_draw_deck(pos_deck, s)

	# Mãos da protagonista em primeira pessoa, segurando o leque por baixo
	_draw_first_person_hands(s)


func _draw_ellipse(center: Vector2, radii: Vector2, color: Color) -> void:
	draw_set_transform(center, 0.0, radii)
	draw_circle(Vector2.ZERO, 1.0, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_ellipse_outline(center: Vector2, radii: Vector2, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in range(73):
		var angle := TAU * float(i) / 72.0
		points.append(center + Vector2(cos(angle) * radii.x, sin(angle) * radii.y))
	draw_polyline(points, color, width, true)


func _draw_shelf(origin: Vector2, s: float) -> void:
	var shelf_w := 180 * s
	for row in range(2):
		var y := origin.y + row * 64 * s
		draw_rect(Rect2(origin.x, y + 44 * s, shelf_w, 7 * s), Color(0.25, 0.14, 0.30))
		var bottle_colors := [
			Color(0.45, 0.25, 0.60, 0.9), Color(0.75, 0.35, 0.50, 0.9),
			Color(0.30, 0.55, 0.55, 0.9), Color(0.85, 0.62, 0.25, 0.9),
			Color(0.55, 0.30, 0.70, 0.9), Color(0.65, 0.25, 0.40, 0.9),
		]
		for i in range(6):
			var bx := origin.x + (12 + i * 29) * s
			var bh := (30 + (i * 7 + row * 5) % 14) * s
			var c: Color = bottle_colors[(i + row * 3) % bottle_colors.size()]
			draw_rect(Rect2(bx, y + 44 * s - bh, 15 * s, bh), c)
			draw_rect(Rect2(bx + 4 * s, y + 36 * s - bh, 7 * s, 9 * s), c)


func _draw_deck(center: Vector2, s: float) -> void:
	var deck_size := Vector2(62, 88) * s
	for i in range(3):
		var rect := Rect2(center - deck_size * 0.5 + Vector2(i * 2.5, -i * 2.5) * s, deck_size)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.34, 0.16, 0.50) if i == 2 else Color(0.24, 0.11, 0.36)
		sb.border_color = GOLD
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(int(8 * s))
		draw_style_box(sb, rect)
	var top_center := center + Vector2(5, -5) * s
	var r := 13 * s
	draw_colored_polygon(PackedVector2Array([
		top_center + Vector2(0, -r), top_center + Vector2(r * 0.7, 0),
		top_center + Vector2(0, r), top_center + Vector2(-r * 0.7, 0),
	]), GOLD)


func _draw_first_person_hands(s: float) -> void:
	var skin := Color(0.92, 0.72, 0.58)
	for side in [-1.0, 1.0]:
		var hand := pos_player_hand + Vector2(side * 252 * s, 126 * s)
		_draw_ellipse(hand, Vector2(52, 34) * s, skin)
		for f in range(4):
			var finger := hand + Vector2(side * (28 - f * 16) * s, -26 * s)
			_draw_ellipse(finger, Vector2(10, 24) * s, skin)
			draw_circle(finger + Vector2(0, -22 * s), 4.5 * s, Color(0.80, 0.20, 0.35))
		draw_arc(hand + Vector2(side * 34 * s, 22 * s), 20 * s, 0, TAU, 28, GOLD, 4 * s, true)


func _draw_avatar(center: Vector2, r: float, kind: String) -> void:
	var skin := Color(0.94, 0.76, 0.64)
	var outfit := Color(0.45, 0.20, 0.60)
	var hair := Color(0.16, 0.10, 0.22)
	match kind:
		"left":
			skin = Color(0.82, 0.32, 0.28)
			outfit = Color(0.94, 0.92, 0.88)
			hair = Color(0.20, 0.12, 0.16)
		"right":
			skin = Color(0.62, 0.64, 0.70)
			outfit = Color(0.72, 0.16, 0.28)
			hair = Color(0.94, 0.94, 0.97)
		"dealer":
			skin = Color(0.96, 0.80, 0.68)
			outfit = Color(0.55, 0.22, 0.62)
			hair = Color(0.25, 0.14, 0.35)

	# Cabelo longo atrás (Cinza) / chifres (Vermelho) / orelhas de gato (banca)
	if kind == "right":
		_draw_ellipse(center + Vector2(0, r * 0.55), Vector2(r * 0.78, r * 1.25), hair)
	elif kind == "left":
		for side in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(side * r * 0.42, -r * 0.72),
				center + Vector2(side * r * 0.95, -r * 1.25),
				center + Vector2(side * r * 0.78, -r * 0.45),
			]), Color(0.65, 0.20, 0.22))
	elif kind == "dealer":
		for side in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(side * r * 0.30, -r * 0.78),
				center + Vector2(side * r * 0.72, -r * 1.30),
				center + Vector2(side * r * 0.82, -r * 0.55),
			]), hair)
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(side * r * 0.48, -r * 0.80),
				center + Vector2(side * r * 0.68, -r * 1.12),
				center + Vector2(side * r * 0.74, -r * 0.66),
			]), PINK)

	# Corpo/roupa
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-r * 0.95, r * 1.55), center + Vector2(-r * 0.55, r * 0.55),
		center + Vector2(r * 0.55, r * 0.55), center + Vector2(r * 0.95, r * 1.55),
	]), outfit)
	if kind == "left":
		# Camisa e gravata do terno branco
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(-r * 0.30, r * 0.58), center + Vector2(r * 0.30, r * 0.58),
			center + Vector2(0, r * 1.25),
		]), Color(0.30, 0.16, 0.42))
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(-r * 0.09, r * 0.62), center + Vector2(r * 0.09, r * 0.62),
			center + Vector2(r * 0.06, r * 1.15), center + Vector2(-r * 0.06, r * 1.15),
		]), Color(0.72, 0.16, 0.28))
	else:
		# Decote e colar dourado
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(-r * 0.32, r * 0.56), center + Vector2(r * 0.32, r * 0.56),
			center + Vector2(0, r * 1.05),
		]), skin)
		draw_arc(center + Vector2(0, r * 0.52), r * 0.34, 0.25, PI - 0.25, 24, GOLD, 3.5, true)

	# Cabeça e cabelo
	draw_circle(center, r * 0.62, skin)
	if kind == "dealer":
		_draw_ellipse(center + Vector2(0, -r * 0.50), Vector2(r * 0.66, r * 0.34), hair)
		for side in [-1.0, 1.0]:
			_draw_ellipse(center + Vector2(side * r * 0.60, r * 0.18),
					Vector2(r * 0.20, r * 0.52), hair)
	elif kind == "right":
		_draw_ellipse(center + Vector2(0, -r * 0.50), Vector2(r * 0.64, r * 0.34), hair)
	else:
		_draw_ellipse(center + Vector2(0, -r * 0.42), Vector2(r * 0.60, r * 0.34), hair)

	# Rosto simples
	if kind == "left":
		# Óculos escuros
		var glasses := Rect2(center + Vector2(-r * 0.52, -r * 0.16), Vector2(r * 1.04, r * 0.30))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.08, 0.06, 0.12)
		sb.set_corner_radius_all(int(r * 0.12))
		draw_style_box(sb, glasses)
	else:
		for side in [-1.0, 1.0]:
			draw_circle(center + Vector2(side * r * 0.24, -r * 0.02), r * 0.065,
					Color(0.14, 0.10, 0.20))
	draw_arc(center + Vector2(0, r * 0.16), r * 0.22, 0.35, PI - 0.35, 20,
			Color(0.45, 0.16, 0.24), 3.0, true)
	if kind != "left":
		for side in [-1.0, 1.0]:
			draw_circle(center + Vector2(side * r * 0.40, r * 0.16), r * 0.11,
					Color(0.95, 0.50, 0.60, 0.45))

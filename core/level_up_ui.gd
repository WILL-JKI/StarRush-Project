extends CanvasLayer
class_name LevelUpUI

## Tela de escolha de upgrade. Roda com PROCESS_MODE_ALWAYS e pausa a árvore;
## a arena decide quando abrir/consumir pending_level_ups e retomar.

signal choice_selected(upgrade_id: String)
signal restart_requested
signal reroll_requested
signal ban_requested(upgrade_id: String)

var _root: Control
var _title: Label
var _subtitle: Label
var _cards_box: HBoxContainer
var _offers: Array[Dictionary] = []
var _stacks: Dictionary = {}
var _rerolls_left: int = 0
var _bans_left: int = 0
var _footer_label: Label
var _reroll_button: Button
var is_open: bool = false


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("level_up_ui")
	_build_ui()
	_root.visible = false


func open_offers(
	offers: Array[Dictionary],
	stacks: Dictionary,
	level: int,
	pending_after: int,
	rerolls_left: int = 0,
	bans_left: int = 0
) -> void:
	_offers = offers.duplicate(true)
	_stacks = stacks.duplicate(true)
	_rerolls_left = rerolls_left
	_bans_left = bans_left
	is_open = true
	_title.text = "NÍVEL %d!" % level
	var im := get_node_or_null("/root/InputManager")
	var choose_hint := "D-pad/analógico + %s" % str(im.call("prompt", "ui_accept")) \
		if im != null and bool(im.call("is_gamepad_active")) else "teclas 1, 2 ou 3"
	_subtitle.text = "Escolha uma melhoria  •  %s%%s" % choose_hint % (
		"  •  +%d escolha(s) na fila" % pending_after if pending_after > 0 else ""
	)
	_rebuild_cards()
	_refresh_strategy_footer()
	_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Reroll/banimento trocam cartas sem fechar a escolha nem consumir outro nível.
func refresh_offers(offers: Array[Dictionary], rerolls_left: int, bans_left: int) -> void:
	if not is_open:
		return
	_offers = offers.duplicate(true)
	_rerolls_left = rerolls_left
	_bans_left = bans_left
	_rebuild_cards()
	_refresh_strategy_footer()


func close() -> void:
	is_open = false
	_offers.clear()
	_root.visible = false


func current_offers() -> Array[Dictionary]:
	return _offers.duplicate(true)


func rerolls_left() -> int:
	return _rerolls_left


func bans_left() -> int:
	return _bans_left


func request_reroll() -> bool:
	if not is_open or _rerolls_left <= 0:
		return false
	reroll_requested.emit()
	return true


func request_ban(index: int) -> bool:
	if not is_open or _bans_left <= 0 or index < 0 or index >= _offers.size():
		return false
	ban_requested.emit(str(_offers[index].get("id", "")))
	return true


func choose_index(index: int) -> bool:
	if not is_open or index < 0 or index >= _offers.size():
		return false
	var upgrade_id := str(_offers[index].get("id", ""))
	is_open = false
	_root.visible = false
	choice_selected.emit(upgrade_id)
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("reroll_cards"):
		if request_reroll():
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ban_card"):
		# Shift/LT bane a carta focada (navegação por gamepad/teclado).
		var focused := get_viewport().gui_get_focus_owner()
		var index := _focused_card_index(focused)
		if index >= 0 and request_ban(index):
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		var index := -1
		match event.keycode:
			KEY_1, KEY_KP_1:
				index = 0
			KEY_2, KEY_KP_2:
				index = 1
			KEY_3, KEY_KP_3:
				index = 2
		if index >= 0:
			if Input.is_action_pressed("ban_card"):
				request_ban(index)
			else:
				choose_index(index)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("restart_encounter"):
		restart_requested.emit()
		get_viewport().set_input_as_handled()


func _focused_card_index(focused: Control) -> int:
	if focused == null:
		return -1
	var cards := _cards_box.get_children()
	for i in range(cards.size()):
		if focused == cards[i] or (cards[i] as Node).is_ancestor_of(focused):
			return i
	return -1


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "LevelUpRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.015, 0.025, 0.05, 0.72)
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	center.add_child(vbox)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 42)
	_title.add_theme_color_override("font_color", Color(0.55, 0.95, 1.0))
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	vbox.add_child(_title)

	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 16)
	_subtitle.add_theme_color_override("font_color", Color(0.88, 0.94, 1.0))
	vbox.add_child(_subtitle)

	_cards_box = HBoxContainer.new()
	_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_box.add_theme_constant_override("separation", 16)
	vbox.add_child(_cards_box)

	_footer_label = Label.new()
	_footer_label.name = "StrategyFooter"
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_label.add_theme_font_size_override("font_size", 14)
	_footer_label.add_theme_color_override("font_color", Color(0.82, 0.92, 1.0))
	vbox.add_child(_footer_label)

	_reroll_button = Button.new()
	_reroll_button.name = "RerollButton"
	_reroll_button.custom_minimum_size = Vector2(300, 38)
	_reroll_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_reroll_button.pressed.connect(request_reroll)
	vbox.add_child(_reroll_button)


func _refresh_strategy_footer() -> void:
	if _footer_label == null or _reroll_button == null:
		return
	if _rerolls_left <= 0 and _bans_left <= 0:
		_footer_label.text = "Mesa de Estratégia: sem rerolls/banimentos nesta run."
		_reroll_button.visible = false
		return
	var im := get_node_or_null("/root/InputManager")
	var reroll_prompt := str(im.call("prompt", "reroll_cards")) if im != null else "[Q]"
	var ban_prompt := str(im.call("prompt", "ban_card")) if im != null else "[Shift]"
	_footer_label.text = "Mesa de Estratégia: %d reroll(s) %s  •  %d banimento(s) %s na carta focada" % [
		_rerolls_left, reroll_prompt, _bans_left, ban_prompt,
	]
	_reroll_button.visible = _rerolls_left > 0
	var im2 := get_node_or_null("/root/InputManager")
	_reroll_button.text = "Reroll das cartas %s (%d restante(s))" % [
		str(im2.call("prompt", "reroll_cards")) if im2 != null else "[Q]", _rerolls_left]
	_reroll_button.disabled = _rerolls_left <= 0


func _rebuild_cards() -> void:
	for child in _cards_box.get_children():
		child.queue_free()
	for i in range(_offers.size()):
		var offer := _offers[i]
		var button := Button.new()
		button.custom_minimum_size = Vector2(258, 392)
		button.focus_mode = Control.FOCUS_ALL
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var rarity := str(offer.get("rarity", "comum"))
		var color := _rarity_color(rarity)
		button.add_theme_stylebox_override("normal", _card_style(Color(0.07, 0.10, 0.16, 0.96), color, 2))
		button.add_theme_stylebox_override("hover", _card_style(Color(0.11, 0.16, 0.25, 0.98), color.lightened(0.25), 3))
		button.add_theme_stylebox_override("pressed", _card_style(Color(0.14, 0.22, 0.32, 1.0), color.lightened(0.4), 3))
		button.add_theme_stylebox_override("focus", _card_style(Color(0.11, 0.16, 0.25, 0.98), Color.WHITE, 3))
		var index := i
		button.pressed.connect(func(): choose_index(index))
		_cards_box.add_child(button)

		var margin := MarginContainer.new()
		margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 16)
		margin.add_theme_constant_override("margin_top", 14)
		margin.add_theme_constant_override("margin_right", 16)
		margin.add_theme_constant_override("margin_bottom", 14)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(margin)

		var card_vbox := VBoxContainer.new()
		card_vbox.add_theme_constant_override("separation", 7)
		card_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(card_vbox)

		var key_label := Label.new()
		key_label.text = "[ %d ]" % (i + 1)
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_label.add_theme_font_size_override("font_size", 15)
		key_label.add_theme_color_override("font_color", color.lightened(0.25))
		card_vbox.add_child(key_label)

		var name_label := Label.new()
		name_label.text = str(offer.get("name", "Upgrade"))
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.add_theme_font_size_override("font_size", 21)
		name_label.add_theme_color_override("font_color", Color.WHITE)
		card_vbox.add_child(name_label)

		var meta_label := Label.new()
		var current := int(_stacks.get(str(offer.get("id", "")), 0))
		var max_stacks := int(offer.get("max_stacks", 1))
		var requirement := str(offer.get("requirement_text", ""))
		meta_label.text = "%s • %s\nNível atual: %d/%s%s" % [
			rarity.capitalize(),
			str(offer.get("category", "status")).capitalize(),
			current,
			"∞" if max_stacks >= 999 else str(max_stacks),
			"\n" + requirement if not requirement.is_empty() else "",
		]
		meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		meta_label.add_theme_font_size_override("font_size", 13)
		meta_label.add_theme_color_override("font_color", color.lightened(0.2))
		card_vbox.add_child(meta_label)

		var desc_label := Label.new()
		desc_label.text = str(offer.get("description", ""))
		desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_label.add_theme_font_size_override("font_size", 15)
		desc_label.add_theme_color_override("font_color", Color(0.90, 0.95, 1.0))
		card_vbox.add_child(desc_label)

		var tags: Array = offer.get("tags", [])
		var tag_texts: Array[String] = []
		for tag in tags:
			tag_texts.append("#" + str(tag))
		var tags_label := Label.new()
		tags_label.text = " ".join(tag_texts)
		tags_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tags_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tags_label.add_theme_font_size_override("font_size", 12)
		tags_label.add_theme_color_override("font_color", Color(0.62, 0.86, 1.0))
		card_vbox.add_child(tags_label)

		var hint := str(offer.get("synergy_hint", ""))
		if not hint.is_empty():
			var hint_label := Label.new()
			hint_label.text = "★ " + hint
			hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hint_label.add_theme_font_size_override("font_size", 13)
			hint_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.35))
			card_vbox.add_child(hint_label)

		for label_node in card_vbox.get_children():
			if label_node is Label:
				(label_node as Label).custom_minimum_size.x = 0.0
				(label_node as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
				(label_node as Label).clip_text = false
		if _bans_left > 0:
			var ban_button := Button.new()
			ban_button.name = "BanButton_%d" % i
			var im3 := get_node_or_null("/root/InputManager")
			ban_button.text = "Banir carta %s" % (str(im3.call("prompt", "ban_card")) if im3 != null else "[Shift]")
			ban_button.custom_minimum_size = Vector2(0, 34)
			ban_button.mouse_filter = Control.MOUSE_FILTER_STOP
			var ban_index := i
			ban_button.pressed.connect(func(): request_ban(ban_index))
			card_vbox.add_child(ban_button)
		if i == 0:
			button.call_deferred("grab_focus")
	# Cadeia de foco explícita: esquerda/direita entre cartas, baixo = reroll.
	var card_buttons := _cards_box.get_children()
	for i in range(card_buttons.size()):
		var card := card_buttons[i] as Control
		if i > 0:
			card.focus_neighbor_left = card.get_path_to(card_buttons[i - 1] as Control)
		if i < card_buttons.size() - 1:
			card.focus_neighbor_right = card.get_path_to(card_buttons[i + 1] as Control)
		if _reroll_button != null:
			card.focus_neighbor_bottom = card.get_path_to(_reroll_button)


func _card_style(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(14)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 4)
	return style


func _rarity_color(rarity: String) -> Color:
	match rarity:
		"incomum":
			return Color(0.35, 0.95, 0.45)
		"raro":
			return Color(0.35, 0.75, 1.0)
		"épico":
			return Color(0.78, 0.45, 1.0)
		"especial":
			return Color(1.0, 0.80, 0.25)
		_:
			return Color(0.75, 0.82, 0.92)

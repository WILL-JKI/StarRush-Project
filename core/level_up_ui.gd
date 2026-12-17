extends CanvasLayer
class_name LevelUpUI

## Tela de escolha de upgrade. Roda com PROCESS_MODE_ALWAYS e pausa a árvore;
## a arena decide quando abrir/consumir pending_level_ups e retomar.

signal choice_selected(upgrade_id: String)
signal restart_requested

var _root: Control
var _title: Label
var _subtitle: Label
var _cards_box: HBoxContainer
var _offers: Array[Dictionary] = []
var _stacks: Dictionary = {}
var is_open: bool = false


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("level_up_ui")
	_build_ui()
	_root.visible = false


func open_offers(offers: Array[Dictionary], stacks: Dictionary, level: int, pending_after: int) -> void:
	_offers = offers.duplicate(true)
	_stacks = stacks.duplicate(true)
	is_open = true
	_title.text = "NÍVEL %d!" % level
	_subtitle.text = "Escolha uma melhoria  •  teclas 1, 2 ou 3%s" % (
		"  •  +%d escolha(s) na fila" % pending_after if pending_after > 0 else ""
	)
	_rebuild_cards()
	_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	is_open = false
	_offers.clear()
	_root.visible = false


func current_offers() -> Array[Dictionary]:
	return _offers.duplicate(true)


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
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1, KEY_KP_1:
				choose_index(0)
				get_viewport().set_input_as_handled()
			KEY_2, KEY_KP_2:
				choose_index(1)
				get_viewport().set_input_as_handled()
			KEY_3, KEY_KP_3:
				choose_index(2)
				get_viewport().set_input_as_handled()
	if event.is_action_pressed("restart_encounter"):
		restart_requested.emit()
		get_viewport().set_input_as_handled()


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


func _rebuild_cards() -> void:
	for child in _cards_box.get_children():
		child.queue_free()
	for i in range(_offers.size()):
		var offer := _offers[i]
		var button := Button.new()
		button.custom_minimum_size = Vector2(250, 285)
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
		card_vbox.add_theme_constant_override("separation", 9)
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
		name_label.add_theme_font_size_override("font_size", 23)
		name_label.add_theme_color_override("font_color", Color.WHITE)
		card_vbox.add_child(name_label)

		var meta_label := Label.new()
		var current := int(_stacks.get(str(offer.get("id", "")), 0))
		var max_stacks := int(offer.get("max_stacks", 1))
		meta_label.text = "%s • %s\nNível atual: %d/%s" % [
			rarity.capitalize(),
			str(offer.get("category", "status")).capitalize(),
			current,
			"∞" if max_stacks >= 999 else str(max_stacks),
		]
		meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		meta_label.add_theme_font_size_override("font_size", 13)
		meta_label.add_theme_color_override("font_color", color.lightened(0.2))
		card_vbox.add_child(meta_label)

		var desc_label := Label.new()
		desc_label.text = str(offer.get("description", ""))
		desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_label.add_theme_font_size_override("font_size", 16)
		desc_label.add_theme_color_override("font_color", Color(0.90, 0.95, 1.0))
		card_vbox.add_child(desc_label)
		if i == 0:
			button.call_deferred("grab_focus")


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

extends CanvasLayer
class_name AmuletChoiceUI

## Escolha de amuleto (etapa 37): 1 entre 3 ou recusar por moedas/XP.
## Com slots cheios, escolher uma carta abre a substituição de um
## amuleto atual (sem soft-lock: sempre dá para voltar/recusar).
## PROCESS_MODE_ALWAYS + árvore pausada pela arena, como o level-up.

signal choice_selected(amulet_id: String, replace_id: String)
signal refused

const AmuletCatalogScript := preload("res://core/amulet_catalog.gd")

var is_open: bool = false
var _root: Control
var _title: Label
var _subtitle: Label
var _slots_label: Label
var _cards_box: HBoxContainer
var _replace_box: HBoxContainer
var _refuse_button: Button
var _offers: Array[Dictionary] = []
var _owned: Array = []
var _pending_amulet_id: String = ""
var _source: String = ""
var _refusal: Dictionary = {}


func _ready() -> void:
	layer = 61
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("amulet_choice_ui")
	_build_ui()
	_root.visible = false


func _locale() -> String:
	var localization := get_node_or_null("/root/Localization")
	if localization != null:
		return "en" if str(localization.get("locale")) == "en" else "pt"
	return "en" if TranslationServer.get_locale().begins_with("en") else "pt"


func _t(pt: String, en: String) -> String:
	return en if _locale() == "en" else pt


func open_offers(offers: Array[Dictionary], owned: Array, source: String, refusal: Dictionary) -> void:
	_offers = offers.duplicate(true)
	_owned = owned.duplicate()
	_source = source
	_refusal = refusal.duplicate(true)
	_pending_amulet_id = ""
	is_open = true
	_rebuild()
	_root.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var first := _cards_box.get_child(0) as Button if _cards_box.get_child_count() > 0 else null
	if first != null:
		first.grab_focus.call_deferred()


func close() -> void:
	is_open = false
	_offers.clear()
	_pending_amulet_id = ""
	if _root != null:
		_root.visible = false


func current_offers() -> Array[Dictionary]:
	return _offers.duplicate(true)


func pending_amulet_id() -> String:
	return _pending_amulet_id


func choose_index(index: int) -> bool:
	if not is_open or index < 0 or index >= _offers.size():
		return false
	var amulet_id := str(_offers[index].get("id", ""))
	if _owned.size() >= AmuletCatalogScript.MAX_SLOTS:
		_pending_amulet_id = amulet_id
		_rebuild()
		var first := _replace_box.get_child(0) as Button if _replace_box.get_child_count() > 0 else null
		if first != null:
			first.grab_focus.call_deferred()
		return true
	_finish_choice(amulet_id, "")
	return true


func choose_replace(replace_id: String) -> bool:
	if not is_open or _pending_amulet_id.is_empty() or not _owned.has(replace_id):
		return false
	_finish_choice(_pending_amulet_id, replace_id)
	return true


func cancel_replace() -> bool:
	if not is_open or _pending_amulet_id.is_empty():
		return false
	_pending_amulet_id = ""
	_rebuild()
	return true


func refuse() -> bool:
	if not is_open:
		return false
	is_open = false
	_root.visible = false
	refused.emit()
	return true


func _finish_choice(amulet_id: String, replace_id: String) -> void:
	is_open = false
	_root.visible = false
	choice_selected.emit(amulet_id, replace_id)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1, KEY_KP_1: choose_index(0)
			KEY_2, KEY_KP_2: choose_index(1)
			KEY_3, KEY_KP_3: choose_index(2)
			KEY_4, KEY_KP_4: refuse()
			KEY_ESCAPE:
				if not cancel_replace():
					refuse()
			_: return
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "AmuletChoiceRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.015, 0.045, 0.78)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	center.add_child(vbox)
	_title = _label(38, Color(1.0, 0.84, 0.45))
	vbox.add_child(_title)
	_subtitle = _label(15, Color(0.90, 0.94, 1.0))
	vbox.add_child(_subtitle)
	_slots_label = _label(14, Color(0.78, 0.90, 1.0))
	vbox.add_child(_slots_label)
	_cards_box = HBoxContainer.new()
	_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_box.add_theme_constant_override("separation", 14)
	vbox.add_child(_cards_box)
	_replace_box = HBoxContainer.new()
	_replace_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_replace_box.add_theme_constant_override("separation", 10)
	vbox.add_child(_replace_box)
	_refuse_button = Button.new()
	_refuse_button.name = "AmuletRefuseButton"
	_refuse_button.custom_minimum_size = Vector2(430, 42)
	_refuse_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_refuse_button.pressed.connect(refuse)
	vbox.add_child(_refuse_button)


func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label


func _rebuild() -> void:
	var locale := _locale()
	_title.text = _t("◇ ALTAR DE AMULETOS", "◇ AMULET ALTAR")
	var im := get_node_or_null("/root/InputManager")
	var hint := _t("teclas 1, 2 ou 3 • 4 recusa", "keys 1, 2 or 3 • 4 refuses")
	if im != null and bool(im.call("is_gamepad_active")):
		hint = _t("D-pad/analógico + %s", "D-pad/stick + %s") % str(im.call("prompt", "ui_accept"))
	if _pending_amulet_id.is_empty():
		_subtitle.text = _t("Escolha 1 amuleto — todo benefício cobra um custo  •  %s", "Choose 1 amulet — every benefit charges a cost  •  %s") % hint
	else:
		var pending := AmuletCatalogScript.get_amulet(_pending_amulet_id)
		_subtitle.text = _t("Slots cheios: substituir qual amuleto por %s?", "Slots full: replace which amulet with %s?") % AmuletCatalogScript.localized(pending, "name", locale)
	var owned_names: Array[String] = []
	for amulet_id in _owned:
		var amulet := AmuletCatalogScript.get_amulet(str(amulet_id))
		owned_names.append("%s %s" % [str(amulet.get("icon", "◇")), AmuletCatalogScript.localized(amulet, "name", locale)])
	_slots_label.text = _t("Slots %d/3%s", "Slots %d/3%s") % [_owned.size(), (" • " + " • ".join(owned_names)) if not owned_names.is_empty() else ""]
	for child in _cards_box.get_children():
		child.queue_free()
	for i in range(_offers.size()):
		_cards_box.add_child(_make_card(i, locale))
	for child in _replace_box.get_children():
		child.queue_free()
	_replace_box.visible = not _pending_amulet_id.is_empty()
	if not _pending_amulet_id.is_empty():
		for amulet_id in _owned:
			var amulet := AmuletCatalogScript.get_amulet(str(amulet_id))
			var btn := Button.new()
			btn.name = "Replace_" + str(amulet_id)
			btn.custom_minimum_size = Vector2(250, 46)
			btn.text = _t("Substituir %s %s", "Replace %s %s") % [str(amulet.get("icon", "◇")), AmuletCatalogScript.localized(amulet, "name", locale)]
			btn.pressed.connect(func() -> void: choose_replace(str(amulet_id)))
			_replace_box.add_child(btn)
		var back := Button.new()
		back.name = "ReplaceBack"
		back.custom_minimum_size = Vector2(150, 46)
		back.text = _t("Voltar", "Back")
		back.pressed.connect(cancel_replace)
		_replace_box.add_child(back)
	_refuse_button.text = _t("Recusar: +%d moedas e +%d XP  [4]", "Refuse: +%d coins and +%d XP  [4]") % [int(_refusal.get("coins", 0)), int(_refusal.get("xp", 0))]


func _make_card(index: int, locale: String) -> Button:
	var amulet := _offers[index]
	var color: Color = amulet.get("color", Color.WHITE)
	var card := Button.new()
	card.name = "AmuletCard%d" % index
	card.custom_minimum_size = Vector2(330, 285)
	card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_theme_font_size_override("font_size", 15)
	card.add_theme_color_override("font_color", Color(0.94, 0.97, 1.0))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.055, 0.10, 0.97)
	style.border_color = color
	style.set_border_width_all(3)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(14)
	card.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.09, 0.10, 0.17, 0.99)
	hover.set_border_width_all(4)
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("focus", hover)
	card.text = "[%d] %s %s\n%s\n\n✓ %s\n\n✗ %s\n\n%s" % [
		index + 1, str(amulet.get("icon", "◇")),
		AmuletCatalogScript.localized(amulet, "name", locale),
		AmuletCatalogScript.rarity_label(str(amulet.get("rarity", "")), locale).to_upper(),
		AmuletCatalogScript.localized(amulet, "benefit", locale),
		AmuletCatalogScript.localized(amulet, "cost", locale),
		AmuletCatalogScript.localized(amulet, "synergies", locale),
	]
	card.pressed.connect(func() -> void: choose_index(index))
	return card

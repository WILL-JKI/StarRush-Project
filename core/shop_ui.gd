extends PanelContainer
class_name ShopUI

## Loja fora da run (itens 7 e 17): Personagens/Armas/Habilidades/Opções,
## saldo permanente, compra com confirmação em dois cliques e feedback de
## saldo insuficiente/requisito. Personagem comprado pode ser equipado aqui;
## habilidade comprada entra no pool do level up; expert liga/desliga aqui
## ou no painel de terrenos; troca de boss é escolhida no painel de terrenos
## (só em terreno concluído).
##
## A UI não guarda estado de jogo: tudo lê/grava no autoload MetaProgression.

signal closed

const ShopCatalogScript := preload("res://core/shop_catalog.gd")
const TerrainCatalog := preload("res://arenas/terrain_catalog.gd")
const WeaponCatalogScript := preload("res://core/weapon_catalog.gd")

var _header_label: Label
var _feedback_label: Label
var _items_box: VBoxContainer
var _tab_buttons: Dictionary = {}
var _current_category: String = "personagens"
var _confirm_item_id: String = ""


func _ready() -> void:
	name = "ShopPanel"
	anchor_left = 0.5
	anchor_top = 0.5
	anchor_right = 0.5
	anchor_bottom = 0.5
	offset_left = -380.0
	offset_top = -300.0
	offset_right = 380.0
	offset_bottom = 300.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.14, 0.98)
	style.border_color = Color(0.45, 0.75, 1.0, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(16.0)
	add_theme_stylebox_override("panel", style)
	_build()
	visible = false
	var meta := _get_meta()
	if meta != null and meta.has_signal("meta_changed"):
		meta.meta_changed.connect(_refresh)


func open_shop() -> void:
	_confirm_item_id = ""
	visible = true
	_refresh()
	_focus_first.call_deferred()


func close_shop() -> void:
	visible = false
	_confirm_item_id = ""
	closed.emit()


func _get_meta() -> Node:
	return get_node_or_null("/root/MetaProgression")


func _build() -> void:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	add_child(vbox)

	var title := Label.new()
	title.text = "LOJA — FORA DA RUN"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	vbox.add_child(title)

	_header_label = Label.new()
	_header_label.name = "ShopHeader"
	_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_header_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_header_label)

	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 8)
	vbox.add_child(tabs)
	var group := ButtonGroup.new()
	for category in ShopCatalogScript.CATEGORIES:
		var category_id := str(category.get("id", ""))
		var btn := Button.new()
		btn.name = "ShopTab_" + category_id
		btn.text = str(category.get("name", category_id))
		btn.toggle_mode = true
		btn.button_group = group
		btn.custom_minimum_size = Vector2(158, 36)
		btn.pressed.connect(_on_tab_pressed.bind(category_id))
		tabs.add_child(btn)
		_tab_buttons[category_id] = btn

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(720, 380)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	_items_box = VBoxContainer.new()
	_items_box.name = "ShopItems"
	_items_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_items_box)

	_feedback_label = Label.new()
	_feedback_label.name = "ShopFeedback"
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_feedback_label)

	var close_btn := Button.new()
	close_btn.name = "ShopClose"
	close_btn.text = "Fechar loja"
	close_btn.pressed.connect(close_shop)
	vbox.add_child(close_btn)


func _on_tab_pressed(category_id: String) -> void:
	_current_category = category_id
	_confirm_item_id = ""
	_refresh()


func _refresh() -> void:
	if _header_label == null:
		return
	var meta := _get_meta()
	if meta == null:
		_header_label.text = "MetaProgression indisponível."
		return
	var character: Dictionary = meta.call("get_selected_character")
	var weapon: Dictionary = meta.call("get_selected_weapon")
	var stats: Dictionary = meta.get("stats")
	_header_label.text = "Saldo: %d moedas  •  %s + %s  •  Expert: %s  •  Runs %d (V %d / D %d)" % [
		int(meta.get("coins")),
		str(character.get("name", "")),
		str(weapon.get("name", "")),
		"ON" if bool(meta.get("expert_enabled")) else "off",
		int(stats.get("runs", 0)), int(stats.get("victories", 0)), int(stats.get("defeats", 0)),
	]
	for category_id in _tab_buttons:
		(_tab_buttons[category_id] as Button).set_pressed_no_signal(category_id == _current_category)
	var close_btn := find_child("ShopClose", true, false) as Button
	var im := get_node_or_null("/root/InputManager")
	if close_btn != null and im != null:
		close_btn.text = "Fechar loja %s" % str(im.call("prompt", "ui_cancel"))
	for child in _items_box.get_children():
		child.queue_free()
	if _current_category == "personagens":
		_add_character_rows(meta)
	elif _current_category == "armas":
		_add_weapon_rows(meta)
	for item in ShopCatalogScript.items_in_category(_current_category):
		if _current_category in ["personagens", "armas"]:
			continue # compra mesclada na linha própria (sem duplicar)
		_add_item_row(meta, item)
	if visible:
		_focus_first.call_deferred()


func _add_character_rows(meta: Node) -> void:
	for character in ShopCatalogScript.get_characters():
		var character_id := str(character.get("id", ""))
		var unlocked := bool(meta.call("is_character_unlocked", character_id))
		var selected := str(meta.get("selected_character_id")) == character_id
		var equipped_weapon: Dictionary = meta.call("get_selected_weapon", character_id)
		var recommended := WeaponCatalogScript.get_weapon(str(character.get("recommended_weapon_id", "bolt")))
		var row := _make_row(
			"%s%s" % [str(character.get("name", character_id)), "  ★ SELECIONADO" if selected else ""],
			"%s\n%s\nArma equipada: %s • recomendada: %s" % [
				str(character.get("description", "")), str(character.get("passive", "")),
				str(equipped_weapon.get("name", "")), str(recommended.get("name", "")),
			]
		)
		var btn := Button.new()
		btn.name = "EquipCharacter_" + character_id
		btn.custom_minimum_size = Vector2(190, 44)
		if selected:
			btn.text = "Selecionado"
			btn.disabled = true
		elif unlocked:
			btn.text = "Selecionar"
			btn.pressed.connect(func():
				var audio := get_node_or_null("/root/AudioManager")
				if audio != null:
					audio.call("play_sfx", "choice")
				meta.call("select_character", character_id)
				_feedback_label.text = "%s selecionado para a próxima run." % str(character.get("name", character_id))
				_refresh()
			)
		else:
			# QA item 15: compra na própria linha (antes duplicava Yuna/Bram
			# como "Bloqueado" + item de compra separado abaixo).
			var item := ShopCatalogScript.get_item("character_" + character_id)
			var price := int(item.get("price", 0))
			var requires := str(item.get("requires_completed_terrain", ""))
			var requirement_met := requires.is_empty() or bool(meta.call("is_terrain_completed", requires))
			if item.is_empty() or not requirement_met:
				btn.text = "Requisito: concluir %s" % str(TerrainCatalog.get_terrain(requires).get("display_name", requires)) if not requires.is_empty() else "Bloqueado"
				btn.disabled = true
			elif _confirm_item_id == str(item.get("id", "")):
				btn.text = "Confirmar: %d moedas" % price
				btn.pressed.connect(_on_buy_pressed.bind(str(item.get("id", ""))))
			else:
				btn.text = "Comprar: %d moedas" % price
				btn.pressed.connect(_on_buy_pressed.bind(str(item.get("id", ""))))
		(row.get_meta("hbox") as HBoxContainer).add_child(btn)
		_items_box.add_child(row)



func _add_weapon_rows(meta: Node) -> void:
	var character: Dictionary = meta.call("get_selected_character")
	var character_id := str(character.get("id", "tsuba"))
	for weapon in WeaponCatalogScript.get_all():
		var weapon_id := str(weapon.get("id", ""))
		var unlocked := bool(meta.call("is_weapon_unlocked", weapon_id))
		var selected := str(meta.call("selected_weapon_id", character_id)) == weapon_id
		var recommended := str(character.get("recommended_weapon_id", "")) == weapon_id
		var desc := "%s\n%s\n%s%s" % [
			str(weapon.get("description", "")),
			WeaponCatalogScript.summary_text(weapon),
			str(weapon.get("tip", "")),
			"\n★ Recomendada para %s." % str(character.get("name", "")) if recommended else "",
		]
		var row := _make_row(
			"%s %s — %s%s" % [
				str(weapon.get("icon", "◆")), str(weapon.get("name", weapon_id)),
				str(weapon.get("style", "")), "  ★ EQUIPADA" if selected else "",
			],
			desc
		)
		var btn := Button.new()
		btn.name = "EquipWeapon_" + weapon_id
		btn.custom_minimum_size = Vector2(190, 44)
		if selected:
			btn.text = "Equipada em %s" % str(character.get("name", ""))
			btn.disabled = true
		elif unlocked:
			btn.text = "Equipar em %s" % str(character.get("name", ""))
			btn.pressed.connect(func():
				var audio := get_node_or_null("/root/AudioManager")
				if audio != null:
					audio.call("play_sfx", "choice")
				meta.call("select_weapon", weapon_id, character_id)
				_feedback_label.text = "%s equipada em %s (seleção salva por personagem)." % [
					str(weapon.get("name", weapon_id)), str(character.get("name", "")),
				]
				_refresh()
			)
		else:
			var item := ShopCatalogScript.get_item("weapon_" + weapon_id)
			var price := int(item.get("price", weapon.get("price", 0)))
			var requires := str(item.get("requires_completed_terrain", ""))
			var requirement_met := requires.is_empty() or bool(meta.call("is_terrain_completed", requires))
			if item.is_empty() or not requirement_met:
				btn.text = "Requisito: concluir %s" % str(TerrainCatalog.get_terrain(requires).get("display_name", requires)) if not requires.is_empty() else "Bloqueada"
				btn.disabled = true
			elif _confirm_item_id == str(item.get("id", "")):
				btn.text = "Confirmar: %d moedas" % price
				btn.pressed.connect(_on_buy_pressed.bind(str(item.get("id", ""))))
			else:
				btn.text = "Comprar: %d moedas" % price
				btn.pressed.connect(_on_buy_pressed.bind(str(item.get("id", ""))))
		(row.get_meta("hbox") as HBoxContainer).add_child(btn)
		_items_box.add_child(row)


func _add_item_row(meta: Node, item: Dictionary) -> void:
	var item_id := str(item.get("id", ""))
	var price := int(item.get("price", 0))
	var owned := bool(meta.call("has_purchase", item_id))
	var requires := str(item.get("requires_completed_terrain", ""))
	var requirement_met := requires.is_empty() or bool(meta.call("is_terrain_completed", requires))
	var desc := str(item.get("description", ""))
	if not requirement_met:
		desc += "\nRequisito: concluir %s." % str(TerrainCatalog.get_terrain(requires).get("display_name", requires))
	var row := _make_row(str(item.get("name", item_id)), desc)
	var btn := Button.new()
	btn.name = "BuyItem_" + item_id
	btn.custom_minimum_size = Vector2(190, 44)
	if owned:
		if item_id == "option_expert_mode":
			btn.text = "Expert: %s (alternar)" % ("ON" if bool(meta.get("expert_enabled")) else "OFF")
			btn.pressed.connect(func():
				meta.call("set_expert_enabled", not bool(meta.get("expert_enabled")))
				_feedback_label.text = "Modo Expert %s." % ("ligado: horda/boss mais fortes, +50% moedas" if bool(meta.get("expert_enabled")) else "desligado")
				_refresh()
			)
		elif item_id == "option_boss_swap":
			btn.text = "Comprado ✓"
			btn.disabled = true
			_feedback_label.text = "Troca de Boss: escolha o boss alternativo no painel de terrenos (terreno concluído)."
		else:
			btn.text = "Comprado ✓"
			btn.disabled = true
	elif not requirement_met:
		btn.text = "Requisito pendente"
		btn.disabled = true
	elif _confirm_item_id == item_id:
		btn.text = "Confirmar: %d moedas" % price
		btn.pressed.connect(_on_buy_pressed.bind(item_id))
	else:
		btn.text = "Comprar: %d moedas" % price
		btn.pressed.connect(_on_buy_pressed.bind(item_id))
	(row.get_meta("hbox") as HBoxContainer).add_child(btn)
	_items_box.add_child(row)


func _make_row(title_text: String, desc_text: String) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.15, 0.22, 1.0)
	style.border_color = Color(0.35, 0.5, 0.75, 0.8)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10.0)
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	panel.set_meta("hbox", row)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title := Label.new()
	title.text = title_text
	title.add_theme_font_size_override("font_size", 15)
	texts.add_child(title)
	var desc := Label.new()
	desc.text = desc_text
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 12)
	texts.add_child(desc)
	row.add_child(texts)
	return panel


func _on_buy_pressed(item_id: String) -> void:
	var meta := _get_meta()
	if meta == null:
		return
	if _confirm_item_id != item_id:
		_confirm_item_id = item_id
		var item := ShopCatalogScript.get_item(item_id)
		_feedback_label.text = "Comprar %s por %d moedas? Clique em Confirmar." % [
			str(item.get("name", item_id)), int(item.get("price", 0)),
		]
		_refresh()
		return
	_confirm_item_id = ""
	var outcome: Dictionary = meta.call("buy_item", item_id)
	if bool(outcome.get("ok", false)):
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null:
			audio.call("play_sfx", "purchase")
		var item := ShopCatalogScript.get_item(item_id)
		_feedback_label.text = "%s comprado! Saldo: %d moedas.%s" % [
			str(item.get("name", item_id)), int(meta.get("coins")),
			" Equipada no personagem atual." if not str(item.get("weapon_id", "")).is_empty() else "",
		]
	else:
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null:
			audio.call("play_sfx", "ui_click", 0.72)
		match str(outcome.get("reason", "")):
			"insufficient_coins":
				_feedback_label.text = "Moedas insuficientes: custa %d, saldo %d. Vença runs (derrota também paga parcial)." % [
					int(outcome.get("price", 0)), int(meta.get("coins")),
				]
			"requirement":
				_feedback_label.text = "Requisito pendente: conclua %s primeiro." % str(
					TerrainCatalog.get_terrain(str(outcome.get("requires_terrain_id", ""))).get("display_name", "")
				)
			"already_owned":
				_feedback_label.text = "Você já tem esse item."
			_:
				_feedback_label.text = "Não foi possível comprar."
	_refresh()


## Navegação por gamepad/teclado: foco inicial na aba atual e refoco após
## reconstruir itens (compra/equipar), para nunca ficar sem foco na loja.
func _focus_first() -> void:
	if not visible:
		return
	var owner := get_viewport().gui_get_focus_owner()
	if owner != null and is_ancestor_of(owner) and owner.visible:
		return
	var tab: Button = _tab_buttons.get(_current_category)
	if tab != null:
		tab.grab_focus()

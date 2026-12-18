extends PanelContainer
class_name CodexUI

## Códice/conquistas/estatísticas/histórico no hub (item 13).
## Painel grande e rolável, pensado para 1280x720, mouse e teclado:
## abas são botões focáveis, [1-9] troca de aba com o painel aberto e
## [Esc] fecha pelo hub. Dados vêm do MetaProgression + catálogos.

const AchievementCatalogScript := preload("res://core/achievement_catalog.gd")
const CodexCatalogScript := preload("res://core/codex_catalog.gd")

const TABS := [
	{"id": "achievements", "label": "★ Conquistas"},
	{"id": "stats", "label": "Estatísticas"},
	{"id": "history", "label": "Histórico"},
	{"id": "bosses", "label": "Bosses"},
	{"id": "enemies", "label": "Inimigos"},
	{"id": "abilities", "label": "Habilidades"},
	{"id": "terrains", "label": "Terrenos"},
	{"id": "characters", "label": "Personagens"},
	{"id": "weapons", "label": "Armas"},
	{"id": "items", "label": "Itens"},
	{"id": "amulets", "label": "Amuletos"},
]

var _meta: Node
var _current_tab: String = "achievements"
var _title_label: Label
var _subtitle_label: Label
var _content: VBoxContainer
var _tab_buttons: Dictionary = {}


func _ready() -> void:
	name = "CodexPanel"
	visible = false
	anchor_left = 0.5
	anchor_top = 0.5
	anchor_right = 0.5
	anchor_bottom = 0.5
	offset_left = -500.0
	offset_top = -330.0
	offset_right = 500.0
	offset_bottom = 330.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.055, 0.10, 0.98)
	style.border_color = Color(0.95, 0.72, 0.28)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(16)
	add_theme_stylebox_override("panel", style)
	_build()
	_meta = get_node_or_null("/root/MetaProgression")
	if _meta != null and _meta.has_signal("meta_changed"):
		_meta.meta_changed.connect(_on_meta_changed)


func _build() -> void:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	add_child(vbox)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vbox.add_child(header)
	_title_label = Label.new()
	_title_label.text = "CÓDICE DE STARRUSH"
	_title_label.add_theme_font_size_override("font_size", 24)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.42))
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_label)
	var close_btn := Button.new()
	close_btn.name = "CodexClose"
	close_btn.text = "Fechar"
	close_btn.pressed.connect(close)
	header.add_child(close_btn)
	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 14)
	_subtitle_label.add_theme_color_override("font_color", Color(0.82, 0.90, 1.0))
	vbox.add_child(_subtitle_label)
	# Duas fileiras de abas: progresso primeiro, códice depois.
	for row_tabs in [TABS.slice(0, 3), TABS.slice(3, 6), TABS.slice(6)]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		vbox.add_child(row)
		for tab in row_tabs:
			var btn := Button.new()
			btn.text = str(tab["label"])
			btn.toggle_mode = true
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.pressed.connect(_select_tab.bind(str(tab["id"])))
			row.add_child(btn)
			_tab_buttons[str(tab["id"])] = btn
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 7)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_content)


func open(tab_id: String = "achievements") -> void:
	visible = true
	var close_btn := find_child("CodexClose", true, false) as Button
	var im := get_node_or_null("/root/InputManager")
	if close_btn != null and im != null:
		close_btn.text = "Fechar %s  •  LB/RB troca de aba" % str(im.call("prompt", "ui_cancel")) \
			if bool(im.call("is_gamepad_active")) else "Fechar %s" % str(im.call("prompt", "ui_cancel"))
	_select_tab(tab_id if _tab_buttons.has(tab_id) else "achievements")
	var btn: Button = _tab_buttons.get(_current_tab)
	if btn != null:
		btn.grab_focus()
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "ui")


func close() -> void:
	if not visible:
		return
	visible = false
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "ui", 0.9)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key >= KEY_1 and key <= KEY_9:
			_select_tab(str(TABS[key - KEY_1]["id"]))
			get_viewport().set_input_as_handled()
			return
	# LB/RB (zoom_out/zoom_in) cicla as abas no gamepad.
	if event is InputEventJoypadButton and (event.is_action_pressed("zoom_out") or event.is_action_pressed("zoom_in")):
		var ids: Array = []
		for tab in TABS:
			ids.append(str(tab["id"]))
		var index := ids.find(_current_tab)
		index = wrapi(index + (1 if event.is_action_pressed("zoom_in") else -1), 0, ids.size())
		_select_tab(ids[index])
		var btn: Button = _tab_buttons.get(_current_tab)
		if btn != null:
			btn.grab_focus()
		get_viewport().set_input_as_handled()


func _on_meta_changed() -> void:
	if visible:
		refresh()


func _select_tab(tab_id: String) -> void:
	_current_tab = tab_id
	for id in _tab_buttons:
		(_tab_buttons[id] as Button).button_pressed = id == tab_id
	refresh()


func refresh() -> void:
	if _content == null:
		return
	for child in _content.get_children():
		child.queue_free()
	if _meta == null:
		_meta = get_node_or_null("/root/MetaProgression")
	if _meta == null:
		_add_text("Meta-progressão indisponível.")
		return
	var title := str(_meta.get("selected_title"))
	_subtitle_label.text = "Saldo: %d moedas • Conquistas %d/%d%s" % [
		int(_meta.get("coins")),
		int(_meta.call("unlocked_achievement_count")),
		AchievementCatalogScript.get_all().size(),
		" • Título: " + title if not title.is_empty() else "",
	]
	match _current_tab:
		"achievements":
			_build_achievements()
		"stats":
			_build_stats()
		"history":
			_build_history()
		_:
			_build_codex(_current_tab)


func _card() -> VBoxContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.11, 0.19, 0.96)
	style.border_color = Color(0.28, 0.42, 0.66)
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	_content.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	panel.add_child(vbox)
	return vbox


func _add_text(text: String, size: int = 14, color: Color = Color(0.90, 0.94, 1.0)) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_content.add_child(label)
	return label


func _card_label(parent: VBoxContainer, text: String, size: int = 14,
		color: Color = Color(0.90, 0.94, 1.0)) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _build_achievements() -> void:
	_add_text(
		"Conquistas pagam moedas uma única vez. Títulos desbloqueados podem ser equipados aqui. Runs de debug não contam.",
		13, Color(0.75, 0.84, 0.98)
	)
	for achievement in AchievementCatalogScript.get_all():
		var achievement_id := str(achievement.get("id", ""))
		var progress: Dictionary = _meta.call("achievement_progress", achievement_id)
		var unlocked := bool(progress.get("unlocked", false))
		var card := _card()
		var reward := int(achievement.get("reward_coins", 0))
		var title := str(achievement.get("title", ""))
		_card_label(card, "%s %s %s" % [
			str(achievement.get("icon", "★")),
			str(achievement.get("name", achievement_id)),
			"— CONCLUÍDA ✓" if unlocked else "— bloqueada",
		], 17, Color(1.0, 0.85, 0.42) if unlocked else Color(0.78, 0.84, 0.96))
		_card_label(card, str(achievement.get("description", "")))
		var value := float(progress.get("value", 0.0))
		var target := float(progress.get("target", 1.0))
		_card_label(card, "Progresso: %s / %s • Recompensa: %d moedas%s" % [
			_format_number(value), _format_number(target), reward,
			" • Título: " + title if not title.is_empty() else "",
		], 13, Color(0.72, 0.95, 0.78) if unlocked else Color(0.75, 0.84, 0.98))
		var bar := ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 1.0
		bar.value = float(progress.get("fraction", 0.0))
		bar.custom_minimum_size = Vector2(0, 14)
		bar.show_percentage = false
		card.add_child(bar)
		if unlocked and not title.is_empty():
			var equip := Button.new()
			var equipped := str(_meta.get("selected_title")) == title
			equip.text = "Título equipado ✓" if equipped else "Equipar título: " + title
			equip.disabled = equipped
			equip.pressed.connect(_on_equip_title.bind(title))
			card.add_child(equip)


func _on_equip_title(title: String) -> void:
	if bool(_meta.call("select_title", title)):
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null:
			audio.call("play_sfx", "choice")
		refresh()


func _build_stats() -> void:
	var stats: Dictionary = _meta.get("stats")
	_add_text("Estatísticas de runs legítimas concluídas (debug fora da conta).", 13,
		Color(0.75, 0.84, 0.98))
	var rows := [
		["Runs", "%d (vitórias %d • derrotas %d)" % [
			int(stats.get("runs", 0)), int(stats.get("victories", 0)), int(stats.get("defeats", 0))]],
		["Tempo jogado", "%s (preparação %s • boss %s)" % [
			_format_duration(float(stats.get("play_seconds", 0.0))),
			_format_duration(float(stats.get("preparation_seconds", 0.0))),
			_format_duration(float(stats.get("boss_seconds", 0.0)))]],
		["Abates", "%d • elites %d" % [int(stats.get("kills", 0)), int(stats.get("elites_defeated", 0))]],
		["Dano", "causado %s • recebido %s" % [
			_format_number(float(stats.get("damage_dealt", 0.0))),
			_format_number(float(stats.get("damage_taken", 0.0)))]],
		["Coleta", "gemas %d • XP %d • itens %d" % [
			int(stats.get("gems_collected", 0)), int(stats.get("xp_collected", 0)),
			int(stats.get("items_collected", 0))]],
		["Eventos/objetivos", "eventos %d • objetivos secundários %d" % [
			int(stats.get("events_completed", 0)), int(stats.get("objectives_completed", 0))]],
		["Desafios", "invocações antecipadas %d • Expert %d runs/%d vitórias • boss sem dano %d" % [
			int(stats.get("early_summons", 0)), int(stats.get("expert_runs", 0)),
			int(stats.get("expert_victories", 0)), int(stats.get("no_damage_boss_victories", 0))]],
		["Moedas", "ganhas %d • gastas %d • saldo %d" % [
			int(stats.get("coins_earned", 0)), int(stats.get("coins_spent", 0)),
			int(_meta.get("coins"))]],
		["Maior nível", str(int(stats.get("highest_level", 0)))],
		["Modos", _mode_records_text()],
		["Build", "sinergias usadas %d/5 • evoluções usadas %d/3" % [
			(stats.get("synergies_used", {}) as Dictionary).size(),
			(stats.get("evolutions_used", {}) as Dictionary).size()]],
	]
	for row in rows:
		var card := _card()
		_card_label(card, "%s: %s" % [row[0], row[1]], 15)
	_add_map_section("Por terreno", stats.get("by_terrain", {}),
		["runs", "victories", "defeats", "kills", "best_level"])
	_add_map_section("Por boss", stats.get("by_boss", {}),
		["encounters", "victories", "defeats"])
	_add_map_section("Por personagem", stats.get("by_character", {}),
		["runs", "victories", "defeats", "kills", "best_level"])
	_add_map_section("Por arma inicial", stats.get("by_weapon", {}),
		["runs", "victories", "defeats", "kills", "best_level"])
	_add_counter_section("Abates por arquétipo", stats.get("kills_by_archetype", {}))
	_add_counter_section("Elites por modificador", stats.get("elite_kills_by_modifier", {}))
	_add_counter_section("Itens coletados", stats.get("items_by_id", {}))


func _mode_records_text() -> String:
	var records: Dictionary = _meta.get("mode_records") if _meta.get("mode_records") is Dictionary else {}
	var rush: Dictionary = records.get("boss_rush", {}) if records.get("boss_rush", {}) is Dictionary else {}
	var daily: Dictionary = records.get("daily", {}) if records.get("daily", {}) is Dictionary else {}
	var endless: Dictionary = records.get("endless", {}) if records.get("endless", {}) is Dictionary else {}
	return "Boss Rush %d conclusões (melhor %s) • Diário melhor %d pts em %s • Endless ciclo %d (%s)" % [
		int(rush.get("completions", 0)),
		_format_duration(float(rush.get("best_time_seconds", 0.0))) if float(rush.get("best_time_seconds", 0.0)) > 0.0 else "—",
		int(daily.get("best_score", 0)),
		str(daily.get("best_date", "—")) if not str(daily.get("best_date", "")).is_empty() else "—",
		int(endless.get("best_cycle_reached", 0)),
		_format_duration(float(endless.get("best_time_seconds", 0.0))),
	]


func _add_map_section(title: String, map: Variant, fields: Array) -> void:
	if not (map is Dictionary) or map.is_empty():
		return
	_add_text(title, 17, Color(1.0, 0.85, 0.42))
	for entry_id in map:
		var entry: Dictionary = map[entry_id] if map[entry_id] is Dictionary else {}
		var parts: Array[String] = []
		for field in fields:
			parts.append("%s %d" % [str(field), int(entry.get(field, 0))])
		var card := _card()
		_card_label(card, "%s — %s" % [str(entry_id), " • ".join(parts)], 14)


func _add_counter_section(title: String, map: Variant) -> void:
	if not (map is Dictionary) or map.is_empty():
		return
	_add_text(title, 17, Color(1.0, 0.85, 0.42))
	var parts: Array[String] = []
	for entry_id in map:
		parts.append("%s %d" % [str(entry_id), int(map[entry_id])])
	var card := _card()
	_card_label(card, " • ".join(parts), 14)


func _build_history() -> void:
	var history: Array = _meta.get("run_history")
	_add_text("Últimas %d runs legítimas concluídas." % history.size(), 13,
		Color(0.75, 0.84, 0.98))
	if history.is_empty():
		_add_text("Nenhuma run registrada ainda. Vença ou perca uma run de verdade para ela aparecer aqui.")
		return
	for entry in history:
		if not (entry is Dictionary):
			continue
		var card := _card()
		_card_label(card, "%s [%s] — %s em %s" % [
			"VITÓRIA ✓" if bool(entry.get("victory", false)) else "DERROTA",
			str(entry.get("mode_name", "Normal")),
			str(entry.get("terrain_name", entry.get("terrain_id", ""))),
			str(entry.get("date_iso", "")).replace("T", " "),
		], 16, Color(0.55, 1.0, 0.70) if bool(entry.get("victory", false)) else Color(1.0, 0.62, 0.55))
		_card_label(card, "%s (%s) vs %s • nível %d • abates %d • +%d moedas • %s%s%s" % [
			str(entry.get("character_name", entry.get("character_id", ""))),
			str(entry.get("weapon_name", entry.get("weapon_id", "Bolt Equilibrado"))),
			str(entry.get("boss_name", entry.get("boss_id", "sem boss"))),
			int(entry.get("level", 0)), int(entry.get("kills", 0)),
			int(entry.get("coins", 0)),
			_format_duration(float(entry.get("duration_seconds", 0.0))),
			" • Expert" if bool(entry.get("expert_mode", false)) else "",
			" • invocação antecipada" if bool(entry.get("early_summon", false)) else "",
		], 13)
		var mode_detail := ""
		if str(entry.get("mode_id", "normal")) == "daily":
			mode_detail = "Seed %d • %s • %d pts%s" % [
				int(entry.get("seed", 0)), str(entry.get("mode_date", "")),
				int(entry.get("score", 0)),
				" • bônus diário +%d" % int(entry.get("daily_bonus_coins", 0)) if int(entry.get("daily_bonus_coins", 0)) > 0 else "",
			]
		elif str(entry.get("mode_id", "normal")) == "endless":
			mode_detail = "Ciclo %d • bosses derrotados %d" % [
				int(entry.get("cycle", 0)), int(entry.get("bosses_defeated", 0))]
		elif str(entry.get("mode_id", "normal")) == "boss_rush":
			mode_detail = "Bosses derrotados %d/4" % int(entry.get("bosses_defeated", 0))
		if not mode_detail.is_empty():
			_card_label(card, mode_detail, 12, Color(0.75, 0.90, 1.0))
		var build := str(entry.get("build_summary", ""))
		if not build.is_empty():
			_card_label(card, build, 12, Color(0.75, 0.84, 0.98))


func _build_codex(category: String) -> void:
	var entries := CodexCatalogScript.entries_for_category(category)
	# Entradas "em breve" (design, etapa 28) são prévia consultável:
	# não contam como desbloqueadas nem entram no denominador.
	var unlocked_count := 0
	var real_count := 0
	var coming_soon_count := 0
	for entry in entries:
		if bool(entry.get("coming_soon", false)):
			coming_soon_count += 1
			continue
		if bool(entry.get("reference", false)):
			continue
		real_count += 1
		var state: Dictionary = _meta.call(
			"codex_entry_state", category, str(entry.get("id", ""))
		)
		if bool(state.get("unlocked", false)):
			unlocked_count += 1
	if category == "amulets":
		_add_text("%d amuletos funcionais: benefício sempre com custo explícito; limite de 3 por run, escolha 1 entre 3 ou recuse. Descobertos: %d/%d." % [entries.size(), unlocked_count, real_count],
			13, Color(0.75, 0.84, 0.98))
	elif category == "items":
		_add_text("%d itens acumuláveis da run (comuns/incomuns/raros): fontes controladas, venda e troca na pausa." % entries.size(),
			13, Color(0.75, 0.84, 0.98))
	else:
		_add_text("Entradas desbloqueadas: %d/%d. Encontre, derrote, compre ou conclua para revelar." % [
			unlocked_count, real_count,
		], 13, Color(0.75, 0.84, 0.98))
	if coming_soon_count > 0:
		_add_text("Entradas em breve são placeholders de design: visíveis para consulta, mas ainda não jogáveis, compráveis ou obtíveis.",
			13, Color(0.85, 0.78, 0.55))
	for entry in entries:
		var entry_id := str(entry.get("id", ""))
		var coming_soon := bool(entry.get("coming_soon", false))
		var reference := bool(entry.get("reference", false))
		var state: Dictionary = {} if (coming_soon or reference) else _meta.call(
			"codex_entry_state", category, entry_id)
		var unlocked := bool(state.get("unlocked", false))
		var card := _card()
		if coming_soon:
			_card_label(card, str(entry.get("name", entry_id)), 17,
				Color(0.85, 0.78, 0.55))
			_card_label(card, str(entry.get("subtitle", "")), 13,
				Color(0.85, 0.78, 0.55))
			_card_label(card, str(entry.get("description", "")))
			if not str(entry.get("tip", "")).is_empty():
				_card_label(card, str(entry.get("tip", "")), 13,
					Color(0.82, 0.90, 1.0))
			_card_label(card, str(entry.get("stats", "")), 13,
				Color(0.75, 0.84, 0.98))
			_card_label(card, "Placeholder de design — sem efeito no jogo atual.",
				13, Color(0.85, 0.78, 0.55))
		elif unlocked or reference:
			_card_label(card, str(entry.get("name", entry_id)), 17, Color(1.0, 0.85, 0.42))
			_card_label(card, str(entry.get("subtitle", "")), 13, Color(0.72, 0.95, 0.78))
			_card_label(card, str(entry.get("description", "")))
			if not str(entry.get("tip", "")).is_empty():
				_card_label(card, "Dica: " + str(entry.get("tip", "")), 13,
					Color(0.82, 0.90, 1.0))
			_card_label(card, str(entry.get("stats", "")), 13, Color(0.75, 0.84, 0.98))
		else:
			_card_label(card, "???", 19, Color(0.62, 0.68, 0.82))
			_card_label(card, _locked_hint(category), 13, Color(0.75, 0.84, 0.98))
			_card_label(card, "Silhueta desconhecida — descrição, dicas e stats revelam ao desbloquear.",
				13, Color(0.62, 0.68, 0.82))
		if not coming_soon and not reference:
			_card_label(card, str(state.get("counters", "")), 13,
				Color(0.72, 0.95, 0.78) if unlocked else Color(0.62, 0.68, 0.82))


func _locked_hint(category: String) -> String:
	match category:
		"bosses":
			return "Encontre este boss numa run legítima para revelar."
		"enemies":
			return "Encontre este inimigo na preparação para revelar."
		"abilities":
			return "Compre na loja ou use numa run legítima para revelar."
		"terrains":
			return "Desbloqueie este terreno concluindo o anterior."
		"characters":
			return "Compre este personagem na loja para revelar."
		"weapons":
			return "Compre esta arma inicial na loja para revelar."
		"amulets":
			return "Aceite este amuleto num altar de uma run legítima para revelar."
		"items":
			return "Item comum da run: elite/evento/objetivo/baú/altar."
	return "Ainda não descoberto."


func _format_number(value: float) -> String:
	if value >= 10000.0:
		return "%.1fk" % (value / 1000.0)
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return "%.1f" % value


func _format_duration(seconds: float) -> String:
	var total := maxi(0, int(round(seconds)))
	if total >= 3600:
		return "%dh%02dm" % [total / 3600, (total % 3600) / 60]
	return "%dm%02ds" % [total / 60, total % 60]

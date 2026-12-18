extends CanvasLayer

const BossCatalog := preload("res://bosses/boss_catalog.gd")
const TerrainCatalog := preload("res://arenas/terrain_catalog.gd")
const GameModeCatalogScript := preload("res://core/game_mode_catalog.gd")
const WeaponCatalogScript := preload("res://core/weapon_catalog.gd")

## Emitido quando o terreno selecionado ou os desbloqueios mudam (o hub
## escuta para atualizar os cartões de seleção).
signal terrain_state_changed

var selected_boss_id: String = BossCatalog.DEFAULT_BOSS_ID
var boss_hp_multiplier: float = 1.0
## Ajuste manual de HP do hub (0.5/1/2): diferente de 1.0 é debug e a run
## não credita moedas nem conclui terreno.
var manual_hp_adjustment: float = 1.0
## QA item 15: intervenção do F1 durante a run (atributos, cura, boss,
## XP, hazard...) marca a run como debug até o próximo início de run.
var run_taint_reason: String = ""

## Terreno selecionado, desbloqueios e conclusões. A fonte persistente é o
## autoload MetaProgression (save em user://, item 7); aqui fica o estado
## de sessão, que o F1 pode mexer para teste sem gravar no save.
var selected_terrain_id: String = TerrainCatalog.DEFAULT_TERRAIN_ID
var unlocked_terrain_ids: Array[String] = [TerrainCatalog.DEFAULT_TERRAIN_ID]
var completed_terrain_ids: Array[String] = []
## Resultado estruturado da última run encerrada (vitória ou derrota).
var last_run_result: Dictionary = {}
## Modos (item 16): modo selecionado no hub e sessão ativa da run.
## A sessão vive no autoload para sobreviver à recarga de cena entre
## segmentos (Boss Rush/Endless trocam terreno/hazard mantendo build).
var selected_game_mode_id: String = GameModeCatalogScript.DEFAULT_MODE_ID
var mode_session: Dictionary = {}
## Override de arma do F1 (item 17): "" = seleção legítima do save/Diário.
## Qualquer uso numa run marca debug e não credita.
var test_weapon_id: String = ""

var _panel: PanelContainer
var _info_label: Label
var _fly_check: CheckBox
var _god_check: CheckBox
var _move_spin: SpinBox
var _sprint_spin: SpinBox
var _jump_spin: SpinBox
var _fly_speed_spin: SpinBox
var _damage_spin: SpinBox
var _boss_section: VBoxContainer
var _run_section: VBoxContainer
var _run_label: Label
var _terrain_label: Label
var _meta_label: Label
var _weapon_test_btn: Button
var _reset_save_btn: Button
var _reset_save_armed: bool = false
var _hint_label: Label
var _syncing_ui: bool = false


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sync_progress_from_meta()
	_build_ui()
	_panel.visible = false
	var meta := _get_meta()
	if meta != null and meta.has_signal("meta_changed"):
		meta.meta_changed.connect(_on_meta_changed)


func _get_meta() -> Node:
	return get_node_or_null("/root/MetaProgression")


func mark_run_taint(reason: String) -> void:
	if run_taint_reason.is_empty():
		run_taint_reason = reason
	var manager := _get_run_manager()
	if manager != null and manager.has_method("mark_dev_taint"):
		manager.call("mark_dev_taint", reason)


func clear_run_taint() -> void:
	run_taint_reason = ""


## Recarrega desbloqueios/conclusões do save (descarta mexidas de teste F1).
func _sync_progress_from_meta() -> void:
	var meta := _get_meta()
	if meta == null:
		return
	unlocked_terrain_ids.clear()
	for terrain_id in meta.get("unlocked_terrain_ids"):
		unlocked_terrain_ids.append(str(terrain_id))
	completed_terrain_ids.clear()
	for terrain_id in meta.get("completed_terrain_ids"):
		completed_terrain_ids.append(str(terrain_id))
	if not unlocked_terrain_ids.has(TerrainCatalog.DEFAULT_TERRAIN_ID):
		unlocked_terrain_ids.push_front(TerrainCatalog.DEFAULT_TERRAIN_ID)


func _on_meta_changed() -> void:
	_sync_progress_from_meta()
	_refresh_terrain_label()
	_refresh_meta_label()
	terrain_state_changed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_dev_mode"):
		toggle_panel()
		get_viewport().set_input_as_handled()


func toggle_panel() -> void:
	_panel.visible = not _panel.visible
	if _panel.visible:
		_sync_from_scene()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var first := _first_focusable(_panel)
		if first != null:
			first.call_deferred("grab_focus")
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func is_terrain_unlocked(terrain_id: String) -> bool:
	return unlocked_terrain_ids.has(terrain_id)


## Seleciona o terreno e sincroniza boss/multiplicador a partir dele.
## Retorna false se o terreno não existe, ainda não está disponível
## ("em breve") ou está bloqueado (a menos que force = true, só p/ debug).
func select_terrain(terrain_id: String, force: bool = false) -> bool:
	if not TerrainCatalog.has_terrain(terrain_id):
		return false
	var terrain := TerrainCatalog.get_terrain(terrain_id)
	if not bool(terrain.get("available", true)):
		return false
	if not force and not is_terrain_unlocked(terrain_id):
		return false
	selected_terrain_id = terrain_id
	var boss_id := str(terrain.get("boss_id", ""))
	# Troca de Boss comprada: terreno concluído pode ter boss alternativo
	# legítimo escolhido na loja/hub (não conclui terreno pela 1ª vez).
	var meta := _get_meta()
	if meta != null and meta.has_method("get_boss_swap"):
		var swap_id := str(meta.call("get_boss_swap", terrain_id))
		if not swap_id.is_empty():
			boss_id = swap_id
	if BossCatalog.has_boss(boss_id):
		selected_boss_id = boss_id
	boss_hp_multiplier = float(terrain.get("boss_hp_multiplier", 1.0))
	terrain_state_changed.emit()
	return true


## Desbloqueio só de sessão (teste F1): não grava no save. O desbloqueio
## real vem de concluir o terreno anterior numa run legítima.
func unlock_terrain(terrain_id: String) -> bool:
	if not TerrainCatalog.has_terrain(terrain_id):
		return false
	if unlocked_terrain_ids.has(terrain_id):
		return false
	unlocked_terrain_ids.append(terrain_id)
	terrain_state_changed.emit()
	return true


## Desbloqueia o próximo terreno disponível ainda bloqueado, na ordem do
## catálogo. Retorna o id desbloqueado ou "" se não houver.
func unlock_next_terrain() -> String:
	for terrain in TerrainCatalog.get_all():
		var terrain_id := str(terrain.get("id", ""))
		if bool(terrain.get("available", true)) and not is_terrain_unlocked(terrain_id):
			unlock_terrain(terrain_id)
			return terrain_id
	return ""


## Desbloqueia todos os terrenos disponíveis (teste). Terrenos "em breve"
## continuam indisponíveis.
func unlock_all_terrains() -> void:
	for terrain in TerrainCatalog.get_all():
		if bool(terrain.get("available", true)):
			unlock_terrain(str(terrain.get("id", "")))


func is_terrain_completed(terrain_id: String) -> bool:
	return completed_terrain_ids.has(terrain_id)


## Marca o terreno como concluído e desbloqueia o próximo da cadeia se ele
## já estiver disponível. Terreno "em breve" continua indisponível mesmo
## com o anterior concluído; concluir a Floresta 3 libera a Floresta 4.
## Retorna o id recém-desbloqueado ou "".
func complete_terrain(terrain_id: String) -> String:
	if not TerrainCatalog.has_terrain(terrain_id):
		return ""
	if not completed_terrain_ids.has(terrain_id):
		completed_terrain_ids.append(terrain_id)
	var next_id := TerrainCatalog.get_next_terrain_id(terrain_id)
	var newly_unlocked := ""
	if not next_id.is_empty():
		var next_terrain := TerrainCatalog.get_terrain(next_id)
		if bool(next_terrain.get("available", true)) and unlock_terrain(next_id):
			newly_unlocked = next_id
	terrain_state_changed.emit()
	return newly_unlocked


## Registra o resultado da run no save: credita moedas uma única vez por
## run_id (vitória ou derrota parcial), estatísticas e conclusão do terreno
## em vitória legítima. Retorna o outcome do MetaProgression:
## {credited_coins, already_credited, newly_unlocked_terrain_id}.
func select_game_mode(mode_id: String) -> bool:
	if not GameModeCatalogScript.has_mode(mode_id):
		return false
	selected_game_mode_id = mode_id
	terrain_state_changed.emit()
	return true


## Inicia sessão de modo (hub ou restart na arena). `config` traz
## terrain_id/character_id/modifier_ids/starting_card_ids/seed/date.
func begin_mode_session(mode_id: String, config: Dictionary = {}) -> Dictionary:
	selected_game_mode_id = mode_id if GameModeCatalogScript.has_mode(mode_id) else "normal"
	mode_session = {
		"active": selected_game_mode_id != "normal",
		"mode_id": selected_game_mode_id,
		"run_id": "",
		"segment_index": 0,
		"cycle": 1,
		"terrain_id": str(config.get("terrain_id", selected_terrain_id)),
		"character_id": str(config.get("character_id", "")),
		"weapon_id": str(config.get("weapon_id", "")),
		"modifier_ids": (config.get("modifier_ids", []) as Array).duplicate() \
			if config.get("modifier_ids", []) is Array else [],
		"starting_card_ids": (config.get("starting_card_ids", []) as Array).duplicate() \
			if config.get("starting_card_ids", []) is Array else [],
		"seed": int(config.get("seed", 0)),
		"date": str(config.get("date", "")),
		"duration_seconds": float(config.get("duration_seconds", 0.0)),
		"expert_mode": bool(config.get("expert_mode", false)),
		"accumulated_coins": 0,
		"bosses_defeated": 0,
		"boss_victories_by_id": {},
		"terrain_segments_by_id": {},
		"elapsed_before_segment": 0.0,
		"preparation_before_segment": 0.0,
		"boss_seconds_before_segment": 0.0,
		"damage_taken_before_segment": 0.0,
		"boss_damage_dealt_before_segment": 0.0,
		"boss_damage_events_before_segment": 0,
		"early_summons_before_segment": 0,
		"progress": {},
		"build_state": {},
		"hp_ratio": 1.0,
		"shield_hp": 0.0,
		"credit_reason": "",
		"started_fresh": true,
	}
	return mode_session.duplicate(true)


func update_mode_session(values: Dictionary) -> void:
	for key in values:
		mode_session[key] = values[key]


func clear_mode_session() -> void:
	mode_session = {}


func record_run_result(result: Dictionary) -> Dictionary:
	last_run_result = result.duplicate(true)
	var outcome := {
		"credited_coins": 0,
		"already_credited": false,
		"newly_unlocked_terrain_id": "",
	}
	var meta := _get_meta()
	if meta != null and meta.has_method("record_run_result"):
		outcome = meta.call("record_run_result", result)
		_sync_progress_from_meta()
	terrain_state_changed.emit()
	return outcome


## Desfaz mexidas de teste do F1 e volta ao progresso gravado no save.
## Para apagar o save de verdade, use o botão "Resetar Save" (confirmação).
func reset_progress() -> void:
	test_weapon_id = ""
	_sync_progress_from_meta()
	last_run_result = {}
	clear_mode_session()
	selected_game_mode_id = GameModeCatalogScript.DEFAULT_MODE_ID
	select_terrain(TerrainCatalog.DEFAULT_TERRAIN_ID, true)
	terrain_state_changed.emit()


func get_selected_terrain() -> Dictionary:
	return TerrainCatalog.get_terrain(selected_terrain_id)



## Cicla a arma de teste: seleção legítima -> cada arma -> legítima.
## Na arena troca na hora e marca taint; no hub vira override da próxima
## run (a arena também marca debug ao iniciar com override).
func cycle_test_weapon() -> String:
	var ids: Array[String] = [""]
	for weapon in WeaponCatalogScript.get_all():
		ids.append(str(weapon.get("id", "")))
	var index := ids.find(test_weapon_id)
	test_weapon_id = ids[(index + 1) % ids.size()] if index >= 0 else ""
	var build := _get_run_build()
	var manager := _get_run_manager()
	if build != null and manager != null and not test_weapon_id.is_empty():
		build.call("set_weapon", WeaponCatalogScript.get_weapon(test_weapon_id), true)
		var scene := get_tree().current_scene
		if scene != null and scene.has_method("refresh_character_visual"):
			scene.call("refresh_character_visual")
	elif build != null and manager != null and test_weapon_id.is_empty():
		mark_run_taint("arma trocada pelo Modo Dev")
	_refresh_weapon_test_button()
	_refresh_meta_label()
	_refresh_run_label()
	return test_weapon_id


func _refresh_weapon_test_button() -> void:
	if _weapon_test_btn == null:
		return
	if test_weapon_id.is_empty():
		_weapon_test_btn.text = "Arma teste: seleção do save/Diário (clicar troca, debug)"
	else:
		_weapon_test_btn.text = "Arma teste: %s (debug, sem crédito)" % str(WeaponCatalogScript.get_weapon(test_weapon_id).get("name", test_weapon_id))


var _dev_info_last_msec: int = 0


func _process(_delta: float) -> void:
	var player := _get_player()
	# Etapa 30: sem "[F1] Modo Dev" permanente ocupando o canto da tela.
	# O hint só aparece para estados ativos que afetam a leitura da run.
	# Etapa 31: sem montar string/array por frame quando nada está ativo.
	var hint_text := ""
	if player != null:
		if player.get("fly_mode") == true:
			hint_text = "VOO ATIVO"
		if player.get("god_mode") == true:
			hint_text = "GOD MODE" if hint_text.is_empty() else hint_text + "  |  GOD MODE"
	if _hint_label.text != hint_text:
		_hint_label.text = hint_text
	_hint_label.visible = not hint_text.is_empty()

	if not _panel.visible:
		return
	# Painel aberto: leitura a 4 Hz basta (antes formatava tudo por frame).
	var now_msec := Time.get_ticks_msec()
	if now_msec - _dev_info_last_msec < 250:
		return
	_dev_info_last_msec = now_msec

	var scene_name := "Nenhuma"
	if get_tree().current_scene != null:
		scene_name = get_tree().current_scene.name
	var pos_text := "N/A"
	if player != null:
		var p := player.global_position
		pos_text = "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]
	_info_label.text = "FPS: %d  |  Cena: %s  |  Pos: %s" % [Engine.get_frames_per_second(), scene_name, pos_text]
	_refresh_run_label()


func _sync_from_scene() -> void:
	_syncing_ui = true
	var player := _get_player()
	var has_player := player != null
	_fly_check.disabled = not has_player
	_god_check.disabled = not has_player
	_move_spin.editable = has_player
	_sprint_spin.editable = has_player
	_jump_spin.editable = has_player
	_fly_speed_spin.editable = has_player
	_damage_spin.editable = has_player

	if has_player:
		_fly_check.button_pressed = bool(player.get("fly_mode"))
		_god_check.button_pressed = bool(player.get("god_mode"))
		_move_spin.value = float(player.get("move_speed"))
		_sprint_spin.value = float(player.get("sprint_speed"))
		_jump_spin.value = float(player.get("jump_velocity"))
		_fly_speed_spin.value = float(player.get("fly_speed"))
		_damage_spin.value = float(player.get("attack_damage"))

	_boss_section.visible = _get_boss() != null
	_run_section.visible = _get_run_manager() != null
	_reset_save_armed = false
	if _reset_save_btn != null:
		_reset_save_btn.text = "Resetar Save (apaga moedas/compras/conquistas/histórico)"
	_refresh_run_label()
	_refresh_terrain_label()
	_refresh_meta_label()
	_refresh_weapon_test_button()
	_syncing_ui = false


func _refresh_terrain_label() -> void:
	if _terrain_label == null:
		return
	var terrain := get_selected_terrain()
	var unlocked_names: Array[String] = []
	for terrain_id in unlocked_terrain_ids:
		unlocked_names.append(str(TerrainCatalog.get_terrain(terrain_id).get("display_name", terrain_id)))
	var completed_names: Array[String] = []
	for terrain_id in completed_terrain_ids:
		completed_names.append(str(TerrainCatalog.get_terrain(terrain_id).get("display_name", terrain_id)))
	var meta := _get_meta()
	var meta_text := ""
	if meta != null:
		var character: Dictionary = meta.call("get_selected_character")
		var weapon: Dictionary = meta.call("get_selected_weapon")
		meta_text = "\nMoedas: %d | Personagem: %s + %s%s | Expert: %s" % [
			int(meta.get("coins")),
			str(character.get("name", "")),
			str(weapon.get("name", "")),
			" (teste F1: %s)" % str(WeaponCatalogScript.get_weapon(test_weapon_id).get("name", "")) if not test_weapon_id.is_empty() else "",
			"ON" if bool(meta.get("expert_enabled")) else "off",
		]
	_terrain_label.text = "Terreno atual: %s — %s (%s, %s)\n◆ %s: %s\nObjetivos: %s\nDesbloqueados: %s\nConcluídos: %s" % [
		str(terrain.get("display_name", selected_terrain_id)),
		str(terrain.get("identity_name", "")),
		TerrainCatalog.format_duration(int(terrain.get("duration_seconds", 0))),
		str(terrain.get("boss_label", "")),
		str(terrain.get("hazard_name", "")),
		str(terrain.get("hazard_description", "")),
		TerrainCatalog.secondary_objective_summary(terrain),
		", ".join(unlocked_names),
		", ".join(completed_names) if not completed_names.is_empty() else "nenhum",
	] + meta_text


func _refresh_meta_label() -> void:
	if _meta_label == null:
		return
	var meta := _get_meta()
	if meta == null:
		_meta_label.text = "MetaProgression indisponível."
		return
	var character: Dictionary = meta.call("get_selected_character")
	var weapon: Dictionary = meta.call("get_selected_weapon")
	var stats: Dictionary = meta.get("stats")
	_meta_label.text = "Moedas: %d | Personagem: %s + %s%s\nCompras: %s\nExpert: %s | Troca de boss: %s\nRuns %d (V %d / D %d) | Abates %d | Objetivos %d | Moedas ganhas %d/gastas %d\nConquistas %d | Histórico %d runs | Maior nível %d | Dano %.0f/%.0f\nSave: %s" % [
		int(meta.get("coins")),
		str(character.get("name", "")),
		str(weapon.get("name", "")),
		" [%s]" % str(meta.get("selected_title")) if not str(meta.get("selected_title")).is_empty() else "",
		", ".join(meta.get("purchases")) if not (meta.get("purchases") as Array).is_empty() else "nenhuma",
		"ON" if bool(meta.get("expert_enabled")) else ("comprado, off" if bool(meta.call("expert_unlocked")) else "não comprado"),
		"comprada" if bool(meta.call("boss_swap_unlocked")) else "não comprada",
		int(stats.get("runs", 0)), int(stats.get("victories", 0)), int(stats.get("defeats", 0)),
		int(stats.get("kills", 0)), int(stats.get("objectives_completed", 0)), int(stats.get("coins_earned", 0)),
		int(stats.get("coins_spent", 0)),
		int(meta.call("unlocked_achievement_count")), (meta.get("run_history") as Array).size(),
		int(stats.get("highest_level", 0)), float(stats.get("damage_dealt", 0.0)),
		float(stats.get("damage_taken", 0.0)),
		str(meta.get("save_path")),
	]


func _get_player() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D


func _get_run_build() -> Node:
	var build := get_tree().get_first_node_in_group("run_build")
	if build == null:
		return null
	var current_scene := get_tree().current_scene
	if current_scene != null and not current_scene.is_ancestor_of(build):
		return null
	return build


func _get_run_manager() -> Node:
	var manager := get_tree().get_first_node_in_group("run_manager")
	if manager == null:
		return null
	var current_scene := get_tree().current_scene
	if current_scene != null and not current_scene.is_ancestor_of(manager):
		return null
	return manager


func _refresh_run_label() -> void:
	if _run_label == null:
		return
	var manager := _get_run_manager()
	if manager == null:
		_run_label.text = "Sem run ativa nesta cena."
		return
	var build := _get_run_build()
	var build_text := ""
	if build != null and build.has_method("summary_text"):
		build_text = "\n" + str(build.call("summary_text"))
	var extra_text := ""
	if manager.has_method("early_summon_preview") and str(manager.call("phase_name")) == "preparation":
		var preview: Dictionary = manager.call("early_summon_preview")
		extra_text += "\nInvocação antecipada: %s (bônus +%d moedas, boss +%.0f%% HP)" % [
			"disponível [B]" if bool(preview.get("available", false)) else "em %.0fs" % float(preview.get("seconds_until_available", 0.0)),
			int(preview.get("bonus_coins", 0)),
			float(preview.get("boss_hp_bonus_fraction", 0.0)) * 100.0,
		]
	if manager.has_method("boss_level_scale"):
		var scale: Dictionary = manager.call("boss_level_scale")
		extra_text += "\nEscala boss: nível %d/%d esperado = ×%.2f (antecipada ×%.2f)" % [
			int(scale.get("level", 1)), int(scale.get("expected_level", 1)),
			float(scale.get("level_scale", 1.0)), float(scale.get("early_scale", 1.0)),
		]
	var identity := get_tree().get_first_node_in_group("terrain_identity")
	if identity != null and identity.has_method("status_text"):
		extra_text += "\n" + str(identity.call("status_text"))
	if build != null and build.has_method("whip_hud_status") \
			and str(build.call("weapon_id")) == "summoning_whip":
		var whip_status: Dictionary = build.call("whip_hud_status")
		extra_text += "\nChicote: caminho %s | invocações %d/%d | marcas %d (primária %.1fs) | Chamado %s" % [
			str(whip_status.get("path", "")) if str(whip_status.get("path", "")) != "" else "—",
			int(whip_status.get("count", 0)), int(whip_status.get("desired", 0)),
			int(whip_status.get("marks", 0)), float(whip_status.get("mark_remaining", 0.0)),
			"pronto [F]" if float(whip_status.get("special_remaining", 0.0)) <= 0.0 \
				else "%.0fs" % ceilf(float(whip_status.get("special_remaining", 0.0))),
		]
	if manager.has_method("director_status_text"):
		extra_text += "\n" + str(manager.call("director_status_text"))
	if manager.has_method("objective_status_text"):
		var objective_text := str(manager.call("objective_status_text"))
		if objective_text != "":
			extra_text += "\n" + objective_text
	if manager.has_method("event_status_text"):
		var event_text := str(manager.call("event_status_text"))
		if event_text != "":
			extra_text += "\n" + event_text
		extra_text += "\nElites vivos %d | Itens no chão %d | Moedas bônus +%d" % [
			int(manager.call("alive_elite_count")), int(manager.call("active_item_count")),
			int(manager.get("item_bonus_coins")),
		]
	if not last_run_result.is_empty():
		extra_text += "\nÚltimo resultado: %s em %s, +%d moedas%s" % [
			"vitória" if bool(last_run_result.get("victory", false)) else "derrota",
			str(last_run_result.get("terrain_name", "")),
			int(last_run_result.get("total_coins", 0)),
			", desbloqueou " + str(last_run_result.get("unlocked_terrain_name", "")) if str(last_run_result.get("unlocked_terrain_id", "")) != "" else "",
		]
	_run_label.text = ("Fase: %s | Restante: %.0fs | Nível %d | XP %d/%d | Abates %d | Monstros %d" % [
		str(manager.call("phase_name")),
		float(manager.get("time_remaining")),
		int(manager.get("level")),
		int(manager.get("xp")),
		int(manager.get("xp_to_next")),
		int(manager.get("kills")),
		int(manager.call("alive_enemy_count")),
	]) + build_text + extra_text


func _get_boss() -> Node:
	var boss := get_tree().get_first_node_in_group("boss")
	if boss == null:
		return null
	var current_scene := get_tree().current_scene
	if current_scene != null and not current_scene.is_ancestor_of(boss):
		return null
	return boss


## DevMode: avança para o próximo terreno (força seleção de teste) e
## recarrega a arena se já estiver nela, para props/hazard trocarem juntos.
func _cycle_terrain_for_test() -> void:
	var terrains := TerrainCatalog.get_all()
	if terrains.is_empty():
		return
	var index := TerrainCatalog.get_terrain_index(selected_terrain_id)
	var next_terrain: Dictionary = terrains[(index + 1) % terrains.size()]
	unlock_terrain(str(next_terrain.get("id", "")))
	if not select_terrain(str(next_terrain.get("id", "")), true):
		return
	_refresh_terrain_label()
	var scene := get_tree().current_scene
	if scene != null and scene.scene_file_path.ends_with("boss_arena.tscn"):
		_panel.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_tree().reload_current_scene()


func _go_to_scene(scene_path: String) -> void:
	_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().change_scene_to_file(scene_path)


func _build_ui() -> void:
	_hint_label = Label.new()
	_hint_label.anchor_left = 1.0
	_hint_label.anchor_right = 1.0
	_hint_label.offset_left = -360.0
	_hint_label.offset_top = 14.0
	_hint_label.offset_right = -18.0
	_hint_label.offset_bottom = 40.0
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.modulate = Color(0.75, 0.94, 1.0, 0.9)
	add_child(_hint_label)

	_panel = PanelContainer.new()
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.offset_left = -350.0
	_panel.offset_top = 46.0
	_panel.offset_right = -16.0
	_panel.offset_bottom = 590.0
	add_child(_panel)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(316, 520)
	_panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)

	var title := Label.new()
	title.text = "MODO DEV  [F1]"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 17)
	vbox.add_child(title)

	_info_label = Label.new()
	_info_label.add_theme_font_size_override("font_size", 11)
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_info_label)

	vbox.add_child(HSeparator.new())

	_fly_check = CheckBox.new()
	_fly_check.text = "Modo Voo (Espaço sobe / Ctrl-C desce)"
	_fly_check.toggled.connect(func(on: bool):
		if _syncing_ui:
			return
		var p := _get_player()
		if p != null:
			if on:
				mark_run_taint("modo voo do Modo Dev")
			p.set("fly_mode", on)
			p.set("velocity", Vector3.ZERO)
	)
	vbox.add_child(_fly_check)

	_god_check = CheckBox.new()
	_god_check.text = "God Mode (Invencível)"
	_god_check.toggled.connect(func(on: bool):
		if _syncing_ui:
			return
		var p := _get_player()
		if p != null:
			if on:
				mark_run_taint("god mode do Modo Dev")
			p.set("god_mode", on)
	)
	vbox.add_child(_god_check)

	_move_spin = _add_stat_row(vbox, "Velocidade", 1.0, 40.0, 0.5, func(v: float):
		var p := _get_player()
		if p != null: p.set("move_speed", v)
	)
	_sprint_spin = _add_stat_row(vbox, "Corrida (Shift)", 2.0, 50.0, 0.5, func(v: float):
		var p := _get_player()
		if p != null: p.set("sprint_speed", v)
	)
	_jump_spin = _add_stat_row(vbox, "Pulo", 2.0, 30.0, 0.5, func(v: float):
		var p := _get_player()
		if p != null: p.set("jump_velocity", v)
	)
	_fly_speed_spin = _add_stat_row(vbox, "Velocidade Voo", 4.0, 80.0, 1.0, func(v: float):
		var p := _get_player()
		if p != null: p.set("fly_speed", v)
	)
	_damage_spin = _add_stat_row(vbox, "Dano Disparo", 5.0, 500.0, 5.0, func(v: float):
		var p := _get_player()
		if p != null: p.set("attack_damage", v)
	)

	var heal_btn := Button.new()
	heal_btn.text = "Curar Jogador (100% HP)"
	heal_btn.pressed.connect(func():
		mark_run_taint("cura pelo Modo Dev")
		var p := _get_player()
		if p != null and p.has_method("reset_health"):
			p.reset_health()
	)
	vbox.add_child(heal_btn)

	vbox.add_child(HSeparator.new())
	var terrain_lbl := Label.new()
	terrain_lbl.text = "Terrenos"
	vbox.add_child(terrain_lbl)

	_terrain_label = Label.new()
	_terrain_label.add_theme_font_size_override("font_size", 11)
	_terrain_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_terrain_label)

	var unlock_next_btn := Button.new()
	unlock_next_btn.text = "Desbloquear Próximo Terreno (teste)"
	unlock_next_btn.pressed.connect(func():
		unlock_next_terrain()
		_refresh_terrain_label()
	)
	vbox.add_child(unlock_next_btn)

	var unlock_all_btn := Button.new()
	unlock_all_btn.text = "Desbloquear Todos os Terrenos (teste)"
	unlock_all_btn.pressed.connect(func():
		unlock_all_terrains()
		_refresh_terrain_label()
	)
	vbox.add_child(unlock_all_btn)

	var complete_btn := Button.new()
	complete_btn.text = "Concluir Terreno Atual (teste)"
	complete_btn.pressed.connect(func():
		complete_terrain(selected_terrain_id)
		_refresh_terrain_label()
	)
	vbox.add_child(complete_btn)

	var reset_progress_btn := Button.new()
	reset_progress_btn.text = "Restaurar Progresso do Save (desfaz teste)"
	reset_progress_btn.pressed.connect(func():
		reset_progress()
		_refresh_terrain_label()
	)
	vbox.add_child(reset_progress_btn)

	vbox.add_child(HSeparator.new())
	var meta_lbl := Label.new()
	meta_lbl.text = "Save / Loja / Conquistas (meta-progressão)"
	vbox.add_child(meta_lbl)
	_meta_label = Label.new()
	_meta_label.add_theme_font_size_override("font_size", 11)
	_meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_meta_label)

	var grant_coins_btn := Button.new()
	grant_coins_btn.text = "Dar +500 Moedas (teste, persiste)"
	grant_coins_btn.pressed.connect(func():
		var meta := _get_meta()
		if meta != null:
			meta.call("dev_grant_coins", 500)
		_refresh_meta_label()
		_refresh_terrain_label()
	)
	vbox.add_child(grant_coins_btn)

	_weapon_test_btn = Button.new()
	_weapon_test_btn.name = "DevCycleWeapon"
	_weapon_test_btn.pressed.connect(cycle_test_weapon)
	vbox.add_child(_weapon_test_btn)
	_refresh_weapon_test_button()

	var grant_achievement_btn := Button.new()
	grant_achievement_btn.name = "DevGrantAchievement"
	grant_achievement_btn.text = "Conceder Próxima Conquista (teste, sem moedas)"
	grant_achievement_btn.pressed.connect(func():
		var meta := _get_meta()
		if meta != null:
			meta.call("dev_grant_next_achievement")
		_refresh_meta_label()
	)
	vbox.add_child(grant_achievement_btn)

	var grant_stat_btn := Button.new()
	grant_stat_btn.name = "DevGrantStat"
	grant_stat_btn.text = "Somar +100 Abates nas Estatísticas (teste)"
	grant_stat_btn.pressed.connect(func():
		var meta := _get_meta()
		if meta != null:
			meta.call("dev_add_stat", "kills", 100.0)
		_refresh_meta_label()
	)
	vbox.add_child(grant_stat_btn)

	_reset_save_btn = Button.new()
	_reset_save_btn.text = "Resetar Save (apaga moedas/compras/conquistas/histórico)"
	_reset_save_btn.pressed.connect(func():
		if not _reset_save_armed:
			_reset_save_armed = true
			_reset_save_btn.text = "Tem certeza? Clique de novo para apagar o save"
			return
		_reset_save_armed = false
		_reset_save_btn.text = "Resetar Save (apaga moedas/compras/conquistas/histórico)"
		var meta := _get_meta()
		if meta != null:
			meta.call("reset_save")
		_sync_progress_from_meta()
		select_terrain(TerrainCatalog.DEFAULT_TERRAIN_ID, true)
		_refresh_meta_label()
		_refresh_terrain_label()
	)
	vbox.add_child(_reset_save_btn)
	_refresh_terrain_label()
	_refresh_meta_label()

	_run_section = VBoxContainer.new()
	_run_section.add_theme_constant_override("separation", 6)
	vbox.add_child(_run_section)
	_run_section.add_child(HSeparator.new())
	var run_lbl := Label.new()
	run_lbl.text = "Run / Preparação"
	_run_section.add_child(run_lbl)
	_run_label = Label.new()
	_run_label.add_theme_font_size_override("font_size", 11)
	_run_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_run_section.add_child(_run_label)
	for entry in [
		{"label": "Timer -60s", "action": "minus60"},
		{"label": "Timer para 10s", "action": "ten"},
		{"label": "Spawnar Boss Agora (debug, sem bônus)", "action": "boss"},
		{"label": "Invocar Boss Antecipado (legítimo, com bônus)", "action": "early_boss"},
		{"label": "Limpar Monstros", "action": "clear"},
		{"label": "Spawnar 10 Monstros", "action": "spawn10"},
		{"label": "Dar +25 XP", "action": "xp"},
		{"label": "Forçar Level Up", "action": "levelup"},
		{"label": "Abrir Escolha de Upgrade", "action": "choose"},
		{"label": "Aplicar Upgrade Aleatório", "action": "random_upgrade"},
		{"label": "Aplicar Todos os Upgrades (1 stack)", "action": "all_upgrades"},
		{"label": "Resetar Build", "action": "reset_build"},
		{"label": "Ativar Sinergia: Circuito Fechado", "action": "synergy:closed_circuit"},
		{"label": "Ativar Sinergia: Terreno Hostil", "action": "synergy:hostile_terrain"},
		{"label": "Ativar Sinergia: Passo Cortante", "action": "synergy:cutting_step"},
		{"label": "Ativar Sinergia: Esquadrão Orbital", "action": "synergy:orbital_squadron"},
		{"label": "Ativar Sinergia: Bombardeio", "action": "synergy:bombardment"},
		{"label": "Preparar Evolução: Corona de Lâminas", "action": "evolution:evolution_orbit_blades"},
		{"label": "Preparar Evolução: Tempestade Perfeita", "action": "evolution:evolution_chain_lightning"},
		{"label": "Preparar Evolução: Zero Absoluto", "action": "evolution:evolution_frost_field"},
		{"label": "Dar Rerolls/Banimento (teste)", "action": "strategy_test"},
		{"label": "Chicote: Forçar Matilha Nv13 (debug)", "action": "whip_pack"},
		{"label": "Chicote: Forçar Guardião Nv13 (debug)", "action": "whip_guardian"},
		{"label": "Chicote: Liberar Chamado (debug)", "action": "whip_special"},
		{"label": "Spawnar Atirador", "action": "arch:shooter"},
		{"label": "Spawnar Investidor", "action": "arch:charger"},
		{"label": "Spawnar Escudeiro", "action": "arch:shieldbearer"},
		{"label": "Spawnar Invocador", "action": "arch:summoner"},
		{"label": "Spawnar Explosivo", "action": "arch:bomber"},
		{"label": "Spawnar Elite Aleatório", "action": "elite"},
		{"label": "Evento: Enxame", "action": "event:swarm"},
		{"label": "Evento: Caçada (elite)", "action": "event:hunt"},
		{"label": "Evento: Chuva de Gemas", "action": "event:gem_rain"},
		{"label": "Dropar Item Aleatório", "action": "item"},
		{"label": "Dropar Item Comum (etapa 30)", "action": "common_item"},
		{"label": "Dropar Escolha de Item Comum (2)", "action": "common_choice"},
		{"label": "Conceder Item Comum Aleatório", "action": "grant_common"},
		{"label": "Amuleto: Forçar Escolha 1/3 (etapa 37)", "action": "amulet_offer"},
		{"label": "Amuleto: Conceder Aleatório (debug)", "action": "amulet_grant"},
		{"label": "Amuleto: Conceder Última Moeda (debug)", "action": "amulet_last_coin"},
		{"label": "Amuleto: Limpar Todos (debug)", "action": "amulet_clear"},
		{"label": "Ativar Hazard do Terreno Agora", "action": "terrain_hazard"},
		{"label": "Completar Próximo Objetivo (debug)", "action": "terrain_objective"},
		{"label": "Trocar para Próximo Terreno (teste)", "action": "cycle_terrain"},
	]:
		var run_btn := Button.new()
		run_btn.text = entry["label"]
		var action: String = entry["action"]
		run_btn.pressed.connect(func():
			var manager := _get_run_manager()
			if manager == null:
				return
			match action:
				"minus60":
					manager.call("dev_set_time_remaining", float(manager.get("time_remaining")) - 60.0)
				"ten":
					manager.call("dev_set_time_remaining", 10.0)
				"boss":
					manager.call("summon_boss_now")
				"early_boss":
					manager.call("request_early_summon")
				"clear":
					manager.call("dev_clear_enemies")
				"spawn10":
					manager.call("dev_spawn_enemies", 10)
				"xp":
					mark_run_taint("XP concedido pelo Modo Dev")
					manager.call("add_xp", 25)
				"levelup":
					manager.call("dev_grant_level_up")
				"choose":
					if int(manager.get("pending_level_ups")) <= 0:
						manager.call("dev_grant_level_up")
					if get_tree().current_scene != null and get_tree().current_scene.has_method("_try_open_level_up"):
						get_tree().current_scene.call("_try_open_level_up")
				"random_upgrade":
					var build := _get_run_build()
					if build != null:
						build.call("dev_apply_random_upgrade")
				"all_upgrades":
					var build_all := _get_run_build()
					if build_all != null:
						build_all.call("dev_apply_all_upgrades")
				"reset_build":
					mark_run_taint("build resetada pelo Modo Dev")
					var build_reset := _get_run_build()
					if build_reset != null:
						build_reset.call("reset_build")
				"strategy_test":
					mark_run_taint("estratégia concedida pelo Modo Dev")
					var build_strategy := _get_run_build()
					if build_strategy != null:
						build_strategy.call("set_strategy_options", true)
				"whip_pack", "whip_guardian":
					var build_whip := _get_run_build()
					if build_whip != null:
						build_whip.call("dev_set_whip_path",
							"pack" if action == "whip_pack" else "guardian")
				"whip_special":
					var build_special := _get_run_build()
					if build_special != null:
						build_special.call("dev_whip_special_ready")
				"terrain_hazard":
					mark_run_taint("hazard ativado pelo Modo Dev")
					var identity := get_tree().get_first_node_in_group("terrain_identity")
					if identity != null and identity.has_method("dev_trigger_hazard"):
						identity.call("dev_trigger_hazard")
				"terrain_objective":
					if manager.has_method("dev_complete_objective"):
						manager.call("dev_complete_objective")
				"cycle_terrain":
					_cycle_terrain_for_test()
				"elite":
					manager.call("dev_spawn_elite")
				"item":
					var items := ["heal", "magnet", "nova", "shield", "freeze", "coins"]
					manager.call("dev_drop_item", items[randi() % items.size()])
				"common_item":
					manager.call("dev_drop_common_item", false)
				"common_choice":
					manager.call("dev_drop_common_item", true)
				"amulet_offer":
					manager.call("dev_force_amulet_offer", "dev")
				"amulet_grant", "amulet_last_coin", "amulet_clear":
					var build_amulet := _get_run_build()
					if build_amulet != null:
						if action == "amulet_clear":
							build_amulet.call("dev_clear_amulets")
						else:
							build_amulet.call("dev_grant_amulet",
								"last_coin" if action == "amulet_last_coin" else "")
				"grant_common":
					var build_grant := _get_run_build()
					if build_grant != null:
						build_grant.call("dev_grant_common_item", "")
				_:
					if action.begins_with("arch:"):
						manager.call("dev_spawn_archetype", action.trim_prefix("arch:"))
					elif action.begins_with("event:"):
						manager.call("dev_start_event", action.trim_prefix("event:"))
					elif action.begins_with("synergy:"):
						var build_synergy := _get_run_build()
						if build_synergy != null:
							build_synergy.call("dev_apply_synergy", action.trim_prefix("synergy:"))
					elif action.begins_with("evolution:"):
						var build_evolution := _get_run_build()
						if build_evolution != null:
							build_evolution.call("dev_prepare_evolution", action.trim_prefix("evolution:"))
			_refresh_run_label()
		)
		_run_section.add_child(run_btn)


	_boss_section = VBoxContainer.new()
	_boss_section.add_theme_constant_override("separation", 6)
	vbox.add_child(_boss_section)
	_boss_section.add_child(HSeparator.new())

	var boss_lbl := Label.new()
	boss_lbl.text = "Controles do Boss"
	_boss_section.add_child(boss_lbl)

	var p2_btn := Button.new()
	p2_btn.text = "Forçar Fase 2"
	p2_btn.pressed.connect(func():
		mark_run_taint("boss manipulado pelo Modo Dev")
		var b := _get_boss()
		if b != null and b.has_method("force_phase_two"):
			b.call("force_phase_two")
		elif b != null and b.has_method("take_damage") and "current_hp" in b and "max_hp" in b:
			var cur := float(b.get("current_hp"))
			var target := float(b.get("max_hp")) * 0.10
			if cur > target:
				b.take_damage(cur - target)
	)
	_boss_section.add_child(p2_btn)

	var reset_boss_btn := Button.new()
	reset_boss_btn.text = "Resetar Boss"
	reset_boss_btn.pressed.connect(func():
		mark_run_taint("boss manipulado pelo Modo Dev")
		var b := _get_boss()
		if b != null and b.has_method("reset_boss"):
			b.reset_boss()
	)
	_boss_section.add_child(reset_boss_btn)

	var kill_boss_btn := Button.new()
	kill_boss_btn.text = "Derrotar Boss"
	kill_boss_btn.pressed.connect(func():
		mark_run_taint("boss manipulado pelo Modo Dev")
		var b := _get_boss()
		if b != null and b.has_method("defeat_boss"):
			b.call("defeat_boss")
		elif b != null and b.has_method("take_damage") and "max_hp" in b:
			b.take_damage(float(b.get("max_hp")) * 2.0)
	)
	_boss_section.add_child(kill_boss_btn)

	vbox.add_child(HSeparator.new())
	var tp_lbl := Label.new()
	tp_lbl.text = "Teleporte Rápido de Cena"
	vbox.add_child(tp_lbl)

	for entry in [
		{"label": "Hub de Debug (Principal)", "path": "res://arenas/debug_hub.tscn"},
		{"label": "Boss Arena (terreno selecionado)", "path": "res://arenas/boss_arena.tscn"},
		{"label": "Cenário Natural (Visual)", "path": "res://arenas/natural_plains.tscn"},
		{"label": "Arena Inicial", "path": "res://arenas/arena.tscn"},
	]:
		var btn := Button.new()
		btn.text = entry["label"]
		var target_path: String = entry["path"]
		btn.pressed.connect(func(): _go_to_scene(target_path))
		vbox.add_child(btn)


func _add_stat_row(parent: VBoxContainer, label_text: String, min_v: float, max_v: float, step_v: float, on_change: Callable) -> SpinBox:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)

	var spin := SpinBox.new()
	spin.min_value = min_v
	spin.max_value = max_v
	spin.step = step_v
	spin.custom_minimum_size = Vector2(92, 0)
	spin.value_changed.connect(func(v: float):
		if not _syncing_ui:
			mark_run_taint("atributo alterado pelo Modo Dev")
			on_change.call(v)
	)
	row.add_child(spin)
	parent.add_child(row)
	return spin


func _first_focusable(node: Node) -> Control:
	for child in node.get_children():
		if child is Control:
			var control := child as Control
			if control.visible and control.focus_mode != Control.FOCUS_NONE \
					and not (control is BaseButton and (control as BaseButton).disabled):
				return control
			var nested := _first_focusable(child)
			if nested != null:
				return nested
	return null

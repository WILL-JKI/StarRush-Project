extends CanvasLayer

## Polish/acessibilidade (item 11): pausa real, configurações, ajuda,
## tutorial contextual e feedback visual (números de dano agregados com
## cap, partículas em pool, flash de tela, shake de câmera e hitstop
## breve/opcional). Autoload sempre processando, acima de loja/level up/
## DevMode, sem guardar estado de gameplay.
##
## Atalhos: Esc/P pausa (arena) ou menu (hub), F2 configurações, H ajuda.
## Painéis existentes (loja, terrenos, level up, DevMode) têm prioridade
## no Esc: o overlay não rouba o fechamento deles.

const DAMAGE_NUMBER_POOL := 28
const BURST_POOL := 10

var _root: Control
var _dim: ColorRect
var _flash: ColorRect
var _panel: PanelContainer
var _title_label: Label
var _pause_box: VBoxContainer
var _settings_box: VBoxContainer
var _help_box: VBoxContainer
var _items_box: VBoxContainer
var _items_list: VBoxContainer
var _items_status: Label
var _items_confirm_key: String = ""
var _items_focus_name: String = ""
var _mode: String = "" # "", "pause", "settings", "help", "items"
var _return_to_pause: bool = false
var _paused_before_overlay: bool = false
var _mouse_before_overlay: int = Input.MOUSE_MODE_CAPTURED
var _settings_controls: Dictionary = {}
var _syncing_settings: bool = false
## Remapeamento (item 14): captura da próxima entrada e botões por ação.
var _capture: Dictionary = {} # {action, category} enquanto aguarda entrada
var _binding_buttons: Dictionary = {} # "action|category" -> Button
var _binding_feedback: Label
var _help_text: Label
var _pause_buttons: Dictionary = {}
var _pause_build_label: Label
var _settings_tab_pages: Array[Control] = []
var _settings_tab_buttons: Array[Button] = []
var _settings_tab_index: int = 0

var _tutorial_panel: PanelContainer
var _tutorial_label: Label
var _tutorial_flags: Dictionary = {}

var _scene_id: int = 0
var _effects_root: Node3D
var _damage_entries: Array[Dictionary] = []
var _bursts: Array[GPUParticles3D] = []
var _burst_index: int = 0
var _flash_alpha: float = 0.0
var _shake_trauma: float = 0.0
var _hitstop_until_ms: int = 0
var _last_hitstop_ms: int = -10000
var _scan_timer: float = 0.0
var _contrast_originals: Dictionary = {}
var _particle_base_amounts: Dictionary = {}
## Toasts de conquistas (item 13), fila acima de gameplay/menus.
var _achievement_toast: PanelContainer
var _achievement_label: Label
var _achievement_queue: Array = []
var _objective_panel: PanelContainer
var _objective_label: Label
var _objective_until_ms: int = 0
var _achievement_until_ms: int = 0
var _achievement_signal_connected: bool = false
## Indicadores direcionais de primeira pessoa (etapa 21): dano recebido e
## ameaça próxima fora do campo de visão, ao redor do crosshair.
var _damage_direction_label: Label
var _threat_direction_label: Label
var _first_person_crosshair: Label
var _damage_direction: Vector3 = Vector3.ZERO
var _damage_direction_timer: float = 0.0
var _damage_direction_strength: float = 0.0
var _threat_direction: Vector3 = Vector3.ZERO
var _threat_timer: float = 0.0
var _threat_scan_timer: float = 0.0
## Overlay de desempenho (etapa 31): amostragem barata por frame (um float
## num anel), texto recalculado a 3 Hz só quando ligado. Fica no canto
## superior direito, abaixo do status contextual/toast, e continua visível
## em menus/pausa/configurações para conferir o efeito ao alternar.
var _perf_panel: PanelContainer
var _perf_label: Label
var _perf_frame_ms: Array[float] = []
var _perf_last_usec: int = 0
var _perf_update_timer: float = 0.0
var _perf_mode_cache: int = -1
## Scans periódicos escalonados (etapa 31): um por vez, com skip quando
## nada mudou — antes os três juntos custavam ~110 ms a cada 0,75 s.
var _scan_step: int = 0
var _hud_scale_applied: float = -1.0
var _particle_quality_applied: int = -1
var _contrast_applied: int = -1
var _scene_has_crosshair_cache: bool = false
var _crosshair_scene_id: int = -1


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_global_theme()
	_build_ui()
	_build_tutorial()
	var settings := _settings()
	if settings != null and settings.has_signal("settings_changed"):
		settings.settings_changed.connect(func(key: String):
			_refresh_settings_controls()
			# Só o scan afetado roda de novo; o resto mantém o escalonamento.
			match key:
				"hud_scale":
					_hud_scale_applied = -1.0
					_scan_step = 0
					_scan_timer = 0.0
				"particle_quality":
					_particle_quality_applied = -1
					_scan_step = 1
					_scan_timer = 0.0
				"high_contrast_telegraphs":
					_contrast_applied = -1
					_scan_step = 2
					_scan_timer = 0.0
				"performance_overlay":
					_perf_mode_cache = -1
					_refresh_performance_overlay(true)
				"":
					_hud_scale_applied = -1.0
					_particle_quality_applied = -1
					_contrast_applied = -1
					_perf_mode_cache = -1
					_scan_timer = 0.0
					_refresh_performance_overlay(true)
		)
	_refresh_tutorial()
	_refresh_prompts()
	var localization := get_node_or_null("/root/Localization")
	if localization != null and localization.has_signal("language_changed"):
		localization.language_changed.connect(func(_locale: String):
			_refresh_prompts()
			_refresh_tutorial()
			_refresh_binding_rows()
			_refresh_settings_controls()
			if _mode == "items":
				_refresh_items()
		)
	var input_manager := get_node_or_null("/root/InputManager")
	if input_manager != null and input_manager.has_signal("device_changed"):
		input_manager.device_changed.connect(func(_device: String):
			_refresh_prompts()
			_refresh_tutorial()
		)
	_connect_achievement_signal.call_deferred()


func _settings() -> Node:
	return get_node_or_null("/root/GameSettings")


func _audio() -> Node:
	return get_node_or_null("/root/AudioManager")


func overlay_mode() -> String:
	return _mode


func is_overlay_open() -> bool:
	return _mode != ""


# ------------------------------------------------------------------ entrada

func _input(event: InputEvent) -> void:
	_track_tutorial_input(event)
	if not _capture.is_empty():
		if _handle_capture_input(event):
			get_viewport().set_input_as_handled()
		return
	if _mode == "settings" and _handle_settings_tab_input(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause_game") or event.is_action_pressed("ui_cancel"):
		if _mode != "":
			close_overlay()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("pause_game"):
			if _in_main_menu():
				return
			# Loja/terrenos/level up/DevMode fecham com Esc/B nas próprias
			# telas; não abrir pausa por cima deles. Start também fica
			# reservado nesses contextos para não empilhar menus.
			if _blocking_panel_open():
				return
			open_pause()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("open_settings"):
		open_settings(_mode == "pause" or _return_to_pause)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("open_help"):
		open_help(_mode == "pause" or _return_to_pause)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if (key == KEY_ENTER or key == KEY_KP_ENTER) and _mode == "" and _tutorial_visible():
			if event.ctrl_pressed:
				dismiss_tutorial()
			else:
				advance_tutorial()
			get_viewport().set_input_as_handled()


func _blocking_panel_open() -> bool:
	var scene := get_tree().current_scene
	if scene != null:
		var level_ui := scene.get_node_or_null("LevelUpUI")
		if level_ui != null and bool(level_ui.get("is_open")):
			return true
		var shop := scene.find_child("ShopPanel", true, false)
		if shop != null and (shop as CanvasItem).visible:
			return true
		var codex := scene.find_child("CodexPanel", true, false)
		if codex != null and (codex as CanvasItem).visible:
			return true
		var config := scene.find_child("BossConfigPanel", true, false)
		if config != null and (config as CanvasItem).visible:
			return true
	var dev := get_node_or_null("/root/DevMode")
	if dev != null:
		var panel := dev.find_child("PanelContainer", false, false)
		# O painel do DevMode é filho direto sem nome próprio estável;
		# qualquer PanelContainer visível no autoload conta como aberto.
		for child in dev.get_children():
			if child is PanelContainer and (child as PanelContainer).visible:
				return true
		if panel != null and (panel as CanvasItem).visible:
			return true
	return false


func _result_panel_open() -> bool:
	var end_panel := get_tree().root.find_child("RunEndPanel", true, false)
	return end_panel != null and (end_panel as CanvasItem).visible


# -------------------------------------------------------------------- menus

func open_pause() -> void:
	_open_overlay("pause", false)
	_play_ui("pause")


func open_settings(from_pause: bool = false) -> void:
	_open_overlay("settings", from_pause)
	_refresh_settings_controls()
	_play_ui("ui_click")


func open_help(from_pause: bool = false) -> void:
	_open_overlay("help", from_pause)
	_play_ui("ui_click")


## Inventário de itens comuns + venda/troca (etapa 30), a partir da pausa.
func open_items() -> void:
	_items_confirm_key = ""
	_open_overlay("items", true)
	_play_ui("ui_click")


func _open_overlay(mode: String, from_pause: bool) -> void:
	if _mode == "":
		_paused_before_overlay = get_tree().paused
		_mouse_before_overlay = Input.mouse_mode
	_return_to_pause = from_pause and mode != "pause"
	_mode = mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_root.visible = true
	_title_label.text = {
		"pause": "PAUSA",
		"settings": "CONFIGURAÇÕES",
		"help": "AJUDA E CONTROLES",
		"items": "ITENS COMUNS",
	}.get(mode, "MENU")
	_pause_box.visible = mode == "pause"
	_settings_box.visible = mode == "settings"
	_help_box.visible = mode == "help"
	_items_box.visible = mode == "items"
	_refresh_pause_buttons()
	_refresh_pause_build()
	if mode == "items":
		_refresh_items()
	_refresh_tutorial()
	_grab_first_focus.call_deferred()


func close_overlay() -> void:
	if _mode == "":
		return
	if _mode in ["settings", "help", "items"] and _return_to_pause:
		_return_to_pause = false
		_open_overlay("pause", false)
		_play_ui("ui_click")
		return
	_mode = ""
	_return_to_pause = false
	_root.visible = false
	_refresh_tutorial()
	get_tree().paused = _paused_before_overlay
	if _blocking_panel_open() or _result_panel_open() or _paused_before_overlay:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = _mouse_before_overlay
	_play_ui("ui_click")


func _refresh_pause_buttons() -> void:
	var in_arena := _in_arena()
	for button_name in ["PauseRestart", "PauseHub", "PauseItems"]:
		var btn := _pause_box.find_child(button_name, false, false) as Button
		if btn != null:
			btn.disabled = not in_arena


## Build detalhada sai do HUD permanente e mora na pausa (etapa 30).
func _refresh_pause_build() -> void:
	if _pause_build_label == null:
		return
	var scene := get_tree().current_scene
	var build := scene.get_node_or_null("RunBuild") if scene != null and _in_arena() else null
	if build == null or not build.has_method("summary_text"):
		_pause_build_label.visible = false
		return
	_pause_build_label.text = str(build.call("summary_text"))
	_pause_build_label.visible = true


func _in_main_menu() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path.ends_with("main_menu.tscn")


func _in_arena() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path.ends_with("boss_arena.tscn")


func _on_continue_pressed() -> void:
	close_overlay()


func _on_restart_pressed() -> void:
	var scene := get_tree().current_scene
	_mode = ""
	_root.visible = false
	get_tree().paused = false
	Engine.time_scale = 1.0
	if scene != null and scene.has_method("_restart_encounter"):
		scene.call("_restart_encounter")
	_play_ui("choice")


func _on_hub_pressed() -> void:
	_mode = ""
	_root.visible = false
	get_tree().paused = false
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().change_scene_to_file("res://arenas/debug_hub.tscn")
	_play_ui("choice")


func _on_main_menu_pressed() -> void:
	_mode = ""
	_return_to_pause = false
	_root.visible = false
	get_tree().paused = false
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://arenas/main_menu.tscn")
	_play_ui("choice")


func _play_ui(sfx_id: String) -> void:
	var audio := _audio()
	if audio != null:
		audio.call("play_sfx", sfx_id)


# ----------------------------------------------------------------- tutorial

func tutorial_step() -> int:
	var settings := _settings()
	return int(settings.call("get_int", "tutorial_step")) if settings != null else 99


func _tutorial_visible() -> bool:
	var settings := _settings()
	return settings != null and not _in_main_menu() and not bool(settings.call("get_bool", "tutorial_seen"))


func dismiss_tutorial() -> void:
	var settings := _settings()
	if settings != null:
		settings.call("set_value", "tutorial_seen", true)
	_refresh_tutorial()
	_play_ui("choice")
	var scene := get_tree().current_scene
	if scene != null and scene.scene_file_path.ends_with("debug_hub.tscn"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		show_objective("Objetivo: aproxime-se do portal TERRENOS e pressione E para escolher a Floresta 1.")


func restart_tutorial() -> void:
	var settings := _settings()
	if settings != null:
		settings.call("set_value", "tutorial_seen", false, false)
		settings.call("set_value", "tutorial_step", 0)
	_tutorial_flags.clear()
	_refresh_tutorial()


func advance_tutorial() -> void:
	var settings := _settings()
	if settings == null or not _tutorial_visible():
		return
	var step := tutorial_step() + 1
	_tutorial_flags.clear()
	if step > 5:
		dismiss_tutorial()
		return
	settings.call("set_value", "tutorial_step", step)
	_refresh_tutorial()
	_play_ui("choice")


func _set_tutorial_step(step: int) -> void:
	var settings := _settings()
	if settings == null or not _tutorial_visible() or tutorial_step() == step:
		return
	_tutorial_flags.clear()
	settings.call("set_value", "tutorial_step", step)
	_refresh_tutorial()


func tutorial_panel_visible() -> bool:
	return _tutorial_panel != null and _tutorial_panel.visible


func _refresh_tutorial() -> void:
	if _tutorial_panel == null:
		return
	var visible := _tutorial_visible() and _mode == "" and not _codex_or_shop_open() and not _result_panel_open()
	_tutorial_panel.visible = visible
	if not visible:
		return
	var im := get_node_or_null("/root/InputManager")
	var pr := func(action: String) -> String:
		return str(im.call("prompt", action)) if im != null else "[?]"
	var gamepad := im != null and bool(im.call("is_gamepad_active"))
	var texts := [
		"① Mova-se com %s e gire a câmera com %s. %s alterna 1ª/3ª pessoa.\nAproxime-se da PORTA: TERRENOS e pressione %s." % [
			"analógico esquerdo" if gamepad else "WASD", "analógico direito" if gamepad else "mouse",
			pr.call("toggle_camera"), pr.call("interact")],
		"② No painel, escolha o modo e a Floresta 1. A loja fica fora da run:\ncompre personagens, habilidades e opções com moedas.",
		"③ Na preparação: %s atira, %s dá dash\n(toque) ou corre (segurar), %s pula." % [
			pr.call("primary_attack"), pr.call("dash"), pr.call("jump")],
		"④ Derrote monstros e colete XP.\nObjetivos opcionais ficam no canto inferior direito.",
		"⑤ Ao subir de nível, escolha 1 de 3 cartas (%s).\nMonte sinergias para preparar a build contra o boss." % (
			"D-pad/analógico + A" if gamepad else "clique ou 1/2/3"),
		"⑥ Quando o timer zerar o boss surge. Sentiu-se pronto antes?\nPressione %s duas vezes para invocar com bônus de moedas." % pr.call("summon_boss"),
	]
	_tutorial_label.text = "TUTORIAL  %d/6\n%s\n%s" % [
		mini(6, tutorial_step() + 1),
		texts[clampi(tutorial_step(), 0, texts.size() - 1)],
		"Complete a ação para avançar  •  %s ajuda" % pr.call("open_help") if gamepad
			else "[Enter] avançar  •  [Ctrl+Enter] pular  •  [H] ajuda",
	]


func _track_tutorial_input(event: InputEvent) -> void:
	if not _tutorial_visible():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_tutorial_flags["mouse"] = true
	if event is InputEventJoypadMotion and (event as InputEventJoypadMotion).axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y] \
			and absf((event as InputEventJoypadMotion).axis_value) > 0.35:
		_tutorial_flags["mouse"] = true
	if event.is_action_pressed("move_left") or event.is_action_pressed("move_right") \
			or event.is_action_pressed("move_forward") or event.is_action_pressed("move_back"):
		_tutorial_flags["move"] = true
	if event.is_action_pressed("primary_attack"):
		_tutorial_flags["shoot"] = true
	if event.is_action_pressed("dash"):
		_tutorial_flags["dash"] = true
	if event.is_action_pressed("interact"):
		_tutorial_flags["interact"] = true


func _codex_or_shop_open() -> bool:
	var scene := get_tree().current_scene
	if scene == null:
		return false
	for panel_name in ["CodexPanel", "ShopPanel"]:
		var panel := scene.find_child(panel_name, true, false)
		if panel != null and (panel as CanvasItem).visible:
			return true
	return false


func _update_tutorial_context() -> void:
	if _tutorial_panel != null:
		var should_show := _tutorial_visible() and _mode == "" and not _codex_or_shop_open() and not _result_panel_open()
		if _tutorial_panel.visible != should_show:
			_refresh_tutorial()
	if not _tutorial_visible() or _mode != "":
		return
	var step := tutorial_step()
	var scene := get_tree().current_scene
	var scene_path := scene.scene_file_path if scene != null else ""
	if _in_arena() and step < 2:
		_set_tutorial_step(2)
		return
	match step:
		0:
			if bool(_tutorial_flags.get("move", false)) and bool(_tutorial_flags.get("mouse", false)):
				advance_tutorial()
		1:
			if _in_arena():
				_set_tutorial_step(2)
		2:
			if bool(_tutorial_flags.get("shoot", false)) and bool(_tutorial_flags.get("dash", false)):
				advance_tutorial()
		3:
			var manager := get_tree().get_first_node_in_group("run_manager")
			if manager != null and int(manager.get("total_xp_collected")) > 0:
				advance_tutorial()
		4:
			var build := get_tree().get_first_node_in_group("run_build")
			if build != null and not (build.get("stacks") as Dictionary).is_empty():
				advance_tutorial()
		5:
			var manager2 := get_tree().get_first_node_in_group("run_manager")
			if manager2 != null and str(manager2.call("phase_name")) in ["boss", "victory", "defeated"]:
				dismiss_tutorial()
			elif scene_path.ends_with("debug_hub.tscn"):
				pass


# ----------------------------------------------------------------- feedback

func damage_number(world_pos: Vector3, amount: float, color: Color = Color.WHITE, big: bool = false) -> void:
	var settings := _settings()
	if settings == null or not bool(settings.call("get_bool", "damage_numbers")) or amount <= 0.0:
		return
	_ensure_effects_root()
	if _effects_root == null:
		return
	# Agrega acertos próximos e recentes (habilidades em área não viram
	# dezenas de rótulos): soma no número existente e renova a vida dele.
	for entry in _damage_entries:
		if entry.get("active", false) and float(entry.get("age", 0.0)) < 0.35 \
				and (entry["pos"] as Vector3).distance_to(world_pos) < 1.35:
			entry["total"] = float(entry["total"]) + amount
			entry["age"] = 0.0
			entry["big"] = bool(entry["big"]) or big
			_update_damage_label(entry)
			return
	var cap: int = [12, 20, DAMAGE_NUMBER_POOL][clampi(int(settings.call("get_int", "particle_quality")), 0, 2)]
	var active_count := 0
	var free_entry: Dictionary = {}
	for entry in _damage_entries:
		if entry.get("active", false):
			active_count += 1
		elif free_entry.is_empty():
			free_entry = entry
	if active_count >= cap:
		return
	if free_entry.is_empty() or not is_instance_valid(free_entry.get("label", null)):
		if free_entry.is_empty() and _damage_entries.size() >= DAMAGE_NUMBER_POOL:
			return
		var label := Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.font_size = 42
		label.pixel_size = 0.009
		label.outline_size = 8
		label.outline_modulate = Color(0.02, 0.03, 0.06, 0.9)
		_effects_root.add_child(label)
		if free_entry.is_empty():
			free_entry = {"label": label, "active": false, "age": 0.0, "total": 0.0,
				"pos": Vector3.ZERO, "color": Color.WHITE, "big": false}
			_damage_entries.append(free_entry)
		else:
			free_entry["label"] = label
	free_entry["active"] = true
	free_entry["age"] = 0.0
	free_entry["total"] = amount
	free_entry["pos"] = world_pos + Vector3(randf_range(-0.35, 0.35), 0.55, randf_range(-0.35, 0.35))
	free_entry["color"] = color
	free_entry["big"] = big
	_update_damage_label(free_entry)


func damage_number_count() -> int:
	var count := 0
	for entry in _damage_entries:
		if entry.get("active", false):
			count += 1
	return count


func _update_damage_label(entry: Dictionary) -> void:
	if not is_instance_valid(entry.get("label", null)):
		entry["active"] = false
		return
	var label := entry["label"] as Label3D
	label.text = "%.0f" % float(entry["total"])
	label.modulate = entry["color"]
	label.font_size = 58 if bool(entry["big"]) else 42
	label.global_position = entry["pos"]
	label.visible = true


func burst(world_pos: Vector3, color: Color, amount_scale: float = 1.0) -> void:
	var settings := _settings()
	if settings == null:
		return
	_ensure_effects_root()
	if _effects_root == null or _bursts.is_empty():
		return
	var quality := clampi(int(settings.call("get_int", "particle_quality")), 0, 2)
	var particles = _bursts[_burst_index % _bursts.size()]
	_burst_index += 1
	if not is_instance_valid(particles):
		return
	particles.amount = clampi(int(round([14, 24, 36][quality] * amount_scale)), 6, 72)
	var material := particles.process_material as ParticleProcessMaterial
	if material != null:
		material.color = color
	particles.global_position = world_pos
	particles.restart()
	particles.emitting = true


func flash(color: Color, strength: float = 0.35) -> void:
	var settings := _settings()
	if settings == null:
		return
	var intensity := float(settings.call("get_float", "flash_intensity"))
	if intensity <= 0.001:
		return
	_flash.color = Color(color.r, color.g, color.b, 1.0)
	_flash_alpha = clampf(strength, 0.0, 0.65) * intensity
	_flash.color.a = _flash_alpha


func shake(amount: float) -> void:
	var settings := _settings()
	if settings == null:
		return
	_shake_trauma = clampf(
		_shake_trauma + amount * float(settings.call("get_float", "camera_shake")),
		0.0, 1.0
	)


## Dano vindo de fora da visão em primeira pessoa: seta vermelha ao redor
## do crosshair apontando para a origem, acompanhando a câmera ao girar.
func directional_damage(source_pos: Vector3, amount: float = 1.0) -> void:
	var settings := _settings()
	if settings != null and not bool(settings.call("get_bool", "directional_indicators")):
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null or source_pos == Vector3.ZERO:
		return
	var rig := player.get_node_or_null("CameraRig")
	if rig == null or not bool(rig.call("is_first_person")):
		return
	var direction := source_pos - player.global_position
	direction.y = 0.0
	if direction.length_squared() < 0.01:
		return
	_damage_direction = direction.normalized()
	_damage_direction_timer = 0.95
	_damage_direction_strength = clampf(0.45 + amount / 35.0, 0.45, 1.0)


func directional_damage_visible() -> bool:
	return _damage_direction_label != null and _damage_direction_label.visible


func threat_indicator_visible() -> bool:
	return _threat_direction_label != null and _threat_direction_label.visible


func first_person_crosshair_visible() -> bool:
	return _first_person_crosshair != null and _first_person_crosshair.visible


func hitstop(duration: float = 0.045, time_scale: float = 0.08) -> void:
	var settings := _settings()
	if settings == null or not bool(settings.call("get_bool", "hitstop_enabled")):
		return
	if get_tree().paused or _mode != "":
		return
	var now := Time.get_ticks_msec()
	if now - _last_hitstop_ms < 220:
		return
	_last_hitstop_ms = now
	Engine.time_scale = clampf(time_scale, 0.02, 0.5)
	_hitstop_until_ms = now + int(duration * 1000.0)


func _ensure_effects_root() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	if _effects_root != null and is_instance_valid(_effects_root) \
			and scene.is_ancestor_of(_effects_root):
		return
	_damage_entries.clear()
	_bursts.clear()
	_effects_root = Node3D.new()
	_effects_root.name = "PolishEffects"
	scene.add_child(_effects_root)
	for i in range(BURST_POOL):
		var particles := GPUParticles3D.new()
		particles.name = "Burst%d" % i
		particles.amount = 24
		particles.lifetime = 0.78
		particles.one_shot = true
		particles.explosiveness = 0.92
		particles.visibility_aabb = AABB(Vector3(-8, -8, -8), Vector3(16, 16, 16))
		particles.emitting = false
		var material := ParticleProcessMaterial.new()
		material.direction = Vector3.UP
		material.spread = 180.0
		material.initial_velocity_min = 2.8
		material.initial_velocity_max = 6.6
		material.gravity = Vector3(0.0, -5.4, 0.0)
		material.damping_min = 1.4
		material.damping_max = 2.8
		# Esfera de 0,13 m de diâmetro * escala 0,55–1,10 = ~0,07–0,14 m.
		# Antes: quad 0,16 * escala 0,045–0,11 = 0,007–0,018 m, invisível.
		material.scale_min = 0.55
		material.scale_max = 1.10
		material.scale_curve = _burst_scale_curve()
		material.color_ramp = _burst_color_ramp()
		material.color = Color.WHITE
		particles.process_material = material
		var sphere := SphereMesh.new()
		sphere.radius = 0.065
		sphere.height = 0.13
		sphere.radial_segments = 10
		sphere.rings = 5
		var sphere_mat := StandardMaterial3D.new()
		sphere_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sphere_mat.vertex_color_use_as_albedo = true
		sphere_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sphere_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sphere.material = sphere_mat
		particles.draw_pass_1 = sphere
		_effects_root.add_child(particles)
		_bursts.append(particles)


func _burst_scale_curve() -> CurveTexture:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.55))
	curve.add_point(Vector2(0.18, 1.0))
	curve.add_point(Vector2(0.72, 0.82))
	curve.add_point(Vector2(1.0, 0.08))
	var texture := CurveTexture.new()
	texture.curve = curve
	return texture


func _burst_color_ramp() -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.62, Color(1, 1, 1, 0.82))
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture


# ------------------------------------------------------------------- ciclo

func _process(delta: float) -> void:
	# Hitstop usa relógio real: o delta aqui já vem escalado.
	if _hitstop_until_ms > 0 and Time.get_ticks_msec() >= _hitstop_until_ms:
		_hitstop_until_ms = 0
		if not get_tree().paused:
			Engine.time_scale = 1.0
	if _flash_alpha > 0.0:
		_flash_alpha = maxf(0.0, _flash_alpha - delta * 2.8)
		_flash.color.a = _flash_alpha
	_update_shake(delta)
	_update_directional_indicators(delta)
	_update_damage_numbers(delta)
	_update_tutorial_context()
	_update_achievement_toast()
	_update_objective_toast()
	_track_scene()
	_sample_performance_frame()
	_perf_update_timer -= delta
	if _perf_update_timer <= 0.0:
		_perf_update_timer = 1.0 / 3.0
		_refresh_performance_overlay()
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		# Um scan por vez a cada 0,25 s (ciclo completo em 0,75 s, como
		# antes), nunca os três no mesmo frame.
		_scan_timer = 0.25
		match _scan_step % 3:
			0:
				_apply_hud_scale()
			1:
				_apply_particle_quality()
			2:
				_apply_high_contrast()
		_scan_step += 1


func _track_scene() -> void:
	var scene := get_tree().current_scene
	var id := scene.get_instance_id() if scene != null else 0
	if id == _scene_id:
		return
	_scene_id = id
	_effects_root = null
	_damage_entries.clear()
	_bursts.clear()
	_contrast_originals.clear()
	_particle_base_amounts.clear()
	_hud_scale_applied = -1.0
	_particle_quality_applied = -1
	_contrast_applied = -1
	_scan_timer = 0.0
	_refresh_tutorial()
	if scene != null and not _in_arena():
		var audio := _audio()
		if audio != null:
			audio.call("set_music_context", "hub", 0)


func _update_shake(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if _shake_trauma <= 0.001:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		return
	_shake_trauma = maxf(0.0, _shake_trauma - delta * 2.6)
	var strength := _shake_trauma * _shake_trauma * 0.16
	camera.h_offset = randf_range(-strength, strength)
	camera.v_offset = randf_range(-strength, strength)


func _update_damage_numbers(delta: float) -> void:
	for entry in _damage_entries:
		if not entry.get("active", false):
			continue
		entry["age"] = float(entry["age"]) + delta
		if not is_instance_valid(entry.get("label", null)):
			entry["active"] = false
			continue
		var label := entry["label"] as Label3D
		var pos := entry["pos"] as Vector3
		pos.y += delta * 1.35
		entry["pos"] = pos
		label.global_position = pos
		var color := entry["color"] as Color
		color.a = clampf(1.0 - float(entry["age"]) / 0.85, 0.0, 1.0)
		label.modulate = color
		if float(entry["age"]) >= 0.85:
			entry["active"] = false
			label.visible = false


## Tema global de UI (item 18): botões com fundo/borda coesos e foco de
## gamepad/teclado bem visível (borda ciano grossa) em todas as telas.
## Overrides locais (cartas, abas) continuam valendo por cima.
func _apply_global_theme() -> void:
	var theme := Theme.new()
	theme.set_default_font_size(15)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.10, 0.13, 0.20, 0.95)
	normal.border_color = Color(0.35, 0.50, 0.70, 0.55)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(6)
	normal.set_content_margin_all(8.0)
	normal.content_margin_top = 4.0
	normal.content_margin_bottom = 4.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.16, 0.22, 0.34, 0.98)
	hover.border_color = Color(0.55, 0.85, 1.0, 0.9)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.10, 0.30, 0.42, 0.98)
	pressed.border_color = Color(0.55, 0.95, 1.0, 1.0)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0, 0, 0, 0)
	focus.border_color = Color(0.55, 0.95, 1.0, 1.0)
	focus.set_border_width_all(3)
	focus.set_corner_radius_all(6)
	focus.set_content_margin_all(8.0)
	focus.content_margin_top = 4.0
	focus.content_margin_bottom = 4.0
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.07, 0.08, 0.11, 0.85)
	disabled.border_color = Color(0.30, 0.34, 0.42, 0.4)
	theme.set_stylebox("normal", "Button", normal)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", pressed)
	theme.set_stylebox("focus", "Button", focus)
	theme.set_stylebox("disabled", "Button", disabled)
	theme.set_color("font_color", "Button", Color(0.92, 0.96, 1.0))
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color(0.55, 0.60, 0.68))
	theme.set_color("font_color", "Label", Color(0.92, 0.96, 1.0))
	get_tree().root.theme = theme


# ------------------------------------------------- acessibilidade aplicada

func _apply_hud_scale() -> void:
	var settings := _settings()
	if settings == null:
		return
	var scale := float(settings.call("get_float", "hud_scale"))
	# Etapa 31: reaplicar o mesmo tamanho em centenas de controles a cada
	# 0,75 s invalidava tema/layout e custava ~110 ms (pior hitch do jogo).
	# Agora cada controle guarda o tamanho aplicado e só muda se diferir;
	# controles novos (chips, cartas) são pegos no próximo ciclo.
	var scale_changed := not is_equal_approx(scale, _hud_scale_applied)
	_hud_scale_applied = scale
	var roots: Array[Node] = []
	if get_tree().current_scene != null:
		roots.append(get_tree().current_scene)
	for autoload_name in ["DevMode"]:
		var node := get_node_or_null("/root/" + autoload_name)
		if node != null:
			roots.append(node)
	roots.append(self)
	for root in roots:
		for node in root.find_children("*", "Control", true, false):
			var control := node as Control
			if control == null:
				continue
			if not control.has_meta("polish_base_font_size"):
				control.set_meta("polish_base_font_size", control.get_theme_font_size("font_size"))
			var base := int(control.get_meta("polish_base_font_size"))
			if base <= 0:
				continue
			var target := maxi(9, int(round(base * scale)))
			if not scale_changed and control.has_meta("polish_applied_font_size") \
					and int(control.get_meta("polish_applied_font_size")) == target:
				continue
			control.set_meta("polish_applied_font_size", target)
			control.add_theme_font_size_override("font_size", target)


func _apply_particle_quality() -> void:
	var settings := _settings()
	var scene := get_tree().current_scene
	if settings == null or scene == null:
		return
	var quality := clampi(int(settings.call("get_int", "particle_quality")), 0, 2)
	var factor: float = [0.35, 0.7, 1.0][quality]
	var quality_changed := quality != _particle_quality_applied
	_particle_quality_applied = quality
	for node in scene.find_children("*", "GPUParticles3D", true, false):
		var particles := node as GPUParticles3D
		# Bursts do pool já recebem quantidade pela qualidade em burst();
		# o scan não pode sobrescrever um burst importante em andamento.
		if particles.name.begins_with("Burst"):
			continue
		var id := particles.get_instance_id()
		if not _particle_base_amounts.has(id):
			_particle_base_amounts[id] = particles.amount
		elif not quality_changed:
			continue # já aplicado; emissores novos entram pelo ramo acima
		var target_amount := maxi(2, int(round(float(_particle_base_amounts[id]) * factor)))
		if particles.amount != target_amount:
			particles.amount = target_amount


func _apply_high_contrast() -> void:
	var settings := _settings()
	var scene := get_tree().current_scene
	if settings == null or scene == null:
		return
	var enabled := bool(settings.call("get_bool", "high_contrast_telegraphs"))
	var enabled_key := 1 if enabled else 0
	if not enabled and _contrast_originals.is_empty() and _contrast_applied == 0:
		return # desligado e nada para restaurar: nem varre a cena
	_contrast_applied = enabled_key
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := node as MeshInstance3D
		# Classificação por nome é estável por nó: cache em meta evita
		# to_lower + buscas de substring em toda mesh a cada ciclo.
		if mesh_inst.has_meta("polish_telegraph_kind"):
			var kind := int(mesh_inst.get_meta("polish_telegraph_kind"))
			if kind == 0:
				continue
			_apply_contrast_to(mesh_inst, enabled, kind == 2)
			continue
		var lower_name := mesh_inst.name.to_lower()
		# Marcadores amigos (ex.: meteoro do jogador) nunca viram "perigo".
		if "friendly" in lower_name:
			mesh_inst.set_meta("polish_telegraph_kind", 0)
			continue
		var is_telegraph := "telegraph" in lower_name or "warning" in lower_name \
			or "danger" in lower_name or "safe" in lower_name \
			or "spawnring" in lower_name or "rootrunering" in lower_name
		if not is_telegraph:
			mesh_inst.set_meta("polish_telegraph_kind", 0)
			continue
		var safe := "safe" in lower_name
		mesh_inst.set_meta("polish_telegraph_kind", 2 if safe else 1)
		_apply_contrast_to(mesh_inst, enabled, safe)


func _apply_contrast_to(mesh_inst: MeshInstance3D, enabled: bool, safe: bool) -> void:
	var id := mesh_inst.get_instance_id()
	if enabled:
		if _contrast_originals.has(id):
			return # material de contraste já aplicado neste ciclo de vida
		_contrast_originals[id] = mesh_inst.material_override
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.15, 1.0, 0.95, 0.92) if safe else Color(1.0, 0.92, 0.08, 0.94)
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = 3.2
		mesh_inst.material_override = mat
	elif _contrast_originals.has(id):
		mesh_inst.material_override = _contrast_originals[id]
		_contrast_originals.erase(id)


# ------------------------------------------------- overlay de desempenho
#
# Etapa 31: Configurações > Vídeo > Desempenho (FPS): Desligado/FPS/
# Detalhado (persistente, settings v5). Compacto no canto superior direito
# (abaixo do status contextual e do toast de conquista), sem mouse e sem
# entrar no HUD limpo: desligado por padrão. Continua visível em pausa/
# configurações/menus — é justamente onde o jogador alterna e confere.
# Texto recalculado a 3 Hz; amostragem é um float por frame num anel de
# 240 frames (~4 s a 60 FPS) para média e 1% low estáveis.

const PERF_SAMPLE_CAP := 240


func _build_performance_overlay() -> void:
	_perf_panel = PanelContainer.new()
	_perf_panel.name = "PerformanceOverlay"
	_perf_panel.anchor_left = 1.0
	_perf_panel.anchor_right = 1.0
	_perf_panel.offset_left = -252.0
	_perf_panel.offset_top = 100.0
	_perf_panel.offset_right = -12.0
	_perf_panel.offset_bottom = 132.0
	_perf_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_panel.set_meta("localization_skip", true)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.04, 0.07, 0.62)
	style.border_color = Color(0.45, 0.85, 1.0, 0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(7.0)
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	_perf_panel.add_theme_stylebox_override("panel", style)
	_perf_label = Label.new()
	_perf_label.name = "PerformanceOverlayLabel"
	_perf_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_label.add_theme_font_size_override("font_size", 13)
	_perf_label.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0, 0.95))
	_perf_panel.add_child(_perf_label)
	_perf_panel.visible = false
	add_child(_perf_panel)


func performance_overlay_mode() -> int:
	var settings := _settings()
	if settings == null:
		return 0
	return clampi(int(settings.call("get_int", "performance_overlay")), 0, 2)


func performance_overlay_visible() -> bool:
	return _perf_panel != null and _perf_panel.visible


func performance_overlay_text() -> String:
	return _perf_label.text if _perf_label != null else ""


func _sample_performance_frame() -> void:
	var now := Time.get_ticks_usec()
	if _perf_last_usec > 0:
		var frame_ms := clampf(float(now - _perf_last_usec) / 1000.0, 0.0, 250.0)
		_perf_frame_ms.append(frame_ms)
		if _perf_frame_ms.size() > PERF_SAMPLE_CAP:
			_perf_frame_ms.remove_at(0)
	_perf_last_usec = now


## Estatísticas do anel: {fps, frame_ms, low1_fps}. Público para smoke.
func performance_stats() -> Dictionary:
	if _perf_frame_ms.is_empty():
		return {"fps": 0.0, "frame_ms": 0.0, "low1_fps": 0.0, "samples": 0}
	var total := 0.0
	for value in _perf_frame_ms:
		total += value
	var avg_ms := total / float(_perf_frame_ms.size())
	var sorted := _perf_frame_ms.duplicate()
	sorted.sort()
	var tail := maxi(1, int(ceil(float(sorted.size()) * 0.01)))
	var tail_total := 0.0
	for i in range(sorted.size() - tail, sorted.size()):
		tail_total += sorted[i]
	var tail_avg := tail_total / float(tail)
	return {
		"fps": 1000.0 / avg_ms if avg_ms > 0.0 else 0.0,
		"frame_ms": avg_ms,
		"low1_fps": 1000.0 / tail_avg if tail_avg > 0.0 else 0.0,
		"samples": _perf_frame_ms.size(),
	}


func _perf_word(key: String, fallback: String) -> String:
	var localization := get_node_or_null("/root/Localization")
	if localization != null and localization.has_method("t"):
		var text := str(localization.call("t", key))
		if text != key:
			return text
	return fallback


func _active_group_count(group_name: String) -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group(group_name):
		if is_instance_valid(node) and (not ("active" in node) or bool(node.get("active"))):
			count += 1
	return count


func _refresh_performance_overlay(force: bool = false) -> void:
	if _perf_panel == null or _perf_label == null:
		return
	var mode := performance_overlay_mode()
	if mode == 0:
		_perf_panel.visible = false
		_perf_mode_cache = 0
		return
	if not force and mode == _perf_mode_cache and not _perf_panel.visible:
		return
	_perf_mode_cache = mode
	var stats := performance_stats()
	var fps := float(stats["fps"])
	var low1 := float(stats["low1_fps"])
	if mode == 1:
		_perf_label.text = "FPS %d · 1%% %d" % [int(round(fps)), int(round(low1))]
	else:
		var monsters := 0
		var manager := get_tree().get_first_node_in_group("run_manager")
		if manager != null and manager.has_method("alive_enemy_count"):
			monsters = int(manager.call("alive_enemy_count"))
		var projectiles := _active_group_count("player_projectile") \
			+ _active_group_count("enemy_projectile") \
			+ _active_group_count("boss_projectile")
		_perf_label.text = "FPS %d · 1%% %d · %.1f ms\nproc %.1f · phys %.1f ms\n%s %d · %s %d · %s %d\n%s %d · %s %.0f MB" % [
			int(round(fps)), int(round(low1)), float(stats["frame_ms"]),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			_perf_word("perf.monsters", "monstros"), monsters,
			_perf_word("perf.projectiles", "proj"), projectiles,
			_perf_word("perf.nodes", "nós"),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			_perf_word("perf.draw_calls", "draw"),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			_perf_word("perf.memory", "mem"),
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		]
	_perf_panel.offset_bottom = 100.0 + (32.0 if mode == 1 else 88.0)
	_perf_panel.visible = true


# ----------------------------------------------------------------------- UI

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "PolishRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.01, 0.02, 0.045, 0.78)
	_root.add_child(_dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "PolishPanel"
	_panel.custom_minimum_size = Vector2(740, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.14, 0.99)
	style.border_color = Color(0.45, 0.80, 1.0, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(18.0)
	_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.name = "PolishTitle"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 26)
	vbox.add_child(_title_label)

	_pause_box = _build_pause_box()
	vbox.add_child(_pause_box)
	_items_box = _build_items_box()
	vbox.add_child(_items_box)
	_settings_box = _build_settings_box()
	vbox.add_child(_settings_box)
	_help_box = _build_help_box()
	vbox.add_child(_help_box)

	_flash = ColorRect.new()
	_flash.name = "DamageFlash"
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 0.2, 0.15, 0)
	add_child(_flash)
	_build_directional_indicators()
	_build_achievement_toast()
	_build_objective_toast()
	_build_performance_overlay()


func _build_directional_indicators() -> void:
	_damage_direction_label = _direction_label("DamageDirectionIndicator", Color(1.0, 0.22, 0.16), 46)
	_threat_direction_label = _direction_label("ThreatDirectionIndicator", Color(1.0, 0.62, 0.16), 34)
	_first_person_crosshair = Label.new()
	_first_person_crosshair.name = "FirstPersonCrosshair"
	_first_person_crosshair.text = "+"
	_first_person_crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_first_person_crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_first_person_crosshair.add_theme_font_size_override("font_size", 24)
	_first_person_crosshair.add_theme_color_override("font_color", Color(0.85, 1.0, 1.0, 0.95))
	_first_person_crosshair.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_first_person_crosshair.add_theme_constant_override("outline_size", 6)
	_first_person_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_first_person_crosshair.visible = false
	add_child(_first_person_crosshair)


func _direction_label(label_name: String, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.name = label_name
	label.text = "▲"
	label.custom_minimum_size = Vector2(64, 64)
	label.size = Vector2(64, 64)
	label.pivot_offset = Vector2(32, 32)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.visible = false
	add_child(label)
	return label


func _update_directional_indicators(delta: float) -> void:
	if _damage_direction_label == null:
		return
	_damage_direction_timer = maxf(0.0, _damage_direction_timer - delta)
	_threat_timer = maxf(0.0, _threat_timer - delta)
	_threat_scan_timer -= delta
	var settings := _settings()
	var enabled := settings == null or bool(settings.call("get_bool", "directional_indicators"))
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var rig := player.get_node_or_null("CameraRig") if player != null else null
	var first_person := rig != null and bool(rig.call("is_first_person"))
	var camera := get_viewport().get_camera_3d()
	var show := enabled and first_person and camera != null and _mode == "" and not get_tree().paused
	# Crosshair próprio só onde a cena não tem um (planície/arena inicial);
	# hub e Boss Arena já trazem o deles.
	var scene := get_tree().current_scene
	var scene_id_now := scene.get_instance_id() if scene != null else 0
	if scene_id_now != _crosshair_scene_id:
		_crosshair_scene_id = scene_id_now
		_scene_has_crosshair_cache = scene != null \
			and scene.find_child("Crosshair", true, false) != null
	var scene_has_crosshair := _scene_has_crosshair_cache
	if _first_person_crosshair != null:
		_first_person_crosshair.visible = first_person and _mode == "" and not scene_has_crosshair
		if _first_person_crosshair.visible:
			var viewport_size := get_viewport().get_visible_rect().size
			_first_person_crosshair.size = Vector2(48, 48)
			_first_person_crosshair.position = viewport_size * 0.5 - Vector2(24, 24)
	if show and _threat_scan_timer <= 0.0:
		_threat_scan_timer = 0.12
		_scan_offscreen_threat(player, camera)
	_place_direction_label(
		_damage_direction_label, _damage_direction, camera,
		show and _damage_direction_timer > 0.0,
		clampf(_damage_direction_timer / 0.95, 0.0, 1.0) * _damage_direction_strength,
		0.30
	)
	_place_direction_label(
		_threat_direction_label, _threat_direction, camera,
		show and _threat_timer > 0.0, 0.82, 0.38
	)


func _scan_offscreen_threat(player: Node3D, camera: Camera3D) -> void:
	var forward := -camera.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.01:
		return
	forward = forward.normalized()
	var best_distance := 16.0
	var best_direction := Vector3.ZERO
	for group_name in ["run_enemy", "slime_minion", "vesper_minion", "enemy_projectile", "boss_projectile"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if not (node is Node3D) or not is_instance_valid(node):
				continue
			if node.get("active") == false or node.get("dying") == true:
				continue
			var offset := (node as Node3D).global_position - player.global_position
			offset.y = 0.0
			var distance := offset.length()
			if distance < 0.5 or distance >= best_distance:
				continue
			# Dentro do cone central a ameaça já é legível; avisa só fora dele.
			if forward.dot(offset / distance) > 0.62:
				continue
			best_distance = distance
			best_direction = offset / distance
	if best_direction != Vector3.ZERO:
		_threat_direction = best_direction
		_threat_timer = 0.28


func _place_direction_label(label: Label, world_direction: Vector3, camera: Camera3D,
		visible_now: bool, alpha: float, radius_fraction: float) -> void:
	label.visible = visible_now and world_direction != Vector3.ZERO and camera != null
	if not label.visible:
		return
	var forward := -camera.global_transform.basis.z
	forward.y = 0.0
	var right := camera.global_transform.basis.x
	right.y = 0.0
	if forward.length_squared() < 0.01 or right.length_squared() < 0.01:
		label.visible = false
		return
	forward = forward.normalized()
	right = right.normalized()
	var angle := atan2(world_direction.dot(right), world_direction.dot(forward))
	var viewport_size := get_viewport().get_visible_rect().size
	var radius := minf(viewport_size.x, viewport_size.y) * radius_fraction
	var center := viewport_size * 0.5 + Vector2(sin(angle), -cos(angle)) * radius
	label.size = Vector2(64, 64)
	label.pivot_offset = Vector2(32, 32)
	label.position = center - Vector2(32, 32)
	label.rotation = angle
	var color := label.get_theme_color("font_color")
	color.a = clampf(alpha, 0.0, 1.0)
	label.add_theme_color_override("font_color", color)



func _build_objective_toast() -> void:
	_objective_panel = PanelContainer.new()
	_objective_panel.name = "ObjectiveToast"
	_objective_panel.anchor_left = 0.5
	_objective_panel.anchor_top = 1.0
	_objective_panel.anchor_right = 0.5
	_objective_panel.anchor_bottom = 1.0
	_objective_panel.offset_left = -260.0
	_objective_panel.offset_top = -58.0
	_objective_panel.offset_right = 260.0
	_objective_panel.offset_bottom = -14.0
	_objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.08, 0.13, 0.96)
	style.border_color = Color(0.40, 0.90, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(8)
	_objective_panel.add_theme_stylebox_override("panel", style)
	_objective_label = Label.new()
	_objective_label.name = "ObjectiveToastLabel"
	_objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective_label.add_theme_font_size_override("font_size", 13)
	_objective_label.add_theme_color_override("font_color", Color(0.82, 0.97, 1.0))
	_objective_panel.add_child(_objective_label)
	_objective_panel.visible = false
	add_child(_objective_panel)


func show_objective(text: String) -> void:
	if _objective_panel == null:
		return
	_objective_label.text = text
	_objective_panel.visible = true
	_objective_until_ms = Time.get_ticks_msec() + 4200


func objective_visible() -> bool:
	return _objective_panel != null and _objective_panel.visible


func _update_objective_toast() -> void:
	if _objective_panel != null and _result_panel_open():
		_objective_panel.visible = false
		return
	if _objective_panel != null and _objective_panel.visible and Time.get_ticks_msec() >= _objective_until_ms:
		_objective_panel.visible = false

func _build_achievement_toast() -> void:
	_achievement_toast = PanelContainer.new()
	_achievement_toast.name = "AchievementToast"
	_achievement_toast.anchor_left = 1.0
	_achievement_toast.anchor_right = 1.0
	_achievement_toast.offset_left = -344.0
	_achievement_toast.offset_top = 14.0
	_achievement_toast.offset_right = -14.0
	_achievement_toast.offset_bottom = 72.0
	_achievement_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.07, 0.03, 0.97)
	style.border_color = Color(1.0, 0.78, 0.28)
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(8)
	_achievement_toast.add_theme_stylebox_override("panel", style)
	_achievement_label = Label.new()
	_achievement_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_achievement_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_achievement_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_achievement_label.add_theme_font_size_override("font_size", 13)
	_achievement_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.55))
	_achievement_toast.add_child(_achievement_label)
	_achievement_toast.visible = false
	add_child(_achievement_toast)


func _connect_achievement_signal() -> void:
	var meta := get_node_or_null("/root/MetaProgression")
	if meta == null:
		return
	if not _achievement_signal_connected and meta.has_signal("achievements_unlocked"):
		meta.achievements_unlocked.connect(_on_achievements_unlocked)
		_achievement_signal_connected = true
	# Desbloqueios da migração podem ter acontecido antes deste autoload
	# conectar (PolishOverlay carrega antes do MetaProgression).
	if meta.has_method("consume_achievement_toasts"):
		for unlock in meta.call("consume_achievement_toasts"):
			_queue_achievement_toast(unlock)


func _on_achievements_unlocked(unlocks: Array) -> void:
	var meta := get_node_or_null("/root/MetaProgression")
	if meta != null and meta.has_method("consume_achievement_toasts"):
		meta.call("consume_achievement_toasts")
	for unlock in unlocks:
		_queue_achievement_toast(unlock)


func _queue_achievement_toast(unlock: Variant) -> void:
	if unlock is Dictionary:
		_achievement_queue.append(unlock)


func show_achievement_toast(unlock: Dictionary) -> void:
	_queue_achievement_toast(unlock)
	_update_achievement_toast()


func achievement_toast_visible() -> bool:
	return _achievement_toast != null and _achievement_toast.visible


func achievement_queue_size() -> int:
	return _achievement_queue.size()


## Resultado lista as conquistas; toast por cima do modal só duplicaria.
func clear_achievement_toasts() -> void:
	_achievement_queue.clear()
	_achievement_until_ms = 0
	if _achievement_toast != null:
		_achievement_toast.visible = false


func _update_achievement_toast() -> void:
	if _achievement_toast == null:
		return
	if _result_panel_open():
		clear_achievement_toasts()
		return
	if not _achievement_signal_connected:
		_connect_achievement_signal()
	var now := Time.get_ticks_msec()
	if _achievement_toast.visible and now < _achievement_until_ms:
		return
	if _achievement_queue.is_empty():
		_achievement_toast.visible = false
		return
	var unlock: Dictionary = _achievement_queue.pop_front()
	var title := str(unlock.get("title", ""))
	_achievement_label.text = "★ %s  •  +%d moedas%s" % [
		str(unlock.get("name", "Conquista")),
		int(unlock.get("reward_coins", 0)),
		"  •  Título: " + title if not title.is_empty() else "",
	]
	_achievement_toast.visible = true
	_achievement_until_ms = now + 3000
	var audio := _audio()
	if audio != null:
		audio.call("play_sfx", "level_up", 1.12)


func _menu_button(text: String, button_name: String) -> Button:
	var btn := Button.new()
	btn.name = button_name
	btn.text = text
	btn.custom_minimum_size = Vector2(420, 44)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", 16)
	return btn


func _build_pause_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "PauseBox"
	box.add_theme_constant_override("separation", 8)
	_pause_build_label = Label.new()
	_pause_build_label.name = "PauseBuildSummary"
	_pause_build_label.custom_minimum_size = Vector2(560, 0)
	_pause_build_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_build_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pause_build_label.add_theme_font_size_override("font_size", 13)
	_pause_build_label.add_theme_color_override("font_color", Color(0.78, 0.90, 1.0))
	_pause_build_label.visible = false
	box.add_child(_pause_build_label)
	var continue_btn := _menu_button("Continuar", "PauseContinue")
	_pause_buttons["continue"] = continue_btn
	continue_btn.pressed.connect(_on_continue_pressed)
	box.add_child(continue_btn)
	var items_btn := _menu_button("Itens comuns — vender / trocar", "PauseItems")
	_pause_buttons["items"] = items_btn
	items_btn.pressed.connect(open_items)
	box.add_child(items_btn)
	var settings_btn := _menu_button("Configurações", "PauseSettings")
	_pause_buttons["settings"] = settings_btn
	settings_btn.pressed.connect(func(): open_settings(true))
	box.add_child(settings_btn)
	var help_btn := _menu_button("Ajuda e controles", "PauseHelp")
	_pause_buttons["help"] = help_btn
	help_btn.pressed.connect(func(): open_help(true))
	box.add_child(help_btn)
	var restart_btn := _menu_button("Reiniciar run", "PauseRestart")
	_pause_buttons["restart"] = restart_btn
	restart_btn.pressed.connect(_on_restart_pressed)
	box.add_child(restart_btn)
	var hub_btn := _menu_button("Voltar ao hub", "PauseHub")
	hub_btn.pressed.connect(_on_hub_pressed)
	box.add_child(hub_btn)
	var main_menu_btn := _menu_button("Menu principal", "PauseMainMenu")
	main_menu_btn.pressed.connect(_on_main_menu_pressed)
	box.add_child(main_menu_btn)
	return box


# ------------------------------------- itens comuns: inventário/venda/troca
## Tela da pausa (etapa 30): lista stacks com efeito atual, vender 1 por
## moedas da run, trocar 3 comuns (mesmo item ou misto) por incomum/raro
## e reroll 2->1. Toda ação pede confirmação no segundo clique/toque;
## botões são focáveis (mouse/teclado/gamepad) e o foco é restaurado
## após reconstruir a lista.

func _locale() -> String:
	var localization := get_node_or_null("/root/Localization")
	return str(localization.get("locale")) if localization != null else "pt"


func _t(pt: String, en: String) -> String:
	return en if _locale() == "en" else pt


func _run_build_node() -> Node:
	var scene := get_tree().current_scene
	if scene != null and _in_arena():
		var build := scene.get_node_or_null("RunBuild")
		if build != null:
			return build
	# Fallback (smoke instanciando a arena): build viva na árvore.
	return get_tree().get_first_node_in_group("run_build")


func _build_items_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "ItemsBox"
	box.add_theme_constant_override("separation", 8)
	_items_status = Label.new()
	_items_status.name = "ItemsStatus"
	_items_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_items_status.custom_minimum_size = Vector2(680, 0)
	_items_status.add_theme_font_size_override("font_size", 13)
	_items_status.add_theme_color_override("font_color", Color(0.82, 0.92, 1.0))
	box.add_child(_items_status)
	var scroll := ScrollContainer.new()
	scroll.name = "ItemsScroll"
	scroll.custom_minimum_size = Vector2(680, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_items_list = VBoxContainer.new()
	_items_list.name = "ItemsList"
	_items_list.add_theme_constant_override("separation", 6)
	_items_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_items_list)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(footer)
	var mixed_btn := Button.new()
	mixed_btn.name = "ItemsMixedTrade"
	mixed_btn.custom_minimum_size = Vector2(250, 42)
	mixed_btn.add_theme_font_size_override("font_size", 14)
	mixed_btn.pressed.connect(func(): _on_items_action("mixed", ""))
	footer.add_child(mixed_btn)
	var reroll_btn := Button.new()
	reroll_btn.name = "ItemsReroll"
	reroll_btn.custom_minimum_size = Vector2(210, 42)
	reroll_btn.add_theme_font_size_override("font_size", 14)
	reroll_btn.pressed.connect(func(): _on_items_action("reroll", ""))
	footer.add_child(reroll_btn)
	var back_btn := Button.new()
	back_btn.name = "ItemsBack"
	back_btn.custom_minimum_size = Vector2(170, 42)
	back_btn.add_theme_font_size_override("font_size", 14)
	back_btn.pressed.connect(close_overlay)
	footer.add_child(back_btn)
	return box


func _refresh_items() -> void:
	if _items_list == null:
		return
	for child in _items_list.get_children():
		child.queue_free()
	var build := _run_build_node()
	var locale := _locale()
	var mixed_btn := _items_box.find_child("ItemsMixedTrade", true, false) as Button
	var reroll_btn := _items_box.find_child("ItemsReroll", true, false) as Button
	var back_btn := _items_box.find_child("ItemsBack", true, false) as Button
	if back_btn != null:
		back_btn.text = _t("Voltar", "Back") + "  " + _prompt("ui_cancel")
	if build == null or not build.has_method("common_item_inventory"):
		_items_status.text = _t(
			"Itens comuns só existem durante uma run.",
			"Common items only exist during a run.")
		if mixed_btn != null:
			mixed_btn.disabled = true
		if reroll_btn != null:
			reroll_btn.disabled = true
		return
	var rows: Array = build.call("common_item_inventory", locale)
	var result: Dictionary = build.call("common_items_result")
	_items_status.text = _t(
		"Moedas da run: %d • stacks: %d • vendas %d • trocas %d • rerolls %d. Vender paga moedas da run (creditadas no resultado); trocar 3 comuns dá 1 incomum (80%%) ou raro (20%%).",
		"Run coins: %d • stacks: %d • sales %d • trades %d • rerolls %d. Selling pays run coins (credited in the result); trading 3 commons gives 1 uncommon (80%%) or rare (20%%).") % [
		int(build.get("run_coins")), int(result.get("total_stacks", 0)),
		int(result.get("sales", 0)), int(result.get("trades", 0)),
		int(result.get("rerolls", 0))]
	if rows.is_empty():
		var empty := Label.new()
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size = Vector2(660, 0)
		empty.add_theme_font_size_override("font_size", 14)
		empty.text = _t(
			"Nenhum item comum ainda. Eles caem de elites (escolha entre 2), eventos, objetivos, baú (35% da preparação), altar (70%) e raramente da horda — e empilham sem teto, com retorno decrescente.",
			"No common items yet. They drop from elites (pick 1 of 2), events, objectives, the chest (35% of preparation), the altar (70%) and rarely from the horde — and stack without a cap, with diminishing returns.")
		_items_list.add_child(empty)
	for row in rows:
		_items_list.add_child(_build_item_row(build, row, locale))
	if build.has_method("amulet_inventory"):
		var amulet_rows: Array = build.call("amulet_inventory", locale)
		var amulet_header := Label.new()
		amulet_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		amulet_header.add_theme_font_size_override("font_size", 15)
		amulet_header.add_theme_color_override("font_color", Color(1.0, 0.84, 0.45))
		amulet_header.text = _t("AMULETOS (%d/3) — benefício sempre com custo", "AMULETS (%d/3) — every benefit has a cost") % amulet_rows.size()
		_items_list.add_child(amulet_header)
		if amulet_rows.is_empty():
			var none := Label.new()
			none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			none.add_theme_font_size_override("font_size", 13)
			none.text = _t("Nenhum amuleto ainda. Altares abrem durante a preparação (1º por volta de 60–90s): escolha 1 entre 3 ou recuse por moedas/XP.", "No amulets yet. Altars open during preparation (first around 60–90s): choose 1 of 3 or refuse for coins/XP.")
			_items_list.add_child(none)
		for row in amulet_rows:
			var line := Label.new()
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.custom_minimum_size = Vector2(660, 0)
			line.add_theme_font_size_override("font_size", 13)
			line.text = "%s %s (%s)\n✓ %s\n✗ %s" % [str(row.get("icon", "◇")), str(row.get("name", "")), str(row.get("rarity", "")), str(row.get("benefit", "")), str(row.get("cost", ""))]
			_items_list.add_child(line)
	if mixed_btn != null:
		var preview: Array = build.call("trade_preview")
		var preview_text := ""
		if not preview.is_empty():
			var names: Array[String] = []
			for pick in preview:
				names.append("%s ×%d" % [_item_display_name(str(pick["id"]), locale), int(pick["count"])])
			preview_text = " (" + " + ".join(names) + ")"
		mixed_btn.text = (_t("Confirmar troca mista?", "Confirm mixed trade?")
			if _items_confirm_key == "mixed"
			else _t("Trocar 3 comuns (misto)", "Trade 3 commons (mixed)")) + preview_text
		mixed_btn.disabled = not bool(build.call("can_trade_items"))
	if reroll_btn != null:
		reroll_btn.text = _t("Confirmar reroll 2→1?", "Confirm reroll 2→1?") \
			if _items_confirm_key == "reroll" else _t("Reroll: 2 comuns → 1", "Reroll: 2 commons → 1")
		reroll_btn.disabled = not bool(build.call("can_reroll_items"))
	if not _items_focus_name.is_empty():
		var target := _items_box.find_child(_items_focus_name, true, false) as Control
		if target != null and target.visible \
				and not (target is BaseButton and (target as BaseButton).disabled):
			target.call_deferred("grab_focus")


func _item_display_name(item_id: String, locale: String) -> String:
	var catalog := load("res://core/common_item_catalog.gd")
	var item: Dictionary = catalog.call("get_item", item_id)
	return str(catalog.call("item_name", item, locale)) if not item.is_empty() else item_id


func _build_item_row(build: Node, row: Dictionary, locale: String) -> PanelContainer:
	var item_id := str(row.get("id", ""))
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.11, 0.19, 0.96)
	var accent: Color = row.get("color", Color.WHITE)
	style.border_color = Color(accent.r, accent.g, accent.b, 0.80)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	panel.add_child(hbox)
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(360, 0)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 13)
	var rarity_text: String = str({"comum": _t("Comum", "Common"),
		"incomum": _t("Incomum", "Uncommon"), "raro": _t("Raro", "Rare")}.get(
		str(row.get("rarity", "comum")), ""))
	label.text = "%s %s ×%d [%s]\n%s\n%s" % [
		str(row.get("icon", "◆")), str(row.get("name", item_id)),
		int(row.get("count", 0)), rarity_text,
		str(row.get("effect_text", "")), str(row.get("description", ""))]
	label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	hbox.add_child(label)
	var sell_btn := Button.new()
	sell_btn.name = "Sell_" + item_id
	sell_btn.custom_minimum_size = Vector2(128, 40)
	sell_btn.add_theme_font_size_override("font_size", 13)
	sell_btn.text = _t("Confirmar venda?", "Confirm sale?") \
		if _items_confirm_key == "sell:" + item_id \
		else _t("Vender 1 (+%d)", "Sell 1 (+%d)") % int(row.get("sell_value", 0))
	sell_btn.disabled = not bool(build.call("can_sell_item", item_id))
	sell_btn.pressed.connect(func(): _on_items_action("sell", item_id))
	hbox.add_child(sell_btn)
	if str(row.get("rarity", "")) == "comum":
		var trade_btn := Button.new()
		trade_btn.name = "Trade_" + item_id
		trade_btn.custom_minimum_size = Vector2(128, 40)
		trade_btn.add_theme_font_size_override("font_size", 13)
		trade_btn.text = _t("Confirmar troca?", "Confirm trade?") \
			if _items_confirm_key == "trade:" + item_id \
			else _t("Trocar ×3", "Trade ×3")
		trade_btn.disabled = int(row.get("count", 0)) < 3 \
			or not bool(build.call("can_trade_items"))
		trade_btn.pressed.connect(func(): _on_items_action("trade", item_id))
		hbox.add_child(trade_btn)
	return panel


func _on_items_action(action: String, item_id: String) -> void:
	var build := _run_build_node()
	if build == null:
		return
	var key := action if item_id.is_empty() else action + ":" + item_id
	_items_focus_name = {"sell": "Sell_" + item_id, "trade": "Trade_" + item_id,
		"mixed": "ItemsMixedTrade", "reroll": "ItemsReroll"}.get(action, "ItemsBack")
	if _items_confirm_key != key:
		_items_confirm_key = key
		_play_ui("ui_click")
		_refresh_items()
		return
	_items_confirm_key = ""
	var outcome: Dictionary = {}
	match action:
		"sell":
			outcome = build.call("sell_common_item", item_id)
		"trade":
			outcome = build.call("trade_common_items", item_id)
		"mixed":
			outcome = build.call("trade_common_items", "")
		"reroll":
			outcome = build.call("reroll_common_items")
	_play_ui("choice" if bool(outcome.get("ok", false)) else "ui_click")
	_refresh_items()
	_refresh_pause_build()
	if bool(outcome.get("ok", false)) and outcome.has("item_id") and action != "sell":
		var gained := _item_display_name(str(outcome["item_id"]), _locale())
		_items_status.text = _t("Você recebeu: %s. ", "You received: %s. ") % gained \
			+ _items_status.text


func _build_help_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "HelpBox"
	box.add_theme_constant_override("separation", 8)
	var text := Label.new()
	text.name = "HelpText"
	_help_text = text
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(560, 0)
	text.add_theme_font_size_override("font_size", 15)
	text.text = """OBJETIVO
Escolha um terreno, prepare-se derrotando monstros e coletando XP, monte a build nas cartas e derrote o boss. Terrenos desbloqueiam em sequência; moedas alimentam a loja fora da run.

CONTROLES
• WASD/setas — mover  •  Mouse — câmera  •  Scroll — zoom/FOV (1ª pessoa)  •  V — alternar 1ª/3ª pessoa
• Clique esquerdo — atirar  •  Espaço — pular/pulo duplo/wall jump
• Shift (toque) — dash invulnerável  •  Shift (segurar) — correr
• E — portal/interagir  •  B duas vezes — invocar boss antes (bônus)
• R — reiniciar run  •  N — próximo terreno no resultado
• 1/2/3 — escolher carta  •  Q — reroll  •  Shift+1/2/3 — banir carta
• Esc/P — pausa  •  F2 — configurações  •  H — ajuda  •  F1 — Modo Dev

LEITURA DE COMBATE
Telegraph amarelo/vermelho = saia da área ou pule/dash. Círculo verde/ciano = zona segura. Escudeiro quase não toma dano de frente: flanqueie. Atirador é bloqueado por cobertura. Em primeira pessoa, seta vermelha indica a origem do dano e seta laranja avisa ameaça próxima fora da visão; FOV, balanço de cabeça e indicadores ficam em Configurações > Câmera.

TERRENOS E OBJETIVOS
Cada Floresta tem props, hazard e 3 objetivos secundários opcionais no HUD. Poças de Geleia desaceleram; Conduítes descarregam após telegraph; Círculos do Compasso buffam dano/cadência; sombra do Eclipse desacelera e luz acelera. Objetivos pagam moedas bônus e nunca bloqueiam o próximo terreno.

AMULETOS
Durante a preparação, altares oferecem 1 amuleto entre 3 (ou recuse por moedas/XP). Limite de 3 por run, sem repetir; com slots cheios dá para substituir. Todo amuleto tem benefício E custo reais — leia os dois antes de aceitar. Elites, objetivos e eventos podem antecipar o próximo altar, mas nunca interrompem o boss.

MODOS
Normal: um terreno + boss. Desafio Diário (após Floresta 1): seed da data fixa terreno/personagem/modificadores/cartas; bônus de 150 só na 1ª vitória do dia, repetir é treino. Boss Rush (após as 4 Florestas): 4 bosses em sequência com preparação curta, build mantida e cura parcial. Endless (após Floresta 4): ciclos de 3min + boss com escala crescente; sobreviva o máximo."""
	box.add_child(text)
	var tutorial_btn := _menu_button("Rever tutorial contextual", "HelpTutorial")
	tutorial_btn.pressed.connect(func():
		restart_tutorial()
		close_overlay()
	)
	box.add_child(tutorial_btn)
	var back_btn := _menu_button("Voltar", "HelpBack")
	_pause_buttons["help_back"] = back_btn
	back_btn.pressed.connect(close_overlay)
	box.add_child(back_btn)
	return box


func _build_settings_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "SettingsBox"
	box.add_theme_constant_override("separation", 8)

	var tab_bar := HBoxContainer.new()
	tab_bar.name = "SettingsTabs"
	tab_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	tab_bar.add_theme_constant_override("separation", 5)
	box.add_child(tab_bar)
	var tab_names := ["Áudio", "Vídeo", "Câmera", "Controles", "Acessibilidade", "Idioma"]
	for i in range(tab_names.size()):
		var tab_button := Button.new()
		tab_button.name = "SettingsTab%d" % i
		tab_button.text = tab_names[i]
		tab_button.toggle_mode = true
		tab_button.custom_minimum_size = Vector2(104, 38)
		tab_button.add_theme_font_size_override("font_size", 14)
		var tab_index := i
		tab_button.pressed.connect(func(): select_settings_tab(tab_index, true))
		tab_bar.add_child(tab_button)
		_settings_tab_buttons.append(tab_button)

	var hint := Label.new()
	hint.name = "SettingsTabHint"
	hint.text = "LB/RB ou PageUp/PageDown troca de aba"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.72, 0.82, 0.92))
	box.add_child(hint)

	var pages := {}
	for i in range(tab_names.size()):
		var scroll := ScrollContainer.new()
		scroll.name = "SettingsPage%d" % i
		scroll.custom_minimum_size = Vector2(680, 405)
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		box.add_child(scroll)
		var rows := VBoxContainer.new()
		rows.name = "SettingsRows%d" % i
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_theme_constant_override("separation", 7)
		scroll.add_child(rows)
		_settings_tab_pages.append(scroll)
		pages[tab_names[i]] = rows

	var audio_rows: VBoxContainer = pages["Áudio"]
	audio_rows.add_child(_section_label("ÁUDIO"))
	_add_slider(audio_rows, "master_volume", "Volume geral", 0.0, 1.0, 0.05, true)
	_add_slider(audio_rows, "sfx_volume", "Efeitos (SFX)", 0.0, 1.0, 0.05, true)
	_add_slider(audio_rows, "music_volume", "Música", 0.0, 1.0, 0.05, true)
	_add_check(audio_rows, "mute_all", "Silenciar tudo")

	var video_rows: VBoxContainer = pages["Vídeo"]
	video_rows.add_child(_section_label("VÍDEO E PERFORMANCE"))
	_add_option(video_rows, "particle_quality", "Qualidade de partículas", ["Baixa", "Média", "Alta"])
	_add_option(video_rows, "performance_overlay", "Desempenho (FPS)", ["Desligado", "FPS", "Detalhado"])
	var perf_hint := Label.new()
	perf_hint.name = "PerformanceOverlayHint"
	perf_hint.text = "Mostra FPS (e, no detalhado, tempos/contagens) num canto discreto. Atualiza 3×/s."
	perf_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	perf_hint.add_theme_font_size_override("font_size", 12)
	perf_hint.add_theme_color_override("font_color", Color(0.75, 0.86, 0.94))
	video_rows.add_child(perf_hint)
	_add_option(video_rows, "resolution_index", "Resolução (janela)", ["1280×720", "1600×900", "1920×1080"])
	_add_check(video_rows, "fullscreen", "Tela cheia")
	_add_check(video_rows, "vsync", "VSync")

	var camera_rows: VBoxContainer = pages["Câmera"]
	camera_rows.add_child(_section_label("CÂMERA"))
	_add_camera_mode_option(camera_rows)
	_add_slider(camera_rows, "first_person_fov", "FOV da primeira pessoa", 60.0, 100.0, 1.0, false)
	_add_slider(camera_rows, "first_person_head_bob", "Balanço de cabeça (1ª pessoa)", 0.0, 1.0, 0.05, true)
	_add_check(camera_rows, "directional_indicators", "Indicadores direcionais (1ª pessoa)")
	_add_slider(camera_rows, "mouse_sensitivity", "Sensibilidade do mouse", 0.35, 2.2, 0.05, true)
	_add_check(camera_rows, "invert_y", "Inverter eixo Y da câmera")

	var control_rows: VBoxContainer = pages["Controles"]
	control_rows.add_child(_section_label("CONTROLES — GAMEPAD"))
	_add_slider(control_rows, "gamepad_deadzone", "Deadzone dos analógicos", 0.05, 0.40, 0.01, true)
	_add_slider(control_rows, "gamepad_sensitivity", "Sensibilidade da câmera (gamepad)", 0.35, 2.2, 0.05, true)
	_add_slider(control_rows, "gamepad_curve", "Curva do analógico direito", 1.0, 2.5, 0.1, false)
	_add_check(control_rows, "gamepad_invert_y", "Inverter Y da câmera (gamepad)")
	_add_slider(control_rows, "aim_assist", "Mira assistida (gamepad)", 0.0, 1.0, 0.05, true)
	_add_check(control_rows, "vibration_enabled", "Vibração do controle")
	_add_slider(control_rows, "vibration_intensity", "Intensidade da vibração", 0.0, 1.0, 0.05, true)
	control_rows.add_child(_section_label("REMAPEAR — clique e aperte a nova tecla/botão (Esc/B cancela)"))
	_binding_feedback = Label.new()
	_binding_feedback.name = "BindingFeedback"
	_binding_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_binding_feedback.add_theme_font_size_override("font_size", 13)
	_binding_feedback.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	control_rows.add_child(_binding_feedback)
	_build_binding_rows(control_rows)
	var reset_bindings_btn := _menu_button("Restaurar controles padrão", "SettingsResetBindings")
	reset_bindings_btn.custom_minimum_size = Vector2(340, 38)
	reset_bindings_btn.pressed.connect(func():
		var settings := _settings()
		if settings != null:
			settings.call("reset_bindings")
		_refresh_binding_rows()
		_set_binding_feedback("Controles restaurados para o padrão.")
		_play_ui("choice")
	)
	control_rows.add_child(reset_bindings_btn)

	var access_rows: VBoxContainer = pages["Acessibilidade"]
	access_rows.add_child(_section_label("ACESSIBILIDADE"))
	_add_check(access_rows, "landing_preview", "Previsão de pouso")
	var landing_hint := Label.new()
	landing_hint.name = "LandingPreviewHint"
	landing_hint.text = "Mostra um anel ciano no chão onde você deve pousar ao cair, pular ou usar dash."
	landing_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	landing_hint.add_theme_font_size_override("font_size", 12)
	landing_hint.add_theme_color_override("font_color", Color(0.75, 0.86, 0.94))
	access_rows.add_child(landing_hint)
	_add_slider(access_rows, "camera_shake", "Tremor de câmera", 0.0, 1.0, 0.05, true)
	_add_slider(access_rows, "flash_intensity", "Intensidade de flashes", 0.0, 1.0, 0.05, true)
	_add_check(access_rows, "hitstop_enabled", "Hitstop breve em acertos fortes")
	_add_check(access_rows, "damage_numbers", "Mostrar números de dano")
	_add_check(access_rows, "high_contrast_telegraphs", "Telegraphs em alto contraste (amarelo/ciano)")
	_add_slider(access_rows, "hud_scale", "Tamanho do HUD/fontes", 0.85, 1.25, 0.05, true)

	var language_rows: VBoxContainer = pages["Idioma"]
	language_rows.add_child(_section_label("IDIOMA"))
	_add_language_option(language_rows)
	var language_hint := Label.new()
	language_hint.name = "LanguageHint"
	language_hint.text = "Automático usa o idioma do sistema (português ou inglês)."
	language_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	language_hint.add_theme_font_size_override("font_size", 12)
	language_hint.add_theme_color_override("font_color", Color(0.75, 0.82, 0.90))
	language_rows.add_child(language_hint)

	var reset_btn := _menu_button("Restaurar padrões", "SettingsReset")
	reset_btn.pressed.connect(func():
		var settings := _settings()
		if settings != null:
			settings.call("reset_settings")
		_refresh_settings_controls()
		_play_ui("choice")
	)
	box.add_child(reset_btn)
	var back_btn := _menu_button("Voltar", "SettingsBack")
	_pause_buttons["settings_back"] = back_btn
	back_btn.pressed.connect(close_overlay)
	box.add_child(back_btn)
	select_settings_tab(0, false)
	return box


func settings_tab_count() -> int:
	return _settings_tab_pages.size()


func settings_tab_index() -> int:
	return _settings_tab_index


func select_settings_tab(index: int, grab_focus: bool = true) -> void:
	if _settings_tab_pages.is_empty():
		return
	_settings_tab_index = wrapi(index, 0, _settings_tab_pages.size())
	for i in range(_settings_tab_pages.size()):
		_settings_tab_pages[i].visible = i == _settings_tab_index
		if i < _settings_tab_buttons.size():
			_settings_tab_buttons[i].set_pressed_no_signal(i == _settings_tab_index)
	if grab_focus and _mode == "settings":
		_grab_settings_focus.call_deferred()
		_play_ui("ui_click")


func _grab_settings_focus() -> void:
	if _mode != "settings" or _settings_tab_pages.is_empty():
		return
	var first := _first_focusable(_settings_tab_pages[_settings_tab_index])
	if first != null:
		first.grab_focus()
	elif _settings_tab_index < _settings_tab_buttons.size():
		_settings_tab_buttons[_settings_tab_index].grab_focus()


func _handle_settings_tab_input(event: InputEvent) -> bool:
	if event is InputEventJoypadButton and event.pressed and not event.is_echo():
		var button := (event as InputEventJoypadButton).button_index
		if button == JOY_BUTTON_LEFT_SHOULDER:
			select_settings_tab(_settings_tab_index - 1, true)
			return true
		if button == JOY_BUTTON_RIGHT_SHOULDER:
			select_settings_tab(_settings_tab_index + 1, true)
			return true
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key == KEY_PAGEUP:
			select_settings_tab(_settings_tab_index - 1, true)
			return true
		if key == KEY_PAGEDOWN:
			select_settings_tab(_settings_tab_index + 1, true)
			return true
	return false

func _section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0))
	return label


func _setting_row(parent: VBoxContainer, label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(270, 0)
	label.add_theme_font_size_override("font_size", 14)
	row.add_child(label)
	parent.add_child(row)
	return row


func _add_language_option(parent: VBoxContainer) -> void:
	var row := _setting_row(parent, "Idioma")
	var option := OptionButton.new()
	option.name = "Setting_language_mode"
	option.custom_minimum_size = Vector2(190, 32)
	for text in ["Automático", "Português", "English"]:
		option.add_item(text)
	row.add_child(option)
	_settings_controls["language_mode"] = {"control": option, "kind": "language"}
	option.item_selected.connect(func(index: int):
		if _syncing_settings:
			return
		var mode: String = ["auto", "pt", "en"][clampi(index, 0, 2)]
		var localization := get_node_or_null("/root/Localization")
		if localization != null:
			localization.call("set_language_mode", mode)
		else:
			var settings := _settings()
			if settings != null:
				settings.call("set_value", "language_mode", mode)
		_play_ui("ui_click")
	)


func _add_camera_mode_option(parent: VBoxContainer) -> void:
	var row := _setting_row(parent, "Câmera preferida")
	var option := OptionButton.new()
	option.name = "Setting_camera_mode_preference"
	option.custom_minimum_size = Vector2(190, 32)
	for text in ["Terceira pessoa", "Primeira pessoa"]:
		option.add_item(text)
	row.add_child(option)
	_settings_controls["camera_mode_preference"] = {"control": option, "kind": "camera_mode"}
	option.item_selected.connect(func(index: int):
		if _syncing_settings:
			return
		var settings := _settings()
		if settings != null:
			settings.call("set_value", "camera_mode_preference",
				"first_person" if index == 1 else "third_person")
		_play_ui("ui_click")
	)


func _add_slider(parent: VBoxContainer, key: String, label_text: String,
		min_value: float, max_value: float, step: float, percent: bool) -> void:
	var row := _setting_row(parent, label_text)
	var slider := HSlider.new()
	slider.name = "Setting_" + key
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.custom_minimum_size = Vector2(190, 28)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size = Vector2(58, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	_settings_controls[key] = {"control": slider, "value_label": value_label, "percent": percent}
	slider.value_changed.connect(func(value: float):
		if _syncing_settings:
			return
		var settings := _settings()
		if settings != null:
			settings.call("set_value", key, value)
		_update_slider_label(key, value)
	)


func _add_check(parent: VBoxContainer, key: String, label_text: String) -> void:
	var row := _setting_row(parent, label_text)
	var check := CheckBox.new()
	check.name = "Setting_" + key
	check.text = "Desligado"
	row.add_child(check)
	_settings_controls[key] = {"control": check}
	check.toggled.connect(func(on: bool):
		check.text = "Ligado" if on else "Desligado"
		if _syncing_settings:
			return
		var settings := _settings()
		if settings != null:
			settings.call("set_value", key, on)
		_play_ui("ui_click")
	)


func _add_option(parent: VBoxContainer, key: String, label_text: String, options: Array) -> void:
	var row := _setting_row(parent, label_text)
	var option := OptionButton.new()
	option.name = "Setting_" + key
	option.custom_minimum_size = Vector2(190, 32)
	for text in options:
		option.add_item(str(text))
	row.add_child(option)
	_settings_controls[key] = {"control": option}
	option.item_selected.connect(func(index: int):
		if _syncing_settings:
			return
		var settings := _settings()
		if settings != null:
			settings.call("set_value", key, index)
		_play_ui("ui_click")
	)


func _update_slider_label(key: String, value: float) -> void:
	var entry: Dictionary = _settings_controls.get(key, {})
	var label := entry.get("value_label") as Label
	if label == null:
		return
	if key == "first_person_fov":
		label.text = "%.0f°" % value
	else:
		label.text = "%d%%" % int(round(value * 100.0)) if bool(entry.get("percent", false)) else "%.2f" % value


func _refresh_settings_controls() -> void:
	var settings := _settings()
	if settings == null or _settings_controls.is_empty():
		return
	_syncing_settings = true
	for key in _settings_controls:
		var entry: Dictionary = _settings_controls[key]
		var control := entry.get("control") as Control
		if control is HSlider:
			(control as HSlider).value = float(settings.call("get_float", key))
			_update_slider_label(key, (control as HSlider).value)
		elif control is CheckBox:
			var check := control as CheckBox
			check.set_pressed_no_signal(bool(settings.call("get_bool", key)))
			check.text = "Ligado" if check.button_pressed else "Desligado"
		elif control is OptionButton:
			if str(entry.get("kind", "")) == "language":
				var mode := str(settings.call("get_value", key))
				(control as OptionButton).select(maxi(0, ["auto", "pt", "en"].find(mode)))
			elif str(entry.get("kind", "")) == "camera_mode":
				var camera_mode := str(settings.call("get_value", key))
				(control as OptionButton).select(1 if camera_mode == "first_person" else 0)
			else:
				(control as OptionButton).select(int(settings.call("get_int", key)))
	_syncing_settings = false
	_refresh_binding_rows()


func _build_tutorial() -> void:
	_tutorial_panel = PanelContainer.new()
	_tutorial_panel.name = "TutorialPanel"
	_tutorial_panel.anchor_top = 1.0
	_tutorial_panel.anchor_bottom = 1.0
	_tutorial_panel.offset_left = 14.0
	_tutorial_panel.offset_top = -132.0
	_tutorial_panel.offset_right = 394.0
	_tutorial_panel.offset_bottom = -14.0
	_tutorial_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.13, 0.88)
	style.border_color = Color(0.45, 0.90, 0.75, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(9.0)
	_tutorial_panel.add_theme_stylebox_override("panel", style)
	add_child(_tutorial_panel)
	_tutorial_label = Label.new()
	_tutorial_label.name = "TutorialLabel"
	_tutorial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tutorial_label.add_theme_font_size_override("font_size", 13)
	_tutorial_label.add_theme_color_override("font_color", Color(0.92, 0.98, 1.0))
	_tutorial_panel.add_child(_tutorial_label)


# ------------------------------------------- prompts dinâmicos e remapeamento

func _prompt(action: String) -> String:
	var im := get_node_or_null("/root/InputManager")
	return str(im.call("prompt", action)) if im != null else "[?]"


func _is_gamepad() -> bool:
	var im := get_node_or_null("/root/InputManager")
	return im != null and bool(im.call("is_gamepad_active"))


## Textos de botões/ajuda seguem o último dispositivo e os bindings atuais.
func _refresh_prompts() -> void:
	if _pause_buttons.has("continue"):
		(_pause_buttons["continue"] as Button).text = "Continuar  %s" % _prompt("pause_game")
	if _pause_buttons.has("settings"):
		(_pause_buttons["settings"] as Button).text = "Configurações  %s" % _prompt("open_settings")
	if _pause_buttons.has("help"):
		(_pause_buttons["help"] as Button).text = "Ajuda e controles  %s" % _prompt("open_help")
	if _pause_buttons.has("restart"):
		(_pause_buttons["restart"] as Button).text = "Reiniciar run  %s" % _prompt("restart_encounter")
	for key in ["help_back", "settings_back"]:
		if _pause_buttons.has(key):
			(_pause_buttons[key] as Button).text = "Voltar  %s" % _prompt("ui_cancel")
	if _help_text != null:
		_help_text.text = _help_body_text()
	_refresh_binding_rows()


func _help_body_text() -> String:
	var gamepad := _is_gamepad()
	var move_text := "Analógico esquerdo/D-pad" if gamepad else "WASD/setas"
	var camera_text := "Analógico direito" if gamepad else "Mouse"
	var zoom_text := "%s/%s" % [_prompt("zoom_out"), _prompt("zoom_in")]
	var cards_text := "D-pad/analógico + %s" % _prompt("ui_accept") if gamepad else "1/2/3 ou clique"
	return """OBJETIVO
Escolha um terreno, prepare-se derrotando monstros e coletando XP, monte a build nas cartas e derrote o boss. Terrenos desbloqueiam em sequência; moedas alimentam a loja fora da run.

CONTROLES (%s)
• %s — mover  •  %s — câmera  •  %s — zoom/FOV (1ª pessoa)  •  %s — alternar 1ª/3ª pessoa
• %s — atirar/chicotear  •  %s — especial da arma (Chamado do Chicote)  •  %s — pular/pulo duplo/wall jump
• %s (toque) — dash invulnerável  •  %s (segurar) — correr
• %s — portal/interagir  •  %s duas vezes — invocar boss antes (bônus)
• %s — reiniciar run  •  %s — próximo terreno no resultado
• %s — escolher carta  •  %s — reroll  •  %s — banir carta focada
• %s — pausa  •  %s — configurações  •  %s — ajuda  •  %s — Modo Dev
Teclado/mouse e gamepad funcionam juntos; remapeie em Configurações > Remapear. Desconectar o controle em uso pausa a arena.

LEITURA DE COMBATE
Telegraph amarelo/vermelho = saia da área ou pule/dash. Círculo verde/ciano = zona segura. Escudeiro quase não toma dano de frente: flanqueie. Atirador é bloqueado por cobertura. Em primeira pessoa, seta vermelha indica a origem do dano e seta laranja avisa ameaça próxima fora da visão; FOV, balanço de cabeça e indicadores ficam em Configurações > Câmera.

TERRENOS E OBJETIVOS
Cada Floresta tem props, hazard e 3 objetivos secundários opcionais no HUD. Poças de Geleia desaceleram; Conduítes descarregam após telegraph; Círculos do Compasso buffam dano/cadência; sombra do Eclipse desacelera e luz acelera. Objetivos pagam moedas bônus e nunca bloqueiam o próximo terreno.

MODOS
Normal: um terreno + boss. Desafio Diário (após Floresta 1): seed da data fixa terreno/personagem/modificadores/cartas; bônus de 150 só na 1ª vitória do dia, repetir é treino. Boss Rush (após as 4 Florestas): 4 bosses em sequência com preparação curta, build mantida e cura parcial. Endless (após Floresta 4): ciclos de 3min + boss com escala crescente; sobreviva o máximo.""" % [
		"gamepad" if gamepad else "teclado/mouse",
		move_text, camera_text, zoom_text, _prompt("toggle_camera"),
		_prompt("primary_attack"), _prompt("weapon_special"), _prompt("jump"),
		_prompt("dash"), _prompt("dash"),
		_prompt("interact"), _prompt("summon_boss"),
		_prompt("restart_encounter"), _prompt("next_terrain"),
		cards_text, _prompt("reroll_cards"), _prompt("ban_card"),
		_prompt("pause_game"), _prompt("open_settings"), _prompt("open_help"), _prompt("toggle_dev_mode"),
	]


func _grab_first_focus() -> void:
	if _mode == "":
		return
	if _mode == "settings":
		_grab_settings_focus()
		return
	var box := _pause_box if _mode == "pause" else (_items_box if _mode == "items" else _help_box)
	var first := _first_focusable(box)
	if first != null:
		first.grab_focus()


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


func _build_binding_rows(rows: VBoxContainer) -> void:
	var settings := _settings()
	if settings == null:
		return
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	for pair in [["Ação", 240], ["Teclado/mouse", 190], ["Gamepad", 190]]:
		var label := Label.new()
		label.text = str(pair[0])
		label.custom_minimum_size = Vector2(float(pair[1]), 0)
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color", Color(0.65, 0.80, 0.95))
		header.add_child(label)
	rows.add_child(header)
	for def in settings.call("action_defs"):
		var action := str(def.get("id", ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var label := Label.new()
		label.text = str(def.get("label", action)) + (" 🔒" if bool(def.get("protected", false)) else "")
		label.custom_minimum_size = Vector2(240, 0)
		label.add_theme_font_size_override("font_size", 13)
		row.add_child(label)
		for category in ["keyboard", "gamepad"]:
			var btn := Button.new()
			btn.name = "Bind_%s_%s" % [action, category]
			btn.custom_minimum_size = Vector2(190, 34)
			btn.add_theme_font_size_override("font_size", 13)
			var captured_action: String = action
			var captured_category: String = category
			btn.pressed.connect(func(): _start_capture(captured_action, captured_category))
			row.add_child(btn)
			_binding_buttons[action + "|" + category] = btn
		rows.add_child(row)
	_refresh_binding_rows()


func _refresh_binding_rows() -> void:
	var settings := _settings()
	if settings == null:
		return
	for key in _binding_buttons:
		var parts := str(key).split("|")
		var btn := _binding_buttons[key] as Button
		if btn == null:
			continue
		if not _capture.is_empty() and str(_capture.get("action", "")) == parts[0] \
				and str(_capture.get("category", "")) == parts[1]:
			btn.text = "Aperte uma entrada…"
		else:
			var label := str(settings.call("binding_label",
				settings.call("get_binding", parts[0], parts[1])))
			btn.text = "[%s]" % (label if not label.is_empty() else "—")


func _set_binding_feedback(text: String) -> void:
	if _binding_feedback != null:
		_binding_feedback.text = text


func _start_capture(action: String, category: String) -> void:
	_capture = {"action": action, "category": category}
	var settings := _settings()
	var label := str(settings.call("action_def", action).get("label", action)) if settings != null else action
	_set_binding_feedback("Remapeando %s (%s): aperte a nova entrada. Esc/B cancela." % [
		label, "gamepad" if category == "gamepad" else "teclado/mouse"])
	_refresh_binding_rows()
	_play_ui("ui_click")


func is_capturing_binding() -> bool:
	return not _capture.is_empty()


## Captura da próxima entrada. Retorna true se consumiu o evento.
## Esc (teclado) ou B (gamepad) cancela sem alterar nada.
func _handle_capture_input(event: InputEvent) -> bool:
	var category := str(_capture.get("category", ""))
	var binding: Dictionary = {}
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key_event := event as InputEventKey
		if key_event.keycode == KEY_ESCAPE or key_event.physical_keycode == KEY_ESCAPE:
			_cancel_capture()
			return true
		if category != "keyboard":
			return true
		var code := key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode
		binding = {"type": "key", "code": code}
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if category != "keyboard":
			return true
		binding = {"type": "mouse", "code": (event as InputEventMouseButton).button_index}
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var joy_event := event as InputEventJoypadButton
		if joy_event.button_index == JOY_BUTTON_B:
			_cancel_capture()
			return true
		if category != "gamepad":
			return true
		binding = {"type": "joy_button", "code": joy_event.button_index}
	elif event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		var threshold := 0.55 if motion.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] else 0.70
		if absf(motion.axis_value) < threshold:
			return false
		if category != "gamepad":
			return true
		binding = {"type": "joy_axis", "code": motion.axis, "value": signf(motion.axis_value)}
	else:
		return false
	if binding.is_empty():
		return true
	var action := str(_capture.get("action", ""))
	_capture = {}
	var settings := _settings()
	if settings != null:
		var result: Dictionary = settings.call("remap_binding", action, category, binding)
		_set_binding_feedback(str(result.get("message", "")))
		_play_ui("choice" if bool(result.get("ok", false)) else "ui_click")
	_refresh_binding_rows()
	_refresh_prompts()
	return true


func _cancel_capture() -> void:
	_capture = {}
	_set_binding_feedback("Remapeamento cancelado.")
	_refresh_binding_rows()
	_play_ui("ui_click")

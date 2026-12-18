extends Node

## Entrada unificada teclado/mouse + gamepad (item 14).
##
## Responsabilidades:
## - rastrear o último dispositivo usado (prompts dinâmicos na UI/HUD);
## - hot-plug: conectar avisa, desconectar o controle em uso pausa a arena
##   com segurança (sem soft-lock; teclado/mouse continuam funcionando);
## - vibração opcional configurável (dano, boss, vitória, UI);
## - dizer se o gameplay pode ler entrada agora (menus abertos bloqueiam
##   movimento/tiro/câmera, para o analógico navegar na UI sem andar).
##
## Os bindings em si (padrões, remapeamento, conflitos) vivem no
## GameSettings, que aplica tudo no InputMap. As ações continuam definidas
## no project.godot; aqui só lemos eventos e estado.

signal device_changed(device: String)

const DEVICE_KEYBOARD := "keyboard"
const DEVICE_GAMEPAD := "gamepad"

var last_device: String = DEVICE_KEYBOARD
var joy_device: int = 0
## Última vibração pedida (para smoke/diagnóstico; headless não vibra de fato).
var last_vibration: Dictionary = {}

var _notice_layer: CanvasLayer
var _notice_panel: PanelContainer
var _notice_label: Label
var _notice_until_ms: int = 0
var _panel_cache_scene_id: int = 0
var _panel_cache: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_build_notice()


func _settings() -> Node:
	return get_node_or_null("/root/GameSettings")


func is_gamepad_active() -> bool:
	return last_device == DEVICE_GAMEPAD


func connected_joypad_count() -> int:
	return Input.get_connected_joypads().size()


# ------------------------------------------------------------- dispositivo

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		joy_device = (event as InputEventJoypadButton).device
		_set_device(DEVICE_GAMEPAD)
	elif event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		# Gatilhos descansam em -1; só contam como uso ao apertar.
		var active := motion.axis_value > 0.55 if motion.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] \
			else absf(motion.axis_value) > _deadzone() + 0.10
		if active:
			joy_device = motion.device
			_set_device(DEVICE_GAMEPAD)
	elif event is InputEventKey and (event as InputEventKey).pressed:
		_set_device(DEVICE_KEYBOARD)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_set_device(DEVICE_KEYBOARD)
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 2.0:
		_set_device(DEVICE_KEYBOARD)


func _set_device(device: String) -> void:
	if last_device == device:
		return
	last_device = device
	device_changed.emit(device)


## Força o dispositivo (smokes e troca manual); emite o sinal como uso real.
func set_device_for_test(device: String) -> void:
	_set_device(device)


func _deadzone() -> float:
	var settings := _settings()
	return float(settings.call("get_float", "gamepad_deadzone")) if settings != null else 0.18


# ----------------------------------------------------------------- prompts

## Rótulo do binding primário da ação no dispositivo atual, ex.: "[RT]".
func prompt(action: String) -> String:
	var settings := _settings()
	if settings == null:
		return "[?]"
	var category := "gamepad" if is_gamepad_active() else "keyboard"
	var label := str(settings.call("binding_label", settings.call("get_binding", action, category)))
	if label.is_empty():
		var other := "keyboard" if category == "gamepad" else "gamepad"
		label = str(settings.call("binding_label", settings.call("get_binding", action, other)))
	return "[%s]" % (label if not label.is_empty() else "—")


## Substitui {acao} pelos prompts do dispositivo atual.
func prompt_text(template: String) -> String:
	var result := template
	var settings := _settings()
	if settings != null:
		for def in settings.call("action_defs"):
			var action := str(def.get("id", ""))
			result = result.replace("{%s}" % action, prompt(action))
	return result


# ------------------------------------------------------- gameplay liberado

## Menus abertos (pausa/config/ajuda, loja, códice, terrenos, resultado,
## level up, DevMode) bloqueiam a leitura de gameplay: o analógico navega
## na UI sem mover/atirar, e o teclado não anda atrás do painel.
func gameplay_input_allowed() -> bool:
	if get_tree().paused:
		return false
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null and bool(polish.call("is_overlay_open")):
		return false
	return not _blocking_panel_visible()


func _blocking_panel_visible() -> bool:
	var scene := get_tree().current_scene
	if scene == null:
		return false
	if scene.get_instance_id() != _panel_cache_scene_id:
		_panel_cache_scene_id = scene.get_instance_id()
		_panel_cache.clear()
		for panel_name in ["ShopPanel", "CodexPanel", "BossConfigPanel", "RunEndPanel", "WhipPathPanel"]:
			var panel := scene.find_child(panel_name, true, false)
			if panel != null:
				_panel_cache.append(panel)
		var level_ui := scene.get_node_or_null("LevelUpUI")
		if level_ui != null:
			_panel_cache.append(level_ui)
	for panel in _panel_cache:
		if panel == null or not is_instance_valid(panel):
			continue
		if panel.has_method("get") and panel.get("is_open") == true:
			return true
		if panel is CanvasItem and (panel as CanvasItem).visible:
			return true
	var dev := get_node_or_null("/root/DevMode")
	if dev != null:
		for child in dev.get_children():
			if child is PanelContainer and (child as PanelContainer).visible:
				return true
	return false


# ---------------------------------------------------------------- vibração

## Vibração opcional por tipo de evento. Intensidade/duração base por tipo,
## multiplicadas pela configuração; desligada ou zerada não chama o motor.
func vibrate(kind: String, scale: float = 1.0) -> Dictionary:
	var settings := _settings()
	var enabled := settings != null and bool(settings.call("get_bool", "vibration_enabled"))
	var intensity := float(settings.call("get_float", "vibration_intensity")) if settings != null else 0.0
	var base: Array = {
		"ui": [0.15, 0.25, 0.06],
		"damage": [0.35, 0.70, 0.18],
		"boss_spawn": [0.50, 0.90, 0.35],
		"boss_phase": [0.45, 0.85, 0.30],
		"victory": [0.55, 0.80, 0.45],
		"defeat": [0.70, 0.95, 0.50],
	}.get(kind, [0.25, 0.45, 0.12])
	var weak := clampf(float(base[0]) * intensity * scale, 0.0, 1.0)
	var strong := clampf(float(base[1]) * intensity * scale, 0.0, 1.0)
	var duration := float(base[2])
	var applied := enabled and intensity > 0.001 and scale > 0.0
	if applied:
		# Seguro em headless/sem controle: o motor ignora dispositivo ausente.
		Input.start_joy_vibration(joy_device, weak, strong, duration)
	last_vibration = {
		"kind": kind, "weak": weak, "strong": strong,
		"duration": duration, "device": joy_device, "applied": applied,
	}
	return last_vibration.duplicate()


func stop_vibration() -> void:
	Input.stop_joy_vibration(joy_device)


# ---------------------------------------------------------------- hot-plug

func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		joy_device = device
		var joy_name := Input.get_joy_name(device)
		show_notice("🎮 Controle conectado%s" % (": " + joy_name if not joy_name.is_empty() else ""))
		return
	handle_joy_disconnected(device)


## Desconexão do controle em uso: volta para teclado/mouse, avisa e pausa a
## arena se o gameplay estava rolando. Público para smoke simular sem hardware.
func handle_joy_disconnected(device: int) -> void:
	if device != joy_device and last_device != DEVICE_GAMEPAD:
		return
	var was_gamepad := last_device == DEVICE_GAMEPAD
	_set_device(DEVICE_KEYBOARD)
	stop_vibration()
	show_notice("🎮 Controle desconectado — teclado/mouse ativos")
	if not was_gamepad:
		return
	var scene := get_tree().current_scene
	var in_arena := (scene != null and scene.scene_file_path.ends_with("boss_arena.tscn")) \
		or get_tree().get_first_node_in_group("run_manager") != null
	var polish := get_node_or_null("/root/PolishOverlay")
	if in_arena and polish != null and not get_tree().paused \
			and not bool(polish.call("is_overlay_open")) and not _blocking_panel_visible():
		polish.call("open_pause")


# ------------------------------------------------------------------- aviso

func show_notice(text: String, seconds: float = 3.2) -> void:
	if _notice_panel == null:
		_build_notice()
	_notice_label.text = text
	_notice_panel.visible = true
	_notice_until_ms = Time.get_ticks_msec() + int(seconds * 1000.0)


func notice_visible() -> bool:
	return _notice_panel != null and _notice_panel.visible


func notice_text() -> String:
	return _notice_label.text if _notice_label != null else ""


func _process(_delta: float) -> void:
	if _notice_panel != null and _notice_panel.visible \
			and Time.get_ticks_msec() >= _notice_until_ms:
		_notice_panel.visible = false


func _build_notice() -> void:
	_notice_layer = CanvasLayer.new()
	_notice_layer.name = "InputNoticeLayer"
	_notice_layer.layer = 95
	_notice_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_notice_layer)
	_notice_panel = PanelContainer.new()
	_notice_panel.name = "InputNotice"
	_notice_panel.anchor_left = 0.5
	_notice_panel.anchor_right = 0.5
	_notice_panel.offset_left = -300.0
	_notice_panel.offset_top = 14.0
	_notice_panel.offset_right = 300.0
	_notice_panel.offset_bottom = 58.0
	_notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.13, 0.95)
	style.border_color = Color(0.45, 0.85, 1.0, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10.0)
	_notice_panel.add_theme_stylebox_override("panel", style)
	_notice_label = Label.new()
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notice_label.add_theme_font_size_override("font_size", 15)
	_notice_label.add_theme_color_override("font_color", Color(0.90, 0.97, 1.0))
	_notice_panel.add_child(_notice_label)
	_notice_panel.visible = false
	_notice_layer.add_child(_notice_panel)

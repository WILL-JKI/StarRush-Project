extends Node

## Configurações persistentes de acessibilidade, áudio, câmera, vídeo e
## controles (itens 11 e 14: gamepad + remapeamento). Ficam separadas do save de meta-progressão para resetar
## preferências nunca apagar moedas/compras/progresso.
##
## Arquivo: user://starrush_settings.json (JSON versionado, com .bak e
## recuperação de corrupção no mesmo espírito do MetaProgression).

signal settings_changed(key: String)

const SETTINGS_VERSION := 5
const DEFAULT_SETTINGS_PATH := "user://starrush_settings.json"
const RESOLUTIONS := [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
]

var settings_path: String = DEFAULT_SETTINGS_PATH
var values: Dictionary = {}
var recovered_from_corruption: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	apply_all()


func default_values() -> Dictionary:
	return {
		"version": SETTINGS_VERSION,
		# Áudio (0..1).
		"master_volume": 0.85,
		"sfx_volume": 0.85,
		"music_volume": 0.55,
		"mute_all": false,
		# Câmera/controles.
		"mouse_sensitivity": 1.0, # multiplicador sobre a sensibilidade base
		"invert_y": false,
		# Primeira pessoa opcional (etapa 21). Terceira pessoa continua padrão.
		"camera_mode_preference": "third_person",
		"first_person_fov": 75.0,
		"first_person_head_bob": 0.35, # 0 desliga (acessibilidade)
		"directional_indicators": true,
		"landing_preview": true, # etapa 25; ligado por padrão a pedido do Will
		# Gamepad (item 14).
		"gamepad_deadzone": 0.18,
		"gamepad_sensitivity": 1.0,
		"gamepad_curve": 1.6, # expoente da curva do analógico direito
		"gamepad_invert_y": false,
		"aim_assist": 0.45, # 0 desliga; mira assistida leve só no gamepad
		"vibration_enabled": true,
		"vibration_intensity": 0.8,
		# Remapeamento: só overrides; vazio = padrões de ACTION_DEFS.
		"input_bindings": {},
		# Game feel / acessibilidade.
		"camera_shake": 0.65, # 0 desliga
		"flash_intensity": 0.65, # 0 desliga flashes de tela
		"hitstop_enabled": true,
		"damage_numbers": true,
		"hud_scale": 1.0,
		"high_contrast_telegraphs": false,
		"particle_quality": 1, # 0 baixa, 1 média, 2 alta
		# Overlay de desempenho (etapa 31): 0 desligado, 1 FPS, 2 detalhado.
		# Chave nova dentro da v5: settings antigos migram pelo default sem
		# perder nenhuma preferência (versão do arquivo continua 5).
		"performance_overlay": 0,
		# Vídeo.
		"fullscreen": false,
		"resolution_index": 0,
		"vsync": true,
		# Idioma da interface (etapa 20): auto/pt/en. Fica nas configurações,
		# nunca no save de progresso.
		"language_mode": "auto",
		# Tutorial.
		"tutorial_seen": false,
		"tutorial_step": 0,
	}


func configure_settings_path(path: String) -> void:
	settings_path = path
	load_settings()
	apply_all()
	settings_changed.emit("")


func get_value(key: String) -> Variant:
	if values.has(key):
		return values[key]
	return default_values().get(key)


func get_float(key: String) -> float:
	return float(get_value(key))


func get_int(key: String) -> int:
	return int(get_value(key))


func get_bool(key: String) -> bool:
	return bool(get_value(key))


func set_value(key: String, value: Variant, save: bool = true) -> void:
	values[key] = _sanitize(key, value)
	if save:
		save_settings()
	apply_all()
	settings_changed.emit(key)


func reset_settings() -> void:
	values = default_values()
	save_settings()
	apply_all()
	settings_changed.emit("")


func load_settings() -> void:
	recovered_from_corruption = false
	if not FileAccess.file_exists(settings_path):
		values = default_values()
		return
	var data := _read_json(settings_path)
	if data.is_empty():
		recovered_from_corruption = true
		var backup := _read_json(settings_path + ".bak")
		if not backup.is_empty():
			_apply_data(backup)
			return
		DirAccess.copy_absolute(
			ProjectSettings.globalize_path(settings_path),
			ProjectSettings.globalize_path(settings_path + ".corrupt")
		)
		values = default_values()
		return
	_apply_data(data)


func save_settings() -> bool:
	var global_path := ProjectSettings.globalize_path(settings_path)
	DirAccess.make_dir_recursive_absolute(global_path.get_base_dir())
	if FileAccess.file_exists(settings_path):
		DirAccess.copy_absolute(global_path, global_path + ".bak")
	var file := FileAccess.open(settings_path, FileAccess.WRITE)
	if file == null:
		push_error("GameSettings: não consegui gravar em %s" % settings_path)
		return false
	var data := default_values()
	for key in values:
		data[key] = values[key]
	data["version"] = SETTINGS_VERSION
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true


func apply_all() -> void:
	_apply_audio()
	_apply_display()
	apply_input_bindings()


func resolution() -> Vector2i:
	return RESOLUTIONS[clampi(get_int("resolution_index"), 0, RESOLUTIONS.size() - 1)]


func _apply_data(data: Dictionary) -> void:
	values = default_values()
	for key in data:
		if values.has(key):
			values[key] = _sanitize(key, data[key])
	values["version"] = SETTINGS_VERSION


func _sanitize(key: String, value: Variant) -> Variant:
	match key:
		"master_volume", "sfx_volume", "music_volume", "camera_shake", "flash_intensity":
			return clampf(float(value), 0.0, 1.0)
		"mouse_sensitivity", "gamepad_sensitivity":
			return clampf(float(value), 0.35, 2.2)
		"gamepad_deadzone":
			return clampf(float(value), 0.05, 0.40)
		"gamepad_curve":
			return clampf(float(value), 1.0, 2.5)
		"aim_assist", "vibration_intensity", "first_person_head_bob":
			return clampf(float(value), 0.0, 1.0)
		"camera_mode_preference":
			var camera_mode := str(value).to_lower()
			return camera_mode if camera_mode in ["third_person", "first_person"] else "third_person"
		"first_person_fov":
			return clampf(float(value), 60.0, 100.0)
		"input_bindings":
			return _sanitize_bindings(value)
		"language_mode":
			var mode := str(value).to_lower()
			return mode if mode in ["auto", "pt", "en"] else "auto"
		"hud_scale":
			return clampf(float(value), 0.85, 1.25)
		"particle_quality", "performance_overlay":
			return clampi(int(value), 0, 2)
		"resolution_index":
			return clampi(int(value), 0, RESOLUTIONS.size() - 1)
		"tutorial_step":
			return clampi(int(value), 0, 99)
		"mute_all", "invert_y", "gamepad_invert_y", "vibration_enabled", \
		"hitstop_enabled", "damage_numbers", "directional_indicators", "landing_preview", \
		"high_contrast_telegraphs", "fullscreen", "vsync", "tutorial_seen":
			return bool(value)
		_:
			return value


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var json := JSON.new()
	var err := json.parse(file.get_as_text())
	file.close()
	if err != OK:
		return {}
	return json.data if json.data is Dictionary else {}


func _apply_audio() -> void:
	# Os buses SFX/Music são criados pelo AudioManager; aqui só aplicamos
	# volumes/mute quando existirem (headless com driver dummy incluso).
	_set_bus("Master", get_float("master_volume"), get_bool("mute_all"))
	_set_bus("SFX", get_float("sfx_volume"), false)
	_set_bus("Music", get_float("music_volume"), false)


func _set_bus(bus_name: String, linear_volume: float, muted: bool) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	AudioServer.set_bus_mute(index, muted or linear_volume <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.0001, linear_volume)))


func _apply_display() -> void:
	# Em headless não há janela real; DisplayServer aceita as chamadas, mas
	# evitamos mexer para não gerar ruído em smokes/CI.
	if DisplayServer.get_name() == "headless":
		return
	var window := get_window()
	if window == null:
		return
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if get_bool("vsync") else DisplayServer.VSYNC_DISABLED
	)
	if get_bool("fullscreen"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(resolution())


# ------------------------------------------------- controles / remapeamento
#
# Cada ação tem um binding PRIMÁRIO remapeável por categoria (teclado/mouse
# e gamepad) mais alternates fixos (setas, D-pad, P, C...) que sempre valem.
# Conflito de primário dentro do mesmo grupo de contexto troca os bindings
# entre as ações (nenhuma fica vazia); compartilhar entre grupos é permitido
# porque os contextos não coexistem (ex.: B = dash no gameplay e cancelar
# nos menus, Y = invocar na preparação e próximo terreno no resultado).
# Pausa/confirmar/cancelar são protegidas: nunca ficam sem binding.

static func _key(code: int) -> Dictionary:
	return {"type": "key", "code": code}


static func _mouse(code: int) -> Dictionary:
	return {"type": "mouse", "code": code}


static func _joy_button(code: int) -> Dictionary:
	return {"type": "joy_button", "code": code}


static func _joy_axis(code: int, value: float) -> Dictionary:
	return {"type": "joy_axis", "code": code, "value": value}


const ACTION_DEFS: Array = [
	{"id": "move_forward", "label": "Mover ↑", "group": "gameplay",
		"keyboard": {"type": "key", "code": KEY_W}, "gamepad": {"type": "joy_axis", "code": JOY_AXIS_LEFT_Y, "value": -1.0},
		"fixed_keyboard": [{"type": "key", "code": KEY_UP}], "fixed_gamepad": [{"type": "joy_button", "code": JOY_BUTTON_DPAD_UP}]},
	{"id": "move_back", "label": "Mover ↓", "group": "gameplay",
		"keyboard": {"type": "key", "code": KEY_S}, "gamepad": {"type": "joy_axis", "code": JOY_AXIS_LEFT_Y, "value": 1.0},
		"fixed_keyboard": [{"type": "key", "code": KEY_DOWN}], "fixed_gamepad": [{"type": "joy_button", "code": JOY_BUTTON_DPAD_DOWN}]},
	{"id": "move_left", "label": "Mover ←", "group": "gameplay",
		"keyboard": {"type": "key", "code": KEY_A}, "gamepad": {"type": "joy_axis", "code": JOY_AXIS_LEFT_X, "value": -1.0},
		"fixed_keyboard": [{"type": "key", "code": KEY_LEFT}], "fixed_gamepad": [{"type": "joy_button", "code": JOY_BUTTON_DPAD_LEFT}]},
	{"id": "move_right", "label": "Mover →", "group": "gameplay",
		"keyboard": {"type": "key", "code": KEY_D}, "gamepad": {"type": "joy_axis", "code": JOY_AXIS_LEFT_X, "value": 1.0},
		"fixed_keyboard": [{"type": "key", "code": KEY_RIGHT}], "fixed_gamepad": [{"type": "joy_button", "code": JOY_BUTTON_DPAD_RIGHT}]},
	{"id": "jump", "label": "Pular", "group": "gameplay",
		"keyboard": {"type": "key", "code": KEY_SPACE}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_A}},
	{"id": "dash", "label": "Dash / correr", "group": "gameplay",
		"keyboard": {"type": "key", "code": KEY_SHIFT}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_B},
		"fixed_gamepad": [{"type": "joy_button", "code": JOY_BUTTON_LEFT_STICK}]},
	{"id": "primary_attack", "label": "Atirar", "group": "gameplay",
		"keyboard": {"type": "mouse", "code": MOUSE_BUTTON_LEFT}, "gamepad": {"type": "joy_axis", "code": JOY_AXIS_TRIGGER_RIGHT, "value": 1.0}},
	{"id": "weapon_special", "label": "Especial da arma (Chamado)", "group": "gameplay",
		"keyboard": {"type": "key", "code": KEY_F}, "gamepad": {"type": "joy_axis", "code": JOY_AXIS_TRIGGER_LEFT, "value": 1.0}},
	{"id": "interact", "label": "Interagir / portal", "group": "gameplay",
		"keyboard": {"type": "key", "code": KEY_E}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_X}},
	{"id": "summon_boss", "label": "Invocar boss (2×)", "group": "gameplay",
		"keyboard": {"type": "key", "code": KEY_B}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_Y}},
	{"id": "fly_down", "label": "Descer (voo Dev)", "group": "gameplay",
		"keyboard": {"type": "key", "code": KEY_CTRL}, "gamepad": {"type": "joy_axis", "code": JOY_AXIS_TRIGGER_LEFT, "value": 1.0},
		"fixed_keyboard": [{"type": "key", "code": KEY_C}]},
	{"id": "camera_left", "label": "Câmera ←", "group": "gameplay",
		"keyboard": {}, "gamepad": {"type": "joy_axis", "code": JOY_AXIS_RIGHT_X, "value": -1.0}},
	{"id": "camera_right", "label": "Câmera →", "group": "gameplay",
		"keyboard": {}, "gamepad": {"type": "joy_axis", "code": JOY_AXIS_RIGHT_X, "value": 1.0}},
	{"id": "camera_up", "label": "Câmera ↑", "group": "gameplay",
		"keyboard": {}, "gamepad": {"type": "joy_axis", "code": JOY_AXIS_RIGHT_Y, "value": -1.0}},
	{"id": "camera_down", "label": "Câmera ↓", "group": "gameplay",
		"keyboard": {}, "gamepad": {"type": "joy_axis", "code": JOY_AXIS_RIGHT_Y, "value": 1.0}},
	{"id": "zoom_in", "label": "Zoom +", "group": "gameplay",
		"keyboard": {"type": "mouse", "code": MOUSE_BUTTON_WHEEL_UP}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_RIGHT_SHOULDER}},
	{"id": "zoom_out", "label": "Zoom −", "group": "gameplay",
		"keyboard": {"type": "mouse", "code": MOUSE_BUTTON_WHEEL_DOWN}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_LEFT_SHOULDER}},
	{"id": "toggle_camera", "label": "Alternar câmera (1ª/3ª pessoa)", "group": "gameplay",
		"keyboard": {"type": "key", "code": KEY_V}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_MISC1}},
	{"id": "reroll_cards", "label": "Reroll de cartas", "group": "system",
		"keyboard": {"type": "key", "code": KEY_Q}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_LEFT_SHOULDER}},
	{"id": "ban_card", "label": "Banir carta", "group": "system",
		"keyboard": {"type": "key", "code": KEY_SHIFT}, "gamepad": {"type": "joy_axis", "code": JOY_AXIS_TRIGGER_LEFT, "value": 1.0}},
	{"id": "restart_encounter", "label": "Reiniciar run", "group": "system",
		"keyboard": {"type": "key", "code": KEY_R}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_BACK}},
	{"id": "next_terrain", "label": "Próximo terreno", "group": "system",
		"keyboard": {"type": "key", "code": KEY_N}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_Y}},
	{"id": "pause_game", "label": "Pausa / menu", "group": "system", "protected": true,
		"keyboard": {"type": "key", "code": KEY_ESCAPE}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_START},
		"fixed_keyboard": [{"type": "key", "code": KEY_P}]},
	{"id": "open_settings", "label": "Configurações", "group": "system",
		"keyboard": {"type": "key", "code": KEY_F2}, "gamepad": {}},
	{"id": "open_help", "label": "Ajuda", "group": "system",
		"keyboard": {"type": "key", "code": KEY_H}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_RIGHT_STICK}},
	{"id": "toggle_dev_mode", "label": "Modo Dev", "group": "system",
		"keyboard": {"type": "key", "code": KEY_F1}, "gamepad": {}},
	{"id": "ui_accept", "label": "Confirmar (menus)", "group": "ui", "protected": true,
		"keyboard": {"type": "key", "code": KEY_ENTER}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_A},
		"fixed_keyboard": [{"type": "key", "code": KEY_KP_ENTER}, {"type": "key", "code": KEY_SPACE}]},
	{"id": "ui_cancel", "label": "Cancelar / voltar", "group": "ui", "protected": true,
		"keyboard": {"type": "key", "code": KEY_ESCAPE}, "gamepad": {"type": "joy_button", "code": JOY_BUTTON_B}},
]


func action_defs() -> Array:
	return ACTION_DEFS


func action_def(action: String) -> Dictionary:
	for def in ACTION_DEFS:
		if str(def.get("id", "")) == action:
			return def
	return {}


## Binding primário atual (override salvo ou padrão). {} = sem binding.
func get_binding(action: String, category: String) -> Dictionary:
	var overrides: Dictionary = values.get("input_bindings", {})
	var per_action: Dictionary = overrides.get(action, {})
	if per_action.has(category):
		return (per_action[category] as Dictionary).duplicate()
	var def := action_def(action)
	return (def.get(category, {}) as Dictionary).duplicate()


func binding_label(binding: Dictionary) -> String:
	if binding.is_empty():
		return ""
	var code := int(binding.get("code", 0))
	match str(binding.get("type", "")):
		"key":
			match code:
				KEY_ESCAPE: return "Esc"
				KEY_SPACE: return "Espaço"
				KEY_SHIFT: return "Shift"
				KEY_CTRL: return "Ctrl"
				KEY_ENTER: return "Enter"
				KEY_KP_ENTER: return "Enter (num)"
				KEY_UP: return "↑"
				KEY_DOWN: return "↓"
				KEY_LEFT: return "←"
				KEY_RIGHT: return "→"
				_:
					var text := OS.get_keycode_string(code)
					return text if not text.is_empty() else "Tecla %d" % code
		"mouse":
			match code:
				MOUSE_BUTTON_LEFT: return "Clique esquerdo"
				MOUSE_BUTTON_RIGHT: return "Clique direito"
				MOUSE_BUTTON_MIDDLE: return "Clique do meio"
				MOUSE_BUTTON_WHEEL_UP: return "Scroll ↑"
				MOUSE_BUTTON_WHEEL_DOWN: return "Scroll ↓"
				_: return "Mouse %d" % code
		"joy_button":
			match code:
				JOY_BUTTON_A: return "A"
				JOY_BUTTON_B: return "B"
				JOY_BUTTON_X: return "X"
				JOY_BUTTON_Y: return "Y"
				JOY_BUTTON_BACK: return "Back"
				JOY_BUTTON_GUIDE: return "Guide"
				JOY_BUTTON_MISC1: return "Share"
				JOY_BUTTON_START: return "Start"
				JOY_BUTTON_LEFT_STICK: return "L3"
				JOY_BUTTON_RIGHT_STICK: return "R3"
				JOY_BUTTON_LEFT_SHOULDER: return "LB"
				JOY_BUTTON_RIGHT_SHOULDER: return "RB"
				JOY_BUTTON_DPAD_UP: return "D-pad ↑"
				JOY_BUTTON_DPAD_DOWN: return "D-pad ↓"
				JOY_BUTTON_DPAD_LEFT: return "D-pad ←"
				JOY_BUTTON_DPAD_RIGHT: return "D-pad →"
				_: return "Botão %d" % code
		"joy_axis":
			var sign_text := "+" if float(binding.get("value", 1.0)) >= 0.0 else "−"
			match code:
				JOY_AXIS_LEFT_X: return "Analógico E " + ("→" if sign_text == "+" else "←")
				JOY_AXIS_LEFT_Y: return "Analógico E " + ("↓" if sign_text == "+" else "↑")
				JOY_AXIS_RIGHT_X: return "Analógico D " + ("→" if sign_text == "+" else "←")
				JOY_AXIS_RIGHT_Y: return "Analógico D " + ("↓" if sign_text == "+" else "↑")
				JOY_AXIS_TRIGGER_LEFT: return "LT"
				JOY_AXIS_TRIGGER_RIGHT: return "RT"
				_: return "Eixo %d%s" % [code, sign_text]
	return ""


static func bindings_equal(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return a.is_empty() and b.is_empty()
	if str(a.get("type", "")) != str(b.get("type", "")):
		return false
	if int(a.get("code", -1)) != int(b.get("code", -2)):
		return false
	if str(a.get("type", "")) == "joy_axis":
		return signf(float(a.get("value", 1.0))) == signf(float(b.get("value", 1.0)))
	return true


## Remapeia o primário de uma ação. Retorna {ok, message, swapped_with}.
## Conflito no mesmo grupo troca os primários; conflito com alternate fixo
## do mesmo grupo é recusado; ação protegida nunca fica vazia.
func remap_binding(action: String, category: String, binding: Dictionary) -> Dictionary:
	var def := action_def(action)
	if def.is_empty() or category not in ["keyboard", "gamepad"]:
		return {"ok": false, "message": "Ação desconhecida."}
	if binding.is_empty() and bool(def.get("protected", false)):
		return {"ok": false, "message": "%s é protegida e não pode ficar sem botão." % str(def.get("label", action))}
	if not _binding_valid_for_category(binding, category):
		return {"ok": false, "message": "Entrada incompatível com %s." % ("gamepad" if category == "gamepad" else "teclado/mouse")}
	var group := str(def.get("group", ""))
	var swapped_with := ""
	if not binding.is_empty():
		for other in ACTION_DEFS:
			var other_id := str(other.get("id", ""))
			if other_id == action or str(other.get("group", "")) != group:
				continue
			for fixed in other.get("fixed_" + category, []):
				if bindings_equal(fixed, binding):
					return {"ok": false, "message": "[%s] já é alternate fixo de %s." % [
						binding_label(binding), str(other.get("label", other_id))]}
			if bindings_equal(get_binding(other_id, category), binding):
				swapped_with = other_id
				break
	var overrides: Dictionary = (values.get("input_bindings", {}) as Dictionary).duplicate(true)
	var previous := get_binding(action, category)
	if not swapped_with.is_empty():
		var other_entry: Dictionary = overrides.get(swapped_with, {})
		other_entry[category] = previous
		overrides[swapped_with] = other_entry
	var entry: Dictionary = overrides.get(action, {})
	entry[category] = binding.duplicate()
	overrides[action] = entry
	values["input_bindings"] = overrides
	save_settings()
	apply_input_bindings()
	settings_changed.emit("input_bindings")
	var message := "%s agora é [%s]." % [str(def.get("label", action)), binding_label(binding)]
	if not swapped_with.is_empty():
		message += " Trocou com %s ([%s])." % [
			str(action_def(swapped_with).get("label", swapped_with)), binding_label(previous)]
	return {"ok": true, "message": message, "swapped_with": swapped_with}


func reset_bindings() -> void:
	values["input_bindings"] = {}
	save_settings()
	apply_input_bindings()
	settings_changed.emit("input_bindings")


## Aplica primários + alternates fixos no InputMap. As ações existem no
## project.godot; add_action aqui é só rede de segurança para ui_*.
func apply_input_bindings() -> void:
	for def in ACTION_DEFS:
		var action := str(def.get("id", ""))
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		for category in ["keyboard", "gamepad"]:
			var primary := get_binding(action, category)
			if not primary.is_empty():
				InputMap.action_add_event(action, _binding_to_event(primary))
			for fixed in def.get("fixed_" + category, []):
				InputMap.action_add_event(action, _binding_to_event(fixed))
		var analog := action.begins_with("move_") or action.begins_with("camera_")
		InputMap.action_set_deadzone(action, get_float("gamepad_deadzone") if analog else 0.35)


func _binding_to_event(binding: Dictionary) -> InputEvent:
	var code := int(binding.get("code", 0))
	match str(binding.get("type", "")):
		"key":
			var event := InputEventKey.new()
			event.device = -1
			event.physical_keycode = code
			return event
		"mouse":
			var event := InputEventMouseButton.new()
			event.device = -1
			event.button_index = code
			return event
		"joy_button":
			var event := InputEventJoypadButton.new()
			event.device = -1
			event.button_index = code
			return event
		"joy_axis":
			var event := InputEventJoypadMotion.new()
			event.device = -1
			event.axis = code
			event.axis_value = signf(float(binding.get("value", 1.0)))
			return event
	return InputEventKey.new()


func _binding_valid_for_category(binding: Dictionary, category: String) -> bool:
	if binding.is_empty():
		return true
	var type := str(binding.get("type", ""))
	if category == "keyboard":
		return type in ["key", "mouse"]
	return type in ["joy_button", "joy_axis"]


func _sanitize_bindings(value: Variant) -> Dictionary:
	var result := {}
	if not (value is Dictionary):
		return result
	for action in value:
		if action_def(str(action)).is_empty():
			continue
		var per_action: Variant = value[action]
		if not (per_action is Dictionary):
			continue
		var clean := {}
		for category in ["keyboard", "gamepad"]:
			if not per_action.has(category):
				continue
			var binding: Variant = per_action[category]
			if binding is Dictionary and _binding_valid_for_category(binding, category):
				var entry := {"type": str(binding.get("type", "")), "code": int(binding.get("code", 0))}
				if entry["type"] == "joy_axis":
					entry["value"] = signf(float(binding.get("value", 1.0)))
				clean[category] = entry
		if not clean.is_empty():
			result[str(action)] = clean
	return result

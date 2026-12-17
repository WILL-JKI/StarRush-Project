extends Node

## Configurações persistentes de acessibilidade, áudio, câmera e vídeo
## (item 11). Ficam separadas do save de meta-progressão para resetar
## preferências nunca apagar moedas/compras/progresso.
##
## Arquivo: user://starrush_settings.json (JSON versionado, com .bak e
## recuperação de corrupção no mesmo espírito do MetaProgression).

signal settings_changed(key: String)

const SETTINGS_VERSION := 1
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
		# Game feel / acessibilidade.
		"camera_shake": 0.65, # 0 desliga
		"flash_intensity": 0.65, # 0 desliga flashes de tela
		"hitstop_enabled": true,
		"damage_numbers": true,
		"hud_scale": 1.0,
		"high_contrast_telegraphs": false,
		"particle_quality": 1, # 0 baixa, 1 média, 2 alta
		# Vídeo.
		"fullscreen": false,
		"resolution_index": 0,
		"vsync": true,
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
		"mouse_sensitivity":
			return clampf(float(value), 0.35, 2.2)
		"hud_scale":
			return clampf(float(value), 0.85, 1.25)
		"particle_quality":
			return clampi(int(value), 0, 2)
		"resolution_index":
			return clampi(int(value), 0, RESOLUTIONS.size() - 1)
		"tutorial_step":
			return clampi(int(value), 0, 99)
		"mute_all", "invert_y", "hitstop_enabled", "damage_numbers", \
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

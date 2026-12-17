extends Node3D

const BossCatalog := preload("res://bosses/boss_catalog.gd")
const TerrainCatalog := preload("res://arenas/terrain_catalog.gd")
const RunManagerScript := preload("res://core/run_manager.gd")
const RunBuildScript := preload("res://core/run_build.gd")
const LevelUpUIScript := preload("res://core/level_up_ui.gd")

@onready var player: CharacterBody3D = $Player
@onready var boss_title: Label = $HUD/BossBarPanel/VBox/BossTitle
@onready var boss_hp_bar: ProgressBar = $HUD/BossBarPanel/VBox/BossHPBar
@onready var boss_vbox: VBoxContainer = $HUD/BossBarPanel/VBox
@onready var boss_state_label: Label = $HUD/BossBarPanel/VBox/BossStateLabel
@onready var player_hp_bar: ProgressBar = $HUD/PlayerPanel/VBox/PlayerHPBar
@onready var result_label: Label = $HUD/ResultLabel

var boss: Node3D
var _boss_config: Dictionary = {}
var _terrain_config: Dictionary = {}
var _terrain_label: Label
var _player_spawn: Vector3 = Vector3(0.0, 0.05, 22.0)
var _banner_timer: float = 0.0
var _solid_footprints: Array[Rect2] = []
var _boss_bars_container: VBoxContainer
var _boss_bar_rows: Array[Dictionary] = []
var run_manager: RunManager
var _run_panel: PanelContainer
var _run_title_label: Label
var _run_timer_label: Label
var _run_stats_label: Label
var _xp_bar: ProgressBar
var _level_label: Label
var _end_panel: PanelContainer
var _run_ended: bool = false
var run_build: RunBuild
var level_up_ui: LevelUpUI
var _build_label: Label
var _mouse_mode_before_level_up: int = Input.MOUSE_MODE_CAPTURED
var _level_up_open: bool = false


func _ready() -> void:
	_resolve_terrain()
	_apply_terrain_theme()
	_build_terrain_label()
	_build_boss_bars_container()
	_build_perimeter_monoliths()
	_build_test_obstacles()
	_build_grass_patches()
	_player_spawn = player.global_position
	_build_run_hud()
	_build_end_panel()
	_layout_top_hud()
	_start_run()

	if player.has_signal("hp_changed"):
		player.hp_changed.connect(_on_player_hp_changed)
	if player.has_signal("player_defeated"):
		player.player_defeated.connect(_on_player_defeated)

	_on_player_hp_changed(player.current_hp, player.max_hp)
	result_label.visible = false
	_update_run_hud()


func get_terrain_config() -> Dictionary:
	return _terrain_config


func _resolve_terrain() -> void:
	var terrain_id := TerrainCatalog.DEFAULT_TERRAIN_ID
	var dev := get_node_or_null("/root/DevMode")
	if dev != null:
		terrain_id = str(dev.get("selected_terrain_id"))
	_terrain_config = TerrainCatalog.get_terrain(terrain_id)
	if not bool(_terrain_config.get("available", true)):
		# Terreno "em breve" nunca entra em run; volta para o padrão.
		_terrain_config = TerrainCatalog.get_terrain(TerrainCatalog.DEFAULT_TERRAIN_ID)


func _build_terrain_label() -> void:
	_terrain_label = Label.new()
	_terrain_label.name = "TerrainLabel"
	_terrain_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_terrain_label.add_theme_font_size_override("font_size", 14)
	var accent: Color = _terrain_config.get("theme", {}).get("accent", Color.WHITE)
	_terrain_label.add_theme_color_override("font_color", accent.lightened(0.3))
	_terrain_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_terrain_label.text = "%s — preparação de %s • %s" % [
		str(_terrain_config.get("display_name", "")),
		TerrainCatalog.format_duration(int(_terrain_config.get("duration_seconds", 0))),
		str(_terrain_config.get("difficulty_label", "")),
	]
	boss_vbox.add_child(_terrain_label)
	boss_vbox.move_child(_terrain_label, 0)


func _apply_terrain_theme() -> void:
	var theme: Dictionary = _terrain_config.get("theme", {})
	if theme.is_empty():
		return
	# Chão: parâmetros do shader (instance_alpha do fade anti-oclusão intacto).
	var floor_mesh := get_node_or_null("Floor/MeshInstance3D") as MeshInstance3D
	if floor_mesh != null:
		var floor_mat := floor_mesh.get_surface_override_material(0) as ShaderMaterial
		if floor_mat != null:
			floor_mat = floor_mat.duplicate() as ShaderMaterial
			floor_mat.set_shader_parameter("base_color", theme.get("floor_base", Color(0.115, 0.155, 0.225)))
			floor_mat.set_shader_parameter("grid_color", theme.get("floor_grid", Color(0.22, 0.36, 0.55)))
			floor_mat.set_shader_parameter("major_grid_color", theme.get("floor_major", Color(0.35, 0.68, 0.95)))
			floor_mat.set_shader_parameter("moss_color", theme.get("moss", Color(0.09, 0.23, 0.15)))
			floor_mat.set_shader_parameter("border_color", theme.get("accent", Color(0.95, 0.28, 0.22)))
			floor_mesh.set_surface_override_material(0, floor_mat)
	# Céu, ambiente e neblina.
	var world_env := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null and world_env.environment != null:
		var env := world_env.environment.duplicate() as Environment
		if env.sky != null and env.sky.sky_material is ShaderMaterial:
			var sky_mat := (env.sky.sky_material as ShaderMaterial).duplicate() as ShaderMaterial
			sky_mat.set_shader_parameter("zenith_color", theme.get("sky_zenith", Color(0.09, 0.16, 0.30)))
			sky_mat.set_shader_parameter("mid_sky_color", theme.get("sky_mid", Color(0.18, 0.31, 0.52)))
			sky_mat.set_shader_parameter("horizon_color", theme.get("sky_horizon", Color(0.36, 0.54, 0.78)))
			sky_mat.set_shader_parameter("ground_color", theme.get("sky_ground", Color(0.07, 0.10, 0.16)))
			env.sky = env.sky.duplicate() as Sky
			env.sky.sky_material = sky_mat
		env.ambient_light_color = theme.get("ambient", env.ambient_light_color)
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = theme.get("fog", Color(0.3, 0.4, 0.55))
		env.fog_depth_begin = 55.0
		env.fog_depth_end = 150.0
		world_env.environment = env
	# Luz principal segue a cor do terreno.
	var sun := get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if sun != null:
		sun.light_color = theme.get("light", sun.light_color)


func _start_run() -> void:
	_ensure_build_and_ui()
	get_tree().paused = false
	_level_up_open = false
	if level_up_ui != null:
		level_up_ui.close()
	if run_manager == null:
		run_manager = RunManagerScript.new() as RunManager
		run_manager.name = "RunManager"
		add_child(run_manager)
		run_manager.stats_changed.connect(_update_run_hud)
		run_manager.boss_time_reached.connect(_on_boss_time_reached)
		run_manager.level_up.connect(_on_run_level_up)
	if boss != null and is_instance_valid(boss):
		boss.queue_free()
	boss = null
	_boss_config = {}
	_run_ended = false
	_end_panel.visible = false
	player.set_physics_process(true)
	run_manager.setup(_terrain_config, player, _solid_footprints)
	run_build.setup(player, run_manager)
	run_build.reset_build()
	run_manager.start_run()
	run_build.setup(player, run_manager)
	$HUD/BossBarPanel.visible = false
	_run_panel.visible = true
	_show_banner(
		"%s\nPrepare-se: o boss surge em %s" % [
			str(_terrain_config.get("display_name", "")),
			_format_time(run_manager.time_remaining),
		],
		Color(0.55, 0.95, 0.65),
		2.6
	)
	_update_run_hud()


func _on_boss_time_reached() -> void:
	_spawn_selected_boss()
	_connect_boss_signals()
	$HUD/BossBarPanel.visible = boss != null
	_sync_boss_hud()
	var boss_name := str(_boss_config.get("display_name", _terrain_config.get("boss_label", "BOSS")))
	_show_banner("O BOSS SURGIU!\n%s" % boss_name, Color(1.0, 0.45, 0.35), 2.8)
	_update_run_hud()


func _on_run_level_up(_new_level: int, _pending: int) -> void:
	_update_run_hud()
	_try_open_level_up()


func _ensure_build_and_ui() -> void:
	if run_build == null:
		run_build = RunBuildScript.new() as RunBuild
		run_build.name = "RunBuild"
		add_child(run_build)
		run_build.build_changed.connect(_update_run_hud)
	if level_up_ui == null:
		level_up_ui = LevelUpUIScript.new() as LevelUpUI
		level_up_ui.name = "LevelUpUI"
		add_child(level_up_ui)
		level_up_ui.choice_selected.connect(_on_level_up_choice)
		level_up_ui.restart_requested.connect(_restart_encounter)


func _try_open_level_up() -> void:
	if _level_up_open or _run_ended or run_manager == null or run_build == null:
		return
	if run_manager.pending_level_ups <= 0:
		return
	if run_manager.phase == RunManager.Phase.DEFEATED or run_manager.phase == RunManager.Phase.VICTORY:
		return
	if float(player.get("current_hp")) <= 0.0:
		return
	_mouse_mode_before_level_up = Input.mouse_mode
	if not run_manager.consume_pending_level_up():
		return
	_level_up_open = true
	get_tree().paused = true
	level_up_ui.open_offers(
		run_build.draw_offers(3),
		run_build.stacks,
		run_manager.level,
		run_manager.pending_level_ups
	)
	_update_run_hud()


func _on_level_up_choice(upgrade_id: String) -> void:
	run_build.apply_upgrade(upgrade_id)
	_level_up_open = false
	if _run_ended:
		get_tree().paused = false
		level_up_ui.close()
		return
	if run_manager.pending_level_ups > 0:
		_try_open_level_up()
		return
	get_tree().paused = false
	Input.mouse_mode = _mouse_mode_before_level_up
	_update_run_hud()


func _close_level_up_for_end() -> void:
	_level_up_open = false
	get_tree().paused = false
	if level_up_ui != null:
		level_up_ui.close()


func _show_banner(text: String, color: Color, seconds: float) -> void:
	result_label.text = text
	result_label.modulate = color
	result_label.visible = true
	_banner_timer = seconds


func _format_time(seconds: float) -> String:
	var total := int(ceil(maxf(0.0, seconds)))
	return "%d:%02d" % [total / 60, total % 60]


func _build_run_hud() -> void:
	_run_panel = PanelContainer.new()
	_run_panel.name = "RunPanel"
	_run_panel.anchor_left = 0.5
	_run_panel.anchor_right = 0.5
	_run_panel.offset_left = -190.0
	_run_panel.offset_top = 18.0
	_run_panel.offset_right = 190.0
	_run_panel.offset_bottom = 118.0
	_run_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_run_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$HUD.add_child(_run_panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	_run_panel.add_child(vbox)
	_run_title_label = Label.new()
	_run_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_run_title_label.add_theme_font_size_override("font_size", 16)
	vbox.add_child(_run_title_label)
	_run_timer_label = Label.new()
	_run_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_run_timer_label.add_theme_font_size_override("font_size", 30)
	vbox.add_child(_run_timer_label)
	_run_stats_label = Label.new()
	_run_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_run_stats_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_run_stats_label)
	# Nível/XP no painel do jogador.
	var player_vbox := $HUD/PlayerPanel/VBox as VBoxContainer
	_level_label = Label.new()
	_level_label.add_theme_font_size_override("font_size", 13)
	player_vbox.add_child(_level_label)
	player_vbox.move_child(_level_label, 2)
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(0, 12)
	_xp_bar.show_percentage = false
	var xp_fill := StyleBoxFlat.new()
	xp_fill.bg_color = Color(0.35, 0.95, 0.45)
	xp_fill.corner_radius_top_left = 4
	xp_fill.corner_radius_top_right = 4
	xp_fill.corner_radius_bottom_right = 4
	xp_fill.corner_radius_bottom_left = 4
	_xp_bar.add_theme_stylebox_override("fill", xp_fill)
	var xp_bg := StyleBoxFlat.new()
	xp_bg.bg_color = Color(0.08, 0.09, 0.13, 0.85)
	xp_bg.corner_radius_top_left = 4
	xp_bg.corner_radius_top_right = 4
	xp_bg.corner_radius_bottom_right = 4
	xp_bg.corner_radius_bottom_left = 4
	_xp_bar.add_theme_stylebox_override("background", xp_bg)
	player_vbox.add_child(_xp_bar)
	player_vbox.move_child(_xp_bar, 3)
	_build_label = Label.new()
	_build_label.add_theme_font_size_override("font_size", 11)
	_build_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	player_vbox.add_child(_build_label)
	player_vbox.move_child(_build_label, 4)
	$HUD/PlayerPanel.offset_right = 330.0
	$HUD/PlayerPanel.offset_bottom = 168.0


func _layout_top_hud() -> void:
	var boss_panel := $HUD/BossBarPanel as PanelContainer
	boss_panel.offset_left = -260.0
	boss_panel.offset_right = 260.0
	if _run_panel == null:
		return
	var boss_phase := run_manager != null and run_manager.phase == RunManager.Phase.BOSS
	if boss_phase:
		boss_panel.offset_top = 18.0
		boss_panel.offset_bottom = 112.0
		_run_panel.offset_top = 120.0
		_run_panel.offset_bottom = 206.0
	else:
		_run_panel.offset_top = 18.0
		_run_panel.offset_bottom = 118.0
		boss_panel.offset_top = 126.0
		boss_panel.offset_bottom = 220.0


func _build_end_panel() -> void:
	_end_panel = PanelContainer.new()
	_end_panel.name = "RunEndPanel"
	_end_panel.anchor_left = 0.5
	_end_panel.anchor_top = 0.5
	_end_panel.anchor_right = 0.5
	_end_panel.anchor_bottom = 0.5
	_end_panel.offset_left = -190.0
	_end_panel.offset_top = 30.0
	_end_panel.offset_right = 190.0
	_end_panel.offset_bottom = 150.0
	_end_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_end_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	$HUD.add_child(_end_panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_end_panel.add_child(vbox)
	var restart_btn := Button.new()
	restart_btn.text = "Reiniciar run [R]"
	restart_btn.pressed.connect(_restart_encounter)
	vbox.add_child(restart_btn)
	var hub_btn := Button.new()
	hub_btn.text = "Voltar ao hub [E]"
	hub_btn.pressed.connect(_return_to_hub)
	vbox.add_child(hub_btn)
	_end_panel.visible = false


func _return_to_hub() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().change_scene_to_file("res://arenas/debug_hub.tscn")


func _update_run_hud() -> void:
	if run_manager == null or _run_panel == null:
		return
	var terrain_name := str(_terrain_config.get("display_name", "Terreno"))
	var boss_label := str(_terrain_config.get("boss_label", "Boss"))
	if run_manager.phase == RunManager.Phase.PREPARATION:
		_run_panel.visible = true
		_run_title_label.text = "%s — preparação para %s" % [terrain_name, boss_label]
		_run_timer_label.text = _format_time(run_manager.time_remaining)
		_run_timer_label.modulate = Color(1.0, 0.45, 0.35) if run_manager.time_remaining <= 30.0 else Color.WHITE
	else:
		_run_title_label.text = "%s — %s" % [terrain_name, boss_label]
		_run_timer_label.text = "BOSS" if run_manager.phase == RunManager.Phase.BOSS else _format_time(0.0)
	_run_stats_label.text = "Nível %d • Abates %d • Monstros %d" % [
		run_manager.level, run_manager.kills, run_manager.alive_enemy_count()
	]
	_level_label.text = "Nível %d  •  XP %d/%d%s" % [
		run_manager.level,
		run_manager.xp,
		run_manager.xp_to_next,
		"  •  +%d upgrade(s)" % run_manager.pending_level_ups if run_manager.pending_level_ups > 0 else "",
	]
	_xp_bar.max_value = maxi(1, run_manager.xp_to_next)
	_xp_bar.value = run_manager.xp
	if _build_label != null and run_build != null:
		_build_label.text = run_build.summary_text()
	_layout_top_hud()


func _spawn_selected_boss() -> void:
	var selected_boss_id := BossCatalog.DEFAULT_BOSS_ID
	var hp_multiplier := 1.0
	var dev := get_node_or_null("/root/DevMode")
	if dev != null:
		selected_boss_id = str(dev.get("selected_boss_id"))
		hp_multiplier = float(dev.get("boss_hp_multiplier"))

	_boss_config = BossCatalog.get_boss(selected_boss_id)
	var scene_path := str(_boss_config.get("scene_path", ""))
	var boss_scene := load(scene_path) as PackedScene
	if boss_scene == null:
		push_error("Boss Arena: cena de boss inválida para '%s': %s" % [selected_boss_id, scene_path])
		return

	boss = boss_scene.instantiate() as Node3D
	if boss == null:
		push_error("Boss Arena: a cena do boss '%s' precisa ter um nó raiz Node3D." % selected_boss_id)
		return

	boss.position = _boss_config.get("spawn_position", Vector3.ZERO)
	add_child(boss)

	if hp_multiplier > 0.0 and not is_equal_approx(hp_multiplier, 1.0):
		if boss.has_method("apply_health_multiplier"):
			boss.call("apply_health_multiplier", hp_multiplier)
		elif "max_hp" in boss and "current_hp" in boss:
			boss.set("max_hp", float(boss.get("max_hp")) * hp_multiplier)
			boss.set("current_hp", boss.get("max_hp"))


func _connect_boss_signals() -> void:
	if boss == null:
		return
	if boss.has_signal("health_changed"):
		boss.health_changed.connect(_on_boss_health_changed)
	if boss.has_signal("health_bars_changed"):
		boss.health_bars_changed.connect(_on_boss_health_bars_changed)
	if boss.has_signal("state_changed"):
		boss.state_changed.connect(_on_boss_state_changed)
	if boss.has_signal("phase_changed"):
		boss.phase_changed.connect(_on_boss_phase_changed)
	if boss.has_signal("defeated"):
		boss.defeated.connect(_on_boss_defeated)


func _sync_boss_hud() -> void:
	boss_title.text = str(_boss_config.get("hud_title", _boss_config.get("display_name", "BOSS")))
	boss_title.modulate = Color.WHITE
	var initial_state := str(_boss_config.get("initial_state_label", ""))
	boss_state_label.text = "Fase: " + initial_state if not initial_state.is_empty() else "Fase: —"
	_refresh_boss_bars()


func _process(delta: float) -> void:
	if run_manager != null and run_manager.phase == RunManager.Phase.PREPARATION:
		_update_run_hud()
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			result_label.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart_encounter"):
		_restart_encounter()
	elif _run_ended and event.is_action_pressed("interact"):
		_return_to_hub()


func _restart_encounter() -> void:
	_close_level_up_for_end()
	for projectile in get_tree().get_nodes_in_group("boss_projectile"):
		if is_instance_valid(projectile):
			projectile.queue_free()
	for child in get_children():
		if child is PlayerBolt:
			child.queue_free()

	player.global_position = _player_spawn
	player.velocity = Vector3.ZERO
	if player.has_method("clear_root"):
		player.call("clear_root")
	if player.has_method("reset_health"):
		player.reset_health()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_start_run()


func _on_boss_phase_changed(phase: int) -> void:
	if phase >= 2:
		var phase2_title := str(_boss_config.get("phase2_hud_title", ""))
		if not phase2_title.is_empty():
			boss_title.text = phase2_title
		boss_title.modulate = Color(1.0, 0.35, 0.65)
		var phase2_banner := str(_boss_config.get("phase2_banner", ""))
		if not phase2_banner.is_empty():
			result_label.text = phase2_banner
			result_label.modulate = Color(1.0, 0.35, 0.65)
			result_label.visible = true
			_banner_timer = 2.4
	else:
		boss_title.text = str(_boss_config.get("hud_title", _boss_config.get("display_name", "BOSS")))
		boss_title.modulate = Color.WHITE


func _on_boss_health_changed(current_hp: float, max_hp: float) -> void:
	boss_hp_bar.max_value = max_hp
	boss_hp_bar.value = current_hp
	_refresh_boss_bars()


func _on_boss_health_bars_changed() -> void:
	_refresh_boss_bars()


func _build_boss_bars_container() -> void:
	boss_hp_bar.visible = false
	_boss_bars_container = VBoxContainer.new()
	_boss_bars_container.name = "BossHealthBars"
	_boss_bars_container.add_theme_constant_override("separation", 4)
	boss_vbox.add_child(_boss_bars_container)
	boss_vbox.move_child(_boss_bars_container, 1)


func _boss_health_bars_data() -> Array:
	if boss != null and boss.has_method("get_health_bars"):
		var bars = boss.call("get_health_bars")
		if bars is Array and not bars.is_empty():
			return bars
	if boss != null and "current_hp" in boss and "max_hp" in boss:
		return [{
			"label": "",
			"current": float(boss.get("current_hp")),
			"max": float(boss.get("max_hp")),
			"color": Color(0.88, 0.18, 0.15),
			"visible": true,
		}]
	return []


func _refresh_boss_bars() -> void:
	if _boss_bars_container == null:
		return
	var bars := _boss_health_bars_data()
	while _boss_bar_rows.size() < bars.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var label := Label.new()
		label.custom_minimum_size = Vector2(92, 0)
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color", Color.WHITE)
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(label)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 20)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.show_percentage = false
		row.add_child(bar)
		_boss_bars_container.add_child(row)
		_boss_bar_rows.append({"row": row, "label": label, "bar": bar})
	for i in range(_boss_bar_rows.size()):
		var row_data := _boss_bar_rows[i]
		var row: HBoxContainer = row_data["row"]
		if i >= bars.size():
			row.visible = false
			continue
		var data: Dictionary = bars[i]
		row.visible = bool(data.get("visible", true))
		var label: Label = row_data["label"]
		label.text = str(data.get("label", ""))
		label.visible = not label.text.is_empty()
		var bar: ProgressBar = row_data["bar"]
		bar.max_value = maxf(1.0, float(data.get("max", 1.0)))
		bar.value = clampf(float(data.get("current", 0.0)), 0.0, bar.max_value)
		var fill := StyleBoxFlat.new()
		fill.bg_color = data.get("color", Color(0.88, 0.18, 0.15))
		fill.corner_radius_top_left = 4
		fill.corner_radius_top_right = 4
		fill.corner_radius_bottom_right = 4
		fill.corner_radius_bottom_left = 4
		bar.add_theme_stylebox_override("fill", fill)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.08, 0.09, 0.13, 0.85)
		bg.corner_radius_top_left = 4
		bg.corner_radius_top_right = 4
		bg.corner_radius_bottom_right = 4
		bg.corner_radius_bottom_left = 4
		bar.add_theme_stylebox_override("background", bg)


func _on_boss_state_changed(state_name: String) -> void:
	boss_state_label.text = "Fase: " + state_name


func _on_boss_defeated() -> void:
	_close_level_up_for_end()
	if run_manager != null:
		run_manager.mark_boss_defeated()
	_run_ended = true
	_end_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_banner_timer = 0.0
	result_label.text = str(_boss_config.get(
		"defeated_banner",
		"BOSS DERROTADO!\nPressione [R] para enfrentar novamente"
	))
	result_label.modulate = Color(0.45, 0.95, 1.0)
	result_label.visible = true


func _on_player_hp_changed(current_hp: float, max_hp: float) -> void:
	player_hp_bar.max_value = max_hp
	player_hp_bar.value = current_hp


func _on_player_defeated() -> void:
	_close_level_up_for_end()
	if run_manager != null:
		run_manager.mark_player_defeated()
	_run_ended = true
	_end_panel.visible = true
	player.set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_banner_timer = 0.0
	result_label.text = "TSUBA FOI ABATIDA!\n[R] reiniciar a run • [E] voltar ao hub"
	result_label.modulate = Color(1.0, 0.35, 0.3)
	result_label.visible = true


func _build_perimeter_monoliths() -> void:
	var monolith_mat := StandardMaterial3D.new()
	monolith_mat.albedo_color = Color(0.16, 0.22, 0.32)
	monolith_mat.metallic = 0.8
	monolith_mat.roughness = 0.35

	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.albedo_color = Color(0.25, 0.72, 1.0)
	beacon_mat.emission_enabled = true
	beacon_mat.emission = Color(0.2, 0.65, 1.0)
	beacon_mat.emission_energy_multiplier = 2.6

	var monolith_size := Vector3(2.4, 14.0, 2.4)
	var beacon_mesh := BoxMesh.new()
	beacon_mesh.size = Vector3(2.6, 0.9, 2.6)

	var offsets := [
		Vector3(-66, 7.0, -66), Vector3(0, 7.0, -66), Vector3(66, 7.0, -66),
		Vector3(-66, 7.0, 0), Vector3(66, 7.0, 0),
		Vector3(-66, 7.0, 66), Vector3(0, 7.0, 66), Vector3(66, 7.0, 66),
	]
	for pos in offsets:
		_create_solid_box("Monolith", pos, monolith_size, monolith_mat)

		var beacon := MeshInstance3D.new()
		beacon.mesh = beacon_mesh
		beacon.material_override = beacon_mat
		beacon.position = Vector3(pos.x, 12.8, pos.z)
		add_child(beacon)


func _build_test_obstacles() -> void:
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.22, 0.31, 0.44)
	wall_mat.metallic = 0.45
	wall_mat.roughness = 0.55

	var platform_mat := StandardMaterial3D.new()
	platform_mat.albedo_color = Color(0.26, 0.44, 0.56)
	platform_mat.metallic = 0.35
	platform_mat.roughness = 0.5

	var cover_mat := StandardMaterial3D.new()
	cover_mat.albedo_color = Color(0.75, 0.42, 0.24)
	cover_mat.metallic = 0.25
	cover_mat.roughness = 0.6

	var container := Node3D.new()
	container.name = "TestObstacles"
	add_child(container)

	var specs := [
		# Par de paredes paralelas para testar Wall Jump encadeado
		{"name": "WallJumpLeft", "pos": Vector3(-16.0, 5.5, 16.0), "size": Vector3(1.4, 11.0, 9.0), "mat": wall_mat},
		{"name": "WallJumpRight", "pos": Vector3(-10.2, 5.5, 16.0), "size": Vector3(1.4, 11.0, 9.0), "mat": wall_mat},
		# Degraus e parede alta à direita para testar corrida, pulo e wall jump
		{"name": "StepBlock1", "pos": Vector3(13.0, 0.75, 16.0), "size": Vector3(3.5, 1.5, 3.5), "mat": platform_mat},
		{"name": "StepBlock2", "pos": Vector3(16.8, 1.6, 16.0), "size": Vector3(3.5, 3.2, 3.5), "mat": platform_mat},
		{"name": "StepBlock3", "pos": Vector3(20.6, 2.5, 16.0), "size": Vector3(3.5, 5.0, 3.5), "mat": platform_mat},
		{"name": "TowerWall", "pos": Vector3(24.5, 5.5, 16.0), "size": Vector3(1.6, 11.0, 7.0), "mat": wall_mat},
		# Coberturas e pilares táticos pela arena
		{"name": "CoverNorth", "pos": Vector3(0.0, 1.4, -14.0), "size": Vector3(8.0, 2.8, 1.4), "mat": cover_mat},
		{"name": "CoverWest", "pos": Vector3(-24.0, 1.4, -4.0), "size": Vector3(1.4, 2.8, 7.5), "mat": cover_mat},
		{"name": "CoverEast", "pos": Vector3(24.0, 1.4, -6.0), "size": Vector3(1.4, 2.8, 7.5), "mat": cover_mat},
		{"name": "PillarNW", "pos": Vector3(-22.0, 4.5, -24.0), "size": Vector3(3.2, 9.0, 3.2), "mat": wall_mat},
		{"name": "PillarNE", "pos": Vector3(22.0, 4.5, -24.0), "size": Vector3(3.2, 9.0, 3.2), "mat": wall_mat},
		{"name": "PillarSE", "pos": Vector3(18.0, 3.5, 32.0), "size": Vector3(3.0, 7.0, 3.0), "mat": wall_mat},
	]
	for spec in specs:
		_create_solid_box(spec["name"], spec["pos"], spec["size"], spec["mat"], container)


func _create_solid_box(box_name: String, pos: Vector3, box_size: Vector3, mat: Material, parent: Node = self) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = pos

	var mesh_inst := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_size
	mesh_inst.mesh = box_mesh
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = box_size
	col.shape = box_shape
	body.add_child(col)

	parent.add_child(body)
	var pad := 0.45
	_solid_footprints.append(Rect2(
		pos.x - box_size.x * 0.5 - pad,
		pos.z - box_size.z * 0.5 - pad,
		box_size.x + pad * 2.0,
		box_size.z + pad * 2.0
	))
	return body


func _build_grass_patches() -> void:
	var grass_shader := load("res://arenas/shaders/stylized_grass.gdshader") as Shader
	var density_noise := FastNoiseLite.new()
	density_noise.seed = 20261214
	density_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	density_noise.frequency = 0.032
	density_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	density_noise.fractal_octaves = 3

	var variant_noise := FastNoiseLite.new()
	variant_noise.seed = 918273
	variant_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	variant_noise.frequency = 0.068
	variant_noise.fractal_octaves = 2

	_apply_floor_grass_mask(density_noise)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261215

	# 4 buckets: 0 = ShortTurf, 1 = TallReed, 2 = StarFlora, 3 = Wildflower
	var buckets: Array[Array] = [[], [], [], []]
	var step := 1.4
	var limit := 67.5
	var x := -limit
	while x <= limit:
		var z := -limit
		while z <= limit:
			var px := clampf(x + rng.randf_range(-0.62, 0.62), -limit, limit)
			var pz := clampf(z + rng.randf_range(-0.62, 0.62), -limit, limit)
			if not _is_inside_solid(px, pz):
				var density := _sample_grass_density(px, pz, density_noise)
				var spawn_prob := _smoothstep(0.32, 0.66, density)
				if rng.randf() < spawn_prob:
					_add_grass_sample(buckets, px, pz, density, variant_noise, rng)
					if density > 0.68 and rng.randf() < 0.55:
						var ox := clampf(px + rng.randf_range(-0.45, 0.45), -limit, limit)
						var oz := clampf(pz + rng.randf_range(-0.45, 0.45), -limit, limit)
						if not _is_inside_solid(ox, oz):
							_add_grass_sample(buckets, ox, oz, density, variant_noise, rng)
			z += step
		x += step

	var variant_configs := [
		{
			"name": "ArenaGrass_ShortTurf",
			"mesh": _create_grass_mesh(5, 0.54, 0.12, 0.22, false),
			"root": Color(0.06, 0.22, 0.14),
			"tip": Color(0.28, 0.74, 0.40),
			"wind_strength": 0.14,
		},
		{
			"name": "ArenaGrass_TallReed",
			"mesh": _create_grass_mesh(3, 1.18, 0.085, 0.38, false),
			"root": Color(0.11, 0.25, 0.12),
			"tip": Color(0.52, 0.84, 0.34),
			"wind_strength": 0.34,
		},
		{
			"name": "ArenaGrass_StarFlora",
			"mesh": _create_grass_mesh(4, 0.78, 0.10, 0.28, false),
			"root": Color(0.06, 0.24, 0.24),
			"tip": Color(0.24, 0.88, 0.74),
			"wind_strength": 0.22,
		},
		{
			"name": "ArenaGrass_Wildflower",
			"mesh": _create_grass_mesh(3, 0.88, 0.09, 0.26, true),
			"root": Color(0.08, 0.24, 0.15),
			"tip": Color(0.34, 0.78, 0.42),
			"flower": Color(1.0, 0.86, 0.36),
			"wind_strength": 0.24,
		},
	]

	var grass_container := Node3D.new()
	grass_container.name = "ArenaGrass"
	add_child(grass_container)

	for i in range(variant_configs.size()):
		var placements: Array = buckets[i]
		if placements.is_empty():
			continue
		var cfg: Dictionary = variant_configs[i]
		var mat := _make_grass_material(grass_shader, cfg)

		var multi_mesh := MultiMesh.new()
		multi_mesh.transform_format = MultiMesh.TRANSFORM_3D
		multi_mesh.use_colors = true
		multi_mesh.mesh = cfg["mesh"]
		multi_mesh.instance_count = placements.size()

		for idx in range(placements.size()):
			multi_mesh.set_instance_transform(idx, placements[idx]["xform"])
			multi_mesh.set_instance_color(idx, placements[idx]["tint"])

		var mm_inst := MultiMeshInstance3D.new()
		mm_inst.name = cfg["name"]
		mm_inst.multimesh = multi_mesh
		mm_inst.material_override = mat
		mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		grass_container.add_child(mm_inst)


func _add_grass_sample(buckets: Array[Array], px: float, pz: float, density: float, variant_noise: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	var v_val := (variant_noise.get_noise_2d(px, pz) + 1.0) * 0.5
	var variant_idx := 0
	if v_val > 0.66 and rng.randf() < 0.65:
		variant_idx = 2
	elif density > 0.58 and rng.randf() < 0.55:
		variant_idx = 3 if rng.randf() < 0.28 else 1
	elif rng.randf() < 0.15:
		variant_idx = 1

	var density_scale := lerpf(0.62, 1.18, _smoothstep(0.32, 0.88, density))
	var h_scale := rng.randf_range(0.75, 1.18) * density_scale
	var w_scale := rng.randf_range(0.82, 1.24)
	var yaw := rng.randf_range(0.0, TAU)
	var tilt := rng.randf_range(-0.14, 0.14)
	var xform := Transform3D(Basis.from_euler(Vector3(tilt, yaw, 0.0)).scaled(Vector3(w_scale, h_scale, w_scale)), Vector3(px, -0.02, pz))
	var tint := Color(rng.randf_range(0.82, 1.14), rng.randf_range(0.86, 1.15), rng.randf_range(0.78, 1.08))
	buckets[variant_idx].append({"xform": xform, "tint": tint})


func _sample_grass_density(world_x: float, world_z: float, density_noise: FastNoiseLite) -> float:
	var n := clampf((density_noise.get_noise_2d(world_x, world_z) + 1.0) * 0.5, 0.0, 1.0)
	var center_dist := Vector2(world_x, world_z).length()
	var center_clear := _smoothstep(10.0, 23.0, center_dist)
	var obs_dist := _nearest_solid_distance(world_x, world_z)
	var obstacle_boost := 0.24 * (1.0 - clampf(obs_dist / 7.5, 0.0, 1.0))
	var outer_boost := 0.14 * _smoothstep(44.0, 66.0, maxf(absf(world_x), absf(world_z)))
	return clampf((n * 0.88 + obstacle_boost + outer_boost) * center_clear, 0.0, 1.0)


func _apply_floor_grass_mask(density_noise: FastNoiseLite) -> void:
	var floor_mesh := get_node_or_null("Floor/MeshInstance3D") as MeshInstance3D
	if floor_mesh == null:
		return
	var floor_mat := floor_mesh.get_surface_override_material(0) as ShaderMaterial
	if floor_mat == null:
		return

	var res := 140
	var img := Image.create(res, res, false, Image.FORMAT_L8)
	for py in range(res):
		var wz := -70.0 + (py + 0.5)
		for px in range(res):
			var wx := -70.0 + (px + 0.5)
			var d := _sample_grass_density(wx, wz, density_noise)
			img.set_pixel(px, py, Color(d, d, d))
	var tex := ImageTexture.create_from_image(img)
	floor_mat.set_shader_parameter("grass_mask_tex", tex)


func _make_grass_material(grass_shader: Shader, cfg: Dictionary) -> Material:
	if grass_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = grass_shader
		sm.set_shader_parameter("root_color", cfg["root"])
		sm.set_shader_parameter("tip_color", cfg["tip"])
		sm.set_shader_parameter("wind_strength", cfg["wind_strength"])
		if cfg.has("flower"):
			sm.set_shader_parameter("flower_color", cfg["flower"])
		return sm
	var fallback := StandardMaterial3D.new()
	fallback.albedo_color = cfg["tip"]
	fallback.cull_mode = BaseMaterial3D.CULL_DISABLED
	return fallback


func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _nearest_solid_distance(x: float, z: float) -> float:
	var best := 999.0
	var pt := Vector2(x, z)
	for rect in _solid_footprints:
		var clamped := Vector2(
			clampf(pt.x, rect.position.x, rect.end.x),
			clampf(pt.y, rect.position.y, rect.end.y)
		)
		best = minf(best, pt.distance_to(clamped))
	return best


func _is_inside_solid(x: float, z: float) -> bool:
	var pt := Vector2(x, z)
	for rect in _solid_footprints:
		if rect.has_point(pt):
			return true
	return false


func _create_grass_mesh(blade_count: int, height: float, base_width: float, max_lean: float, with_flowers: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up_normal := Vector3(0.0, 1.0, 0.0)

	for blade_idx in range(blade_count):
		var angle := blade_idx * (TAU / float(blade_count)) * 0.5 + blade_idx * 0.35
		var rot := Basis(Vector3.UP, angle)
		var lean := max_lean * (0.7 + 0.3 * sin(blade_idx * 2.1))
		var h := height * (0.86 + 0.24 * cos(blade_idx * 1.7))
		var w0 := base_width
		var w1 := base_width * 0.68
		var w2 := base_width * 0.32
		var offset := rot * Vector3(0.0, 0.0, 0.04 if blade_count > 3 else 0.0)

		var b0l := offset + rot * Vector3(-w0, 0.0, 0.0)
		var b0r := offset + rot * Vector3(w0, 0.0, 0.0)
		var b1l := offset + rot * Vector3(-w1, h * 0.36, lean * 0.2)
		var b1r := offset + rot * Vector3(w1, h * 0.36, lean * 0.2)
		var b2l := offset + rot * Vector3(-w2, h * 0.72, lean * 0.58)
		var b2r := offset + rot * Vector3(w2, h * 0.72, lean * 0.58)
		var tip := offset + rot * Vector3(0.0, h, lean)

		_add_grass_tri(st, up_normal, b0l, b0r, b1r, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 0.36))
		_add_grass_tri(st, up_normal, b0l, b1r, b1l, Vector2(0.0, 0.0), Vector2(1.0, 0.36), Vector2(0.0, 0.36))
		_add_grass_tri(st, up_normal, b1l, b1r, b2r, Vector2(0.0, 0.36), Vector2(1.0, 0.36), Vector2(1.0, 0.72))
		_add_grass_tri(st, up_normal, b1l, b2r, b2l, Vector2(0.0, 0.36), Vector2(1.0, 0.72), Vector2(0.0, 0.72))
		_add_grass_tri(st, up_normal, b2l, b2r, tip, Vector2(0.0, 0.72), Vector2(1.0, 0.72), Vector2(0.5, 1.0))

		if with_flowers and blade_idx < 2:
			var f_size := 0.075
			var f_top := tip + Vector3(0.0, f_size, 0.0)
			var f_bot := tip - Vector3(0.0, f_size * 0.7, 0.0)
			var f_a := tip + rot * Vector3(-f_size, 0.0, 0.0)
			var f_b := tip + rot * Vector3(f_size, 0.0, 0.0)
			var f_c := tip + rot * Vector3(0.0, 0.0, -f_size)
			var f_d := tip + rot * Vector3(0.0, 0.0, f_size)
			_add_grass_tri(st, up_normal, f_a, f_b, f_top, Vector2(2.0, 1.0), Vector2(2.0, 1.0), Vector2(2.0, 1.0))
			_add_grass_tri(st, up_normal, f_b, f_a, f_bot, Vector2(2.0, 0.95), Vector2(2.0, 0.95), Vector2(2.0, 0.95))
			_add_grass_tri(st, up_normal, f_c, f_d, f_top, Vector2(2.0, 1.0), Vector2(2.0, 1.0), Vector2(2.0, 1.0))
			_add_grass_tri(st, up_normal, f_d, f_c, f_bot, Vector2(2.0, 0.95), Vector2(2.0, 0.95), Vector2(2.0, 0.95))

	return st.commit()


func _add_grass_tri(st: SurfaceTool, normal: Vector3, a: Vector3, b: Vector3, c: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2) -> void:
	st.set_normal(normal)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_uv(uvb)
	st.add_vertex(b)
	st.set_normal(normal)
	st.set_uv(uvc)
	st.add_vertex(c)

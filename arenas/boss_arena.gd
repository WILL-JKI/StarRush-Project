extends Node3D

const BossCatalog := preload("res://bosses/boss_catalog.gd")
const TerrainCatalog := preload("res://arenas/terrain_catalog.gd")
const RunManagerScript := preload("res://core/run_manager.gd")
const RunBuildScript := preload("res://core/run_build.gd")
const LevelUpUIScript := preload("res://core/level_up_ui.gd")
const AmuletChoiceUIScript := preload("res://core/amulet_choice_ui.gd")
const AmuletCatalogScript := preload("res://core/amulet_catalog.gd")
const TerrainIdentityScript := preload("res://arenas/terrain_identity.gd")
const GameModeCatalogScript := preload("res://core/game_mode_catalog.gd")
const ShopCatalogScript := preload("res://core/shop_catalog.gd")
const WeaponCatalogScript := preload("res://core/weapon_catalog.gd")
const CharacterVariantVisualScript := preload("res://characters/shared/character_variant_visual.gd")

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
var _terrain_context_text: String = ""
var _player_spawn: Vector3 = Vector3(0.0, 0.05, 22.0)
var _banner_timer: float = 0.0
var _solid_footprints: Array[Rect2] = []
var _boss_bars_container: VBoxContainer
var _boss_bar_rows: Array[Dictionary] = []
var run_manager: RunManager
## HUD limpo (etapa 30): só essencial permanente; detalhe vai para
## pausa/resultado/códice. Nomes antigos de painel não são reutilizados
## para não esconder texto grande atrás de um layout novo.
var _timer_panel: PanelContainer
var _timer_context_label: Label
var _run_timer_label: Label
var _hp_value_label: Label
var _shield_label: Label
var _xp_bar: ProgressBar
var _level_label: Label
var _xp_value_label: Label
var _objectives_panel: PanelContainer
var _objective_labels: Array[Label] = []
var _objective_summary_label: Label
var _objective_completed_at: Dictionary = {}
var _build_chips_box: HFlowContainer
var _build_chips_signature: String = ""
var _status_panel: PanelContainer
var _event_label: Label
var _event_bar: ProgressBar
var _bonus_label: Label
var _hazard_label: Label
var _hazard_announced: bool = false
var _known_synergy_ids: Dictionary = {}
## Performance do HUD (etapa 31): partes pesadas (objetivos/chips/status/
## layout) a 10 Hz no _process; sinais de mudança forçam na hora. Texto
## de label só é atribuído quando muda (evita relayout/localização).
var _hud_heavy_last_msec: int = -1000
var _player_health_node: Node
var _banner_queue: Array[Dictionary] = []
var _banner_priority: int = -1
var _banner_key: String = ""
var _end_dim: ColorRect
var _end_panel: PanelContainer
var _end_subtitle_label: Label
var _end_stats_label: Label
var _end_reward_label: Label
var _end_scroll_box: VBoxContainer
var _run_ended: bool = false
var run_build: RunBuild
var level_up_ui: LevelUpUI
var _mouse_mode_before_level_up: int = Input.MOUSE_MODE_CAPTURED
var _level_up_open: bool = false
# Transição/invocação/resultado (item 6).
const TRANSITION_BREATHER_SECONDS := 2.2
const EARLY_SUMMON_CONFIRM_SECONDS := 4.0
var _end_title_label: Label
var _next_terrain_btn: Button
var _restart_btn: Button
var _hub_btn: Button
var _summon_panel: PanelContainer
var _summon_prompt_label: Label
# Chicote de Invocação (etapa 32): pill compacta + escolha de caminho.
var _whip_panel: PanelContainer
var _whip_label: Label
var _whip_path_panel: PanelContainer
var _whip_path_open: bool = false
var _mouse_mode_before_whip_path: int = Input.MOUSE_MODE_CAPTURED
# Amuletos funcionais (etapa 37): escolha pausada em fila segura.
var amulet_choice_ui: AmuletChoiceUI
var _amulet_choice_open: bool = false
var _amulet_choice_source: String = ""
var _mouse_mode_before_amulet: int = Input.MOUSE_MODE_CAPTURED
var _early_arm_timer: float = 0.0
var _transition_timer: float = 0.0
var _spawn_ring: MeshInstance3D
var _boss_area_states: Dictionary = {}
var _boss_scale_breakdown: Dictionary = {}
var _spawned_boss_id: String = ""
var _last_run_result: Dictionary = {}
var _result_recorded: bool = false
# Meta-progressão (item 7): personagem, expert, idempotência da recompensa.
var _run_id: String = ""
var _character_config: Dictionary = {}
var _expert_mode: bool = false
var _weapon_config: Dictionary = {}
var _weapon_credit_reason: String = ""
var _character_visual: CharacterVariantVisual
var terrain_identity: TerrainIdentity
var _last_player_hp: float = -1.0
## Estatísticas detalhadas da run (item 13).
var _run_started_msec: int = 0
var _boss_started_msec: int = 0
var _boss_encountered: bool = false
var _damage_taken: float = 0.0
var _boss_damage_dealt: float = 0.0
var _last_boss_hp: float = -1.0
var _boss_fight_damage_events: int = 0
var _initial_credit_reason: String = ""
## Modos (item 16): sessão/segmento atual. Boss Rush/Endless recarregam a
## cena entre segmentos (terreno/hazard novos) restaurando build/progresso.
var _mode_id: String = "normal"
var _mode_session: Dictionary = {}
var _segment_config: Dictionary = {}
var _modifier_ids: Array = []
var _modifier_effects: Dictionary = {}
var _advancing_segment: bool = false


func _ready() -> void:
	_resolve_meta()
	_resolve_terrain()
	_apply_terrain_theme()
	_build_terrain_label()
	_build_boss_bars_container()
	_build_perimeter_monoliths()
	_build_test_obstacles()
	_buildterrain_identity()
	_build_grass_patches()
	_player_spawn = player.global_position
	_apply_character_visual()
	_build_run_hud()
	var input_manager := get_node_or_null("/root/InputManager")
	if input_manager != null and input_manager.has_signal("device_changed"):
		input_manager.device_changed.connect(func(_device: String): _refresh_control_prompts())
	_build_summon_prompt()
	_build_whip_hud()
	_build_end_panel()
	_refresh_control_prompts()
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


## Personagem/Expert vêm do save; nos modos especiais a sessão do hub
## fixa personagem (Diário), expert e modificadores da run inteira.
func _resolve_meta() -> void:
	_character_config = {}
	_expert_mode = false
	_mode_id = "normal"
	_mode_session = {}
	var meta := get_node_or_null("/root/MetaProgression")
	var dev := get_node_or_null("/root/DevMode")
	if meta != null:
		_character_config = meta.call("get_selected_character")
		_expert_mode = bool(meta.get("expert_enabled")) and bool(meta.call("expert_unlocked"))
	if dev != null:
		var session: Dictionary = dev.get("mode_session") if dev.get("mode_session") is Dictionary else {}
		if bool(session.get("active", false)):
			_mode_session = session.duplicate(true)
			_mode_id = str(session.get("mode_id", "normal"))
		elif str(dev.get("selected_game_mode_id")) != "normal":
			# Entrada direta/debug sem passar pelo hub: monta sessão fresca.
			_mode_id = str(dev.get("selected_game_mode_id"))
			_mode_session = dev.call("begin_mode_session", _mode_id, _fresh_mode_config(_mode_id))
	if _mode_id != "normal" and not _mode_session.is_empty():
		_expert_mode = bool(_mode_session.get("expert_mode", _expert_mode))
		var character_id := str(_mode_session.get("character_id", ""))
		if not character_id.is_empty() and meta != null \
				and bool(meta.call("is_character_unlocked", character_id)):
			_character_config = ShopCatalogScript.get_character(character_id)
	_weapon_config = {}
	_weapon_credit_reason = ""
	if meta != null:
		_weapon_config = meta.call("get_selected_weapon", str(_character_config.get("id", "tsuba")))
	if _mode_id != "normal" and not _mode_session.is_empty():
		var session_weapon_id := str(_mode_session.get("weapon_id", ""))
		if WeaponCatalogScript.has_weapon(session_weapon_id):
			_weapon_config = WeaponCatalogScript.get_weapon(session_weapon_id)
			if meta != null and not bool(meta.call("is_weapon_unlocked", session_weapon_id)):
				_weapon_credit_reason = "arma do modo bloqueada (debug)"
	if _weapon_config.is_empty():
		_weapon_config = WeaponCatalogScript.get_weapon(WeaponCatalogScript.DEFAULT_WEAPON_ID)
	if dev != null:
		var test_weapon_id := str(dev.get("test_weapon_id"))
		if WeaponCatalogScript.has_weapon(test_weapon_id):
			_weapon_config = WeaponCatalogScript.get_weapon(test_weapon_id)
			_weapon_credit_reason = "arma trocada pelo Modo Dev"
	_modifier_ids = (_mode_session.get("modifier_ids", []) as Array).duplicate() \
		if _mode_session.get("modifier_ids", []) is Array else []
	_modifier_effects = GameModeCatalogScript.aggregate_effects(_modifier_ids)


func _fresh_mode_config(mode_id: String) -> Dictionary:
	var meta := get_node_or_null("/root/MetaProgression")
	var expert := meta != null and bool(meta.get("expert_enabled")) and bool(meta.call("expert_unlocked"))
	if mode_id == "daily" and meta != null:
		var config: Dictionary = meta.call("daily_config_for")
		config["expert_mode"] = expert
		return config
	var character_id := str(meta.get("selected_character_id")) if meta != null else "tsuba"
	return {
		"terrain_id": TerrainCatalog.DEFAULT_TERRAIN_ID,
		"character_id": character_id,
		"weapon_id": str(meta.call("selected_weapon_id", character_id)) if meta != null else WeaponCatalogScript.DEFAULT_WEAPON_ID,
		"expert_mode": expert,
	}


## Visual do personagem: outline + silhueta procedural própria +
## arma flutuante distinta (item 17). O modelo rigado continua o mesmo.
func _apply_character_visual() -> void:
	if _character_config.is_empty():
		return
	var outline: Color = _character_config.get("outline_color", Color(0.45, 0.95, 1.0))
	player.set("outline_color", outline)
	var visual := player.get_node_or_null("PlayerVisual")
	if visual != null and visual.has_method("apply_stencil_outline"):
		visual.call("apply_stencil_outline")
	var weapon := _weapon_config
	if run_build != null and not run_build.weapon_config.is_empty():
		weapon = run_build.weapon_config
	_character_visual = CharacterVariantVisualScript.attach_to(player, _character_config, weapon)


## DevMode chama ao trocar a arma de teste durante a run.
func refresh_character_visual() -> void:
	_apply_character_visual()
	_update_run_hud()


func _resolve_terrain() -> void:
	var terrain_id := TerrainCatalog.DEFAULT_TERRAIN_ID
	var dev := get_node_or_null("/root/DevMode")
	if _mode_id != "normal" and not str(_mode_session.get("terrain_id", "")).is_empty():
		terrain_id = str(_mode_session.get("terrain_id", terrain_id))
	elif dev != null:
		terrain_id = str(dev.get("selected_terrain_id"))
	_terrain_config = TerrainCatalog.get_terrain(terrain_id)
	if not bool(_terrain_config.get("available", true)):
		# Terreno "em breve" nunca entra em run; volta para o padrão.
		_terrain_config = TerrainCatalog.get_terrain(TerrainCatalog.DEFAULT_TERRAIN_ID)


## Props/hazard próprios do terreno. Construído antes da grama e da run
## para os footprints entrarem no spawner e no scatter visual.
func _buildterrain_identity() -> void:
	terrain_identity = TerrainIdentityScript.new() as TerrainIdentity
	add_child(terrain_identity)
	terrain_identity.setup(_terrain_config, player)
	_solid_footprints.append_array(terrain_identity.solid_footprints)


func _build_terrain_label() -> void:
	# Etapa 30: terreno/modo aparecem só como contexto curto da pill do
	# timer; nada de linha permanente dentro do painel do boss.
	_terrain_context_text = "%s%s%s" % [
		"%s • " % GameModeCatalogScript.mode_name(_mode_id) if _mode_id != "normal" else "",
		str(_terrain_config.get("display_name", "")),
		" • EXPERT" if _expert_mode else "",
	]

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
		env.ambient_light_energy = 0.85
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = theme.get("fog", Color(0.3, 0.4, 0.55))
		env.fog_depth_begin = 68.0
		env.fog_depth_end = 175.0
		world_env.environment = env
	# Luz principal segue a cor do terreno.
	var sun := get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if sun != null:
		sun.light_color = theme.get("light", sun.light_color)
		sun.light_energy = 1.55
	var fill := get_node_or_null("FillLight3D") as DirectionalLight3D
	if fill != null:
		fill.light_color = (theme.get("ambient", fill.light_color) as Color).lightened(0.15)
		fill.light_energy = 0.35
	# Partículas ambientes na cor do terreno (qualidade segue a configuração).
	var particles := get_node_or_null("AmbientParticles") as GPUParticles3D
	if particles != null and particles.process_material is ParticleProcessMaterial:
		var process := (particles.process_material as ParticleProcessMaterial).duplicate() as ParticleProcessMaterial
		var accent: Color = theme.get("accent", Color(0.6, 0.82, 1.0))
		process.color = Color(accent.r, accent.g, accent.b, 0.38)
		particles.process_material = process


func _compute_segment_config() -> Dictionary:
	match _mode_id:
		"boss_rush":
			return GameModeCatalogScript.boss_rush_segment(int(_mode_session.get("segment_index", 0)))
		"endless":
			return GameModeCatalogScript.endless_cycle(int(_mode_session.get("cycle", 1)))
		"daily":
			return {
				"duration_seconds": float(_mode_session.get("duration_seconds", 0.0)),
				"expected_level": int(_terrain_config.get("expected_level", 7)),
				"reward_base_coins": -1,
				"seed": int(_mode_session.get("seed", 0)),
			}
	return {}


func _mode_segment_label() -> String:
	match _mode_id:
		"boss_rush":
			return "Boss %d/4" % (int(_mode_session.get("segment_index", 0)) + 1)
		"endless":
			return "Ciclo %d" % int(_mode_session.get("cycle", 1))
		"daily":
			return "Diário %s" % str(_mode_session.get("date", ""))
	return ""


func _total_elapsed_seconds() -> float:
	var segment := maxf(0.0, float(Time.get_ticks_msec() - _run_started_msec) / 1000.0) \
		if _run_started_msec > 0 else 0.0
	return float(_mode_session.get("elapsed_before_segment", 0.0)) + segment


func _start_run() -> void:
	_ensure_build_and_ui()
	get_tree().paused = false
	_level_up_open = false
	_amulet_choice_open = false
	if level_up_ui != null:
		level_up_ui.close()
	if amulet_choice_ui != null:
		amulet_choice_ui.close()
	if run_manager == null:
		run_manager = RunManagerScript.new() as RunManager
		run_manager.name = "RunManager"
		add_child(run_manager)
		run_manager.stats_changed.connect(_update_run_hud)
		run_manager.boss_time_reached.connect(_on_boss_time_reached)
		run_manager.boss_warning.connect(_on_boss_warning)
		run_manager.level_up.connect(_on_run_level_up)
		run_manager.announcement.connect(_on_run_announcement)
		run_manager.event_changed.connect(_update_run_hud)
		run_manager.amulet_offer_queued.connect(_on_amulet_offer_queued)
	if boss != null and is_instance_valid(boss):
		boss.queue_free()
	boss = null
	_boss_config = {}
	_run_ended = false
	_end_panel.visible = false
	if _end_dim != null:
		_end_dim.visible = false
	_early_arm_timer = 0.0
	_transition_timer = 0.0
	_boss_area_states.clear()
	_boss_scale_breakdown = {}
	_spawned_boss_id = ""
	_last_run_result = {}
	_result_recorded = false
	_advancing_segment = false
	_segment_config = _compute_segment_config()
	if _mode_id != "normal" and not str(_mode_session.get("run_id", "")).is_empty():
		_run_id = str(_mode_session.get("run_id", ""))
	else:
		_run_id = "%d_%d_%s" % [int(Time.get_unix_time_from_system() * 1000.0), randi(), _mode_id]
		if _mode_id != "normal":
			_mode_session["run_id"] = _run_id
			var dev_session := get_node_or_null("/root/DevMode")
			if dev_session != null:
				dev_session.call("update_mode_session", {"run_id": _run_id})
	# QA item 15: terreno só desbloqueado na sessão (F1) ou estado dev
	# persistente (god/voo/pulo alterado) não credita nem conclui.
	_initial_credit_reason = ""
	var dev_start := get_node_or_null("/root/DevMode")
	if dev_start != null and dev_start.has_method("clear_run_taint"):
		dev_start.call("clear_run_taint")
	var meta_start := get_node_or_null("/root/MetaProgression")
	if _mode_id != "normal" and not str(_mode_session.get("credit_reason", "")).is_empty():
		_initial_credit_reason = str(_mode_session.get("credit_reason", ""))
	elif _mode_id != "normal" and meta_start != null \
			and not bool(meta_start.call("is_mode_unlocked", _mode_id)):
		_initial_credit_reason = "modo ainda bloqueado no save (debug/treino)"
	elif _mode_id == "daily" and meta_start != null \
			and not bool(meta_start.call("is_character_unlocked", str(_mode_session.get("character_id", "tsuba")))):
		_initial_credit_reason = "personagem do diário bloqueado (debug)"
	elif not _weapon_credit_reason.is_empty():
		_initial_credit_reason = _weapon_credit_reason
	elif meta_start != null and meta_start.has_method("is_terrain_unlocked") \
			and not bool(meta_start.call("is_terrain_unlocked", str(_terrain_config.get("id", "")))):
		_initial_credit_reason = "terreno desbloqueado só na sessão (debug)"
	elif bool(player.get("god_mode")) or bool(player.get("fly_mode")):
		_initial_credit_reason = "god mode/voo ativo"
	elif not is_equal_approx(float(player.get("jump_velocity")), 9.6) \
			or not is_equal_approx(float(player.get("double_jump_velocity")), 9.0):
		_initial_credit_reason = "atributo alterado pelo Modo Dev"
	_run_started_msec = Time.get_ticks_msec()
	_boss_started_msec = 0
	_boss_encountered = false
	_damage_taken = 0.0
	_boss_damage_dealt = 0.0
	_last_boss_hp = -1.0
	_boss_fight_damage_events = 0
	_last_player_hp = player.current_hp
	if _summon_panel != null:
		_summon_panel.visible = false
	if _spawn_ring != null:
		_spawn_ring.visible = false
	player.set_physics_process(true)
	run_manager.setup(_terrain_config, player, _solid_footprints)
	run_manager.expert_mode = _expert_mode
	run_manager.configure_mode({
		"mode_id": _mode_id,
		"modifier_effects": _modifier_effects,
		"duration_seconds": float(_segment_config.get("duration_seconds", 0.0)),
		"expected_level": int(_segment_config.get("expected_level", 0)),
		"reward_base_coins": int(_segment_config.get("reward_base_coins", -1)),
		"scale": float(_segment_config.get("scale", 1.0)),
		"early_summon_min_seconds": 20.0 if _mode_id in ["boss_rush", "endless"] else (30.0 if _mode_id == "daily" else 0.0),
		"seed": int(_segment_config.get("seed", 0)) + int(_mode_session.get("segment_index", 0)) * 7919 + int(_mode_session.get("cycle", 1)) * 104729 if _mode_id == "daily" else 0,
	})
	if terrain_identity != null:
		terrain_identity.set_run_manager(run_manager)
		terrain_identity.set_hazard_intensity(float(_modifier_effects.get("hazard_intensity", 1.0)))
		terrain_identity.reset_run()
	var meta := get_node_or_null("/root/MetaProgression")
	run_build.unlocked_upgrade_ids = meta.call("unlocked_ability_ids") if meta != null else []
	run_build.set_strategy_options(
		bool(meta.call("strategy_table_unlocked")) if meta != null and meta.has_method("strategy_table_unlocked") else false
	)
	run_build.modifier_effects = _modifier_effects.duplicate(true)
	if int(_mode_session.get("seed", 0)) > 0:
		run_build.rng.seed = int(_mode_session.get("seed", 0)) + 424243
	run_build.setup(player, run_manager, _character_config, _weapon_config)
	run_build.reset_build()
	run_manager.start_run()
	run_build.setup(player, run_manager, _character_config, _weapon_config)
	# Segmento seguinte de Boss Rush/Endless: restaura progresso/build/HP.
	var continuing: bool = _mode_id in ["boss_rush", "endless"] \
		and _mode_session.get("progress", {}) is Dictionary \
		and not (_mode_session.get("progress", {}) as Dictionary).is_empty()
	if continuing:
		run_manager.restore_progress(_mode_session.get("progress", {}))
		run_build.restore_build_state(_mode_session.get("build_state", {}))
		var health := player.get_node_or_null("Health")
		if health != null:
			var ratio := clampf(float(_mode_session.get("hp_ratio", 1.0)), 0.05, 1.0)
			health.set("current_hp", maxf(1.0, float(health.get("max_hp")) * ratio))
			if float(_mode_session.get("shield_hp", 0.0)) > 0.0:
				health.call("grant_shield", float(_mode_session.get("shield_hp", 0.0)), 9999.0)
			if health.has_signal("hp_changed"):
				health.hp_changed.emit(float(health.get("current_hp")), float(health.get("max_hp")))
		_last_player_hp = player.current_hp
	elif _mode_id == "daily" and bool(_mode_session.get("started_fresh", true)):
		for card_id in _mode_session.get("starting_card_ids", []):
			run_build.apply_upgrade(str(card_id))
	if _mode_id != "normal":
		_mode_session["started_fresh"] = false
		var dev_update := get_node_or_null("/root/DevMode")
		if dev_update != null:
			dev_update.call("update_mode_session", {"started_fresh": false})
		if continuing and run_manager.pending_level_ups > 0:
			_try_open_level_up.call_deferred()
	$HUD/BossBarPanel.visible = false
	_clear_banner_queue()
	_objective_completed_at.clear()
	_hazard_announced = false
	_known_synergy_ids.clear()
	_build_chips_signature = ""
	_set_gameplay_hud_visible(true)
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("set_music_context", "preparation", TerrainCatalog.get_terrain_index(str(_terrain_config.get("id", ""))))
	var banner_title := "%s — %s%s" % [
		str(_terrain_config.get("display_name", "")),
		str(_terrain_config.get("identity_name", "")),
		" • EXPERT" if _expert_mode else "",
	]
	if _mode_id != "normal":
		banner_title = "%s • %s — %s" % [
			GameModeCatalogScript.mode_name(_mode_id), _mode_segment_label(), banner_title]
	var banner_detail := "◆ %s" % str(_terrain_config.get("hazard_name", ""))
	if not _modifier_ids.is_empty():
		banner_detail += "  •  " + " • ".join(GameModeCatalogScript.modifier_names(_modifier_ids))
	_show_banner("%s\n%s" % [banner_title, banner_detail], Color(0.55, 0.95, 0.65), 2.6, 20, "run_start")
	_update_run_hud()


func _on_run_announcement(text: String, color: Color, seconds: float) -> void:
	if _run_ended:
		return
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		if text.begins_with("★") or text.begins_with("ELITE"):
			audio.call("play_sfx", "elite")
		elif text.begins_with("EVENTO") or text.begins_with("Evento"):
			audio.call("play_sfx", "event")
	var priority := 40
	if text.begins_with("EVENTO") or text.begins_with("★") or text.begins_with("ELITE"):
		priority = 60
	elif text.begins_with("ITEM COMUM") or text.begins_with("BAÚ") or text.begins_with("ALTAR"):
		priority = 52
	elif text.begins_with("✓"):
		priority = 50
	_show_banner(text, color, seconds, priority)

func _on_boss_warning(seconds_left: int) -> void:
	if _run_ended:
		return
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "boss_warning", 0.9 + float(10 - seconds_left) * 0.035)
	_show_banner(
		"⚠ %s em %ds" % [str(_terrain_config.get("boss_label", "Boss")), seconds_left],
		Color(1.0, 0.62, 0.3), 0.92, 90, "boss_warning"
	)

func _on_boss_time_reached() -> void:
	_early_arm_timer = 0.0
	if _summon_panel != null:
		_summon_panel.visible = false
	_clear_projectiles()
	_spawn_selected_boss()
	_boss_encountered = boss != null
	_last_boss_hp = float(boss.get("current_hp")) if boss != null and "current_hp" in boss else -1.0
	_connect_boss_signals()
	$HUD/BossBarPanel.visible = boss != null
	_sync_boss_hud()
	var boss_name := str(_boss_config.get("display_name", _terrain_config.get("boss_label", "BOSS")))
	var mode := run_manager.summon_mode if run_manager != null else "timer"
	var headline := "⚠ %s" % boss_name
	if mode == "early":
		headline = "⚠ %s invocado!" % boss_name
	_show_banner(headline, Color(1.0, 0.45, 0.35), TRANSITION_BREATHER_SECONDS, 95, "boss_spawn")
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "boss_spawn")
		audio.call("set_music_context", "boss", TerrainCatalog.get_terrain_index(str(_terrain_config.get("id", ""))))
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null:
		polish.call("flash", Color(1.0, 0.35, 0.20), 0.22)
		polish.call("shake", 0.42)
	_vibrate("boss_spawn")
	if boss != null:
		_freeze_boss_for_transition()
		_show_spawn_ring(boss.global_position)
		_transition_timer = TRANSITION_BREATHER_SECONDS
	else:
		_transition_timer = 0.0
		_boss_started_msec = Time.get_ticks_msec()
		if run_manager != null:
			run_manager.confirm_boss_active()
	_update_run_hud()
	# Level up pendente não se perde: a escolha pausa a árvore e o respiro.
	_try_open_level_up()


func _clear_projectiles() -> void:
	for projectile in get_tree().get_nodes_in_group("boss_projectile"):
		if is_instance_valid(projectile):
			projectile.queue_free()
	# Projéteis do jogador são pooled: desativa, não destrói.
	for projectile in get_tree().get_nodes_in_group("player_projectile"):
		if is_instance_valid(projectile) and projectile.has_method("deactivate"):
			projectile.call("deactivate")


func _freeze_boss_for_transition() -> void:
	_boss_area_states.clear()
	for node in boss.find_children("*", "Area3D", true, false):
		var area := node as Area3D
		_boss_area_states[area.get_instance_id()] = area.monitorable
		area.set_deferred("monitorable", false)
	boss.process_mode = Node.PROCESS_MODE_DISABLED


func _activate_boss_after_transition() -> void:
	_transition_timer = 0.0
	if _spawn_ring != null:
		_spawn_ring.visible = false
	if boss != null and is_instance_valid(boss) and not _run_ended:
		boss.process_mode = Node.PROCESS_MODE_INHERIT
		for node in boss.find_children("*", "Area3D", true, false):
			var area := node as Area3D
			# Restaura o estado original (ex.: Serena começa sem hurtbox).
			area.set_deferred("monitorable", bool(_boss_area_states.get(area.get_instance_id(), true)))
		_show_banner("LUTEM!", Color(1.0, 0.8, 0.4), 0.9, 80, "boss_fight")
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null:
			audio.call("play_sfx", "boss_attack", 0.85)
	_boss_started_msec = Time.get_ticks_msec()
	if run_manager != null:
		run_manager.confirm_boss_active()
	_update_run_hud()


func _show_spawn_ring(pos: Vector3) -> void:
	if _spawn_ring == null:
		_spawn_ring = MeshInstance3D.new()
		_spawn_ring.name = "BossSpawnRing"
		var torus := TorusMesh.new()
		torus.inner_radius = 3.4
		torus.outer_radius = 3.9
		torus.rings = 48
		torus.ring_segments = 8
		_spawn_ring.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.4, 0.3, 0.85)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.3, 0.2)
		mat.emission_energy_multiplier = 1.7
		_spawn_ring.material_override = mat
		_spawn_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_spawn_ring)
	_spawn_ring.global_position = Vector3(pos.x, 0.22, pos.z)
	_spawn_ring.scale = Vector3.ONE
	_spawn_ring.visible = true


func get_boss_scale_breakdown() -> Dictionary:
	return _boss_scale_breakdown.duplicate(true)


func get_last_run_result() -> Dictionary:
	return _last_run_result.duplicate(true)


func _on_run_level_up(_new_level: int, _pending: int) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "level_up")
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null:
		polish.call("flash", Color(0.35, 0.90, 1.0), 0.20)
		polish.call("burst", player.global_position + Vector3.UP * 1.2, Color(0.45, 0.95, 1.0), 1.25)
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
		level_up_ui.reroll_requested.connect(_on_level_up_reroll)
		level_up_ui.ban_requested.connect(_on_level_up_ban)
	if amulet_choice_ui == null:
		amulet_choice_ui = AmuletChoiceUIScript.new() as AmuletChoiceUI
		amulet_choice_ui.name = "AmuletChoiceUI"
		add_child(amulet_choice_ui)
		amulet_choice_ui.choice_selected.connect(_on_amulet_choice)
		amulet_choice_ui.refused.connect(_on_amulet_refused)


func _try_open_level_up() -> void:
	if _level_up_open or _amulet_choice_open or _whip_path_open or _run_ended or run_manager == null or run_build == null:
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
	_set_gameplay_hud_visible(false)
	get_tree().paused = true
	level_up_ui.open_offers(
		run_build.draw_offers(3),
		run_build.stacks,
		run_manager.level,
		run_manager.pending_level_ups,
		run_build.rerolls_left,
		run_build.bans_left
	)
	_update_run_hud()


func _on_level_up_reroll() -> void:
	if not _level_up_open or run_build == null or level_up_ui == null:
		return
	var outcome := run_build.reroll_offers(level_up_ui.current_offers())
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and bool(outcome.get("ok", false)):
		audio.call("play_sfx", "ui_click", 1.15)
	if bool(outcome.get("ok", false)):
		level_up_ui.refresh_offers(
			outcome.get("offers", []),
			int(outcome.get("rerolls_left", 0)),
			int(outcome.get("bans_left", 0))
		)
	_update_run_hud()


func _on_level_up_ban(upgrade_id: String) -> void:
	if not _level_up_open or run_build == null or level_up_ui == null:
		return
	var outcome := run_build.ban_offer(upgrade_id, level_up_ui.current_offers())
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and bool(outcome.get("ok", false)):
		audio.call("play_sfx", "ui_click", 0.82)
	if bool(outcome.get("ok", false)):
		level_up_ui.refresh_offers(
			outcome.get("offers", []),
			int(outcome.get("rerolls_left", 0)),
			int(outcome.get("bans_left", 0))
		)
	_update_run_hud()


func _on_level_up_choice(upgrade_id: String) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "choice")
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
	_set_gameplay_hud_visible(true)
	_update_run_hud()
	_try_open_amulet_choice.call_deferred()



# ------------------------------------------------ amuletos funcionais (37)
func _on_amulet_offer_queued(_source: String) -> void:
	_try_open_amulet_choice.call_deferred()


## Fila segura: level-up e caminho do Chicote têm prioridade; boss em
## andamento nunca é interrompido (oferta só nasce na preparação e, se
## a transição começar com ela pendente, ela abre no respiro).
func _try_open_amulet_choice() -> void:
	if _amulet_choice_open or _level_up_open or _whip_path_open or _run_ended:
		return
	if run_manager == null or run_build == null or amulet_choice_ui == null:
		return
	if run_manager.pending_amulet_offers.is_empty():
		return
	if run_manager.pending_level_ups > 0 or run_build.whip_path_choice_due():
		if run_manager.pending_level_ups > 0:
			_try_open_level_up()
		else:
			_try_open_whip_path()
		return
	if run_manager.phase == RunManager.Phase.BOSS \
			or run_manager.phase == RunManager.Phase.DEFEATED \
			or run_manager.phase == RunManager.Phase.VICTORY:
		return
	if float(player.get("current_hp")) <= 0.0:
		return
	var source := run_manager.consume_amulet_offer()
	if source.is_empty():
		return
	_amulet_choice_source = source
	_amulet_choice_open = true
	_mouse_mode_before_amulet = Input.mouse_mode
	run_build.note_amulet_offer()
	_set_gameplay_hud_visible(false)
	get_tree().paused = true
	amulet_choice_ui.open_offers(
		run_build.draw_amulet_offers(3), run_build.amulets, source,
		run_manager.amulet_refusal_reward())
	_update_run_hud()


func _finish_amulet_choice() -> void:
	_amulet_choice_open = false
	_amulet_choice_source = ""
	if _run_ended:
		get_tree().paused = false
		return
	if run_manager != null and run_manager.pending_level_ups > 0:
		_try_open_level_up()
		return
	get_tree().paused = false
	Input.mouse_mode = _mouse_mode_before_amulet
	_set_gameplay_hud_visible(true)
	_update_run_hud()
	if run_build != null and run_build.whip_path_choice_due():
		_try_open_whip_path.call_deferred()
	elif run_manager != null and not run_manager.pending_amulet_offers.is_empty():
		_try_open_amulet_choice.call_deferred()


func _on_amulet_choice(amulet_id: String, replace_id: String) -> void:
	if not _amulet_choice_open or run_build == null:
		return
	var outcome := run_build.grant_amulet(amulet_id, replace_id)
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "choice", 1.12 if bool(outcome.get("ok", false)) else 0.7)
	if bool(outcome.get("ok", false)):
		var amulet := AmuletCatalogScript.get_amulet(amulet_id)
		_show_banner("◇ Amuleto: %s %s" % [str(amulet.get("icon", "◇")), str(amulet.get("name_pt", amulet_id))],
			amulet.get("color", Color(1.0, 0.84, 0.45)), 2.6, 65, "amulet")
	_finish_amulet_choice()


func _on_amulet_refused() -> void:
	if not _amulet_choice_open or run_build == null or run_manager == null:
		return
	run_build.note_amulet_refused()
	run_manager.grant_amulet_refusal()
	_finish_amulet_choice()


func _close_level_up_for_end() -> void:
	_level_up_open = false
	_amulet_choice_open = false
	_close_whip_path_for_end()
	get_tree().paused = false
	if level_up_ui != null:
		level_up_ui.close()
	if amulet_choice_ui != null:
		amulet_choice_ui.close()


## Fila única de banners (etapa 30): prioridade maior interrompe menor;
## mesma chave substitui (contagem do boss). Resultado limpa tudo.
func _show_banner(text: String, color: Color, seconds: float, priority: int = 40, key: String = "") -> void:
	if _run_ended and priority < 100:
		return
	var entry := {"text": text, "color": color, "seconds": seconds, "priority": priority, "key": key}
	if result_label.visible and _banner_timer > 0.0:
		if not key.is_empty() and key == _banner_key:
			_display_banner(entry)
			return
		if priority >= 80 and priority > _banner_priority:
			_display_banner(entry)
			return
		if not key.is_empty():
			_banner_queue = _banner_queue.filter(func(item: Dictionary) -> bool: return str(item.get("key", "")) != key)
		_banner_queue.append(entry)
		_banner_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("priority", 0)) > int(b.get("priority", 0)))
		if _banner_queue.size() > 4:
			_banner_queue.resize(4)
		return
	_display_banner(entry)


func _display_banner(entry: Dictionary) -> void:
	result_label.text = str(entry.get("text", ""))
	result_label.modulate = entry.get("color", Color.WHITE)
	result_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	result_label.add_theme_constant_override("shadow_offset_x", 2)
	result_label.add_theme_constant_override("shadow_offset_y", 2)
	result_label.add_theme_constant_override("outline_size", 8)
	result_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	result_label.visible = true
	_banner_timer = float(entry.get("seconds", 2.0))
	_banner_priority = int(entry.get("priority", 40))
	_banner_key = str(entry.get("key", ""))
	_layout_top_hud()


func _clear_banner_queue() -> void:
	_banner_queue.clear()
	_banner_timer = 0.0
	_banner_priority = -1
	_banner_key = ""
	if result_label != null:
		result_label.visible = false


func _advance_banner_queue() -> void:
	_banner_priority = -1
	_banner_key = ""
	if _run_ended or _banner_queue.is_empty():
		result_label.visible = false
		return
	_display_banner(_banner_queue.pop_front())

func _format_time(seconds: float) -> String:
	var total := int(ceil(maxf(0.0, seconds)))
	return "%d:%02d" % [total / 60, total % 60]


func _hud_label(text: String, font_size: int, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _hud_bar(height: float, fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, height)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.04, 0.06, 0.10, 0.82)
	bg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	return bar


## HUD permanente mínimo: HP/XP, timer ou boss, objetivos, chips e
## status contextual. Nome/arma/build textual/controles saíram da tela.
func _build_run_hud() -> void:
	# --- Jogador (top-left): HP + número, XP fina + nível. ---
	var player_panel := $HUD/PlayerPanel as PanelContainer
	player_panel.offset_left = 14.0
	player_panel.offset_top = 14.0
	player_panel.offset_right = 286.0
	player_panel.offset_bottom = 82.0
	_apply_hud_panel_style(player_panel, 0.58, 8.0)
	var player_vbox := $HUD/PlayerPanel/VBox as VBoxContainer
	player_vbox.add_theme_constant_override("separation", 4)
	for child in player_vbox.get_children():
		if child != player_hp_bar:
			child.queue_free()
	player_vbox.remove_child(player_hp_bar)
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 6)
	player_vbox.add_child(hp_row)
	hp_row.add_child(_hud_label("♥", 15, Color(1.0, 0.55, 0.55)))
	player_hp_bar.custom_minimum_size = Vector2(0, 17)
	player_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(player_hp_bar)
	_hp_value_label = _hud_label("100/100", 12)
	_hp_value_label.custom_minimum_size = Vector2(62, 0)
	_hp_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hp_row.add_child(_hp_value_label)
	_shield_label = _hud_label("", 11, Color(0.55, 0.90, 1.0))
	_shield_label.visible = false
	hp_row.add_child(_shield_label)
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 6)
	player_vbox.add_child(xp_row)
	_level_label = _hud_label("Nv 1", 11, Color(0.72, 0.98, 0.78))
	_level_label.custom_minimum_size = Vector2(38, 0)
	xp_row.add_child(_level_label)
	_xp_bar = _hud_bar(8.0, Color(0.35, 0.95, 0.45))
	xp_row.add_child(_xp_bar)
	_xp_value_label = _hud_label("0/5", 10, Color(0.78, 0.92, 0.82))
	_xp_value_label.custom_minimum_size = Vector2(38, 0)
	_xp_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	xp_row.add_child(_xp_value_label)

	# --- Timer (top-center): pill pequena; boss substitui na luta. ---
	_timer_panel = PanelContainer.new()
	_timer_panel.name = "TimerPanel"
	_timer_panel.anchor_left = 0.5
	_timer_panel.anchor_right = 0.5
	_timer_panel.offset_left = -86.0
	_timer_panel.offset_top = 12.0
	_timer_panel.offset_right = 86.0
	_timer_panel.offset_bottom = 66.0
	_timer_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_timer_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_hud_panel_style(_timer_panel, 0.58, 6.0)
	$HUD.add_child(_timer_panel)
	var timer_vbox := VBoxContainer.new()
	timer_vbox.add_theme_constant_override("separation", 0)
	_timer_panel.add_child(timer_vbox)
	_timer_context_label = _hud_label("", 10, Color(0.78, 0.90, 1.0))
	_timer_context_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_context_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	timer_vbox.add_child(_timer_context_label)
	_run_timer_label = _hud_label("5:00", 25)
	_run_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_vbox.add_child(_run_timer_label)

	# --- Objetivos (bottom-right): lista curta, fundo mínimo. ---
	_objectives_panel = PanelContainer.new()
	_objectives_panel.name = "ObjectivesPanel"
	_objectives_panel.anchor_left = 1.0
	_objectives_panel.anchor_top = 1.0
	_objectives_panel.anchor_right = 1.0
	_objectives_panel.anchor_bottom = 1.0
	_objectives_panel.offset_left = -314.0
	_objectives_panel.offset_top = -126.0
	_objectives_panel.offset_right = -14.0
	_objectives_panel.offset_bottom = -14.0
	_objectives_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_hud_panel_style(_objectives_panel, 0.42, 8.0)
	$HUD.add_child(_objectives_panel)
	var objectives_vbox := VBoxContainer.new()
	objectives_vbox.add_theme_constant_override("separation", 2)
	_objectives_panel.add_child(objectives_vbox)
	var objectives_title := _hud_label("OBJETIVOS", 10, Color(0.72, 0.90, 1.0))
	objectives_vbox.add_child(objectives_title)
	_objective_labels.clear()
	for i in range(3):
		var objective_label := _hud_label("", 12)
		objective_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		objectives_vbox.add_child(objective_label)
		_objective_labels.append(objective_label)
	_objective_summary_label = _hud_label("", 12, Color(0.55, 1.0, 0.72))
	_objective_summary_label.visible = false
	objectives_vbox.add_child(_objective_summary_label)

	# --- Build (bottom-left): chips ícone+sigla+stacks. ---
	_build_chips_box = HFlowContainer.new()
	_build_chips_box.name = "BuildChips"
	_build_chips_box.anchor_top = 1.0
	_build_chips_box.anchor_bottom = 1.0
	_build_chips_box.offset_left = 14.0
	_build_chips_box.offset_top = -92.0
	_build_chips_box.offset_right = 430.0
	_build_chips_box.offset_bottom = -14.0
	_build_chips_box.add_theme_constant_override("h_separation", 5)
	_build_chips_box.add_theme_constant_override("v_separation", 5)
	_build_chips_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_chips_box.visible = false
	$HUD.add_child(_build_chips_box)

	# --- Status contextual (top-right): evento/bônus/hazard ativo. ---
	_status_panel = PanelContainer.new()
	_status_panel.name = "ContextStatusPanel"
	_status_panel.anchor_left = 1.0
	_status_panel.anchor_right = 1.0
	_status_panel.offset_left = -286.0
	_status_panel.offset_top = 14.0
	_status_panel.offset_right = -14.0
	_status_panel.offset_bottom = 92.0
	_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_hud_panel_style(_status_panel, 0.55, 8.0)
	_status_panel.visible = false
	$HUD.add_child(_status_panel)
	var status_vbox := VBoxContainer.new()
	status_vbox.add_theme_constant_override("separation", 3)
	_status_panel.add_child(status_vbox)
	_event_label = _hud_label("", 12, Color(1.0, 0.85, 0.45))
	status_vbox.add_child(_event_label)
	_event_bar = _hud_bar(6.0, Color(1.0, 0.72, 0.30))
	status_vbox.add_child(_event_bar)
	_hazard_label = _hud_label("", 12, Color(0.72, 0.98, 0.90))
	status_vbox.add_child(_hazard_label)
	_bonus_label = _hud_label("", 12, Color(1.0, 0.88, 0.45))
	status_vbox.add_child(_bonus_label)

	# Boss compacto; título pequeno e barras sem painel de run atrás.
	boss_title.add_theme_font_size_override("font_size", 15)
	boss_state_label.add_theme_font_size_override("font_size", 11)
	($HUD/BossBarPanel/VBox as VBoxContainer).add_theme_constant_override("separation", 3)
	result_label.add_theme_font_size_override("font_size", 24)
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## Pill compacta do Chicote (bottom-center): espíritos/Guardião, marca e
## recarga do Chamado com prompt do dispositivo. Só com o Chicote equipado.
func _build_whip_hud() -> void:
	_whip_panel = PanelContainer.new()
	_whip_panel.name = "WhipHudPanel"
	_whip_panel.anchor_left = 0.5
	_whip_panel.anchor_right = 0.5
	_whip_panel.anchor_top = 1.0
	_whip_panel.anchor_bottom = 1.0
	_whip_panel.offset_left = -270.0
	_whip_panel.offset_right = 270.0
	_whip_panel.offset_top = -52.0
	_whip_panel.offset_bottom = -16.0
	_whip_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_whip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_hud_panel_style(_whip_panel, 0.66, 7.0)
	_whip_panel.visible = false
	$HUD.add_child(_whip_panel)
	_whip_label = _hud_label("", 13, Color(0.72, 1.0, 0.92))
	_whip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_whip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_whip_panel.add_child(_whip_label)
	# Escolha de caminho no nível 5: modal pausado, foco inicial p/ gamepad.
	_whip_path_panel = PanelContainer.new()
	_whip_path_panel.name = "WhipPathPanel"
	_whip_path_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	_whip_path_panel.anchor_left = 0.5
	_whip_path_panel.anchor_right = 0.5
	_whip_path_panel.anchor_top = 0.5
	_whip_path_panel.anchor_bottom = 0.5
	_whip_path_panel.offset_left = -430.0
	_whip_path_panel.offset_right = 430.0
	_whip_path_panel.offset_top = -190.0
	_whip_path_panel.offset_bottom = 190.0
	_whip_path_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_whip_path_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_apply_hud_panel_style(_whip_path_panel, 0.96, 18.0)
	_whip_path_panel.visible = false
	$HUD.add_child(_whip_path_panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_whip_path_panel.add_child(vbox)
	var title := _hud_label("≋ Chicote de Invocação — escolha o caminho", 24, Color(0.72, 1.0, 0.92))
	title.name = "WhipPathTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(title)
	var subtitle := _hud_label("Nível 5 alcançado. A escolha vale para o resto da run e não pode ser trocada.", 14, Color(0.85, 0.92, 1.0))
	subtitle.name = "WhipPathSubtitle"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(subtitle)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(row)
	var pack_btn := Button.new()
	pack_btn.name = "WhipPathPack"
	pack_btn.custom_minimum_size = Vector2(380, 190)
	pack_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pack_btn.text = "🐺 MATILHA\n\n4 espíritos agora → 5 no nível 9 → 6 no nível 13.\nA Marca do Condutor se espalha para vizinhos e pula ao alvo cair; no nível 9 a mordida no marcado respinga em área.\n\nDano distribuído, pressão em grupo."
	pack_btn.pressed.connect(func() -> void: _choose_whip_path("pack"))
	row.add_child(pack_btn)
	var guardian_btn := Button.new()
	guardian_btn.name = "WhipPathGuardian"
	guardian_btn.custom_minimum_size = Vector2(380, 190)
	guardian_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guardian_btn.text = "⬢ GUARDIÃO\n\nOs espíritos se fundem numa criatura grande com vida própria.\nProvoca monstros próximos, salta no alvo marcado com impacto em área e o Chamado vira salto + escudo maior.\n\nUm corpo só: se cair, volta em 9s."
	guardian_btn.pressed.connect(func() -> void: _choose_whip_path("guardian"))
	row.add_child(guardian_btn)


func _try_open_whip_path() -> void:
	if _whip_path_open or _level_up_open or _amulet_choice_open or _run_ended or run_build == null:
		return
	if run_manager == null or run_manager.pending_level_ups > 0:
		return
	if not run_build.whip_path_choice_due():
		return
	_whip_path_open = true
	_mouse_mode_before_whip_path = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_whip_path_panel.visible = true
	var pack_btn := _whip_path_panel.find_child("WhipPathPack", true, false) as Button
	if pack_btn != null:
		pack_btn.grab_focus()
	_update_whip_hud()


func _choose_whip_path(new_path: String) -> void:
	if not _whip_path_open or run_build == null:
		return
	if not run_build.choose_whip_path(new_path):
		return
	_whip_path_open = false
	_whip_path_panel.visible = false
	get_tree().paused = false
	Input.mouse_mode = _mouse_mode_before_whip_path
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "choice", 1.05)
	_show_banner("≋ Caminho escolhido: %s" % ("Matilha" if new_path == "pack" else "Guardião"),
		Color(0.55, 1.0, 0.85), 2.4, 60, "whip_path")
	_update_run_hud()
	_try_open_amulet_choice.call_deferred()


func _close_whip_path_for_end() -> void:
	_whip_path_open = false
	if _whip_path_panel != null:
		_whip_path_panel.visible = false


func _update_whip_hud() -> void:
	if _whip_panel == null or run_build == null:
		return
	var show := not _run_ended and not _level_up_open and not _amulet_choice_open and not _whip_path_open \
		and run_build.weapon_id() == "summoning_whip"
	_whip_panel.visible = show
	if not show:
		return
	var status := run_build.whip_hud_status()
	var loc := get_node_or_null("/root/Localization")
	var t := func(key: String, params: Dictionary = {}) -> String:
		return str(loc.call("t", key, params)) if loc != null else key
	var parts: Array[String] = []
	if str(status.get("path", "")) == "guardian":
		if float(status.get("guardian_respawn", 0.0)) > 0.0:
			parts.append(t.call("whip.hud.guardian_down",
				{"seconds": "%.0f" % ceilf(float(status["guardian_respawn"]))}))
		else:
			parts.append(t.call("whip.hud.guardian",
				{"hp": ceili(float(status.get("guardian_hp", 0.0))),
				"max_hp": ceili(float(status.get("guardian_max_hp", 0.0)))}))
	elif str(status.get("path", "")) == "pack":
		parts.append(t.call("whip.hud.pack", {"count": int(status.get("count", 0))}))
	else:
		parts.append(t.call("whip.hud.spirits", {"count": int(status.get("count", 0))}))
		if bool(status.get("path_choice_due", false)):
			parts.append(t.call("whip.hud.path_due"))
		else:
			parts.append(t.call("whip.hud.path_at_level", {"level": 5}))
	var mark_left := float(status.get("mark_remaining", 0.0))
	if mark_left > 0.0:
		parts.append(t.call("whip.hud.mark", {"seconds": "%.1f" % mark_left}))
	else:
		parts.append(t.call("whip.hud.no_mark"))
	var special_left := float(status.get("special_remaining", 0.0))
	if special_left <= 0.0:
		parts.append(t.call("whip.hud.special_ready", {"prompt": _prompt("weapon_special")}))
	else:
		parts.append(t.call("whip.hud.special_cooldown",
			{"prompt": _prompt("weapon_special"), "seconds": "%.0f" % ceilf(special_left)}))
	_set_label_text(_whip_label, "  •  ".join(parts))
	_whip_label.modulate = Color(0.65, 1.0, 0.80) if special_left <= 0.0 else Color.WHITE


func _apply_hud_panel_style(panel: PanelContainer, alpha: float = 0.62, margin: float = 8.0) -> void:
	if panel == null:
		return
	var accent: Color = _terrain_config.get("theme", {}).get("accent", Color(0.45, 0.8, 1.0))
	# Etapa 31: não recriar StyleBoxFlat a cada update de HUD.
	var style_key := "%s|%.3f|%.1f" % [accent.to_html(), alpha, margin]
	if panel.has_meta("hud_style_key") and str(panel.get_meta("hud_style_key")) == style_key:
		return
	panel.set_meta("hud_style_key", style_key)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.09, alpha)
	style.border_color = Color(accent.r, accent.g, accent.b, 0.45)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(margin)
	panel.add_theme_stylebox_override("panel", style)


func _set_gameplay_hud_visible(visible_now: bool) -> void:
	var show := visible_now and not _run_ended and not _level_up_open and not _amulet_choice_open and not _amulet_choice_open
	($HUD/PlayerPanel as Control).visible = show
	if _timer_panel != null:
		_timer_panel.visible = show and run_manager != null and run_manager.phase == RunManager.Phase.PREPARATION
	($HUD/BossBarPanel as Control).visible = show and boss != null and run_manager != null \
		and run_manager.phase in [RunManager.Phase.TRANSITION, RunManager.Phase.BOSS]
	if _objectives_panel != null:
		_objectives_panel.visible = show and run_manager != null and not run_manager.objective_states.is_empty()
	if _build_chips_box != null:
		_build_chips_box.visible = show and _build_chips_box.get_child_count() > 0
	if _status_panel != null and not show:
		_status_panel.visible = false
	if _summon_panel != null and not show:
		_summon_panel.visible = false
	if _whip_panel != null and not show:
		_whip_panel.visible = false
	($HUD/Crosshair as Control).visible = show
	if not show:
		_clear_banner_queue()
	_layout_top_hud()


func _layout_top_hud() -> void:
	var boss_panel := $HUD/BossBarPanel as PanelContainer
	var viewport_width := get_viewport().get_visible_rect().size.x if is_inside_tree() else 1280.0
	var polish_for_width := get_node_or_null("/root/PolishOverlay")
	var toast_visible := polish_for_width != null and polish_for_width.has_method("achievement_toast_visible") and bool(polish_for_width.call("achievement_toast_visible"))
	var boss_width := minf(440.0 if toast_visible else 540.0, maxf(340.0, viewport_width - 620.0))
	boss_panel.offset_left = -boss_width * 0.5
	boss_panel.offset_right = boss_width * 0.5
	boss_panel.offset_top = 12.0
	var visible_bars := 0
	for row_data in _boss_bar_rows:
		if (row_data["row"] as Control).visible:
			visible_bars += 1
	boss_panel.offset_bottom = 12.0 + 58.0 + float(maxi(1, visible_bars)) * 21.0
	_apply_hud_panel_style(boss_panel, 0.62, 8.0)
	var boss_phase := run_manager != null and run_manager.phase in [RunManager.Phase.TRANSITION, RunManager.Phase.BOSS]
	if _timer_panel != null:
		_timer_panel.visible = not _run_ended and not _level_up_open and not _amulet_choice_open and not boss_phase \
			and run_manager != null and run_manager.phase == RunManager.Phase.PREPARATION
	boss_panel.visible = not _run_ended and not _level_up_open and not _amulet_choice_open and boss_phase and boss != null
	# Banner abaixo de timer/boss, nunca sobre os painéis.
	result_label.anchor_left = 0.5
	result_label.anchor_top = 0.0
	result_label.anchor_right = 0.5
	result_label.anchor_bottom = 0.0
	result_label.offset_left = -380.0
	result_label.offset_right = 380.0
	result_label.offset_top = (boss_panel.offset_bottom + 10.0) if boss_phase else 76.0
	result_label.offset_bottom = result_label.offset_top + 64.0
	# Achievement toast ocupa o topo direito; status desce para não sobrepor.
	var polish := get_node_or_null("/root/PolishOverlay")
	var achievement_visible := polish != null and polish.has_method("achievement_toast_visible") \
		and bool(polish.call("achievement_toast_visible"))
	if _status_panel != null:
		_status_panel.offset_top = 82.0 if achievement_visible else 14.0
	# Tutorial ocupa bottom-left; chips sobem enquanto ele está visível.
	var tutorial_visible := polish != null and polish.has_method("tutorial_panel_visible") \
		and bool(polish.call("tutorial_panel_visible"))
	if _build_chips_box != null:
		_build_chips_box.offset_top = -210.0 if tutorial_visible else -92.0
		_build_chips_box.offset_bottom = -140.0 if tutorial_visible else -14.0


func _build_summon_prompt() -> void:
	_summon_panel = PanelContainer.new()
	_summon_panel.name = "EarlySummonPrompt"
	_summon_panel.anchor_left = 0.5
	_summon_panel.anchor_right = 0.5
	_summon_panel.offset_left = -250.0
	_summon_panel.offset_top = 72.0
	_summon_panel.offset_right = 250.0
	_summon_panel.offset_bottom = 108.0
	_summon_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_summon_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_hud_panel_style(_summon_panel, 0.72, 7.0)
	_summon_panel.visible = false
	$HUD.add_child(_summon_panel)
	_summon_prompt_label = _hud_label("", 13, Color(1.0, 0.88, 0.50))
	_summon_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summon_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_summon_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summon_panel.add_child(_summon_prompt_label)


func _build_end_panel() -> void:
	_end_dim = ColorRect.new()
	_end_dim.name = "RunEndDim"
	_end_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_dim.color = Color(0.01, 0.02, 0.04, 0.68)
	_end_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_end_dim.visible = false
	$HUD.add_child(_end_dim)
	_end_panel = PanelContainer.new()
	_end_panel.name = "RunEndPanel"
	_end_panel.anchor_left = 0.5
	_end_panel.anchor_top = 0.5
	_end_panel.anchor_right = 0.5
	_end_panel.anchor_bottom = 0.5
	_end_panel.offset_left = -320.0
	_end_panel.offset_top = -262.0
	_end_panel.offset_right = 320.0
	_end_panel.offset_bottom = 262.0
	_end_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_end_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.055, 0.09, 0.985)
	style.border_color = Color(0.45, 0.85, 1.0, 0.75)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(18.0)
	_end_panel.add_theme_stylebox_override("panel", style)
	$HUD.add_child(_end_panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
	_end_panel.add_child(vbox)
	_end_title_label = _hud_label("", 30)
	_end_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_end_title_label)
	_end_subtitle_label = _hud_label("", 14, Color(0.82, 0.92, 1.0))
	_end_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_end_subtitle_label)
	_end_stats_label = _hud_label("", 13, Color(0.88, 0.94, 1.0))
	_end_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_end_stats_label)
	_end_reward_label = _hud_label("", 16, Color(1.0, 0.88, 0.45))
	_end_reward_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_reward_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_end_reward_label)
	var scroll := ScrollContainer.new()
	scroll.name = "RunEndScroll"
	scroll.custom_minimum_size = Vector2(0, 150)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)
	_end_scroll_box = VBoxContainer.new()
	_end_scroll_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_end_scroll_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_end_scroll_box)
	var buttons := HBoxContainer.new()
	buttons.name = "RunEndButtons"
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 8)
	vbox.add_child(buttons)
	_restart_btn = Button.new()
	_restart_btn.name = "RunEndRestart"
	_restart_btn.custom_minimum_size = Vector2(170, 42)
	_restart_btn.text = "Repetir run"
	_restart_btn.pressed.connect(_restart_encounter)
	buttons.add_child(_restart_btn)
	_next_terrain_btn = Button.new()
	_next_terrain_btn.name = "RunEndNext"
	_next_terrain_btn.custom_minimum_size = Vector2(190, 42)
	_next_terrain_btn.text = "Próximo terreno"
	_next_terrain_btn.pressed.connect(_go_to_next_terrain)
	_next_terrain_btn.visible = false
	buttons.add_child(_next_terrain_btn)
	_hub_btn = Button.new()
	_hub_btn.name = "RunEndHub"
	_hub_btn.custom_minimum_size = Vector2(170, 42)
	_hub_btn.text = "Voltar ao hub"
	_hub_btn.pressed.connect(_return_to_hub)
	buttons.add_child(_hub_btn)
	_end_panel.visible = false

func _go_to_next_terrain() -> void:
	if _mode_id != "normal":
		return
	var next_id := str(_last_run_result.get("unlocked_terrain_id", ""))
	if next_id.is_empty():
		# Mesmo sem desbloqueio novo, permite avançar se já estava liberado.
		next_id = TerrainCatalog.get_next_terrain_id(str(_terrain_config.get("id", "")))
	var dev := get_node_or_null("/root/DevMode")
	if dev == null or next_id.is_empty():
		return
	if not bool(dev.call("select_terrain", next_id)):
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().reload_current_scene()


func _return_to_hub() -> void:
	var dev := get_node_or_null("/root/DevMode")
	if dev != null:
		dev.call("clear_mode_session")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().change_scene_to_file("res://arenas/debug_hub.tscn")


static func _set_label_text(label: Label, text: String) -> void:
	if label != null and label.text != text:
		label.text = text


func _update_run_hud(force_heavy: bool = true) -> void:
	if run_manager == null or _timer_panel == null:
		return
	var now_msec := Time.get_ticks_msec()
	var heavy_due := force_heavy or now_msec - _hud_heavy_last_msec >= 100
	if heavy_due:
		_hud_heavy_last_msec = now_msec
		_layout_top_hud()
	var preparation := run_manager.phase == RunManager.Phase.PREPARATION
	_set_label_text(_timer_context_label, _terrain_context_text)
	_set_label_text(_run_timer_label,
		_format_time(run_manager.time_remaining) if preparation else "BOSS")
	_run_timer_label.modulate = Color(1.0, 0.62, 0.35) if preparation and run_manager.time_remaining <= 10.0 else Color.WHITE
	if player != null:
		_set_label_text(_hp_value_label, "%d/%d" % [ceili(player.current_hp), ceili(player.max_hp)])
		if _player_health_node == null or not is_instance_valid(_player_health_node):
			_player_health_node = player.get_node_or_null("Health")
		var shield := float(_player_health_node.get("shield_hp")) \
			if _player_health_node != null else 0.0
		_set_label_text(_shield_label, "⬢ %d" % ceili(shield))
		_shield_label.visible = shield > 0.5
	_set_label_text(_level_label, "Nv %d" % run_manager.level)
	_xp_bar.max_value = maxi(1, run_manager.xp_to_next)
	_xp_bar.value = clampi(run_manager.xp, 0, run_manager.xp_to_next)
	_set_label_text(_xp_value_label, "%d/%d" % [run_manager.xp, run_manager.xp_to_next])
	if heavy_due:
		_update_objectives_hud()
		_update_build_chips()
		_update_context_status()
		_update_summon_prompt()
		_update_whip_hud()


func _update_objectives_hud() -> void:
	if _objectives_panel == null:
		return
	var states := run_manager.objective_states
	var now := _total_elapsed_seconds()
	var visible_rows := 0
	var completed_count := 0
	var all_finished := not states.is_empty()
	for i in range(_objective_labels.size()):
		var label := _objective_labels[i]
		if i >= states.size():
			label.visible = false
			continue
		var state: Dictionary = states[i]
		var completed := bool(state.get("completed", false))
		var failed := bool(state.get("failed", false))
		if completed:
			completed_count += 1
			if not _objective_completed_at.has(i):
				_objective_completed_at[i] = now
		if not completed and not failed:
			all_finished = false
		# Concluído fica legível por alguns segundos e depois colapsa.
		if completed and now - float(_objective_completed_at.get(i, now)) > 4.0:
			label.visible = false
			continue
		var mark := "✓" if completed else ("✗" if failed else "○")
		var progress := ""
		if not completed and int(state.get("target", 1)) > 1:
			progress = " %d/%d" % [int(state.get("progress", 0)), int(state.get("target", 1))]
		var reward := int(state.get("reward_coins", state.get("reward", 0)))
		_set_label_text(label, "%s %s%s  +%d●" % [mark, str(state.get("label", "Objetivo")), progress, reward])
		label.modulate = Color(0.55, 1.0, 0.72) if completed else (Color(0.65, 0.68, 0.75) if failed else Color.WHITE)
		label.visible = true
		visible_rows += 1
	var show_summary := all_finished and visible_rows == 0
	_objective_summary_label.visible = show_summary
	if show_summary:
		_set_label_text(_objective_summary_label, "✓ Objetivos %d/%d" % [completed_count, states.size()])
		visible_rows = 1
	_objectives_panel.visible = not _run_ended and not _level_up_open and not _amulet_choice_open and not states.is_empty()
	_objectives_panel.offset_top = -float(38 + visible_rows * 20)


func _update_build_chips() -> void:
	if _build_chips_box == null or run_build == null:
		return
	var chips := run_build.hud_chips()
	var signature_parts: Array[String] = []
	for chip in chips:
		signature_parts.append(str(chip.get("id", "")) + ":" + str(chip.get("text", "")))
	var signature := "|".join(signature_parts)
	if signature != _build_chips_signature:
		_build_chips_signature = signature
		for child in _build_chips_box.get_children():
			child.queue_free()
		var category_colors := {
			"status": Color(0.45, 0.80, 1.0), "habilidade": Color(0.72, 0.55, 1.0),
			"evolução": Color(1.0, 0.82, 0.35), "sinergia": Color(0.55, 1.0, 0.72),
			"estratégia": Color(0.85, 0.90, 1.0), "especial": Color(1.0, 0.70, 0.45),
			"item_comum": Color(0.75, 0.85, 0.95), "item_incomum": Color(0.45, 0.90, 1.0),
			"item_raro": Color(1.0, 0.78, 0.30),
		}
		for chip in chips:
			var panel := PanelContainer.new()
			panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			panel.tooltip_text = str(chip.get("tooltip", ""))
			var accent: Color = chip.get("color", category_colors.get(
				str(chip.get("category", "status")), Color.WHITE))
			var style := StyleBoxFlat.new()
			style.bg_color = Color(0.03, 0.05, 0.09, 0.62)
			style.border_color = Color(accent.r, accent.g, accent.b, 0.65)
			style.set_border_width_all(1)
			style.set_corner_radius_all(6)
			style.set_content_margin_all(5.0)
			panel.add_theme_stylebox_override("panel", style)
			var label := _hud_label(str(chip.get("text", "")), 11)
			panel.add_child(label)
			_build_chips_box.add_child(panel)
	# Sinergia só vira toast quando ativa; depois é só chip discreto.
	for synergy in run_build.active_synergies():
		var synergy_id := str(synergy.get("id", ""))
		if not _known_synergy_ids.has(synergy_id):
			_known_synergy_ids[synergy_id] = true
			_show_banner("★ Sinergia: %s" % str(synergy.get("name", "")), Color(0.55, 1.0, 0.72), 2.2, 55, "synergy_" + synergy_id)
	_build_chips_box.visible = not _run_ended and not _level_up_open and not _amulet_choice_open and not chips.is_empty()


func _hazard_short_text() -> String:
	if terrain_identity == null or not terrain_identity.has_method("hazard_state"):
		return ""
	var state: Dictionary = terrain_identity.call("hazard_state")
	var hazard_id := str(state.get("hazard_id", ""))
	var in_hazard := bool(state.get("player_in_hazard", false))
	var in_benefit := bool(state.get("player_in_benefit", false))
	match hazard_id:
		"gelatin_puddles":
			return "◆ Geleia: velocidade ↓" if in_hazard else ""
		"electric_conduits":
			var phase := str(state.get("conduit_phase", ""))
			if phase == "telegraph":
				return "⚠ Conduíte: saia da linha"
			if phase == "discharge":
				return "⚡ Conduíte descarregando"
			return ""
		"compass_circles":
			return "♪ Compasso: dano/cadência ↑" if in_benefit else ""
		"eclipse_light_shadow":
			if in_benefit:
				return "☀ Luz: velocidade ↑"
			return "☾ Sombra: velocidade ↓" if in_hazard else ""
	return ""


func _update_context_status() -> void:
	if _status_panel == null:
		return
	var event_data := run_manager.event_hud_data()
	var has_event := not event_data.is_empty()
	_event_label.visible = has_event
	_event_bar.visible = has_event
	if has_event:
		var progress_text := ""
		if int(event_data.get("goal", 1)) > 1:
			progress_text = " %d/%d" % [int(event_data.get("progress", 0)), int(event_data.get("goal", 1))]
		_set_label_text(_event_label, "★ %s%s • %ds" % [str(event_data.get("label", "EVENTO")), progress_text, ceili(float(event_data.get("time_left", 0.0)))])
		_event_bar.max_value = maxf(1.0, float(event_data.get("duration", 1.0)))
		_event_bar.value = clampf(float(event_data.get("time_left", 0.0)), 0.0, _event_bar.max_value)
	var hazard_text := _hazard_short_text()
	_set_label_text(_hazard_label, hazard_text)
	_hazard_label.visible = not hazard_text.is_empty()
	if not hazard_text.is_empty() and not _hazard_announced:
		_hazard_announced = true
		_show_banner(hazard_text, Color(0.72, 0.98, 0.90), 1.8, 30, "hazard_first")
	var bonus := run_manager.item_bonus_coins + run_manager.objective_bonus_coins
	_set_label_text(_bonus_label, "● +%d bônus" % bonus)
	_bonus_label.visible = bonus > 0
	var lines := (2 if has_event else 0) + (1 if _hazard_label.visible else 0) + (1 if bonus > 0 else 0)
	_status_panel.visible = not _run_ended and not _level_up_open and not _amulet_choice_open and lines > 0
	_status_panel.offset_bottom = _status_panel.offset_top + float(18 + (28 if has_event else 0) + (20 if _hazard_label.visible else 0) + (20 if bonus > 0 else 0))


func _update_summon_prompt() -> void:
	if _summon_panel == null:
		return
	var preview := run_manager.early_summon_preview()
	var available := bool(preview.get("available", false))
	var show := not _run_ended and not _level_up_open and not _amulet_choice_open and available \
		and run_manager.phase == RunManager.Phase.PREPARATION
	_summon_panel.visible = show
	if not show:
		return
	var prompt := _prompt("summon_boss")
	if _early_arm_timer > 0.0:
		_summon_prompt_label.text = "%s confirmar invocação • +%d● • boss +%d%% HP" % [
			prompt, int(preview.get("bonus_coins", 0)), roundi(float(preview.get("boss_hp_bonus_fraction", 0.0)) * 100.0)]
		_summon_prompt_label.modulate = Color(1.0, 0.62, 0.40)
	else:
		_summon_prompt_label.text = "%s invocar boss • +%d● • boss +%d%% HP" % [
			prompt, int(preview.get("bonus_coins", 0)), roundi(float(preview.get("boss_hp_bonus_fraction", 0.0)) * 100.0)]
		_summon_prompt_label.modulate = Color.WHITE

func _spawn_selected_boss() -> void:
	var selected_boss_id := BossCatalog.DEFAULT_BOSS_ID
	var hp_multiplier := 1.0
	var dev := get_node_or_null("/root/DevMode")
	if dev != null:
		selected_boss_id = str(dev.get("selected_boss_id"))
		hp_multiplier = float(dev.get("boss_hp_multiplier"))
	if _mode_id != "normal":
		# Modos especiais sempre enfrentam o boss dono do terreno do
		# segmento (Troca de Boss/manual não se aplica); HP manual segue debug.
		selected_boss_id = str(_terrain_config.get("boss_id", selected_boss_id))
		var manual := float(dev.get("manual_hp_adjustment")) if dev != null else 1.0
		hp_multiplier = float(_terrain_config.get("boss_hp_multiplier", 1.0)) * manual

	_spawned_boss_id = selected_boss_id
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

	# Escala total = terreno/manual (DevMode) × nível da build × invocação.
	var scale := run_manager.boss_level_scale() if run_manager != null else {}
	var total_multiplier := hp_multiplier * float(scale.get("combined_scale", 1.0))
	_boss_scale_breakdown = {
		"base_multiplier": hp_multiplier,
		"level": int(scale.get("level", 1)),
		"expected_level": int(scale.get("expected_level", 1)),
		"level_scale": float(scale.get("level_scale", 1.0)),
		"early_scale": float(scale.get("early_scale", 1.0)),
		"expert_scale": float(scale.get("expert_scale", 1.0)),
		"mode_scale": float(scale.get("mode_scale", 1.0)),
		"total_multiplier": total_multiplier,
		"summon_mode": run_manager.summon_mode if run_manager != null else "",
	}
	if total_multiplier > 0.0 and not is_equal_approx(total_multiplier, 1.0):
		if boss.has_method("apply_health_multiplier"):
			boss.call("apply_health_multiplier", total_multiplier)
		elif "max_hp" in boss and "current_hp" in boss:
			boss.set("max_hp", float(boss.get("max_hp")) * total_multiplier)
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
	boss_state_label.text = initial_state
	_refresh_boss_bars()


func _process(delta: float) -> void:
	if run_manager != null and run_manager.phase in [RunManager.Phase.PREPARATION, RunManager.Phase.TRANSITION, RunManager.Phase.BOSS]:
		_update_run_hud(false)
	if _early_arm_timer > 0.0:
		_early_arm_timer -= delta
	if _transition_timer > 0.0 and not _run_ended:
		_transition_timer -= delta
		if _spawn_ring != null and _spawn_ring.visible:
			var pulse := 1.0 + 0.12 * sin(Time.get_ticks_msec() / 90.0)
			_spawn_ring.scale = Vector3(pulse, 1.0, pulse)
			_spawn_ring.rotation.y += delta * 1.6
		if _transition_timer <= 0.0:
			_activate_boss_after_transition()
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			_advance_banner_queue()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart_encounter"):
		_restart_encounter()
	elif _run_ended and event.is_action_pressed("next_terrain"):
		_go_to_next_terrain()
	elif _run_ended and event.is_action_pressed("interact"):
		_return_to_hub()
	elif event.is_action_pressed("summon_boss"):
		_handle_early_summon_input()


## Invocação antecipada com confirmação: primeiro [B] arma e mostra o custo/
## bônus, segundo [B] em até 4s confirma. Sem acidente de tecla única.
func _handle_early_summon_input() -> void:
	if _run_ended or _level_up_open or run_manager == null:
		return
	if run_manager.phase != RunManager.Phase.PREPARATION:
		return
	var preview := run_manager.early_summon_preview()
	if not bool(preview.get("available", false)):
		_show_banner(
			"Invocação libera em %ds" % int(ceil(float(preview.get("seconds_until_available", 0.0)))),
			Color(1.0, 0.85, 0.45), 1.4, 45, "summon_wait"
		)
		return
	if _early_arm_timer > 0.0:
		_early_arm_timer = 0.0
		if _summon_panel != null:
			_summon_panel.visible = false
		run_manager.request_early_summon()
		return
	_early_arm_timer = EARLY_SUMMON_CONFIRM_SECONDS
	_update_summon_prompt()

func _restart_encounter() -> void:
	_close_level_up_for_end()
	_clear_projectiles()
	if _mode_id != "normal":
		# Reiniciar modo especial = run nova do mesmo modo (Diário mantém
		# a seed do dia). Se o terreno inicial difere, recarrega a cena.
		var dev := get_node_or_null("/root/DevMode")
		var config := _fresh_mode_config(_mode_id)
		if dev != null:
			_mode_session = dev.call("begin_mode_session", _mode_id, config)
			dev.set("manual_hp_adjustment", 1.0)
		var initial_terrain := str(config.get("terrain_id", TerrainCatalog.DEFAULT_TERRAIN_ID))
		if initial_terrain != str(_terrain_config.get("id", "")):
			if dev != null:
				dev.call("select_terrain", initial_terrain, true)
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_tree().reload_current_scene()
			return
		_resolve_meta()
		_segment_config = _compute_segment_config()

	_last_player_hp = -1.0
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
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null:
			audio.call("play_sfx", "boss_phase")
		var polish := get_node_or_null("/root/PolishOverlay")
		if polish != null:
			polish.call("flash", Color(0.85, 0.30, 0.95), 0.24)
			polish.call("shake", 0.48)
		_vibrate("boss_phase")
		var phase2_title := str(_boss_config.get("phase2_hud_title", ""))
		if not phase2_title.is_empty():
			boss_title.text = phase2_title
		boss_title.modulate = Color(1.0, 0.35, 0.65)
		var phase2_banner := str(_boss_config.get("phase2_banner", ""))
		if not phase2_banner.is_empty():
			_show_banner(phase2_banner, Color(1.0, 0.35, 0.65), 2.2, 85, "boss_phase")
	else:
		boss_title.text = str(_boss_config.get("hud_title", _boss_config.get("display_name", "BOSS")))
		boss_title.modulate = Color.WHITE


func _on_boss_health_changed(current_hp: float, max_hp: float) -> void:
	if _last_boss_hp >= 0.0 and current_hp < _last_boss_hp:
		_boss_damage_dealt += _last_boss_hp - current_hp
	_last_boss_hp = current_hp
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
		label.custom_minimum_size = Vector2(112, 0)
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", Color.WHITE)
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(label)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 16)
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
	boss_state_label.text = state_name
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and not _run_ended:
		audio.call("play_sfx", "boss_attack", randf_range(0.88, 1.12))


func _current_credit_reason() -> String:
	var reason := _initial_credit_reason
	var dev := get_node_or_null("/root/DevMode")
	if reason.is_empty() and run_manager != null and not run_manager.dev_taint_reason.is_empty():
		reason = run_manager.dev_taint_reason
	elif reason.is_empty() and dev != null and not str(dev.get("run_taint_reason")).is_empty():
		reason = str(dev.get("run_taint_reason"))
	elif reason.is_empty() and run_manager != null and run_manager.summon_mode == "dev":
		reason = "boss spawnado pelo Modo Dev"
	elif reason.is_empty() and dev != null and not is_equal_approx(float(dev.get("manual_hp_adjustment")), 1.0):
		reason = "ajuste manual de HP do hub (debug)"
	elif reason.is_empty() and (bool(player.get("god_mode")) or bool(player.get("fly_mode"))):
		reason = "god mode/voo ativo"
	return reason


## Boss Rush/Endless: boss intermediário não encerra a run. Acumula
## recompensa/estatísticas, cura parcial e recarrega a cena no próximo
## terreno (build, nível, HP e moedas de fallback são restaurados).
func _advance_mode_segment() -> void:
	_advancing_segment = true
	_run_ended = true
	var reward := run_manager.calculate_reward(true, 0.0)
	var now_msec := Time.get_ticks_msec()
	var segment_duration := maxf(0.0, float(now_msec - _run_started_msec) / 1000.0)
	var segment_boss_seconds := maxf(0.0, float(now_msec - _boss_started_msec) / 1000.0) \
		if _boss_started_msec > 0 else 0.0
	var boss_victories: Dictionary = (_mode_session.get("boss_victories_by_id", {}) as Dictionary).duplicate(true) \
		if _mode_session.get("boss_victories_by_id", {}) is Dictionary else {}
	boss_victories[_spawned_boss_id] = int(boss_victories.get(_spawned_boss_id, 0)) + 1
	var terrain_segments: Dictionary = (_mode_session.get("terrain_segments_by_id", {}) as Dictionary).duplicate(true) \
		if _mode_session.get("terrain_segments_by_id", {}) is Dictionary else {}
	var terrain_id := str(_terrain_config.get("id", ""))
	terrain_segments[terrain_id] = int(terrain_segments.get(terrain_id, 0)) + 1
	var terrain_victories: Dictionary = (_mode_session.get("terrain_victories_by_id", {}) as Dictionary).duplicate(true) \
		if _mode_session.get("terrain_victories_by_id", {}) is Dictionary else {}
	terrain_victories[terrain_id] = int(terrain_victories.get(terrain_id, 0)) + 1
	var heal_fraction := float(_segment_config.get("heal_fraction", 0.25))
	var hp_ratio := clampf(float(player.get("current_hp")) / maxf(1.0, float(player.get("max_hp"))), 0.0, 1.0)
	var health := player.get_node_or_null("Health")
	var updates := {
		"accumulated_coins": int(_mode_session.get("accumulated_coins", 0)) + int(reward.get("total_coins", 0)),
		"bosses_defeated": int(_mode_session.get("bosses_defeated", 0)) + 1,
		"boss_victories_by_id": boss_victories,
		"terrain_segments_by_id": terrain_segments,
		"terrain_victories_by_id": terrain_victories,
		"elapsed_before_segment": float(_mode_session.get("elapsed_before_segment", 0.0)) + segment_duration,
		"preparation_before_segment": float(_mode_session.get("preparation_before_segment", 0.0)) + run_manager.preparation_elapsed_at_boss,
		"boss_seconds_before_segment": float(_mode_session.get("boss_seconds_before_segment", 0.0)) + segment_boss_seconds,
		"damage_taken_before_segment": float(_mode_session.get("damage_taken_before_segment", 0.0)) + _damage_taken,
		"boss_damage_dealt_before_segment": float(_mode_session.get("boss_damage_dealt_before_segment", 0.0)) + _boss_damage_dealt,
		"boss_damage_events_before_segment": int(_mode_session.get("boss_damage_events_before_segment", 0)) + _boss_fight_damage_events,
		"early_summons_before_segment": int(_mode_session.get("early_summons_before_segment", 0)) + (1 if run_manager.summon_mode == "early" else 0),
		"progress": run_manager.export_progress(),
		"build_state": run_build.export_build_state(),
		"hp_ratio": clampf(hp_ratio + heal_fraction, 0.05, 1.0),
		"shield_hp": float(health.get("shield_hp")) if health != null else 0.0,
		"credit_reason": _current_credit_reason(),
		"weapon_id": run_build.weapon_id() if run_build != null else str(_weapon_config.get("id", "bolt")),
		"started_fresh": false,
	}
	if _mode_id == "boss_rush":
		updates["segment_index"] = int(_mode_session.get("segment_index", 0)) + 1
		updates["terrain_id"] = str(GameModeCatalogScript.boss_rush_segment(int(updates["segment_index"])).get("terrain_id", ""))
	else:
		updates["cycle"] = int(_mode_session.get("cycle", 1)) + 1
		updates["terrain_id"] = str(GameModeCatalogScript.endless_cycle(int(updates["cycle"])).get("terrain_id", ""))
	for key in updates:
		_mode_session[key] = updates[key]
	var dev := get_node_or_null("/root/DevMode")
	if dev != null:
		dev.call("update_mode_session", updates)
		dev.call("select_terrain", str(updates["terrain_id"]), true)
		var next_terrain := TerrainCatalog.get_terrain(str(updates["terrain_id"]))
		dev.set("selected_boss_id", str(next_terrain.get("boss_id", "")))
		dev.set("boss_hp_multiplier", float(next_terrain.get("boss_hp_multiplier", 1.0)) * float(dev.get("manual_hp_adjustment")))
	_show_banner(
		"✓ Boss derrotado +%d● • cura %.0f%% • %s" % [
			int(reward.get("total_coins", 0)), heal_fraction * 100.0,
			str(TerrainCatalog.get_terrain(str(updates["terrain_id"])).get("display_name", "")),
		],
		Color(0.45, 0.95, 1.0), 1.6, 100, "segment_advance"
	)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().create_timer(1.6).timeout.connect(func():
		if is_inside_tree():
			get_tree().reload_current_scene()
	)


func _on_boss_defeated() -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "victory")
		audio.call("set_music_context", "hub", TerrainCatalog.get_terrain_index(str(_terrain_config.get("id", ""))))
	_vibrate("victory")
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null:
		polish.call("flash", Color(0.45, 0.95, 1.0), 0.30)
		polish.call("shake", 0.55)
		polish.call("hitstop", 0.07, 0.06)
		if boss != null and is_instance_valid(boss):
			polish.call("burst", boss.global_position + Vector3.UP * 1.5, Color(1.0, 0.85, 0.35), 2.0)
	_close_level_up_for_end()
	_transition_timer = 0.0
	if _spawn_ring != null:
		_spawn_ring.visible = false
	if run_manager != null:
		run_manager.mark_boss_defeated()
	var has_next_segment := _mode_id == "endless" \
		or (_mode_id == "boss_rush" and int(_mode_session.get("segment_index", 0)) < 3)
	if has_next_segment:
		_advance_mode_segment()
		return
	_run_ended = true
	_record_run_result(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_clear_banner_queue()


func _on_player_hp_changed(current_hp: float, max_hp: float) -> void:
	if _last_player_hp >= 0.0 and current_hp < _last_player_hp - 0.001:
		_damage_taken += _last_player_hp - current_hp
		if run_manager != null and run_manager.phase == RunManager.Phase.BOSS:
			_boss_fight_damage_events += 1
		if run_manager != null:
			run_manager.note_player_damaged()
	_last_player_hp = current_hp
	player_hp_bar.max_value = max_hp
	player_hp_bar.value = current_hp


func _on_player_defeated() -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "defeat")
		audio.call("set_music_context", "hub", 0)
	_vibrate("defeat")
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null:
		polish.call("flash", Color(0.75, 0.08, 0.08), 0.42)
		polish.call("shake", 0.70)
	_close_level_up_for_end()
	_transition_timer = 0.0
	if _spawn_ring != null:
		_spawn_ring.visible = false
	if run_manager != null:
		run_manager.mark_player_defeated()
	_run_ended = true
	_record_run_result(false)
	player.set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_clear_banner_queue()


## Monta o resultado estruturado da run, registra no save (moedas uma vez
## por run_id, estatísticas, conclusão) e mostra o resumo.
## - `legitimate` (conclui/desbloqueia terreno): vitória contra o boss dono
##   do terreno. Troca de Boss comprada NÃO conclui pela primeira vez.
## - `credit_eligible` (moedas/estatísticas): run de verdade — sem spawn
##   dev, sem ajuste manual de HP, sem god/fly e com boss do terreno ou
##   troca legítima comprada em terreno concluído.
func _record_run_result(victory: bool) -> void:
	if _result_recorded or run_manager == null:
		_end_dim.visible = true
		_end_panel.visible = true
		return
	_result_recorded = true
	_clear_banner_queue()
	_set_gameplay_hud_visible(false)
	var terrain_id := str(_terrain_config.get("id", ""))
	var terrain_boss_id := str(_terrain_config.get("boss_id", ""))
	# Só o Normal conclui/desbloqueia terreno; modos especiais têm
	# recompensa/recordes próprios e nunca pulam a progressão.
	var legitimate := _mode_id == "normal" and victory and not _spawned_boss_id.is_empty() and _spawned_boss_id == terrain_boss_id
	var meta := get_node_or_null("/root/MetaProgression")
	var swap_boss_id := str(meta.call("get_boss_swap", terrain_id)) if meta != null else ""
	var boss_is_legit := _spawned_boss_id == terrain_boss_id \
		or (_mode_id == "normal" and not swap_boss_id.is_empty() and _spawned_boss_id == swap_boss_id) \
		or _spawned_boss_id.is_empty()
	var dev := get_node_or_null("/root/DevMode")
	var credit_reason := _current_credit_reason()
	if credit_reason.is_empty() and not boss_is_legit:
		credit_reason = "boss manual de debug"
	var credit_eligible := credit_reason.is_empty()
	var boss_hp_fraction := 1.0
	if boss != null and is_instance_valid(boss) and "current_hp" in boss and "max_hp" in boss:
		var max_hp := float(boss.get("max_hp"))
		if max_hp > 0.0:
			boss_hp_fraction = clampf(float(boss.get("current_hp")) / max_hp, 0.0, 1.0)
	if victory:
		boss_hp_fraction = 0.0
	var reward := run_manager.calculate_reward(victory, boss_hp_fraction)
	var fallback_coins := run_build.run_coins if run_build != null else 0
	var accumulated_coins := int(_mode_session.get("accumulated_coins", 0))
	var completion_bonus := 0
	if _mode_id == "boss_rush" and victory:
		completion_bonus = GameModeCatalogScript.BOSS_RUSH_COMPLETION_BONUS
		if _expert_mode:
			completion_bonus = int(round(float(completion_bonus) * 1.5))
	var next_id := TerrainCatalog.get_next_terrain_id(terrain_id)
	var now_msec := Time.get_ticks_msec()
	var duration_seconds := float(_mode_session.get("elapsed_before_segment", 0.0)) + (maxf(0.0, float(now_msec - _run_started_msec) / 1000.0) if _run_started_msec > 0 else 0.0)
	var boss_seconds := float(_mode_session.get("boss_seconds_before_segment", 0.0)) + (maxf(0.0, float(now_msec - _boss_started_msec) / 1000.0) if _boss_started_msec > 0 else 0.0)
	var bosses_defeated := int(_mode_session.get("bosses_defeated", 0))
	if victory and _mode_id in ["normal", "daily", "boss_rush"]:
		bosses_defeated += 1
	var boss_victories: Dictionary = (_mode_session.get("boss_victories_by_id", {}) as Dictionary).duplicate(true) if _mode_session.get("boss_victories_by_id", {}) is Dictionary else {}
	var terrain_segments: Dictionary = (_mode_session.get("terrain_segments_by_id", {}) as Dictionary).duplicate(true) if _mode_session.get("terrain_segments_by_id", {}) is Dictionary else {}
	var terrain_victories: Dictionary = (_mode_session.get("terrain_victories_by_id", {}) as Dictionary).duplicate(true) if _mode_session.get("terrain_victories_by_id", {}) is Dictionary else {}
	if _mode_id in ["boss_rush", "endless"]:
		terrain_segments[terrain_id] = int(terrain_segments.get(terrain_id, 0)) + 1
		if victory and not _spawned_boss_id.is_empty():
			boss_victories[_spawned_boss_id] = int(boss_victories.get(_spawned_boss_id, 0)) + 1
			terrain_victories[terrain_id] = int(terrain_victories.get(terrain_id, 0)) + 1
	var detailed := run_manager.detailed_stats()
	var synergy_ids: Array = []
	var evolution_ids: Array = []
	if run_build != null:
		for synergy in run_build.active_synergies():
			synergy_ids.append(str(synergy.get("id", "")))
		for upgrade_id in run_build.stacks:
			if int(run_build.stacks[upgrade_id]) > 0 and str(upgrade_id).begins_with("evolution_"):
				evolution_ids.append(str(upgrade_id))
	_last_run_result = {
		"run_id": _run_id,
		"victory": victory,
		"legitimate": legitimate and credit_eligible,
		"credit_eligible": credit_eligible,
		"credit_reason": credit_reason,
		"terrain_id": terrain_id,
		"terrain_name": str(_terrain_config.get("display_name", terrain_id)),
		"boss_id": _spawned_boss_id,
		"boss_name": str(_boss_config.get("display_name", _terrain_config.get("boss_label", ""))),
		"boss_swap": _mode_id == "normal" and not swap_boss_id.is_empty() and _spawned_boss_id == swap_boss_id,
		"mode_id": _mode_id,
		"mode_name": GameModeCatalogScript.mode_name(_mode_id),
		"seed": int(_mode_session.get("seed", 0)),
		"mode_date": str(_mode_session.get("date", "")),
		"cycle": int(_mode_session.get("cycle", 1)) if _mode_id == "endless" else 0,
		"segment_index": int(_mode_session.get("segment_index", 0)) if _mode_id == "boss_rush" else 0,
		"bosses_defeated": bosses_defeated,
		"modifier_ids": _modifier_ids.duplicate(),
		"modifier_names": GameModeCatalogScript.modifier_names(_modifier_ids),
		"starting_card_ids": (_mode_session.get("starting_card_ids", []) as Array).duplicate() if _mode_session.get("starting_card_ids", []) is Array else [],
		"score": GameModeCatalogScript.daily_score(victory, run_manager.kills, run_manager.level, duration_seconds) if _mode_id == "daily" else 0,
		"boss_victories_by_id": boss_victories,
		"terrain_segments_by_id": terrain_segments,
		"terrain_victories_by_id": terrain_victories,
		"character_id": str(_character_config.get("id", "tsuba")),
		"character_name": str(_character_config.get("name", "Tsuba")),
		"weapon_id": run_build.weapon_id() if run_build != null else str(_weapon_config.get("id", "bolt")),
		"weapon_name": str((run_build.weapon_config if run_build != null else _weapon_config).get("name", "Bolt Equilibrado")),
		"whip_path": run_build.whip_path if run_build != null else "",
		"expert_mode": _expert_mode,
		"summon_mode": run_manager.summon_mode,
		"early_summon": run_manager.summon_mode == "early" or int(_mode_session.get("early_summons_before_segment", 0)) > 0,
		"preparation_seconds": run_manager.duration_seconds,
		"preparation_elapsed": float(_mode_session.get("preparation_before_segment", 0.0)) + (run_manager.preparation_elapsed_at_boss if run_manager.summon_mode != "" else run_manager.elapsed),
		"preparation_remaining": run_manager.preparation_remaining_at_boss if run_manager.summon_mode != "" else run_manager.time_remaining,
		"level": run_manager.level,
		"kills": run_manager.kills,
		"item_bonus_coins": run_manager.item_bonus_coins,
		"items_collected": run_manager.items_collected,
		"elites_defeated": run_manager.elites_defeated,
		"events_completed": run_manager.events_completed,
		"gems_collected": run_manager.gems_collected,
		"date_iso": Time.get_datetime_string_from_system(),
		"duration_seconds": duration_seconds,
		"boss_seconds": boss_seconds,
		"boss_encountered": _boss_encountered,
		"boss_damage_events": int(_mode_session.get("boss_damage_events_before_segment", 0)) + _boss_fight_damage_events,
		"no_boss_damage": victory and _boss_encountered and int(_mode_session.get("boss_damage_events_before_segment", 0)) + _boss_fight_damage_events == 0,
		"xp_collected": run_manager.total_xp_collected,
		"kills_by_archetype": detailed.get("kills_by_archetype", {}),
		"encounters_by_archetype": detailed.get("encounters_by_archetype", {}),
		"elite_kills_by_modifier": detailed.get("elite_kills_by_modifier", {}),
		"elite_encounters_by_modifier": detailed.get("elite_encounters_by_modifier", {}),
		"items_by_id": detailed.get("items_by_id", {}),
		"events_started_by_type": detailed.get("events_started_by_type", {}),
		"events_completed_by_type": detailed.get("events_completed_by_type", {}),
		"synergy_ids": synergy_ids,
		"evolution_ids": evolution_ids,
		"damage_dealt": float(detailed.get("damage_dealt_to_enemies", 0.0)) + float(_mode_session.get("boss_damage_dealt_before_segment", 0.0)) + _boss_damage_dealt,
		"damage_taken": float(_mode_session.get("damage_taken_before_segment", 0.0)) + _damage_taken,
		"hazard_id": str(_terrain_config.get("hazard_id", "")),
		"hazard_name": str(_terrain_config.get("hazard_name", "")),
		"hazard_seconds": run_manager.hazard_seconds,
		"objectives": run_manager.objective_result_data(),
		"objectives_completed": run_manager.objectives_completed,
		"objective_bonus_coins": run_manager.objective_bonus_coins,
		"build_summary": run_build.summary_text() if run_build != null else "",
		"build_stacks": run_build.stacks.duplicate(true) if run_build != null else {},
		"common_items": run_build.common_items_result() if run_build != null else {},
		"common_items_collected": run_manager.common_items_collected,
		"common_items_by_id": detailed.get("common_items_by_id", {}),
		"common_items_by_source": detailed.get("common_items_by_source", {}),
		"amulets": run_build.amulets_result() if run_build != null else {},
		"amulet_ids": run_build.amulets.duplicate() if run_build != null else [],
		"amulet_offers_by_source": detailed.get("amulet_offers_by_source", {}),
		"boss_scale": _boss_scale_breakdown.duplicate(true),
		"base_coins": int(reward.get("base_coins", 0)),
		"bonus_coins": int(reward.get("bonus_coins", 0)),
		"mode_bonus_coins": int(reward.get("mode_bonus_coins", 0)),
		"accumulated_coins": accumulated_coins,
		"completion_bonus_coins": completion_bonus,
		"expert_bonus_coins": int(reward.get("expert_bonus_coins", 0)),
		"fallback_coins": fallback_coins,
		"total_coins": accumulated_coins + completion_bonus + int(reward.get("total_coins", 0)) + fallback_coins,
		"credited_coins": 0,
		"next_terrain_id": next_id,
		"unlocked_terrain_id": "",
		"unlocked_terrain_name": "",
	}
	var newly_unlocked := ""
	if dev != null and dev.has_method("record_run_result"):
		var outcome: Dictionary = dev.call("record_run_result", _last_run_result)
		newly_unlocked = str(outcome.get("newly_unlocked_terrain_id", ""))
		_last_run_result["credited_coins"] = int(outcome.get("credited_coins", 0))
		_last_run_result["already_credited"] = bool(outcome.get("already_credited", false))
		_last_run_result["achievement_unlocks"] = outcome.get("achievement_unlocks", [])
		_last_run_result["achievement_reward_coins"] = int(outcome.get("achievement_reward_coins", 0))
		_last_run_result["daily_bonus_coins"] = int(outcome.get("daily_bonus_coins", 0))
		_last_run_result["daily_training_repeat"] = bool(outcome.get("daily_training_repeat", false))
		_last_run_result["mode_records"] = outcome.get("mode_records", {})
		if int(outcome.get("daily_bonus_coins", 0)) > 0:
			_last_run_result["total_coins"] = int(_last_run_result.get("total_coins", 0)) + int(outcome.get("daily_bonus_coins", 0))
	if not newly_unlocked.is_empty():
		_last_run_result["unlocked_terrain_id"] = newly_unlocked
		_last_run_result["unlocked_terrain_name"] = str(TerrainCatalog.get_terrain(newly_unlocked).get("display_name", newly_unlocked))
	if dev != null:
		dev.set("last_run_result", _last_run_result.duplicate(true))
		dev.call("clear_mode_session")
	_show_end_summary(victory, legitimate and credit_eligible, newly_unlocked)


func _end_section_label(text: String, color: Color = Color.WHITE, font_size: int = 13) -> Label:
	var label := _hud_label(text, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _show_end_summary(victory: bool, legitimate: bool, newly_unlocked: String) -> void:
	# Modal é a única fonte do resultado: banners/toasts de gameplay somem.
	_clear_banner_queue()
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null and polish.has_method("clear_achievement_toasts"):
		polish.call("clear_achievement_toasts")
	_set_gameplay_hud_visible(false)
	_end_title_label.text = ("VITÓRIA!" if victory else "DERROTA") + (" — " + GameModeCatalogScript.mode_name(_mode_id) if _mode_id != "normal" else "")
	_end_title_label.modulate = Color(0.45, 0.95, 1.0) if victory else Color(1.0, 0.45, 0.4)
	_end_subtitle_label.text = "%s — %s" % [str(_last_run_result.get("terrain_name", "")), str(_last_run_result.get("boss_name", ""))]
	var stat_parts: Array[String] = [
		"Tempo %s" % _format_time(float(_last_run_result.get("duration_seconds", 0.0))),
		"Nível %d" % int(_last_run_result.get("level", 1)),
		"Abates %d" % int(_last_run_result.get("kills", 0)),
	]
	if _mode_id == "boss_rush":
		stat_parts.append("Bosses %d/4" % int(_last_run_result.get("bosses_defeated", 0)))
	elif _mode_id == "endless":
		stat_parts.append("Ciclo %d" % int(_last_run_result.get("cycle", 1)))
	elif _mode_id == "daily":
		stat_parts.append("%d pts" % int(_last_run_result.get("score", 0)))
	_end_stats_label.text = " • ".join(stat_parts)
	var reward_parts: Array[String] = ["base %d" % int(_last_run_result.get("base_coins", 0))]
	var reward_fields := [
		["bonus_coins", "invocação"], ["accumulated_coins", "segmentos"],
		["completion_bonus_coins", "conclusão"], ["mode_bonus_coins", "modificadores"],
		["daily_bonus_coins", "diário"], ["expert_bonus_coins", "expert"],
		["objective_bonus_coins", "objetivos"], ["fallback_coins", "bolsa"],
	]
	for field in reward_fields:
		var amount := int(_last_run_result.get(str(field[0]), 0))
		if amount > 0:
			reward_parts.append("%s +%d" % [str(field[1]), amount])
	_end_reward_label.text = "● +%d moedas  (%s)%s" % [
		int(_last_run_result.get("credited_coins", 0)), " + ".join(reward_parts),
		" • parcial" if not victory and bool(_last_run_result.get("credit_eligible", false)) else "",
	]
	for child in _end_scroll_box.get_children():
		child.queue_free()
	var notes: Array[String] = []
	if _mode_id == "daily":
		notes.append("Seed %d • %s" % [int(_last_run_result.get("seed", 0)), str(_last_run_result.get("mode_date", ""))])
		if not _modifier_ids.is_empty():
			notes.append(GameModeCatalogScript.modifiers_summary(_modifier_ids))
		if int(_last_run_result.get("daily_bonus_coins", 0)) > 0:
			notes.append("Bônus diário resgatado.")
		elif bool(_last_run_result.get("daily_training_repeat", false)):
			notes.append("Treino: bônus diário de hoje já resgatado.")
	if bool(_last_run_result.get("early_summon", false)):
		notes.append("Boss invocado com %s restantes." % _format_time(float(_last_run_result.get("preparation_remaining", 0.0))))
	if bool(_last_run_result.get("expert_mode", false)):
		notes.append("Modo Expert ativo.")
	if bool(_last_run_result.get("boss_swap", false)):
		notes.append("Troca de Boss ativa neste terreno concluído.")
	for note in notes:
		_end_scroll_box.add_child(_end_section_label(note, Color(0.82, 0.92, 1.0), 12))
	var objectives: Array = _last_run_result.get("objectives", [])
	if not objectives.is_empty():
		_end_scroll_box.add_child(_end_section_label("OBJETIVOS", Color(0.72, 0.90, 1.0), 11))
		for objective in objectives:
			if objective is Dictionary:
				var completed := bool(objective.get("completed", false))
				_end_scroll_box.add_child(_end_section_label(
					"%s %s  +%d●" % ["✓" if completed else "○", str(objective.get("label", "Objetivo")), int(objective.get("reward_coins", objective.get("reward", 0)))],
					Color(0.55, 1.0, 0.72) if completed else Color(0.78, 0.84, 0.92), 12))
	var unlocks: Array = _last_run_result.get("achievement_unlocks", [])
	if not unlocks.is_empty():
		_end_scroll_box.add_child(_end_section_label("CONQUISTAS", Color(1.0, 0.88, 0.45), 11))
		for unlock in unlocks:
			if unlock is Dictionary:
				_end_scroll_box.add_child(_end_section_label("★ %s  +%d●%s" % [
					str(unlock.get("name", "")), int(unlock.get("reward_coins", 0)),
					" • título: " + str(unlock.get("title", "")) if not str(unlock.get("title", "")).is_empty() else "",
				], Color(1.0, 0.92, 0.62), 12))
	if run_build != null and not run_build.hud_chips().is_empty():
		_end_scroll_box.add_child(_end_section_label("BUILD", Color(0.72, 0.90, 1.0), 11))
		var chips_flow := HFlowContainer.new()
		chips_flow.add_theme_constant_override("h_separation", 5)
		chips_flow.add_theme_constant_override("v_separation", 5)
		chips_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_end_scroll_box.add_child(chips_flow)
		for chip in run_build.hud_chips():
			var chip_panel := PanelContainer.new()
			var chip_style := StyleBoxFlat.new()
			chip_style.bg_color = Color(0.08, 0.12, 0.20, 0.95)
			chip_style.border_color = Color(0.45, 0.80, 1.0, 0.55)
			chip_style.set_border_width_all(1)
			chip_style.set_corner_radius_all(6)
			chip_style.set_content_margin_all(5.0)
			chip_panel.add_theme_stylebox_override("panel", chip_style)
			chip_panel.add_child(_hud_label(str(chip.get("text", "")), 11))
			chips_flow.add_child(chip_panel)
	var common_items: Dictionary = _last_run_result.get("common_items", {})
	if run_build != null and (int(common_items.get("total_stacks", 0)) > 0
			or int(common_items.get("sales", 0)) > 0
			or int(common_items.get("trades", 0)) > 0):
		_end_scroll_box.add_child(_end_section_label("ITENS COMUNS", Color(0.72, 0.90, 1.0), 11))
		for row in run_build.common_item_inventory("pt"):
			_end_scroll_box.add_child(_end_section_label(
				"%s %s ×%d — %s" % [str(row.get("icon", "◆")), str(row.get("name", "")),
					int(row.get("count", 0)), str(row.get("effect_text", ""))],
				Color(0.88, 0.94, 1.0), 12))
		_end_scroll_box.add_child(_end_section_label(
			"Coletados %d • vendas %d (+%d moedas) • trocas %d • rerolls %d" % [
				int(_last_run_result.get("common_items_collected", 0)),
				int(common_items.get("sales", 0)), int(common_items.get("sale_coins", 0)),
				int(common_items.get("trades", 0)), int(common_items.get("rerolls", 0))],
			Color(0.78, 0.90, 1.0), 12))
	if run_build != null and (not run_build.amulets.is_empty() or run_build.amulet_accepted > 0 or run_build.amulet_refused > 0):
		_end_scroll_box.add_child(_end_section_label("AMULETOS", Color(1.0, 0.84, 0.45), 11))
		for row in run_build.amulet_inventory("pt"):
			_end_scroll_box.add_child(_end_section_label(
				"%s %s — %s Custo: %s" % [str(row.get("icon", "◇")), str(row.get("name", "")),
					str(row.get("benefit", "")), str(row.get("cost", ""))],
				Color(0.94, 0.90, 0.78), 12))
		_end_scroll_box.add_child(_end_section_label(
			"Ofertas %d • aceitos %d • recusados %d • substituídos %d • destruídos %d%s" % [
				run_build.amulet_offers_seen, run_build.amulet_accepted, run_build.amulet_refused,
				run_build.amulet_replaced, run_build.amulet_destroyed,
				" • Última Moeda usada" if run_build.last_coin_used else ""],
			Color(0.82, 0.88, 1.0), 12))
	var meta := get_node_or_null("/root/MetaProgression")
	if meta != null:
		_end_scroll_box.add_child(_end_section_label("Saldo na loja: %d moedas" % int(meta.get("coins")), Color(1.0, 0.88, 0.45), 13))
	if not bool(_last_run_result.get("credit_eligible", false)):
		_end_scroll_box.add_child(_end_section_label("Run de debug (%s): sem moedas nem conclusão." % str(_last_run_result.get("credit_reason", "")), Color(1.0, 0.72, 0.55), 12))
	elif victory and not legitimate and _mode_id == "normal":
		_end_scroll_box.add_child(_end_section_label("Troca de Boss: terreno já concluído, sem desbloqueio novo.", Color(0.82, 0.92, 1.0), 12))
	elif _mode_id != "normal":
		_end_scroll_box.add_child(_end_section_label("Modo especial: não conclui/desbloqueia terreno.", Color(0.82, 0.92, 1.0), 12))
	if not newly_unlocked.is_empty():
		_end_scroll_box.add_child(_end_section_label("Novo terreno desbloqueado: %s!" % str(_last_run_result.get("unlocked_terrain_name", "")), Color(0.55, 1.0, 0.72), 13))
	elif victory and legitimate:
		var next_terrain_id := str(_last_run_result.get("next_terrain_id", ""))
		if not next_terrain_id.is_empty() and not bool(TerrainCatalog.get_terrain(next_terrain_id).get("available", true)):
			_end_scroll_box.add_child(_end_section_label("%s concluída! O próximo terreno ainda está em breve." % str(_last_run_result.get("terrain_name", "")), Color(0.55, 1.0, 0.72), 12))
	var dev := get_node_or_null("/root/DevMode")
	var next_id := str(_last_run_result.get("next_terrain_id", ""))
	var can_advance := false
	if _mode_id == "normal" and victory and not next_id.is_empty() and dev != null:
		can_advance = bool(TerrainCatalog.get_terrain(next_id).get("available", true)) and bool(dev.call("is_terrain_unlocked", next_id))
	_next_terrain_btn.visible = can_advance
	if can_advance:
		_next_terrain_btn.text = "Ir para %s %s" % [str(TerrainCatalog.get_terrain(next_id).get("display_name", next_id)), _prompt("next_terrain")]
	_refresh_control_prompts()
	_end_dim.visible = true
	_end_panel.visible = true
	_restart_btn.focus_neighbor_right = _next_terrain_btn.get_path() if can_advance else _hub_btn.get_path()
	_hub_btn.focus_neighbor_left = _next_terrain_btn.get_path() if can_advance else _restart_btn.get_path()
	if can_advance:
		_next_terrain_btn.focus_neighbor_left = _restart_btn.get_path()
		_next_terrain_btn.focus_neighbor_right = _hub_btn.get_path()
	_restart_btn.call_deferred("grab_focus")

func _prompt(action: String) -> String:
	var im := get_node_or_null("/root/InputManager")
	return str(im.call("prompt", action)) if im != null else "[?]"


func _vibrate(kind: String) -> void:
	var im := get_node_or_null("/root/InputManager")
	if im != null:
		im.call("vibrate", kind)


## Rótulos de controle seguem o último dispositivo/bindings (item 14).
func _refresh_control_prompts() -> void:
	# Controles permanentes saíram do HUD; ficam tutorial/ajuda/pausa.
	# Aqui só os atalhos dinâmicos dos botões do resultado.
	if _restart_btn != null:
		_restart_btn.text = "Repetir run %s" % _prompt("restart_encounter")
	if _hub_btn != null:
		_hub_btn.text = "Voltar ao hub %s" % _prompt("interact")

func _build_perimeter_monoliths() -> void:
	var monolith_mat := StandardMaterial3D.new()
	var theme: Dictionary = _terrain_config.get("theme", {})
	monolith_mat.albedo_color = (theme.get("floor_base", Color(0.16, 0.22, 0.32)) as Color).lightened(0.55)
	monolith_mat.metallic = 0.8
	monolith_mat.roughness = 0.35

	var beacon_mat := StandardMaterial3D.new()
	var beacon_color: Color = theme.get("accent", Color(0.25, 0.72, 1.0))
	beacon_mat.albedo_color = beacon_color
	beacon_mat.emission_enabled = true
	beacon_mat.emission = beacon_color
	beacon_mat.emission_energy_multiplier = 1.5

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
	var theme: Dictionary = _terrain_config.get("theme", {})
	wall_mat.albedo_color = (theme.get("floor_grid", Color(0.22, 0.31, 0.44)) as Color).lightened(0.35)
	wall_mat.metallic = 0.45
	wall_mat.roughness = 0.55

	var platform_mat := StandardMaterial3D.new()
	platform_mat.albedo_color = (theme.get("floor_major", Color(0.26, 0.44, 0.56)) as Color).darkened(0.45)
	platform_mat.metallic = 0.35
	platform_mat.roughness = 0.5

	var cover_mat := StandardMaterial3D.new()
	cover_mat.albedo_color = (theme.get("accent", Color(0.75, 0.42, 0.24)) as Color).lerp(theme.get("floor_base", Color(0.1, 0.12, 0.16)), 0.45).darkened(0.20)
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

	# Item 18: flora segue a paleta do terreno (raiz escura, ponta no acento
	# misturado ao verde) para F2/F3/F4 não parecerem o mesmo gramado.
	var theme: Dictionary = _terrain_config.get("theme", {})
	var accent: Color = theme.get("accent", Color(0.35, 0.85, 0.45))
	var moss: Color = theme.get("moss", Color(0.09, 0.23, 0.15))
	var variant_configs := [
		{
			"name": "ArenaGrass_ShortTurf",
			"mesh": _create_grass_mesh(5, 0.54, 0.12, 0.22, false),
			"root": moss.darkened(0.25),
			"tip": accent.lerp(Color(0.28, 0.74, 0.40), 0.55).darkened(0.30),
			"wind_strength": 0.14,
		},
		{
			"name": "ArenaGrass_TallReed",
			"mesh": _create_grass_mesh(3, 1.18, 0.085, 0.38, false),
			"root": moss.darkened(0.10),
			"tip": accent.lerp(Color(0.52, 0.84, 0.34), 0.50).darkened(0.24),
			"wind_strength": 0.34,
		},
		{
			"name": "ArenaGrass_StarFlora",
			"mesh": _create_grass_mesh(4, 0.78, 0.10, 0.28, false),
			"root": moss.darkened(0.30),
			"tip": accent.lerp(Color(0.24, 0.88, 0.74), 0.45).darkened(0.28),
			"wind_strength": 0.22,
		},
		{
			"name": "ArenaGrass_Wildflower",
			"mesh": _create_grass_mesh(3, 0.88, 0.09, 0.26, true),
			"root": moss.darkened(0.20),
			"tip": accent.lerp(Color(0.34, 0.78, 0.42), 0.60).darkened(0.28),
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

extends Node3D

const BossCatalog := preload("res://bosses/boss_catalog.gd")
const TerrainCatalog := preload("res://arenas/terrain_catalog.gd")
const ShopUIScript := preload("res://core/shop_ui.gd")
const CodexUIScript := preload("res://core/codex_ui.gd")

@onready var player: CharacterBody3D = $Player
@onready var prompt_label: Label = $HUD/PromptLabel
@onready var boss_config_panel: PanelContainer = $HUD/BossConfigPanel
@onready var boss_select: OptionButton = $HUD/BossConfigPanel/VBox/BossOption
@onready var hp_mult_option: OptionButton = $HUD/BossConfigPanel/VBox/HPMultOption

var _active_portal: Dictionary = {}
var _dummy_label: Label3D
var _dummy_total_damage: float = 0.0
var _terrain_buttons: Dictionary = {}
var _terrain_status_label: Label
var _shop_ui: ShopUI
var _codex_ui: CodexUI
var _meta_status_label: Label
var _expert_check: CheckBox


func _ready() -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("set_music_context", "hub", 0)
	_build_portals()
	_build_debug_obstacles()
	_build_target_dummy()
	prompt_label.visible = false
	boss_config_panel.visible = false

	boss_select.clear()
	var selected_boss_id := BossCatalog.DEFAULT_BOSS_ID
	var dev := get_node_or_null("/root/DevMode")
	if dev != null:
		selected_boss_id = str(dev.get("selected_boss_id"))
	var selected_index := 0
	for boss in BossCatalog.get_all():
		var idx := boss_select.item_count
		boss_select.add_item(str(boss.get("display_name", boss.get("id", "Boss"))))
		boss_select.set_item_metadata(idx, str(boss.get("id", BossCatalog.DEFAULT_BOSS_ID)))
		if str(boss.get("id", "")) == selected_boss_id:
			selected_index = idx
	if boss_select.item_count > 0:
		boss_select.select(selected_index)

	hp_mult_option.clear()
	for entry in [
		{"label": "HP: 0.5x (Rápido)", "mult": 0.5},
		{"label": "HP: 1.0x (Padrão)", "mult": 1.0},
		{"label": "HP: 2.0x (Resistente)", "mult": 2.0},
	]:
		var idx := hp_mult_option.item_count
		hp_mult_option.add_item(entry["label"])
		hp_mult_option.set_item_metadata(idx, entry["mult"])
	hp_mult_option.select(1)

	_build_terrain_selection()
	_build_meta_row()
	_shop_ui = ShopUIScript.new() as ShopUI
	$HUD.add_child(_shop_ui)
	_codex_ui = CodexUIScript.new() as CodexUI
	$HUD.add_child(_codex_ui)
	boss_select.item_selected.connect(_on_boss_option_selected)
	if dev != null and dev.has_signal("terrain_state_changed"):
		dev.terrain_state_changed.connect(_refresh_terrain_selection)
	var meta := get_node_or_null("/root/MetaProgression")
	if meta != null and meta.has_signal("meta_changed"):
		meta.meta_changed.connect(_refresh_terrain_selection)
	_refresh_terrain_selection()


func _build_terrain_selection() -> void:
	boss_config_panel.offset_top = -335.0
	boss_config_panel.offset_bottom = 335.0
	var vbox := boss_config_panel.get_node("VBox") as VBoxContainer
	var header := vbox.get_node("Header") as Label
	header.text = "SELECIONAR TERRENO"
	var boss_label := vbox.get_node("BossLabel") as Label
	boss_label.text = "Boss (segue o terreno; troca manual = debug):"

	var terrain_label := Label.new()
	terrain_label.text = "Terreno da run (preparação + boss):"
	vbox.add_child(terrain_label)
	vbox.move_child(terrain_label, 1)

	var cards := HBoxContainer.new()
	cards.name = "TerrainCards"
	cards.add_theme_constant_override("separation", 8)
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(cards)
	vbox.move_child(cards, 2)

	var group := ButtonGroup.new()
	for terrain in TerrainCatalog.get_all():
		var terrain_id := str(terrain.get("id", ""))
		var btn := Button.new()
		btn.name = "TerrainCard_" + terrain_id
		btn.toggle_mode = true
		btn.button_group = group
		btn.custom_minimum_size = Vector2(166, 168)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(_on_terrain_card_pressed.bind(terrain_id))
		cards.add_child(btn)
		_terrain_buttons[terrain_id] = btn

	_terrain_status_label = Label.new()
	_terrain_status_label.name = "TerrainStatus"
	_terrain_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_terrain_status_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_terrain_status_label)
	vbox.move_child(_terrain_status_label, 3)


## Linha de meta-progressão no painel de terrenos: saldo, personagem,
## Modo Expert e botão da loja (fora da run).
func _build_meta_row() -> void:
	var vbox := boss_config_panel.get_node("VBox") as VBoxContainer
	_meta_status_label = Label.new()
	_meta_status_label.name = "MetaStatus"
	_meta_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_meta_status_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_meta_status_label)
	vbox.move_child(_meta_status_label, 4)

	var row := HBoxContainer.new()
	row.name = "MetaRow"
	row.add_theme_constant_override("separation", 12)
	vbox.add_child(row)
	vbox.move_child(row, 5)

	_expert_check = CheckBox.new()
	_expert_check.name = "ExpertCheck"
	_expert_check.text = "Modo Expert (+50% moedas, boss +25% HP)"
	_expert_check.toggled.connect(func(on: bool):
		var meta := get_node_or_null("/root/MetaProgression")
		if meta != null:
			meta.call("set_expert_enabled", on)
		_refresh_terrain_selection()
	)
	row.add_child(_expert_check)

	var shop_btn := Button.new()
	shop_btn.name = "OpenShop"
	shop_btn.text = "Abrir Loja"
	shop_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_btn.pressed.connect(func():
		if _shop_ui != null:
			_shop_ui.open_shop()
	)
	row.add_child(shop_btn)

	var settings_btn := Button.new()
	settings_btn.name = "OpenSettings"
	settings_btn.text = "Configurações [F2]"
	settings_btn.pressed.connect(func():
		var polish := get_node_or_null("/root/PolishOverlay")
		if polish != null:
			polish.call("open_settings", false)
	)
	row.add_child(settings_btn)

	var help_btn := Button.new()
	help_btn.name = "OpenHelp"
	help_btn.text = "Ajuda [H]"
	help_btn.pressed.connect(func():
		var polish := get_node_or_null("/root/PolishOverlay")
		if polish != null:
			polish.call("open_help", false)
	)
	row.add_child(help_btn)

	var codex_row := HBoxContainer.new()
	codex_row.name = "CodexRow"
	codex_row.add_theme_constant_override("separation", 12)
	vbox.add_child(codex_row)
	vbox.move_child(codex_row, 6)
	var codex_btn := Button.new()
	codex_btn.name = "OpenCodex"
	codex_btn.text = "★ Códice / Conquistas / Estatísticas"
	codex_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	codex_btn.pressed.connect(func():
		if _codex_ui != null:
			_codex_ui.open("achievements")
	)
	codex_row.add_child(codex_btn)


func _refresh_meta_row() -> void:
	var meta := get_node_or_null("/root/MetaProgression")
	if meta == null or _meta_status_label == null:
		return
	var character: Dictionary = meta.call("get_selected_character")
	var dev := get_node_or_null("/root/DevMode")
	var terrain_id := str(dev.get("selected_terrain_id")) if dev != null else ""
	var swap_id := str(meta.call("get_boss_swap", terrain_id))
	var selected_title := str(meta.get("selected_title"))
	_meta_status_label.text = "Saldo: %d moedas  •  Personagem: %s%s  •  Conquistas: %d%s" % [
		int(meta.get("coins")),
		str(character.get("name", "")),
		" [%s]" % selected_title if not selected_title.is_empty() else "",
		int(meta.call("unlocked_achievement_count")),
		"  •  Troca de Boss ativa: %s" % str(BossCatalog.get_boss(swap_id).get("display_name", swap_id)) if not swap_id.is_empty() else "",
	]
	if _expert_check != null:
		_expert_check.disabled = not bool(meta.call("expert_unlocked"))
		_expert_check.text = "Modo Expert (+50% moedas, boss +25% HP)" if bool(meta.call("expert_unlocked")) else "Modo Expert (comprar na loja)"
		_expert_check.set_pressed_no_signal(bool(meta.get("expert_enabled")))


func _refresh_terrain_selection() -> void:
	var dev := get_node_or_null("/root/DevMode")
	var selected_id := TerrainCatalog.DEFAULT_TERRAIN_ID
	if dev != null:
		selected_id = str(dev.get("selected_terrain_id"))
	for terrain in TerrainCatalog.get_all():
		var terrain_id := str(terrain.get("id", ""))
		var btn := _terrain_buttons.get(terrain_id) as Button
		if btn == null:
			continue
		var available := bool(terrain.get("available", true))
		var unlocked := dev != null and bool(dev.call("is_terrain_unlocked", terrain_id))
		var completed := dev != null and dev.has_method("is_terrain_completed") and bool(dev.call("is_terrain_completed", terrain_id))
		var status := ""
		if not available:
			status = "EM BREVE"
			if completed:
				status = "EM BREVE\n(anterior concluído)"
		elif completed and terrain_id == selected_id:
			status = "CONCLUÍDO ✓\nSELECIONADO"
		elif completed:
			status = "CONCLUÍDO ✓"
		elif not unlocked:
			var requires := str(terrain.get("unlock_requires", ""))
			var requires_name := str(TerrainCatalog.get_terrain(requires).get("display_name", requires))
			status = "BLOQUEADO\nConclua %s" % requires_name
		elif terrain_id == selected_id:
			status = "SELECIONADO"
		else:
			status = "Desbloqueado"
		btn.text = "%s\n%s\nPreparação: %s\nBoss: %s\n%s\n◆ %s\n%s" % [
			str(terrain.get("display_name", terrain_id)),
			str(terrain.get("identity_name", "")),
			TerrainCatalog.format_duration(int(terrain.get("duration_seconds", 0))),
			str(terrain.get("boss_label", "")),
			str(terrain.get("difficulty_label", "")),
			str(terrain.get("hazard_name", "")),
			status,
		]
		btn.set_pressed_no_signal(terrain_id == selected_id)
		var accent: Color = terrain.get("theme", {}).get("accent", Color.WHITE)
		btn.modulate = Color.WHITE if (available and unlocked) else Color(0.55, 0.55, 0.6)
		btn.add_theme_color_override("font_pressed_color", accent.lightened(0.35))
	var selected := TerrainCatalog.get_terrain(selected_id)
	if _terrain_status_label != null:
		var completed_count := 0
		if dev != null:
			completed_count = (dev.get("completed_terrain_ids") as Array).size()
		_terrain_status_label.text = "%s — %s\n%s\n◆ %s: %s\nObjetivos opcionais: %s\nTerrenos concluídos: %d" % [
			str(selected.get("display_name", selected_id)),
			str(selected.get("identity_name", "")),
			str(selected.get("description", "")),
			str(selected.get("hazard_name", "")),
			str(selected.get("hazard_description", "")),
			TerrainCatalog.secondary_objective_summary(selected),
			completed_count,
		]
	_sync_boss_option_to_dev()
	_refresh_meta_row()


func _sync_boss_option_to_dev() -> void:
	var dev := get_node_or_null("/root/DevMode")
	if dev == null:
		return
	var boss_id := str(dev.get("selected_boss_id"))
	for i in range(boss_select.item_count):
		if str(boss_select.get_item_metadata(i)) == boss_id:
			boss_select.select(i)
			return


func _on_terrain_card_pressed(terrain_id: String) -> void:
	var dev := get_node_or_null("/root/DevMode")
	var terrain := TerrainCatalog.get_terrain(terrain_id)
	if dev == null:
		return
	if bool(dev.call("select_terrain", terrain_id)):
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null:
			audio.call("play_sfx", "choice")
		hp_mult_option.select(1)
		_refresh_terrain_selection()
		return
	# Seleção recusada: explica e restaura o cartão do terreno atual.
	_refresh_terrain_selection()
	if not bool(terrain.get("available", true)):
		_terrain_status_label.text = "%s ainda está em breve: o boss deste terreno não existe ainda." % str(terrain.get("display_name", terrain_id))
	else:
		var requires := str(terrain.get("unlock_requires", ""))
		var requires_name := str(TerrainCatalog.get_terrain(requires).get("display_name", requires))
		_terrain_status_label.text = "%s está bloqueado. Derrote o boss de %s para desbloquear (ou use o Modo Dev F1 para testar)." % [
			str(terrain.get("display_name", terrain_id)), requires_name,
		]


func _on_boss_option_selected(index: int) -> void:
	# Troca de boss: com o item da loja comprado e o terreno concluído, a
	# escolha é legítima e persiste (recompensa normal, sem desbloquear
	# terreno novo). Sem isso, é override de debug: não credita/conclui.
	var dev := get_node_or_null("/root/DevMode")
	if dev == null:
		return
	var boss_id := str(boss_select.get_item_metadata(index))
	dev.set("selected_boss_id", boss_id)
	var terrain_id := str(dev.get("selected_terrain_id"))
	var terrain := TerrainCatalog.get_terrain(terrain_id)
	var meta := get_node_or_null("/root/MetaProgression")
	var swap_legit := meta != null and bool(meta.call("boss_swap_unlocked")) \
		and bool(meta.call("is_terrain_completed", terrain_id))
	if swap_legit:
		meta.call("set_boss_swap", terrain_id, boss_id if boss_id != str(terrain.get("boss_id", "")) else "")
		if boss_id != str(terrain.get("boss_id", "")):
			_terrain_status_label.text = "Troca de Boss ativa: %s em %s (terreno concluído; recompensa normal)." % [
				str(BossCatalog.get_boss(boss_id).get("display_name", boss_id)),
				str(terrain.get("display_name", "")),
			]
		_refresh_meta_row()
	elif boss_id != str(terrain.get("boss_id", "")):
		_terrain_status_label.text = "Boss manual (debug): %s. O terreno continua %s. Run não credita moedas nem conclui." % [
			str(BossCatalog.get_boss(boss_id).get("display_name", boss_id)),
			str(terrain.get("display_name", "")),
		]


func _unhandled_input(event: InputEvent) -> void:
	if _codex_ui != null and _codex_ui.visible:
		if event.is_action_pressed("ui_cancel"):
			_codex_ui.close()
			get_viewport().set_input_as_handled()
		return
	if _shop_ui != null and _shop_ui.visible:
		if event.is_action_pressed("ui_cancel"):
			_shop_ui.close_shop()
			get_viewport().set_input_as_handled()
		return
	if boss_config_panel.visible:
		if event.is_action_pressed("ui_cancel"):
			_close_boss_config()
			get_viewport().set_input_as_handled()
		return

	if not _active_portal.is_empty() and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_activate_portal(_active_portal)


func _activate_portal(portal: Dictionary) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "ui_click")
	if portal.get("opens_boss_config", false):
		_refresh_terrain_selection()
		boss_config_panel.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_focus_terrain_panel.call_deferred()
	else:
		var target_scene: String = portal["scene"]
		get_tree().change_scene_to_file(target_scene)


func _close_boss_config() -> void:
	boss_config_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_enter_boss_arena_pressed() -> void:
	var boss_id := str(boss_select.get_selected_metadata())
	var hp_mult := float(hp_mult_option.get_selected_metadata())
	var dev := get_node_or_null("/root/DevMode")
	if dev != null:
		var terrain := TerrainCatalog.get_terrain(str(dev.get("selected_terrain_id")))
		dev.set("selected_boss_id", boss_id)
		# Multiplicador final = dificuldade do terreno x ajuste manual do hub.
		# Ajuste manual != 1.0 é debug: a run não credita moedas/conclui.
		dev.set("manual_hp_adjustment", hp_mult)
		dev.set("boss_hp_multiplier", float(terrain.get("boss_hp_multiplier", 1.0)) * hp_mult)
	boss_config_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().change_scene_to_file("res://arenas/boss_arena.tscn")


func _on_cancel_boss_config_pressed() -> void:
	_close_boss_config()


func _build_portals() -> void:
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.18, 0.22, 0.3)
	frame_mat.metallic = 0.85
	frame_mat.roughness = 0.3

	var portals := [
		{
			"name": "Portal_BossArena",
			"pos": Vector3(-12.0, 0.0, -24.0),
			"title": "PORTA: TERRENOS\n[Selecionar Terreno & Entrar]",
			"color": Color(0.95, 0.22, 0.28),
			"scene": "res://arenas/boss_arena.tscn",
			"opens_boss_config": true,
		},
		{
			"name": "Portal_NaturalPlains",
			"pos": Vector3(0.0, 0.0, -24.0),
			"title": "PORTA: PLANÍCIE NATURAL\n[Teste Visual de Terreno]",
			"color": Color(0.28, 0.88, 0.48),
			"scene": "res://arenas/natural_plains.tscn",
			"opens_boss_config": false,
		},
		{
			"name": "Portal_SimpleArena",
			"pos": Vector3(12.0, 0.0, -24.0),
			"title": "PORTA: ARENA INICIAL\n[Protótipo Básico]",
			"color": Color(0.28, 0.78, 1.0),
			"scene": "res://arenas/arena.tscn",
			"opens_boss_config": false,
		},
	]

	var container := Node3D.new()
	container.name = "Portals"
	add_child(container)

	for p in portals:
		_create_portal_gate(p, frame_mat, container)


func _create_portal_gate(cfg: Dictionary, frame_mat: Material, parent: Node3D) -> void:
	var gate := Node3D.new()
	gate.name = cfg["name"]
	gate.position = cfg["pos"]
	parent.add_child(gate)

	# Door frame pillars and lintel
	_create_solid_box("LeftPillar", Vector3(-2.3, 2.7, 0.0), Vector3(0.7, 5.4, 0.9), frame_mat, gate)
	_create_solid_box("RightPillar", Vector3(2.3, 2.7, 0.0), Vector3(0.7, 5.4, 0.9), frame_mat, gate)
	_create_solid_box("TopLintel", Vector3(0.0, 5.5, 0.0), Vector3(5.3, 0.7, 1.0), frame_mat, gate)

	# Glowing portal energy plane
	var portal_mat := StandardMaterial3D.new()
	var col: Color = cfg["color"]
	portal_mat.albedo_color = Color(col.r, col.g, col.b, 0.55)
	portal_mat.emission_enabled = true
	portal_mat.emission = col
	portal_mat.emission_energy_multiplier = 2.4
	portal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	portal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var screen := MeshInstance3D.new()
	var quad := BoxMesh.new()
	quad.size = Vector3(3.9, 5.0, 0.14)
	screen.mesh = quad
	screen.position = Vector3(0.0, 2.6, 0.0)
	screen.material_override = portal_mat
	gate.add_child(screen)

	var lbl := Label3D.new()
	lbl.text = cfg["title"]
	lbl.position = Vector3(0.0, 6.7, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 42
	lbl.modulate = col.lightened(0.35)
	gate.add_child(lbl)

	var area := Area3D.new()
	area.name = "TriggerArea"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.2, 4.8, 3.0)
	shape.shape = box
	shape.position = Vector3(0.0, 2.4, 0.5)
	area.add_child(shape)

	area.body_entered.connect(func(body: Node3D):
		if body.is_in_group("player"):
			_active_portal = cfg
			var im := get_node_or_null("/root/InputManager")
			prompt_label.text = "Pressione %s — %s" % [
			str(im.call("prompt", "interact")) if im != null else "[E]",
				cfg["title"].replace("\n", " ")]
			prompt_label.visible = true
	)
	area.body_exited.connect(func(body: Node3D):
		if body.is_in_group("player") and _active_portal == cfg:
			_active_portal = {}
			prompt_label.visible = false
	)
	gate.add_child(area)


func _build_debug_obstacles() -> void:
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.22, 0.31, 0.44)
	wall_mat.metallic = 0.45
	wall_mat.roughness = 0.55

	var platform_mat := StandardMaterial3D.new()
	platform_mat.albedo_color = Color(0.26, 0.52, 0.64)
	platform_mat.metallic = 0.3
	platform_mat.roughness = 0.5

	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = Color(0.82, 0.52, 0.24)
	accent_mat.roughness = 0.6

	var container := Node3D.new()
	container.name = "DebugObstacles"
	add_child(container)

	var specs := [
		# Corredor de Wall Jump à esquerda
		{"name": "WallJump_L", "pos": Vector3(-22.0, 5.5, 4.0), "size": Vector3(1.4, 11.0, 10.0), "mat": wall_mat},
		{"name": "WallJump_R", "pos": Vector3(-16.2, 5.5, 4.0), "size": Vector3(1.4, 11.0, 10.0), "mat": wall_mat},
		# Degraus e plataformas à direita
		{"name": "Step_1", "pos": Vector3(16.0, 0.75, 4.0), "size": Vector3(3.6, 1.5, 3.6), "mat": platform_mat},
		{"name": "Step_2", "pos": Vector3(20.0, 1.6, 4.0), "size": Vector3(3.6, 3.2, 3.6), "mat": platform_mat},
		{"name": "Step_3", "pos": Vector3(24.0, 2.5, 4.0), "size": Vector3(3.6, 5.0, 3.6), "mat": platform_mat},
		{"name": "HighDeck", "pos": Vector3(24.0, 3.5, 11.5), "size": Vector3(7.0, 7.0, 7.0), "mat": wall_mat},
		# Obstáculos baixos para pulo e cobertura
		{"name": "LowBarrier_A", "pos": Vector3(-6.0, 0.85, 12.0), "size": Vector3(5.0, 1.7, 1.2), "mat": accent_mat},
		{"name": "LowBarrier_B", "pos": Vector3(6.0, 1.2, 12.0), "size": Vector3(5.0, 2.4, 1.2), "mat": accent_mat},
	]
	for spec in specs:
		_create_solid_box(spec["name"], spec["pos"], spec["size"], spec["mat"], container)

	# Rampa inclinada para testar subida em declive
	var ramp := _create_solid_box("TestRamp", Vector3(16.0, 1.2, 12.0), Vector3(4.0, 0.6, 9.0), platform_mat, container)
	ramp.rotation.x = 0.28


func _build_target_dummy() -> void:
	var dummy := StaticBody3D.new()
	dummy.name = "TargetDummy"
	dummy.position = Vector3(-10.0, 1.4, -8.0)
	add_child(dummy)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.32, 0.25)
	mat.metallic = 0.5
	mat.roughness = 0.35

	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.65
	cyl.bottom_radius = 0.8
	cyl.height = 2.8
	mesh.mesh = cyl
	mesh.material_override = mat
	dummy.add_child(mesh)

	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.8
	shape.height = 2.8
	col.shape = shape
	dummy.add_child(col)

	var hurt := Area3D.new()
	hurt.name = "Hurtbox"
	hurt.add_to_group("boss_hurtbox")
	hurt.set_meta("boss_ref", self)
	hurt.set_meta("segment_node", dummy)
	var hcol := CollisionShape3D.new()
	var hshape := CylinderShape3D.new()
	hshape.radius = 0.95
	hshape.height = 2.9
	hcol.shape = hshape
	hurt.add_child(hcol)
	dummy.add_child(hurt)

	_dummy_label = Label3D.new()
	_dummy_label.text = "ALVO DE TESTE\nDano: 0"
	_dummy_label.position = Vector3(0.0, 2.2, 0.0)
	_dummy_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_dummy_label.font_size = 36
	dummy.add_child(_dummy_label)


func take_damage(amount: float, _hit_pos: Vector3 = Vector3.ZERO, _seg: Node3D = null) -> void:
	_dummy_total_damage += amount
	if _dummy_label != null:
		_dummy_label.text = "ALVO DE TESTE\nÚltimo: %.0f | Total: %.0f" % [amount, _dummy_total_damage]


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
	return body


## Foco inicial do painel de terrenos para navegação por gamepad/teclado.
func _focus_terrain_panel() -> void:
	if not boss_config_panel.visible:
		return
	var dev := get_node_or_null("/root/DevMode")
	var selected := str(dev.get("selected_terrain_id")) if dev != null else ""
	var btn: Button = _terrain_buttons.get(selected)
	if btn == null or btn.disabled:
		for terrain_id in _terrain_buttons:
			var candidate := _terrain_buttons[terrain_id] as Button
			if candidate != null and not candidate.disabled:
				btn = candidate
				break
	if btn != null:
		btn.grab_focus()

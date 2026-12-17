extends Node3D

const BossCatalog := preload("res://bosses/boss_catalog.gd")

@onready var player: CharacterBody3D = $Player
@onready var prompt_label: Label = $HUD/PromptLabel
@onready var boss_config_panel: PanelContainer = $HUD/BossConfigPanel
@onready var boss_select: OptionButton = $HUD/BossConfigPanel/VBox/BossOption
@onready var hp_mult_option: OptionButton = $HUD/BossConfigPanel/VBox/HPMultOption

var _active_portal: Dictionary = {}
var _dummy_label: Label3D
var _dummy_total_damage: float = 0.0


func _ready() -> void:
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


func _unhandled_input(event: InputEvent) -> void:
	if boss_config_panel.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_close_boss_config()
			get_viewport().set_input_as_handled()
		return

	if not _active_portal.is_empty() and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_activate_portal(_active_portal)


func _activate_portal(portal: Dictionary) -> void:
	if portal.get("opens_boss_config", false):
		boss_config_panel.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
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
		dev.set("selected_boss_id", boss_id)
		dev.set("boss_hp_multiplier", hp_mult)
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
			"title": "PORTA: BOSS ARENA\n[Configurar Boss & Entrar]",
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
			prompt_label.text = "Pressione [E] — " + cfg["title"].replace("\n", " ")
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

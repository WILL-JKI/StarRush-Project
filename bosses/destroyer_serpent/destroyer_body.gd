extends Node3D
## Visual procedural do Destroyer: materiais, segmentos, hurtboxes,
## telegraph/laser e flash de hit. A lógica de batalha fica no controlador
## e nos componentes de movimento/ataques; aqui só construção e apresentação.

var segments: Array[Node3D] = []
var segment_cores: Array[Array] = []
var segment_armor: Array[Array] = [] # [{mesh, mat}] por segmento (flash de hit)
var telegraph_ring: MeshInstance3D
var laser_root: Node3D
var laser_aim_mesh: MeshInstance3D
var laser_outer_mesh: MeshInstance3D
var laser_core_mesh: MeshInstance3D
var laser_impact_ring: MeshInstance3D
var laser_aim_mat: StandardMaterial3D

var _boss: Node3D
var _flash_timers: Dictionary = {}
var _armor_dark_mat: StandardMaterial3D
var _armor_trim_mat: StandardMaterial3D
var _core_mat: Material
var _hit_flash_mat: StandardMaterial3D
var _fire_flash_mat: StandardMaterial3D
var _telegraph_mat: StandardMaterial3D
var _laser_fire_mat: StandardMaterial3D
var _laser_core_mat: StandardMaterial3D
var _segments_root: Node3D


func setup(boss: Node3D) -> void:
	_boss = boss


func build() -> void:
	_init_materials()
	_build_telegraph_ring()
	_build_laser_visuals()
	_build_serpent()
	apply_phase_visuals(1)


func reset_visuals() -> void:
	_flash_timers.clear()
	hide_telegraphs()
	for cores in segment_cores:
		for core_mesh in cores:
			(core_mesh as MeshInstance3D).material_override = null
	for armor in segment_armor:
		for entry in armor:
			(entry["mesh"] as MeshInstance3D).material_override = entry["mat"]
	for seg in segments:
		seg.visible = true
		seg.scale = Vector3.ONE
	apply_phase_visuals(1)


func set_segment_scale(value: float) -> void:
	for seg in segments:
		seg.scale = Vector3.ONE * value


## kind "hit": branco quente em núcleos E armadura (acertei).
## kind "fire": âmbar só nos núcleos (segmento disparou/laser).
func flash_segment(idx: int, duration: float, kind: String = "hit") -> void:
	if idx < 0 or idx >= segment_cores.size():
		return
	_flash_timers[idx] = duration
	var mat := _fire_flash_mat if kind == "fire" else _hit_flash_mat
	for core_mesh in segment_cores[idx]:
		(core_mesh as MeshInstance3D).material_override = mat
	if kind != "fire" and idx < segment_armor.size():
		for entry in segment_armor[idx]:
			(entry["mesh"] as MeshInstance3D).material_override = _hit_flash_mat


func update_flash_timers(delta: float) -> void:
	if _flash_timers.is_empty():
		return
	var finished: Array[int] = []
	for idx in _flash_timers.keys():
		_flash_timers[idx] -= delta
		if _flash_timers[idx] <= 0.0:
			finished.append(idx)
	for idx in finished:
		_flash_timers.erase(idx)
		for core_mesh in segment_cores[idx]:
			(core_mesh as MeshInstance3D).material_override = null
		if idx < segment_armor.size():
			for entry in segment_armor[idx]:
				(entry["mesh"] as MeshInstance3D).material_override = entry["mat"]


func pulse_core_material() -> void:
	var hp_ratio: float = _boss.current_hp / maxf(1.0, _boss.max_hp)
	var pulse_speed := (8.5 if _boss.phase >= 2 else 4.5) if hp_ratio > 0.45 else 11.0
	var strength := (4.8 if _boss.phase >= 2 else 3.2) if hp_ratio > 0.45 else 5.5
	if _core_mat is ShaderMaterial:
		var sm := _core_mat as ShaderMaterial
		sm.set_shader_parameter("pulse_speed", pulse_speed)
		sm.set_shader_parameter("emission_strength", strength)
	elif _core_mat is StandardMaterial3D:
		(_core_mat as StandardMaterial3D).emission_energy_multiplier = 2.8 + 1.1 * sin(Time.get_ticks_msec() * 0.001 * pulse_speed)


func apply_phase_visuals(phase: int) -> void:
	if _core_mat is ShaderMaterial:
		var sm := _core_mat as ShaderMaterial
		if phase >= 2:
			sm.set_shader_parameter("core_color", Color(1.0, 0.12, 0.48, 1.0))
			sm.set_shader_parameter("rim_color", Color(1.0, 0.85, 0.35, 1.0))
		else:
			sm.set_shader_parameter("core_color", Color(1.0, 0.22, 0.12, 1.0))
			sm.set_shader_parameter("rim_color", Color(1.0, 0.72, 0.25, 1.0))
	elif _core_mat is StandardMaterial3D:
		var std := _core_mat as StandardMaterial3D
		std.emission = Color(1.0, 0.12, 0.48) if phase >= 2 else Color(1.0, 0.15, 0.08)


func _init_materials() -> void:
	_armor_dark_mat = StandardMaterial3D.new()
	_armor_dark_mat.albedo_color = Color(0.20, 0.23, 0.30)
	_armor_dark_mat.metallic = 0.92
	_armor_dark_mat.roughness = 0.28

	_armor_trim_mat = StandardMaterial3D.new()
	_armor_trim_mat.albedo_color = Color(0.44, 0.49, 0.57)
	_armor_trim_mat.metallic = 0.88
	_armor_trim_mat.roughness = 0.34

	var core_shader := load("res://bosses/destroyer_serpent/shaders/boss_core.gdshader") as Shader
	if core_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = core_shader
		_core_mat = sm
	else:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = Color(0.95, 0.18, 0.12)
		fallback.emission_enabled = true
		fallback.emission = Color(1.0, 0.15, 0.08)
		fallback.emission_energy_multiplier = 3.2
		fallback.roughness = 0.2
		_core_mat = fallback

	_hit_flash_mat = StandardMaterial3D.new()
	_hit_flash_mat.albedo_color = Color(1.0, 0.92, 0.7)
	_hit_flash_mat.emission_enabled = true
	_hit_flash_mat.emission = Color(1.0, 0.85, 0.5)
	_hit_flash_mat.emission_energy_multiplier = 6.0

	_fire_flash_mat = StandardMaterial3D.new()
	_fire_flash_mat.albedo_color = Color(1.0, 0.62, 0.15)
	_fire_flash_mat.emission_enabled = true
	_fire_flash_mat.emission = Color(1.0, 0.5, 0.08)
	_fire_flash_mat.emission_energy_multiplier = 5.0

	_telegraph_mat = StandardMaterial3D.new()
	_telegraph_mat.albedo_color = Color(1.0, 0.15, 0.1, 0.8)
	_telegraph_mat.emission_enabled = true
	_telegraph_mat.emission = Color(1.0, 0.18, 0.1)
	_telegraph_mat.emission_energy_multiplier = 2.8
	_telegraph_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	laser_aim_mat = StandardMaterial3D.new()
	laser_aim_mat.albedo_color = Color(1.0, 0.28, 0.12, 0.75)
	laser_aim_mat.emission_enabled = true
	laser_aim_mat.emission = Color(1.0, 0.25, 0.1)
	laser_aim_mat.emission_energy_multiplier = 3.5
	laser_aim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	laser_aim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_laser_fire_mat = StandardMaterial3D.new()
	_laser_fire_mat.albedo_color = Color(1.0, 0.18, 0.22, 0.65)
	_laser_fire_mat.emission_enabled = true
	_laser_fire_mat.emission = Color(1.0, 0.15, 0.25)
	_laser_fire_mat.emission_energy_multiplier = 4.8
	_laser_fire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_laser_core_mat = StandardMaterial3D.new()
	_laser_core_mat.albedo_color = Color(1.0, 0.96, 0.92)
	_laser_core_mat.emission_enabled = true
	_laser_core_mat.emission = Color(1.0, 0.9, 0.82)
	_laser_core_mat.emission_energy_multiplier = 6.5
	_laser_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _build_telegraph_ring() -> void:
	telegraph_ring = MeshInstance3D.new()
	telegraph_ring.name = "TelegraphRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 3.2
	ring_mesh.outer_radius = 4.2
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 8
	telegraph_ring.mesh = ring_mesh
	telegraph_ring.material_override = _telegraph_mat
	telegraph_ring.visible = false
	add_child(telegraph_ring)


func _build_laser_visuals() -> void:
	laser_root = Node3D.new()
	laser_root.name = "LaserBeam"
	laser_root.visible = false
	add_child(laser_root)

	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 14

	laser_aim_mesh = _add_mesh(laser_root, cyl, Vector3.ZERO, laser_aim_mat)
	laser_aim_mesh.rotation.x = PI * 0.5

	laser_outer_mesh = _add_mesh(laser_root, cyl, Vector3.ZERO, _laser_fire_mat)
	laser_outer_mesh.rotation.x = PI * 0.5

	laser_core_mesh = _add_mesh(laser_root, cyl, Vector3.ZERO, _laser_core_mat)
	laser_core_mesh.rotation.x = PI * 0.5

	laser_impact_ring = MeshInstance3D.new()
	laser_impact_ring.name = "TelegraphLaserImpactRing"
	var impact_mesh := TorusMesh.new()
	impact_mesh.inner_radius = 1.2
	impact_mesh.outer_radius = 1.9
	impact_mesh.rings = 24
	impact_mesh.ring_segments = 8
	laser_impact_ring.mesh = impact_mesh
	laser_impact_ring.material_override = _telegraph_mat
	laser_impact_ring.visible = false
	add_child(laser_impact_ring)


func _build_serpent() -> void:
	_segments_root = Node3D.new()
	_segments_root.name = "Segments"
	add_child(_segments_root)

	segments.clear()
	segment_cores.clear()
	segment_armor.clear()

	for i in range(_boss.segment_count):
		var seg: Node3D
		var cores: Array = []
		if i == 0:
			seg = _create_head_segment(cores)
		elif i == _boss.segment_count - 1:
			seg = _create_tail_segment(cores)
		else:
			seg = _create_body_segment(i, cores)
		_attach_hurtbox(seg, _boss.body_radius * (1.35 if i == 0 else 1.15))
		_segments_root.add_child(seg)
		segments.append(seg)
		segment_cores.append(cores)
		var armor: Array = []
		for child in seg.get_children():
			var mi := child as MeshInstance3D
			if mi != null and mi.material_override in [_armor_dark_mat, _armor_trim_mat]:
				armor.append({"mesh": mi, "mat": mi.material_override})
		segment_armor.append(armor)


func _create_head_segment(cores: Array) -> Node3D:
	var head := Node3D.new()
	head.name = "Head"

	# Main armored skull (-Z is forward)
	_add_box(head, Vector3(2.9, 2.1, 3.4), Vector3.ZERO, _armor_dark_mat)
	# Upper ridge armor
	_add_box(head, Vector3(1.9, 0.75, 2.8), Vector3(0.0, 1.25, 0.15), _armor_trim_mat)
	# Front tapered snout
	var snout := _add_mesh(head, PrismMesh.new(), Vector3(0.0, -0.1, -2.4), _armor_trim_mat)
	(snout.mesh as PrismMesh).size = Vector3(2.3, 1.6, 1.8)
	snout.rotation = Vector3(-PI * 0.5, 0.0, 0.0)

	# Mechanical mandibles
	for side in [-1.0, 1.0]:
		var jaw := _add_box(head, Vector3(0.52, 0.65, 2.6), Vector3(side * 1.35, -0.25, -2.5), _armor_trim_mat)
		jaw.rotation.y = side * -0.28

		# Glowing red optic sensors
		var eye := _add_sphere(head, 0.4, Vector3(side * 1.22, 0.48, -1.3), _core_mat)
		cores.append(eye)

	var head_light := OmniLight3D.new()
	head_light.light_color = Color(1.0, 0.2, 0.12)
	head_light.light_energy = 2.2
	head_light.omni_range = 12.0
	head_light.position = Vector3(0.0, 0.5, -1.8)
	head.add_child(head_light)

	return head


func _create_body_segment(index: int, cores: Array) -> Node3D:
	var seg := Node3D.new()
	seg.name = "Segment_%02d" % index

	var cyl := CylinderMesh.new()
	cyl.top_radius = _boss.body_radius
	cyl.bottom_radius = _boss.body_radius
	cyl.height = 1.45
	cyl.radial_segments = 12
	var body_mesh := _add_mesh(seg, cyl, Vector3.ZERO, _armor_dark_mat)
	body_mesh.rotation.x = PI * 0.5

	var ring := TorusMesh.new()
	ring.inner_radius = _boss.body_radius * 0.88
	ring.outer_radius = _boss.body_radius * 1.24
	ring.rings = 16
	ring.ring_segments = 6
	var ring_mesh := _add_mesh(seg, ring, Vector3.ZERO, _armor_trim_mat)
	ring_mesh.rotation.x = PI * 0.5

	# Dorsal spine plate
	_add_box(seg, Vector3(0.32, 0.65, 1.0), Vector3(0.0, _boss.body_radius + 0.25, 0.0), _armor_trim_mat)

	# Side glowing Destroyer cores
	for side in [-1.0, 1.0]:
		var core := _add_sphere(seg, 0.34, Vector3(side * (_boss.body_radius + 0.14), 0.0, 0.0), _core_mat)
		cores.append(core)

	return seg


func _create_tail_segment(cores: Array) -> Node3D:
	var tail := Node3D.new()
	tail.name = "Tail"

	var cone := CylinderMesh.new()
	cone.top_radius = _boss.body_radius * 0.9
	cone.bottom_radius = 0.12
	cone.height = 2.8
	cone.radial_segments = 12
	var cone_mesh := _add_mesh(tail, cone, Vector3(0.0, 0.0, 0.6), _armor_dark_mat)
	cone_mesh.rotation.x = PI * 0.5

	var tip := _add_sphere(tail, 0.28, Vector3(0.0, 0.0, 2.05), _core_mat)
	cores.append(tip)

	return tail


func _attach_hurtbox(seg: Node3D, radius: float) -> void:
	var area := Area3D.new()
	area.name = "Hurtbox"
	area.add_to_group("boss_hurtbox")
	area.set_meta("boss_ref", _boss)
	area.set_meta("segment_node", seg)

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	col.shape = shape
	area.add_child(col)

	area.body_entered.connect(_on_segment_body_entered)
	seg.add_child(area)


func _on_segment_body_entered(body: Node3D) -> void:
	if _boss.is_defeated():
		return
	if body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(_boss.contact_damage, body.global_position)


func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _add_box(parent: Node3D, box_size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = box_size
	return _add_mesh(parent, box, pos, mat)


func _add_sphere(parent: Node3D, radius: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 10
	sphere.rings = 6
	return _add_mesh(parent, sphere, pos, mat)


func update_ground_ring(center: Vector3, base_scale: float, pulse_rate: float, state_timer: float) -> void:
	telegraph_ring.visible = true
	telegraph_ring.global_position = Vector3(center.x, 0.06, center.z)
	var pulse: float = _boss.size_scale * base_scale * (1.0 + 0.18 * sin(state_timer * pulse_rate))
	telegraph_ring.scale = Vector3(pulse, 1.0, pulse)


func update_laser_meshes(origin: Vector3, target: Vector3, aim_only: bool, beam_radius: float, state_timer: float) -> void:
	var delta := target - origin
	var dist := maxf(0.1, delta.length())

	laser_root.visible = true
	laser_root.global_position = origin
	_safe_look_at(laser_root, target)

	laser_aim_mesh.visible = aim_only
	laser_outer_mesh.visible = not aim_only
	laser_core_mesh.visible = not aim_only

	if aim_only:
		laser_aim_mesh.position = Vector3(0.0, 0.0, -dist * 0.5)
		laser_aim_mesh.scale = Vector3(beam_radius, dist, beam_radius)
		var blink := 0.45 + 0.55 * absf(sin(state_timer * 18.0))
		laser_aim_mat.albedo_color.a = blink
	else:
		laser_outer_mesh.position = Vector3(0.0, 0.0, -dist * 0.5)
		laser_outer_mesh.scale = Vector3(beam_radius, dist, beam_radius)
		laser_core_mesh.position = Vector3(0.0, 0.0, -dist * 0.5)
		laser_core_mesh.scale = Vector3(beam_radius * 0.45, dist, beam_radius * 0.45)

	laser_impact_ring.visible = true
	laser_impact_ring.global_position = Vector3(target.x, 0.08, target.z)
	var impact_scale: float = (0.55 if aim_only else 1.25) * _boss.size_scale
	laser_impact_ring.scale = Vector3(impact_scale, 1.0, impact_scale)


func hide_telegraphs() -> void:
	if telegraph_ring != null:
		telegraph_ring.visible = false
	if laser_root != null:
		laser_root.visible = false
	if laser_impact_ring != null:
		laser_impact_ring.visible = false


func _safe_look_at(node: Node3D, target_pos: Vector3) -> void:
	var to_target := target_pos - node.global_position
	if to_target.length_squared() < 0.0001:
		return
	var dir := to_target.normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	node.look_at(target_pos, up)

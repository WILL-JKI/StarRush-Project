extends Node3D
class_name VesperVisual
## Visual procedural separável de Vesper, a Tecelã do Eclipse.
##
## Mariposa-aranha celestial flutuante: asas âmbar/violeta com olhos de
## eclipse, coroa de agulhas, pernas longas e núcleo luminoso. A lógica da
## batalha fica em vesper_weaver.gd; aqui ficam corpo, hurtbox e estados
## visuais (núcleo exposto, eclipse, derrota) para troca futura de modelo.

var _boss: Node
var _body_root: Node3D
var _wing_left: Node3D
var _wing_right: Node3D
var _legs: Array[Node3D] = []
var _core: MeshInstance3D
var _core_mat: StandardMaterial3D
var _core_ring: MeshInstance3D
var _flash_shell: MeshInstance3D
var _hurtbox: Area3D
var _hurt_shape: CollisionShape3D
var _time: float = 0.0
var _flash_timer: float = 0.0
var _core_exposed: bool = false
var _eclipse: bool = false
var _defeated: bool = false
var _hover_height: float = 4.35


func setup(boss: Node) -> void:
	_boss = boss
	_build_visual()
	_build_hurtbox()


func set_active(active: bool) -> void:
	if _hurtbox != null:
		_hurtbox.set_deferred("monitoring", active)
		_hurtbox.set_deferred("monitorable", active)
	if _hurt_shape != null:
		_hurt_shape.set_deferred("disabled", not active)


func set_core_exposed(exposed: bool) -> void:
	_core_exposed = exposed
	_update_core_material()


func is_core_exposed() -> bool:
	return _core_exposed


func set_eclipse(active: bool) -> void:
	_eclipse = active
	_update_core_material()


func set_hover_height(value: float) -> void:
	_hover_height = value


func flash_hit() -> void:
	_flash_timer = 0.11
	if _flash_shell != null:
		_flash_shell.visible = true


func set_defeated(value: bool) -> void:
	_defeated = value
	if _body_root != null:
		_body_root.rotation.z = 0.38 if value else 0.0
		_body_root.position.y = 1.15 if value else _hover_height
	set_active(not value)


func reset_visual() -> void:
	_defeated = false
	_core_exposed = false
	_eclipse = false
	_hover_height = 4.35
	_flash_timer = 0.0
	if _flash_shell != null:
		_flash_shell.visible = false
	if _body_root != null:
		_body_root.rotation = Vector3.ZERO
		_body_root.position.y = _hover_height
	_update_core_material()
	set_active(true)


func face_toward(world_target: Vector3, delta: float, turn_speed: float = 3.4) -> void:
	var to_target := world_target - global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.001:
		return
	rotation.y = rotate_toward(rotation.y, atan2(to_target.x, to_target.z), turn_speed * delta)


func core_global_position() -> Vector3:
	if _core != null:
		return _core.global_position
	return global_position + Vector3(0.0, _hover_height, 0.0)


func _process(delta: float) -> void:
	_time += delta
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _flash_shell != null:
			_flash_shell.visible = false
	if _body_root == null:
		return
	if not _defeated:
		_body_root.position.y = _hover_height + sin(_time * 2.1) * 0.24
		_body_root.rotation.x = sin(_time * 1.7) * 0.045
	var flap_speed := 7.5 if _eclipse else 5.2
	var flap := sin(_time * flap_speed) * (0.20 if not _defeated else 0.03)
	if _wing_left != null:
		_wing_left.rotation.z = 0.18 + flap
	if _wing_right != null:
		_wing_right.rotation.z = -0.18 - flap
	for i in range(_legs.size()):
		var leg := _legs[i]
		if is_instance_valid(leg):
			leg.rotation.x = sin(_time * 3.1 + float(i) * 1.37) * 0.10
	if _core != null:
		var base := 1.28 if _core_exposed else 1.0
		var pulse := base * (1.0 + sin(_time * (6.0 if _core_exposed else 3.0)) * 0.08)
		_core.scale = Vector3.ONE * pulse
	if _core_ring != null:
		_core_ring.rotation.z += delta * (2.6 if _core_exposed else 1.1)
		_core_ring.rotation.y += delta * 0.7


func _update_core_material() -> void:
	if _core_mat == null:
		return
	if _core_exposed:
		_core_mat.albedo_color = Color(1.0, 0.86, 0.30)
		_core_mat.emission = Color(1.0, 0.62, 0.08)
		_core_mat.emission_energy_multiplier = 3.4
	elif _eclipse:
		_core_mat.albedo_color = Color(0.72, 0.42, 1.0)
		_core_mat.emission = Color(0.48, 0.16, 0.95)
		_core_mat.emission_energy_multiplier = 2.5
	else:
		_core_mat.albedo_color = Color(1.0, 0.72, 0.28)
		_core_mat.emission = Color(0.95, 0.45, 0.08)
		_core_mat.emission_energy_multiplier = 2.0


func _build_hurtbox() -> void:
	_hurtbox = Area3D.new()
	_hurtbox.name = "Hurtbox"
	_hurtbox.add_to_group("boss_hurtbox")
	_hurtbox.set_meta("boss_ref", _boss)
	_hurtbox.set_meta("segment_node", self)
	_hurt_shape = CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 2.45
	_hurt_shape.shape = sphere
	_hurt_shape.position = Vector3(0.0, 4.35, 0.0)
	_hurtbox.add_child(_hurt_shape)
	add_child(_hurtbox)


func _build_visual() -> void:
	_body_root = Node3D.new()
	_body_root.name = "Body"
	_body_root.position.y = _hover_height
	add_child(_body_root)

	var violet := _mat(Color(0.25, 0.12, 0.42), 0.34, Color(0.28, 0.08, 0.55), 0.55)
	var violet_dark := _mat(Color(0.10, 0.05, 0.20), 0.42, Color(0.12, 0.03, 0.28), 0.35)
	var amber := _mat(Color(0.98, 0.58, 0.16), 0.28, Color(0.95, 0.42, 0.05), 0.9)
	var amber_pale := _mat(Color(1.0, 0.82, 0.42, 0.88), 0.24, Color(1.0, 0.58, 0.12), 0.75)
	var wing_mat := _mat(Color(0.48, 0.22, 0.72, 0.72), 0.22, Color(0.42, 0.12, 0.80), 0.65)
	var wing_edge := _mat(Color(0.96, 0.62, 0.18, 0.92), 0.24, Color(0.95, 0.45, 0.05), 0.9)
	var pale := _mat(Color(0.96, 0.88, 0.72), 0.36)
	var dark := _mat(Color(0.035, 0.02, 0.07), 0.25)
	_core_mat = _mat(Color(1.0, 0.72, 0.28), 0.16, Color(0.95, 0.45, 0.08), 2.0)

	# Abdômen e tórax segmentados, como aranha suspensa por fios invisíveis.
	_add_sphere(_body_root, violet, Vector3(0.0, 0.15, -1.15), Vector3(1.45, 1.30, 1.85))
	_add_sphere(_body_root, violet_dark, Vector3(0.0, 0.28, 0.55), Vector3(1.05, 0.95, 1.10))
	_add_sphere(_body_root, pale, Vector3(0.0, 0.78, 1.42), Vector3(0.72, 0.66, 0.62))
	# Faixas âmbar no abdômen.
	for i in range(3):
		var band := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 1.08 - float(i) * 0.12
		torus.outer_radius = 1.24 - float(i) * 0.12
		torus.rings = 28
		torus.ring_segments = 6
		band.mesh = torus
		band.material_override = amber
		band.position = Vector3(0.0, 0.18, -0.55 - float(i) * 0.62)
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body_root.add_child(band)

	# Olhos múltiplos: dois grandes âmbar e quatro menores violeta.
	for side in [-1.0, 1.0]:
		_add_sphere(_body_root, amber_pale, Vector3(side * 0.34, 0.92, 1.96), Vector3(0.22, 0.28, 0.12))
		_add_sphere(_body_root, dark, Vector3(side * 0.34, 0.90, 2.08), Vector3(0.09, 0.15, 0.05))
		_add_sphere(_body_root, violet, Vector3(side * 0.66, 0.72, 1.82), Vector3(0.13, 0.16, 0.08))
		_add_sphere(_body_root, violet, Vector3(side * 0.16, 1.22, 1.86), Vector3(0.11, 0.13, 0.07))
	# Presas/agullhas bucais.
	for side in [-1.0, 1.0]:
		var fang := _add_cone(_body_root, pale, Vector3(side * 0.34, 0.28, 1.92), 0.13, 0.85)
		fang.rotation.x = PI * 0.82
		fang.rotation.z = side * 0.22

	# Coroa de agulhas atrás da cabeça.
	for i in range(7):
		var t := float(i) / 6.0
		var angle := lerpf(-1.15, 1.15, t)
		var needle := _add_cone(_body_root, amber, Vector3(sin(angle) * 0.95, 1.55 + cos(angle) * 0.28, 1.10), 0.09, 1.25)
		needle.rotation.z = -angle * 0.72
		needle.rotation.x = -0.28

	# Núcleo de eclipse no peito, cercado por anel.
	_core = _add_sphere(_body_root, _core_mat, Vector3(0.0, 0.05, 1.28), Vector3.ONE)
	_core.scale = Vector3.ONE
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.62
	core_mesh.height = 1.24
	core_mesh.radial_segments = 24
	core_mesh.rings = 12
	_core.mesh = core_mesh
	_core_ring = MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.78
	ring_mesh.outer_radius = 0.92
	ring_mesh.rings = 36
	ring_mesh.ring_segments = 7
	_core_ring.mesh = ring_mesh
	_core_ring.material_override = amber
	_core_ring.position = Vector3(0.0, 0.05, 1.30)
	_core_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body_root.add_child(_core_ring)

	_wing_left = _build_wing(-1.0, wing_mat, wing_edge, amber_pale, dark)
	_wing_right = _build_wing(1.0, wing_mat, wing_edge, amber_pale, dark)
	_build_legs(violet_dark, amber)

	_flash_shell = _add_sphere(_body_root, _mat(Color(1, 1, 1, 0.38), 0.2, Color.WHITE, 1.0), Vector3(0.0, 0.25, -0.15), Vector3(1.75, 1.55, 2.45))
	_flash_shell.visible = false
	_update_core_material()


func _build_wing(side: float, wing_mat: Material, edge_mat: Material, eye_mat: Material, dark_mat: Material) -> Node3D:
	var wing := Node3D.new()
	wing.name = "WingLeft" if side < 0.0 else "WingRight"
	wing.position = Vector3(side * 0.72, 0.72, -0.15)
	wing.rotation.z = side * -0.18
	_body_root.add_child(wing)
	# Duas lâminas translúcidas por asa.
	var upper := _add_sphere(wing, wing_mat, Vector3(side * 2.55, 0.55, -0.25), Vector3(2.75, 1.35, 0.16))
	upper.rotation.z = side * 0.28
	var lower := _add_sphere(wing, wing_mat, Vector3(side * 2.15, -0.72, -0.72), Vector3(2.15, 0.95, 0.14))
	lower.rotation.z = side * -0.34
	# Borda luminosa simplificada com esferas alongadas.
	var edge := _add_sphere(wing, edge_mat, Vector3(side * 4.55, 1.18, -0.22), Vector3(0.72, 0.16, 0.12))
	edge.rotation.z = side * 0.55
	# Olho de eclipse: disco âmbar com centro escuro.
	_add_sphere(wing, eye_mat, Vector3(side * 3.05, 0.72, 0.02), Vector3(0.72, 0.72, 0.10))
	_add_sphere(wing, dark_mat, Vector3(side * 3.05, 0.72, 0.13), Vector3(0.42, 0.42, 0.06))
	_add_sphere(wing, eye_mat, Vector3(side * 2.45, -0.78, -0.48), Vector3(0.42, 0.42, 0.08))
	_add_sphere(wing, dark_mat, Vector3(side * 2.45, -0.78, -0.38), Vector3(0.24, 0.24, 0.05))
	return wing


func _build_legs(leg_mat: Material, joint_mat: Material) -> void:
	for side in [-1.0, 1.0]:
		for i in range(4):
			var leg := Node3D.new()
			leg.name = "Leg"
			leg.position = Vector3(side * 0.82, -0.18, 0.72 - float(i) * 0.62)
			_body_root.add_child(leg)
			_legs.append(leg)
			var upper := _add_cylinder_between(leg, leg_mat, Vector3.ZERO, Vector3(side * 1.75, 0.72 - float(i) * 0.10, -0.25 + float(i) * 0.10), 0.11)
			upper.name = "UpperLeg"
			_add_sphere(leg, joint_mat, Vector3(side * 1.75, 0.72 - float(i) * 0.10, -0.25 + float(i) * 0.10), Vector3.ONE * 0.19)
			var lower := _add_cylinder_between(leg, leg_mat, Vector3(side * 1.75, 0.72 - float(i) * 0.10, -0.25 + float(i) * 0.10), Vector3(side * 2.65, -2.35, -0.55 + float(i) * 0.28), 0.085)
			lower.name = "LowerLeg"
			var claw := _add_cone(leg, joint_mat, Vector3(side * 2.72, -2.62, -0.55 + float(i) * 0.28), 0.11, 0.55)
			claw.rotation.x = PI


func _add_sphere(parent: Node3D, mat: Material, pos: Vector3, radii: Vector3) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 22
	mesh.rings = 11
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.scale = radii
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


func _add_cone(parent: Node3D, mat: Material, pos: Vector3, radius: float, height: float) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.001
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


func _add_cylinder_between(parent: Node3D, mat: Material, from_pos: Vector3, to_pos: Vector3, radius: float) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = from_pos.distance_to(to_pos)
	mesh.radial_segments = 8
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = (from_pos + to_pos) * 0.5
	var direction := (to_pos - from_pos).normalized()
	if absf(direction.dot(Vector3.UP)) < 0.98:
		inst.transform.basis = Basis.looking_at(direction, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


func _mat(color: Color, roughness: float, emission: Color = Color.BLACK, energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	if color.a < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = energy
	return mat

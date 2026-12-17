extends Node3D
class_name SlimeKingVisual
## Visual procedural separável do Rei Geleia.
##
## A lógica da batalha fica em slime_king.gd. Este nó constrói o corpo
## gelatinoso translúcido, coroa, olhos, núcleo, hurtbox grande (alvo fácil)
## e o squash/stretch, para o modelo poder ser trocado depois sem reescrever
## a máquina de estados.

var _boss: Node
var _body_root: Node3D
var _crown: Node3D
var _core: MeshInstance3D
var _flash_shell: MeshInstance3D
var _hurtbox: Area3D
var _hurt_shape: CollisionShape3D
var _flash_timer: float = 0.0
var _gel_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _gem_mat: StandardMaterial3D
var _time: float = 0.0
var _squash: float = 1.0
var _target_squash: float = 1.0
var _base_scale: float = 1.0
var _defeated: bool = false


func setup(boss: Node) -> void:
	_boss = boss
	_build_visual()
	_build_hurtbox()


func set_active(active: bool) -> void:
	if _hurtbox != null:
		_hurtbox.monitoring = active
		_hurtbox.monitorable = active
	if _hurt_shape != null:
		_hurt_shape.disabled = not active


func set_base_scale(value: float) -> void:
	_base_scale = value


## Fase final legível (item 18): gel/núcleo/gema mais quentes e coroa
## inclinada — não é só "menor". Reset restaura os valores originais.
func set_phase_two() -> void:
	if _gel_mat != null:
		_gel_mat.emission = Color(0.35, 0.85, 0.10)
		_gel_mat.emission_energy_multiplier = 0.70
	if _core_mat != null:
		_core_mat.emission = Color(1.0, 0.72, 0.15)
		_core_mat.emission_energy_multiplier = 2.6
	if _gem_mat != null:
		_gem_mat.emission_energy_multiplier = 2.6
	if _crown != null:
		_crown.rotation.z = -0.28


func set_squash(value: float) -> void:
	_target_squash = clampf(value, 0.45, 1.45)


func flash_hit() -> void:
	_flash_timer = 0.12
	if _flash_shell != null:
		_flash_shell.visible = true


func set_defeated(value: bool) -> void:
	_defeated = value
	if value:
		set_squash(0.42)
		if _crown != null:
			_crown.rotation.z = 0.55
			_crown.position.x = 0.9
	else:
		if _crown != null:
			_crown.rotation = Vector3.ZERO
			_crown.position.x = 0.0


func reset_visual() -> void:
	_defeated = false
	_base_scale = 1.0
	_squash = 1.0
	_target_squash = 1.0
	_flash_timer = 0.0
	if _gel_mat != null:
		_gel_mat.emission = Color(0.04, 0.58, 0.20)
		_gel_mat.emission_energy_multiplier = 0.30
	if _core_mat != null:
		_core_mat.emission = Color(0.45, 0.95, 0.20)
		_core_mat.emission_energy_multiplier = 1.5
	if _gem_mat != null:
		_gem_mat.emission_energy_multiplier = 1.4
	if _flash_shell != null:
		_flash_shell.visible = false
	set_defeated(false)
	set_active(true)
	_apply_squash()


func face_toward(world_target: Vector3, delta: float, turn_speed: float = 5.0) -> void:
	var to_target := world_target - global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.001:
		return
	rotation.y = rotate_toward(rotation.y, atan2(to_target.x, to_target.z), turn_speed * delta)


func _process(delta: float) -> void:
	_time += delta
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _flash_shell != null:
			_flash_shell.visible = false
	_squash = lerpf(_squash, _target_squash, minf(1.0, delta * 12.0))
	_apply_squash()
	if _core != null and not _defeated:
		var pulse := 1.0 + sin(_time * 3.2) * 0.07
		_core.scale = Vector3.ONE * pulse


func _apply_squash() -> void:
	if _body_root == null:
		return
	var idle := 1.0 + sin(_time * 2.6) * 0.018
	var y := _squash * idle
	var xz := clampf(2.0 - _squash, 0.72, 1.42)
	_body_root.scale = Vector3(xz, y, xz) * _base_scale


func _build_hurtbox() -> void:
	_hurtbox = Area3D.new()
	_hurtbox.name = "Hurtbox"
	_hurtbox.add_to_group("boss_hurtbox")
	_hurtbox.set_meta("boss_ref", _boss)
	_hurtbox.set_meta("segment_node", self)
	_hurt_shape = CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	# Alvo deliberadamente grande: é o boss de entrada da Floresta 1.
	sphere.radius = 3.35
	_hurt_shape.shape = sphere
	_hurt_shape.position = Vector3(0.0, 2.35, 0.0)
	_hurtbox.add_child(_hurt_shape)
	add_child(_hurtbox)


func _build_visual() -> void:
	_body_root = Node3D.new()
	_body_root.name = "Body"
	add_child(_body_root)

	var gel := StandardMaterial3D.new()
	_gel_mat = gel
	gel.albedo_color = Color(0.02, 0.62, 0.22, 0.94)
	gel.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gel.roughness = 0.16
	gel.metallic = 0.0
	gel.emission_enabled = true
	gel.emission = Color(0.04, 0.58, 0.20)
	gel.emission_energy_multiplier = 0.30
	gel.cull_mode = BaseMaterial3D.CULL_DISABLED

	var gel_dark := _mat(Color(0.08, 0.58, 0.25, 0.88), 0.25, Color(0.04, 0.45, 0.18), 0.25)
	var gold := _mat(Color(1.0, 0.76, 0.20), 0.28, Color(0.95, 0.58, 0.08), 0.45)
	gold.metallic = 0.72
	var white := _mat(Color(0.98, 0.99, 0.96), 0.32)
	var dark := _mat(Color(0.03, 0.07, 0.05), 0.28)
	var cheek := _mat(Color(1.0, 0.48, 0.58, 0.72), 0.4, Color(0.9, 0.25, 0.38), 0.25)
	var core_mat := _mat(Color(0.72, 1.0, 0.42), 0.2, Color(0.45, 0.95, 0.20), 1.5)
	_core_mat = core_mat
	var gem := _mat(Color(0.95, 0.18, 0.32), 0.18, Color(0.95, 0.08, 0.24), 1.4)
	_gem_mat = gem

	# Corpo principal e base achatada, como uma geleia pousada no chão.
	_add_sphere(gel, Vector3(0, 2.35, 0), Vector3(3.45, 2.55, 3.45))
	_add_sphere(gel_dark, Vector3(0, 0.72, 0), Vector3(3.65, 1.05, 3.65))
	# Núcleo interno visível através do corpo translúcido.
	_core = _add_sphere(core_mat, Vector3(0, 2.05, 0.35), Vector3(1.05, 0.92, 1.05))
	# Bolhas internas.
	_add_sphere(white, Vector3(-1.55, 3.15, 1.95), Vector3(0.34, 0.26, 0.18))
	_add_sphere(white, Vector3(1.85, 1.55, 2.35), Vector3(0.24, 0.20, 0.14))
	_add_sphere(gel_dark, Vector3(2.15, 3.35, 1.15), Vector3(0.42, 0.34, 0.30))
	_add_sphere(gel_dark, Vector3(-2.35, 1.35, 1.65), Vector3(0.36, 0.30, 0.26))

	# Olhos simples e bem legíveis na frente (+Z local).
	for side in [-1.0, 1.0]:
		_add_sphere(white, Vector3(side * 1.08, 2.95, 3.02), Vector3(0.52, 0.62, 0.28))
		_add_sphere(dark, Vector3(side * 1.08, 2.90, 3.30), Vector3(0.24, 0.32, 0.14))
		_add_sphere(white, Vector3(side * 0.98, 3.08, 3.43), Vector3(0.09, 0.11, 0.05))
		_add_sphere(cheek, Vector3(side * 2.05, 2.15, 2.82), Vector3(0.52, 0.30, 0.16))
	# Boca pequena em arco.
	var mouth := MeshInstance3D.new()
	var mouth_mesh := TorusMesh.new()
	mouth_mesh.inner_radius = 0.42
	mouth_mesh.outer_radius = 0.56
	mouth_mesh.rings = 24
	mouth_mesh.ring_segments = 6
	mouth.mesh = mouth_mesh
	mouth.material_override = dark
	mouth.position = Vector3(0, 2.28, 3.28)
	mouth.rotation.x = PI * 0.5
	mouth.scale = Vector3(1.0, 0.62, 1.0)
	mouth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body_root.add_child(mouth)

	# Coroa dourada: aro, pontas e gema frontal.
	_crown = Node3D.new()
	_crown.name = "Crown"
	_crown.position = Vector3(0, 4.72, 0)
	_crown.rotation.z = -0.06
	_body_root.add_child(_crown)
	var band := MeshInstance3D.new()
	var band_mesh := CylinderMesh.new()
	band_mesh.top_radius = 1.28
	band_mesh.bottom_radius = 1.42
	band_mesh.height = 0.62
	band_mesh.radial_segments = 24
	band.mesh = band_mesh
	band.material_override = gold
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crown.add_child(band)
	for i in range(6):
		var angle := TAU * float(i) / 6.0
		var spike := MeshInstance3D.new()
		var spike_mesh := CylinderMesh.new()
		spike_mesh.top_radius = 0.0
		spike_mesh.bottom_radius = 0.34
		spike_mesh.height = 1.05
		spike_mesh.radial_segments = 8
		spike.mesh = spike_mesh
		spike.material_override = gold
		spike.position = Vector3(sin(angle) * 1.18, 0.72, cos(angle) * 1.18)
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_crown.add_child(spike)
		var orb := MeshInstance3D.new()
		var orb_mesh := SphereMesh.new()
		orb_mesh.radius = 0.18
		orb_mesh.height = 0.36
		orb_mesh.radial_segments = 10
		orb_mesh.rings = 5
		orb.mesh = orb_mesh
		orb.material_override = gold
		orb.position = Vector3(sin(angle) * 1.18, 1.30, cos(angle) * 1.18)
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_crown.add_child(orb)
	_add_sphere_to(_crown, gem, Vector3(0, 0.02, 1.42), Vector3(0.30, 0.38, 0.18))

	_flash_shell = _add_sphere(_mat(Color(1, 1, 1, 0.42), 0.2, Color.WHITE, 1.0), Vector3(0, 2.35, 0), Vector3(3.62, 2.72, 3.62))
	_flash_shell.visible = false


func _add_sphere(mat: Material, pos: Vector3, radii: Vector3) -> MeshInstance3D:
	return _add_sphere_to(_body_root, mat, pos, radii)


func _add_sphere_to(parent: Node3D, mat: Material, pos: Vector3, radii: Vector3) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.scale = radii
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


func _mat(color: Color, roughness: float, emission: Color = Color.BLACK, energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	if color.a < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = energy
	return mat

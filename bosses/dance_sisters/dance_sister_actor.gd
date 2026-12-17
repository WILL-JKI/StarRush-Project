extends Node3D
class_name DanceSisterActor
## Ator visual procedural de uma irmã.
##
## A lógica da batalha fica em dance_sisters.gd. Este nó concentra apenas a
## construção do modelo temporário, poses procedurais, hurtbox e feedback de
## hit, para que o visual possa ser substituído por um modelo importado depois
## sem reescrever a máquina de estados do boss.

var sister_name: String = "Irmã"
var is_active: bool = false
var contact_enabled: bool = false

var _boss: Node
var _accent := Color(0.2, 0.9, 0.75)
var _secondary := Color(0.95, 0.78, 0.35)
var _pose: String = "idle"
var _time: float = 0.0
var _flash_timer: float = 0.0
var _spin_velocity: float = 0.0

var _visual: Node3D
var _torso: Node3D
var _head: Node3D
var _cloak: MeshInstance3D
var _blade_arm: Node3D
var _off_arm: Node3D
var _skirt: MeshInstance3D
var _hurtbox: Area3D
var _hurt_shape: CollisionShape3D
var _materials: Array[StandardMaterial3D] = []
var _base_albedos: Array[Color] = []
var _base_emissions: Array[Color] = []
var _base_emission_energies: Array[float] = []


func setup(boss: Node, display_name: String, accent: Color, secondary: Color) -> void:
	_boss = boss
	sister_name = display_name
	_accent = accent
	_secondary = secondary
	name = display_name
	_build_visual()
	_visual.scale = Vector3.ONE * 1.18
	_build_hurtbox()
	set_active(false)


func set_active(active: bool) -> void:
	is_active = active
	contact_enabled = active
	if _hurtbox != null:
		_hurtbox.monitoring = active
		_hurtbox.monitorable = active
	if _hurt_shape != null:
		_hurt_shape.disabled = not active


func set_pose(pose: String) -> void:
	_pose = pose
	if pose == "lunge" or pose == "spin":
		_spin_velocity = 10.0
	elif pose == "bow":
		_spin_velocity = 0.0


func get_pose() -> String:
	return _pose


func flash_hit() -> void:
	_flash_timer = 0.12
	_apply_flash(1.0)


func face_toward(world_target: Vector3, delta: float, turn_speed: float = 10.0) -> void:
	var flat_target := Vector3(world_target.x, global_position.y, world_target.z)
	var to_target := flat_target - global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.001:
		return
	var target_yaw := atan2(to_target.x, to_target.z)
	rotation.y = rotate_toward(rotation.y, target_yaw, turn_speed * delta)


func face_direction(direction: Vector3) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() > 0.001:
		rotation.y = atan2(flat.x, flat.z)


func blade_tip_global() -> Vector3:
	if _blade_arm == null:
		return global_position + Vector3.UP * 1.8
	return _blade_arm.global_position + global_transform.basis.z * 1.4 + Vector3.UP * 0.25


func _process(delta: float) -> void:
	_time += delta
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		_apply_flash(_flash_timer / 0.12)
	if _visual == null:
		return

	var bob := sin(_time * 2.4) * 0.055
	var lean := 0.0
	var torso_pitch := 0.04
	var head_pitch := 0.0
	var blade_rot := Vector3(-0.35, 0.0, -0.55)
	var off_arm_rot := Vector3(0.25, 0.0, 0.75)
	var skirt_scale := Vector3.ONE

	match _pose:
		"observe":
			bob = sin(_time * 1.7) * 0.12
			torso_pitch = -0.03
			blade_rot = Vector3(0.55, 0.0, -0.25)
			off_arm_rot = Vector3(-0.15, 0.0, 0.45)
		"windup":
			lean = -0.12
			torso_pitch = -0.18
			blade_rot = Vector3(-1.85, 0.0, -1.15)
			off_arm_rot = Vector3(0.7, 0.0, 1.05)
		"lunge", "spin":
			lean = 0.22
			torso_pitch = 0.34
			blade_rot = Vector3(-1.45, 0.0, 0.05)
			off_arm_rot = Vector3(-0.8, 0.0, 0.9)
			skirt_scale = Vector3(1.12, 0.92, 1.12)
		"throw", "cast":
			bob = sin(_time * 3.4) * 0.09 + 0.10
			lean = -0.06
			torso_pitch = -0.14
			blade_rot = Vector3(-2.35, 0.0, -0.7)
			off_arm_rot = Vector3(-1.65, 0.0, 1.35)
			skirt_scale = Vector3(1.10, 0.94, 1.10)
		"leap":
			bob += 0.08
			torso_pitch = -0.22
			blade_rot = Vector3(-2.7, 0.0, -0.35)
			off_arm_rot = Vector3(-1.2, 0.0, 1.15)
			skirt_scale = Vector3(1.18, 0.88, 1.18)
		"slam":
			lean = 0.16
			torso_pitch = 0.48
			head_pitch = 0.25
			blade_rot = Vector3(0.65, 0.0, -0.15)
			off_arm_rot = Vector3(0.9, 0.0, 0.65)
			skirt_scale = Vector3(1.22, 0.82, 1.22)
		"recover":
			bob = sin(_time * 3.2) * 0.035
			torso_pitch = 0.18
			head_pitch = 0.18
			blade_rot = Vector3(0.35, 0.0, -0.35)
			off_arm_rot = Vector3(0.55, 0.0, 0.55)
		"bow":
			torso_pitch = 0.58
			head_pitch = 0.34
			blade_rot = Vector3(0.85, 0.0, -1.05)
			off_arm_rot = Vector3(-0.35, 0.0, 1.25)
			skirt_scale = Vector3(1.08, 0.94, 1.08)
		"defeated":
			bob = -0.58
			torso_pitch = 0.72
			head_pitch = 0.45
			blade_rot = Vector3(1.05, 0.0, -0.2)
			off_arm_rot = Vector3(0.8, 0.0, 0.35)

	_visual.position.y = bob
	_visual.rotation.x = lerpf(_visual.rotation.x, lean, minf(1.0, delta * 10.0))
	_torso.rotation.x = lerpf(_torso.rotation.x, torso_pitch, minf(1.0, delta * 9.0))
	_head.rotation.x = lerpf(_head.rotation.x, head_pitch, minf(1.0, delta * 9.0))
	_blade_arm.rotation = _blade_arm.rotation.lerp(blade_rot, minf(1.0, delta * 11.0))
	_off_arm.rotation = _off_arm.rotation.lerp(off_arm_rot, minf(1.0, delta * 9.0))
	_skirt.scale = _skirt.scale.lerp(skirt_scale, minf(1.0, delta * 8.0))
	_cloak.rotation.x = lerpf(_cloak.rotation.x, 0.22 + lean * 0.7 + sin(_time * 2.1) * 0.05, minf(1.0, delta * 6.0))

	if _spin_velocity > 0.01:
		_visual.rotation.y += _spin_velocity * delta
		_spin_velocity = move_toward(_spin_velocity, 0.0, delta * 18.0)
	else:
		_visual.rotation.y = rotate_toward(_visual.rotation.y, 0.0, delta * 7.0)


func _build_hurtbox() -> void:
	_hurtbox = Area3D.new()
	_hurtbox.name = "Hurtbox"
	_hurtbox.add_to_group("boss_hurtbox")
	_hurtbox.set_meta("boss_ref", _boss)
	_hurtbox.set_meta("segment_node", self)
	_hurt_shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.82
	capsule.height = 3.85
	_hurt_shape.shape = capsule
	_hurt_shape.position = Vector3(0.0, 2.02, 0.0)
	_hurtbox.add_child(_hurt_shape)
	_hurtbox.body_entered.connect(_on_hurtbox_body_entered)
	add_child(_hurtbox)


func _on_hurtbox_body_entered(body: Node3D) -> void:
	if not is_active or not contact_enabled:
		return
	if body.is_in_group("player") and _boss != null and _boss.has_method("on_sister_contact"):
		_boss.on_sister_contact(self, body)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	var ivory := _mat(Color(0.94, 0.91, 0.82), 0.08, 0.42)
	var dark := _mat(Color(0.055, 0.065, 0.09), 0.25, 0.5)
	var accent_mat := _mat(_accent, 0.35, 0.32, _accent, 1.15)
	var secondary_mat := _mat(_secondary, 0.55, 0.28, _secondary, 0.55)
	var blade_mat := _mat(Color(0.86, 0.94, 1.0), 0.85, 0.18, _accent, 0.8)
	var eye_mat := _mat(Color(0.02, 0.02, 0.03), 0.0, 0.25, _accent, 2.2)

	# Pernas longas e pés pontudos.
	for side in [-1.0, 1.0]:
		var leg := _capsule(0.13, 1.55, dark)
		leg.position = Vector3(0.24 * side, 0.82, 0.02 * side)
		leg.rotation.z = 0.10 * side
		leg.rotation.x = 0.08 * side
		_visual.add_child(leg)
		var foot := _box(Vector3(0.18, 0.10, 0.52), accent_mat)
		foot.position = Vector3(0.31 * side, 0.08, 0.16)
		foot.rotation.y = 0.18 * side
		_visual.add_child(foot)

	# Saia/manto em cone e torso esguio.
	_skirt = _cylinder(0.34, 0.92, 1.25, dark)
	_skirt.position = Vector3(0.0, 1.48, 0.0)
	_visual.add_child(_skirt)
	var skirt_trim := _torus(0.78, 0.88, accent_mat)
	skirt_trim.position = Vector3(0.0, 0.92, 0.0)
	_visual.add_child(skirt_trim)

	_torso = Node3D.new()
	_torso.name = "Torso"
	_torso.position = Vector3(0.0, 1.95, 0.0)
	_visual.add_child(_torso)
	var chest := _capsule(0.34, 1.15, dark)
	chest.position = Vector3(0.0, 0.38, 0.0)
	chest.scale = Vector3(0.82, 1.0, 0.68)
	_torso.add_child(chest)
	var sash := _box(Vector3(0.62, 0.16, 0.50), accent_mat)
	sash.position = Vector3(0.0, 0.12, 0.02)
	sash.rotation.z = -0.28
	_torso.add_child(sash)
	var brooch := _sphere(0.13, secondary_mat)
	brooch.position = Vector3(0.0, 0.62, 0.30)
	brooch.scale = Vector3(1.0, 1.25, 0.45)
	_torso.add_child(brooch)

	_cloak = _box(Vector3(0.92, 1.75, 0.08), accent_mat)
	_cloak.position = Vector3(0.0, 0.18, -0.38)
	_cloak.rotation.x = 0.22
	_torso.add_child(_cloak)
	for side in [-1.0, 1.0]:
		var ribbon := _box(Vector3(0.13, 1.15, 0.035), secondary_mat)
		ribbon.position = Vector3(0.42 * side, -0.12, -0.34)
		ribbon.rotation.z = 0.22 * side
		ribbon.rotation.x = 0.18
		_torso.add_child(ribbon)

	# Cabeça/máscara clara, olhos brilhantes e chifres curvos por cones.
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0.0, 1.13, 0.0)
	_torso.add_child(_head)
	var mask := _sphere(0.42, ivory)
	mask.scale = Vector3(0.78, 1.08, 0.72)
	_head.add_child(mask)
	var crest := _box(Vector3(0.10, 0.46, 0.34), secondary_mat)
	crest.position = Vector3(0.0, 0.48, -0.02)
	crest.rotation.x = -0.18
	_head.add_child(crest)
	for side in [-1.0, 1.0]:
		var eye := _sphere(0.065, eye_mat)
		eye.position = Vector3(0.16 * side, 0.08, 0.30)
		eye.scale = Vector3(1.35, 0.72, 0.45)
		_head.add_child(eye)
		var horn := _cone(0.11, 0.92, ivory)
		horn.position = Vector3(0.34 * side, 0.48, -0.04)
		horn.rotation.z = -0.72 * side
		horn.rotation.x = -0.18
		_head.add_child(horn)
		var horn_tip := _cone(0.065, 0.52, secondary_mat)
		horn_tip.position = Vector3(0.62 * side, 0.78, -0.10)
		horn_tip.rotation.z = -1.18 * side
		_head.add_child(horn_tip)

	# Braço da lâmina-agulha.
	_blade_arm = Node3D.new()
	_blade_arm.name = "BladeArm"
	_blade_arm.position = Vector3(0.42, 0.72, 0.05)
	_torso.add_child(_blade_arm)
	var blade_upper := _capsule(0.105, 0.82, dark)
	blade_upper.position = Vector3(0.10, -0.34, 0.0)
	blade_upper.rotation.z = -0.22
	_blade_arm.add_child(blade_upper)
	var blade_hand := _sphere(0.13, ivory)
	blade_hand.position = Vector3(0.20, -0.76, 0.03)
	_blade_arm.add_child(blade_hand)
	var guard := _torus(0.15, 0.22, secondary_mat)
	guard.position = Vector3(0.22, -0.82, 0.08)
	guard.rotation.x = PI * 0.5
	_blade_arm.add_child(guard)
	var blade_width := 0.10 if sister_name == "Aurelia" else 0.055
	var blade := _box(Vector3(blade_width, 2.35, 0.11), blade_mat)
	blade.position = Vector3(0.22, -2.02, 0.08)
	_blade_arm.add_child(blade)
	var blade_tip := _cone(0.075, 0.42, blade_mat)
	blade_tip.position = Vector3(0.22, -3.38, 0.08)
	blade_tip.rotation.x = PI
	_blade_arm.add_child(blade_tip)

	# Braço livre, usado para equilibrar as poses de dança.
	_off_arm = Node3D.new()
	_off_arm.name = "OffArm"
	_off_arm.position = Vector3(-0.42, 0.72, 0.05)
	_torso.add_child(_off_arm)
	var off_upper := _capsule(0.10, 0.82, dark)
	off_upper.position = Vector3(-0.10, -0.34, 0.0)
	off_upper.rotation.z = 0.22
	_off_arm.add_child(off_upper)
	var off_hand := _sphere(0.12, ivory)
	off_hand.position = Vector3(-0.20, -0.76, 0.03)
	_off_arm.add_child(off_hand)
	var off_ribbon := _box(Vector3(0.09, 0.72, 0.03), accent_mat)
	off_ribbon.position = Vector3(-0.24, -1.08, -0.05)
	off_ribbon.rotation.z = 0.18
	_off_arm.add_child(off_ribbon)

	if sister_name == "Serena":
		# Halo de runas flutuante: maga à distância, leitura imediata.
		var halo := _torus(0.52, 0.60, accent_mat)
		halo.position = Vector3(0.0, 0.95, -0.10)
		halo.rotation.x = PI * 0.42
		_head.add_child(halo)
		for i in range(5):
			var angle := TAU * float(i) / 5.0
			var rune := _sphere(0.075, secondary_mat)
			rune.position = Vector3(sin(angle) * 0.56, 0.95 + cos(angle) * 0.18, -0.10 + cos(angle) * 0.30)
			_head.add_child(rune)


func _apply_flash(amount: float) -> void:
	for i in range(_materials.size()):
		var mat := _materials[i]
		var base := _base_albedos[i]
		mat.albedo_color = base.lerp(Color(1.0, 0.92, 0.95), clampf(amount, 0.0, 1.0) * 0.82)
		if amount > 0.01:
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.35, 0.55)
			mat.emission_energy_multiplier = 2.4 * amount
		else:
			mat.emission_enabled = _base_emission_energies[i] > 0.0
			mat.emission = _base_emissions[i]
			mat.emission_energy_multiplier = _base_emission_energies[i]


func _mat(color: Color, metallic: float, roughness: float, emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	_materials.append(mat)
	_base_albedos.append(color)
	_base_emissions.append(emission)
	_base_emission_energies.append(emission_energy)
	return mat


func _box(size: Vector3, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	inst.mesh = mesh
	inst.material_override = mat
	return inst


func _sphere(radius: float, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 18
	mesh.rings = 10
	inst.mesh = mesh
	inst.material_override = mat
	return inst


func _capsule(radius: float, height: float, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 14
	mesh.rings = 6
	inst.mesh = mesh
	inst.material_override = mat
	return inst


func _cylinder(top_radius: float, bottom_radius: float, height: float, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = 22
	inst.mesh = mesh
	inst.material_override = mat
	return inst


func _cone(radius: float, height: float, mat: Material) -> MeshInstance3D:
	return _cylinder(0.001, radius, height, mat)


func _torus(inner_radius: float, outer_radius: float, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner_radius
	mesh.outer_radius = outer_radius
	mesh.rings = 28
	mesh.ring_segments = 8
	inst.mesh = mesh
	inst.material_override = mat
	return inst

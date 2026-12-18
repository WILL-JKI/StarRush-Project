extends Node3D
class_name VesperMinion
## Casulo/mariposa menor da Vesper.
##
## Nasce como casulo damageable pendurado por fio; se não for destruído,
## eclode numa mariposa perseguidora simples. Usa o contrato damageable,
## sem acoplar no pool de monstros da preparação.

signal died(minion: VesperMinion)
signal hatched(minion: VesperMinion)

var max_hp: float = 320.0
var current_hp: float = 320.0
var speed: float = 4.4
var contact_damage: float = 9.0
var active: bool = false
var cocoon_state: bool = true

var _player: Node3D
var _hatch_timer: float = 2.2
var _contact_cooldown: float = 0.4
var _flash_timer: float = 0.0
var _death_timer: float = 0.0
var _dying: bool = false
var _time: float = 0.0
var _visual: Node3D
var _cocoon_root: Node3D
var _moth_root: Node3D
var _wing_left: Node3D
var _wing_right: Node3D
var _flash_shell: MeshInstance3D
var _hurtbox: Area3D
var _hurt_shape: CollisionShape3D


func _ready() -> void:
	top_level = true
	add_to_group("vesper_minion")
	_build_visual()
	_build_hurtbox()


func configure_cocoon(spawn_position: Vector3, player: Node3D, hp: float = 320.0, move_speed: float = 4.4, hatch_time: float = 2.2) -> void:
	max_hp = hp
	current_hp = hp
	speed = move_speed
	_player = player
	_hatch_timer = hatch_time
	global_position = Vector3(spawn_position.x, 1.65, spawn_position.z)
	rotation = Vector3.ZERO
	scale = Vector3.ONE
	_contact_cooldown = 0.4
	_dying = false
	active = true
	cocoon_state = true
	visible = true
	set_physics_process(true)
	_set_hurtbox_enabled(true)
	_refresh_state_visual()


func deactivate() -> void:
	active = false
	_dying = false
	visible = false
	set_physics_process(false)
	_set_hurtbox_enabled(false)
	if is_inside_tree():
		global_position = Vector3(0.0, -50.0, 0.0)


func take_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO, _hit_segment: Node3D = null) -> void:
	if not active or _dying or amount <= 0.0:
		return
	current_hp -= amount
	_flash_timer = 0.11
	if _flash_shell != null:
		_flash_shell.visible = true
	if hit_pos != Vector3.ZERO and not cocoon_state:
		var push := global_position - hit_pos
		push.y = 0.0
		if push.length_squared() > 0.001:
			global_position += push.normalized() * 0.32
	if current_hp <= 0.0:
		_dying = true
		_death_timer = 0.24
		_set_hurtbox_enabled(false)
		died.emit(self)


func _physics_process(delta: float) -> void:
	if not active:
		return
	_time += delta
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _flash_shell != null:
			_flash_shell.visible = false
	if _dying:
		_death_timer -= delta
		var t := clampf(_death_timer / 0.24, 0.0, 1.0)
		scale = Vector3.ONE * maxf(0.05, t)
		rotation.z += delta * 7.0
		if _death_timer <= 0.0:
			deactivate()
		return
	if cocoon_state:
		_hatch_timer -= delta
		var shake := clampf(1.0 - _hatch_timer / 2.2, 0.0, 1.0)
		if _cocoon_root != null:
			_cocoon_root.rotation.z = sin(_time * (8.0 + shake * 14.0)) * (0.03 + shake * 0.10)
			var s := 1.0 + sin(_time * 9.0) * 0.025 * shake
			_cocoon_root.scale = Vector3(s, 2.0 - s, s)
		if _hatch_timer <= 0.0:
			cocoon_state = false
			_refresh_state_visual()
			hatched.emit(self)
		return
	if _player == null or not is_instance_valid(_player):
		return
	_contact_cooldown = maxf(0.0, _contact_cooldown - delta)
	var target := _player.global_position + Vector3(0.0, 1.35, 0.0)
	var to_target := target - global_position
	var dist := to_target.length()
	if dist > 1.15:
		global_position += to_target.normalized() * speed * delta
	global_position.x = clampf(global_position.x, -64.0, 64.0)
	global_position.z = clampf(global_position.z, -64.0, 64.0)
	global_position.y = clampf(global_position.y + sin(_time * 7.0) * delta * 0.55, 0.75, 4.2)
	var flat := _player.global_position - global_position
	flat.y = 0.0
	if flat.length_squared() > 0.001:
		rotation.y = lerp_angle(rotation.y, atan2(flat.x, flat.z), minf(1.0, delta * 7.0))
	var flap := sin(_time * 16.0) * 0.48
	if _wing_left != null:
		_wing_left.rotation.z = 0.22 + flap
	if _wing_right != null:
		_wing_right.rotation.z = -0.22 - flap
	if _contact_cooldown <= 0.0 and dist <= 1.55:
		_contact_cooldown = 1.0
		if _player.has_method("take_damage"):
			_player.call("take_damage", contact_damage, global_position)


func _refresh_state_visual() -> void:
	if _cocoon_root != null:
		_cocoon_root.visible = cocoon_state
	if _moth_root != null:
		_moth_root.visible = not cocoon_state
	if _hurt_shape != null:
		_hurt_shape.position.y = 0.0 if cocoon_state else 0.15


func _set_hurtbox_enabled(enabled: bool) -> void:
	if _hurtbox != null:
		_hurtbox.set_deferred("monitoring", enabled)
		_hurtbox.set_deferred("monitorable", enabled)
	if _hurt_shape != null:
		_hurt_shape.set_deferred("disabled", not enabled)


func _build_hurtbox() -> void:
	_hurtbox = Area3D.new()
	_hurtbox.name = "Hurtbox"
	_hurtbox.add_to_group("enemy_hurtbox")
	_hurtbox.add_to_group("damageable")
	_hurtbox.set_meta("damageable_ref", self)
	_hurtbox.set_meta("segment_node", self)
	_hurt_shape = CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.92
	_hurt_shape.shape = sphere
	_hurtbox.add_child(_hurt_shape)
	add_child(_hurtbox)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	var silk := _mat(Color(0.92, 0.82, 0.62), 0.48, Color(0.65, 0.42, 0.16), 0.35)
	var violet := _mat(Color(0.34, 0.16, 0.58), 0.34, Color(0.34, 0.10, 0.72), 0.8)
	var amber := _mat(Color(0.98, 0.58, 0.16), 0.28, Color(0.95, 0.42, 0.05), 1.1)
	var wing := _mat(Color(0.58, 0.30, 0.82, 0.74), 0.22, Color(0.48, 0.16, 0.90), 0.75)
	var dark := _mat(Color(0.05, 0.03, 0.10), 0.3)

	_cocoon_root = Node3D.new()
	_cocoon_root.name = "Cocoon"
	_visual.add_child(_cocoon_root)
	_add_sphere(_cocoon_root, silk, Vector3.ZERO, Vector3(0.72, 1.08, 0.72))
	for i in range(4):
		var band := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.58 - absf(float(i) - 1.5) * 0.08
		torus.outer_radius = torus.inner_radius + 0.10
		torus.rings = 22
		torus.ring_segments = 5
		band.mesh = torus
		band.material_override = violet if i % 2 == 0 else amber
		band.position.y = -0.62 + float(i) * 0.42
		band.rotation.x = PI * 0.5
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cocoon_root.add_child(band)
	# Fio até acima da arena.
	var thread := MeshInstance3D.new()
	var thread_mesh := CylinderMesh.new()
	thread_mesh.top_radius = 0.025
	thread_mesh.bottom_radius = 0.025
	thread_mesh.height = 7.0
	thread_mesh.radial_segments = 5
	thread.mesh = thread_mesh
	thread.material_override = silk
	thread.position.y = 4.4
	thread.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cocoon_root.add_child(thread)

	_moth_root = Node3D.new()
	_moth_root.name = "Moth"
	_visual.add_child(_moth_root)
	_add_sphere(_moth_root, violet, Vector3(0.0, 0.0, -0.18), Vector3(0.48, 0.42, 0.78))
	_add_sphere(_moth_root, amber, Vector3(0.0, 0.08, 0.58), Vector3(0.34, 0.30, 0.30))
	_add_sphere(_moth_root, dark, Vector3(-0.16, 0.18, 0.84), Vector3(0.09, 0.12, 0.05))
	_add_sphere(_moth_root, dark, Vector3(0.16, 0.18, 0.84), Vector3(0.09, 0.12, 0.05))
	_wing_left = _build_wing(-1.0, wing, amber, dark)
	_wing_right = _build_wing(1.0, wing, amber, dark)
	for side in [-1.0, 1.0]:
		var antenna := MeshInstance3D.new()
		var antenna_mesh := CylinderMesh.new()
		antenna_mesh.top_radius = 0.018
		antenna_mesh.bottom_radius = 0.035
		antenna_mesh.height = 0.78
		antenna_mesh.radial_segments = 5
		antenna.mesh = antenna_mesh
		antenna.material_override = amber
		antenna.position = Vector3(side * 0.28, 0.48, 0.62)
		antenna.rotation.z = side * -0.55
		antenna.rotation.x = -0.35
		antenna.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_moth_root.add_child(antenna)

	_flash_shell = _add_sphere(_visual, _mat(Color(1, 1, 1, 0.42), 0.2, Color.WHITE, 1.0), Vector3.ZERO, Vector3(0.98, 1.05, 0.98))
	_flash_shell.visible = false
	_refresh_state_visual()


func _build_wing(side: float, wing_mat: Material, eye_mat: Material, dark_mat: Material) -> Node3D:
	var wing_root := Node3D.new()
	wing_root.position = Vector3(side * 0.28, 0.22, -0.05)
	_moth_root.add_child(wing_root)
	var blade := _add_sphere(wing_root, wing_mat, Vector3(side * 0.92, 0.18, -0.18), Vector3(1.02, 0.48, 0.08))
	blade.rotation.z = side * 0.24
	_add_sphere(wing_root, eye_mat, Vector3(side * 1.05, 0.28, -0.05), Vector3(0.28, 0.28, 0.05))
	_add_sphere(wing_root, dark_mat, Vector3(side * 1.05, 0.28, 0.01), Vector3(0.16, 0.16, 0.03))
	return wing_root


func _add_sphere(parent: Node3D, mat: Material, pos: Vector3, radii: Vector3) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 18
	mesh.rings = 9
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
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = energy
	return mat

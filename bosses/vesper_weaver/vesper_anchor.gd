extends Node3D
class_name VesperAnchor
## Âncora de fio da Vesper: totem destrutível que sustenta a teia.
##
## Quebrar âncoras corta fios e expõe o núcleo do boss. A âncora usa o
## contrato damageable dos monstros/minions, então PlayerBolt e habilidades
## automáticas acertam sem código específico. Ela se refaz depois de um tempo.

signal broken(anchor: VesperAnchor)
signal restored(anchor: VesperAnchor)

var max_hp: float = 1800.0
var current_hp: float = 1800.0
var active: bool = true
var broken_state: bool = false
var respawn_seconds: float = 14.0

var _respawn_timer: float = 0.0
var _time: float = 0.0
var _flash_timer: float = 0.0
var _visual: Node3D
var _crystal: MeshInstance3D
var _crystal_mat: StandardMaterial3D
var _ring: MeshInstance3D
var _flash_shell: MeshInstance3D
var _label: Label3D
var _hurtbox: Area3D
var _hurt_shape: CollisionShape3D


func _ready() -> void:
	top_level = true
	add_to_group("vesper_anchor")
	_build_visual()
	_build_hurtbox()
	_refresh_visual()


func configure(spawn_position: Vector3, hp: float, respawn_time: float) -> void:
	global_position = Vector3(spawn_position.x, 0.0, spawn_position.z)
	max_hp = hp
	current_hp = hp
	respawn_seconds = respawn_time
	active = true
	broken_state = false
	_respawn_timer = 0.0
	visible = true
	set_physics_process(true)
	_set_hurtbox_enabled(true)
	_refresh_visual()


func set_max_hp(hp: float) -> void:
	var ratio := current_hp / maxf(1.0, max_hp)
	max_hp = maxf(1.0, hp)
	current_hp = max_hp * ratio
	_refresh_visual()


func reset_anchor() -> void:
	current_hp = max_hp
	active = true
	broken_state = false
	_respawn_timer = 0.0
	visible = true
	set_physics_process(true)
	_set_hurtbox_enabled(true)
	_refresh_visual()


func deactivate() -> void:
	active = false
	broken_state = false
	visible = false
	set_physics_process(false)
	_set_hurtbox_enabled(false)


func is_broken() -> bool:
	return broken_state


func take_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO, _hit_segment: Node3D = null) -> void:
	if not active or broken_state or amount <= 0.0:
		return
	current_hp = maxf(0.0, current_hp - amount)
	_flash_timer = 0.12
	if _flash_shell != null:
		_flash_shell.visible = true
	if hit_pos != Vector3.ZERO and _visual != null:
		var push := global_position - hit_pos
		push.y = 0.0
		if push.length_squared() > 0.001:
			_visual.position = push.normalized() * 0.12
	if current_hp <= 0.0:
		broken_state = true
		_respawn_timer = respawn_seconds
		_set_hurtbox_enabled(false)
		_refresh_visual()
		broken.emit(self)
	else:
		_refresh_visual()


func _physics_process(delta: float) -> void:
	_time += delta
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _flash_shell != null:
			_flash_shell.visible = false
	if _visual != null:
		_visual.position = _visual.position.lerp(Vector3.ZERO, minf(1.0, delta * 8.0))
	if _crystal != null:
		_crystal.rotation.y += delta * (0.25 if broken_state else 1.15)
		_crystal.position.y = (0.72 if broken_state else 2.55 + sin(_time * 2.4) * 0.14)
	if _ring != null:
		_ring.rotation.y -= delta * 0.8
		var pulse := 1.0 + sin(_time * 3.2) * 0.05
		_ring.scale = Vector3(pulse, 1.0, pulse)
	if broken_state and active:
		_respawn_timer -= delta
		_refresh_label()
		if _respawn_timer <= 0.0:
			current_hp = max_hp
			broken_state = false
			_set_hurtbox_enabled(true)
			_refresh_visual()
			restored.emit(self)


func _refresh_visual() -> void:
	if _crystal_mat != null:
		if broken_state:
			_crystal_mat.albedo_color = Color(0.24, 0.16, 0.34, 0.72)
			_crystal_mat.emission = Color(0.20, 0.08, 0.36)
			_crystal_mat.emission_energy_multiplier = 0.45
		else:
			_crystal_mat.albedo_color = Color(1.0, 0.62, 0.18, 0.92)
			_crystal_mat.emission = Color(0.95, 0.42, 0.05)
			_crystal_mat.emission_energy_multiplier = 1.9
	if _crystal != null:
		_crystal.rotation.z = 0.72 if broken_state else 0.0
		_crystal.scale = Vector3(0.82, 0.62, 0.82) if broken_state else Vector3.ONE
	_refresh_label()


func _refresh_label() -> void:
	if _label == null:
		return
	if broken_state:
		_label.text = "ÂNCORA QUEBRADA\n%ds" % int(ceil(maxf(0.0, _respawn_timer)))
		_label.modulate = Color(0.78, 0.68, 1.0)
	else:
		_label.text = "ÂNCORA\n%d / %d" % [int(ceil(current_hp)), int(ceil(max_hp))]
		_label.modulate = Color(1.0, 0.82, 0.46)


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
	var capsule := CapsuleShape3D.new()
	capsule.radius = 1.05
	capsule.height = 3.6
	_hurt_shape.shape = capsule
	_hurt_shape.position = Vector3(0.0, 1.85, 0.0)
	_hurtbox.add_child(_hurt_shape)
	add_child(_hurtbox)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	var stone := _mat(Color(0.16, 0.10, 0.24), 0.55, Color(0.18, 0.06, 0.34), 0.35)
	var violet := _mat(Color(0.34, 0.16, 0.58), 0.34, Color(0.34, 0.10, 0.72), 0.8)
	var amber := _mat(Color(0.98, 0.58, 0.16), 0.28, Color(0.95, 0.42, 0.05), 1.1)
	_crystal_mat = _mat(Color(1.0, 0.62, 0.18, 0.92), 0.18, Color(0.95, 0.42, 0.05), 1.9)

	# Base de pedra e coluna torcida.
	_add_cylinder(_visual, stone, Vector3(0.0, 0.28, 0.0), 1.45, 1.75, 0.56, 10)
	_add_cylinder(_visual, violet, Vector3(0.0, 1.25, 0.0), 0.42, 0.72, 1.65, 8)
	_add_cylinder(_visual, stone, Vector3(0.0, 2.05, 0.0), 0.78, 0.48, 0.42, 10)
	# Garras segurando o cristal.
	for i in range(4):
		var angle := TAU * float(i) / 4.0 + PI * 0.25
		var claw := _add_cone(_visual, amber, Vector3(sin(angle) * 0.62, 2.38, cos(angle) * 0.62), 0.16, 0.95)
		claw.rotation.x = cos(angle) * 0.38
		claw.rotation.z = -sin(angle) * 0.38
	# Cristal âmbar flutuante.
	_crystal = MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.92, 1.85, 0.92)
	_crystal.mesh = prism
	_crystal.material_override = _crystal_mat
	_crystal.position = Vector3(0.0, 2.85, 0.0)
	_crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(_crystal)
	# Anel no chão para leitura à distância.
	_ring = MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 1.72
	ring_mesh.outer_radius = 1.92
	ring_mesh.rings = 36
	ring_mesh.ring_segments = 6
	_ring.mesh = ring_mesh
	_ring.material_override = amber
	_ring.position.y = 0.09
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(_ring)

	_label = Label3D.new()
	_label.name = "AnchorLabel"
	_label.position = Vector3(0.0, 4.35, 0.0)
	_label.font_size = 42
	_label.pixel_size = 0.012
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.outline_size = 8
	_label.outline_modulate = Color(0.05, 0.02, 0.10, 0.9)
	_visual.add_child(_label)

	_flash_shell = _add_sphere(_visual, _mat(Color(1, 1, 1, 0.40), 0.2, Color.WHITE, 1.0), Vector3(0.0, 2.15, 0.0), Vector3(1.18, 1.65, 1.18))
	_flash_shell.visible = false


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


func _add_cylinder(parent: Node3D, mat: Material, pos: Vector3, top_radius: float, bottom_radius: float, height: float, segments: int) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = segments
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst


func _add_cone(parent: Node3D, mat: Material, pos: Vector3, radius: float, height: float) -> MeshInstance3D:
	return _add_cylinder(parent, mat, pos, 0.001, radius, height, 9)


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

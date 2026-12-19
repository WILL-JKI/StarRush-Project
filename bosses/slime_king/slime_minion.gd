extends Node3D
class_name SlimeMinion
## Geleinha invocada pelo Rei Geleia.
##
## Minion próprio e simples (não acopla no pool da run): persegue devagar,
## causa dano de contato baixo e pode ser derrotada com o disparo do jogador.
## Hurtbox damageable no mesmo contrato dos monstros da preparação.

signal died(minion: SlimeMinion)

var max_hp: float = 240.0
var current_hp: float = 240.0
var speed: float = 2.6
var contact_damage: float = 6.0
var active: bool = false

var _player: Node3D
var _contact_cooldown: float = 0.35
var _flash_timer: float = 0.0
var _death_timer: float = 0.0
var _dying: bool = false
var _time: float = 0.0
var _visual: Node3D
var _flash_shell: MeshInstance3D
var _hurtbox: Area3D
var _hurt_shape: CollisionShape3D


func _ready() -> void:
	top_level = true
	add_to_group("slime_minion")
	_build_visual()
	_build_hurtbox()


func configure(spawn_pos: Vector3, player: Node3D, hp: float = 240.0, move_speed: float = 2.6) -> void:
	max_hp = hp
	current_hp = hp
	speed = move_speed
	_player = player
	global_position = Vector3(spawn_pos.x, 0.0, spawn_pos.z)
	_contact_cooldown = 0.35
	_dying = false
	active = true
	visible = true
	scale = Vector3.ONE
	if _visual != null:
		_visual.scale = Vector3.ONE
	set_physics_process(true)
	_set_hurtbox_enabled(true)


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
	_flash_timer = 0.12
	if _flash_shell != null:
		_flash_shell.visible = true
	if hit_pos != Vector3.ZERO:
		var push := global_position - hit_pos
		push.y = 0.0
		if push.length_squared() > 0.001:
			global_position += push.normalized() * 0.35
	if current_hp <= 0.0:
		_dying = true
		_death_timer = 0.22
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
		var t := clampf(_death_timer / 0.22, 0.0, 1.0)
		# Squash só no visual: escalar a raiz (pai da Hurtbox Area3D) com
		# escala não uniforme faz o Jolt recusar a forma e achatar a hitbox.
		if _visual != null:
			_visual.scale = Vector3(2.0 - t, maxf(0.08, t), 2.0 - t)
		if _death_timer <= 0.0:
			deactivate()
		return
	if _player == null or not is_instance_valid(_player):
		return
	_contact_cooldown = maxf(0.0, _contact_cooldown - delta)
	var to_player := _player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	# Saltinhos lentos: anda em pulsos, fácil de desviar.
	var pulse := 0.55 + 0.45 * maxf(0.0, sin(_time * 5.2))
	if dist > 1.25:
		global_position += to_player.normalized() * speed * pulse * delta
	global_position.x = clampf(global_position.x, -64.0, 64.0)
	global_position.z = clampf(global_position.z, -64.0, 64.0)
	global_position.y = absf(sin(_time * 5.2)) * 0.22
	if dist > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(to_player.x, to_player.z), minf(1.0, delta * 7.0))
	var squash := 1.0 + sin(_time * 10.4) * 0.10
	if _visual != null:
		_visual.scale = Vector3(2.0 - squash, squash, 2.0 - squash)
	if _contact_cooldown <= 0.0 and dist <= 1.65:
		_contact_cooldown = 1.0
		if _player.has_method("take_damage"):
			_player.call("take_damage", contact_damage, global_position)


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
	sphere.radius = 0.95
	_hurt_shape.shape = sphere
	_hurt_shape.position = Vector3(0, 0.78, 0)
	_hurtbox.add_child(_hurt_shape)
	add_child(_hurtbox)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	var gel := StandardMaterial3D.new()
	gel.albedo_color = Color(0.05, 0.72, 0.28, 0.92)
	gel.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gel.roughness = 0.18
	gel.emission_enabled = true
	gel.emission = Color(0.12, 0.72, 0.28)
	gel.emission_energy_multiplier = 0.35
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.07, 0.05)
	dark.roughness = 0.3
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.76, 0.20)
	gold.metallic = 0.7
	gold.roughness = 0.3
	_add_sphere(gel, Vector3(0, 0.78, 0), Vector3(0.95, 0.78, 0.95))
	_add_sphere(dark, Vector3(-0.32, 0.95, 0.82), Vector3(0.11, 0.15, 0.07))
	_add_sphere(dark, Vector3(0.32, 0.95, 0.82), Vector3(0.11, 0.15, 0.07))
	# Mini coroa para ler como "filhote do rei".
	var crown := MeshInstance3D.new()
	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.34
	crown_mesh.bottom_radius = 0.42
	crown_mesh.height = 0.34
	crown_mesh.radial_segments = 12
	crown.mesh = crown_mesh
	crown.material_override = gold
	crown.position = Vector3(0, 1.62, 0)
	crown.rotation.z = 0.12
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(crown)
	var flash_mat := StandardMaterial3D.new()
	flash_mat.albedo_color = Color(1, 1, 1, 0.45)
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_shell = _add_sphere(flash_mat, Vector3(0, 0.78, 0), Vector3(1.02, 0.86, 1.02))
	_flash_shell.visible = false


func _add_sphere(mat: Material, pos: Vector3, radii: Vector3) -> MeshInstance3D:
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
	_visual.add_child(inst)
	return inst

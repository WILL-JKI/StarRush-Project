extends Node3D
class_name EnemyProjectile

## Projétil manual do atirador da preparação. Movimento e colisão são
## resolvidos por distância/raycast para não exigir um corpo físico por tiro
## na horda; cobertura StaticBody3D bloqueia e o dash/invulnerabilidade do
## jogador continuam valendo porque o dano passa por player.take_damage().

signal finished(projectile: EnemyProjectile)

var active: bool = false
var damage: float = 10.0
var speed: float = 16.0
var direction: Vector3 = Vector3.FORWARD

var _player: Node3D
var _age: float = 0.0
var _lifetime: float = 3.2
var _frozen_timer: float = 0.0
var _mesh_inst: MeshInstance3D

static var _shared_mesh: Mesh
static var _shared_material: Material


func _ready() -> void:
	add_to_group("enemy_projectile")
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = _get_shared_mesh()
	_mesh_inst.material_override = _get_shared_material()
	_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh_inst)
	visible = false
	set_physics_process(false)


func configure(spawn_pos: Vector3, target_pos: Vector3, player: Node3D, projectile_damage: float, projectile_speed: float = 16.0) -> void:
	global_position = spawn_pos
	_player = player
	damage = projectile_damage
	speed = projectile_speed
	var delta := target_pos - spawn_pos
	direction = delta.normalized() if delta.length_squared() > 0.001 else Vector3.FORWARD
	_age = 0.0
	_frozen_timer = 0.0
	active = true
	visible = true
	set_physics_process(true)
	look_at(global_position + direction, Vector3.UP)


func deactivate() -> void:
	if not active:
		return
	active = false
	visible = false
	set_physics_process(false)
	if is_inside_tree():
		global_position = Vector3(0.0, -50.0, 0.0)
	finished.emit(self)


func freeze(duration: float) -> void:
	_frozen_timer = maxf(_frozen_timer, duration)


func _physics_process(delta: float) -> void:
	if not active:
		return
	if _frozen_timer > 0.0:
		_frozen_timer -= delta
		return
	_age += delta
	var from := global_position
	var to := from + direction * speed * delta
	# Cobertura sólida bloqueia o tiro antes de ele alcançar o jogador.
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	if _player != null and is_instance_valid(_player) and _player is CollisionObject3D:
		query.exclude = [(_player as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit.get("collider") is StaticBody3D:
		deactivate()
		return
	global_position = to
	if _player != null and is_instance_valid(_player):
		var center := _player.global_position + Vector3(0.0, 0.95, 0.0)
		if global_position.distance_squared_to(center) <= 0.72 * 0.72:
			if _player.has_method("take_damage"):
				_player.call("take_damage", damage, global_position - direction)
			deactivate()
			return
	if _age >= _lifetime or absf(global_position.x) > 70.0 or absf(global_position.z) > 70.0:
		deactivate()


static func _get_shared_mesh() -> Mesh:
	if _shared_mesh != null:
		return _shared_mesh
	var sphere := SphereMesh.new()
	sphere.radius = 0.40
	sphere.height = 0.80
	sphere.radial_segments = 10
	sphere.rings = 5
	_shared_mesh = sphere
	return _shared_mesh


static func _get_shared_material() -> Material:
	if _shared_material != null:
		return _shared_material
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 1.0, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.95, 0.15)
	mat.emission_energy_multiplier = 3.2
	mat.roughness = 0.2
	_shared_material = mat
	return _shared_material

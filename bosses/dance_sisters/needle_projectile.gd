extends Area3D
class_name DanceNeedleProjectile
## Agulha arremessada pelas Irmãs da Dança.
## Entra no grupo comum "boss_projectile" para a arena limpar no restart.

@export var speed: float = 30.0
@export var damage: float = 10.0
@export var lifetime: float = 3.2

var direction: Vector3 = Vector3.FORWARD
var _age: float = 0.0
var _color := Color(0.45, 1.0, 0.88)
var _spawn_position := Vector3.ZERO
var _has_spawn_position: bool = false
var visual_scale: float = 1.0
var spin_speed: float = 0.0


func _ready() -> void:
	add_to_group("boss_projectile")
	body_entered.connect(_on_body_entered)
	if _has_spawn_position:
		global_position = _spawn_position
	_build_visual()


func setup(spawn_position: Vector3, target_position: Vector3, proj_speed: float = 30.0, proj_damage: float = 10.0, color: Color = Color(0.45, 1.0, 0.88), proj_scale: float = 1.0, proj_spin: float = 0.0) -> void:
	_spawn_position = spawn_position
	_has_spawn_position = true
	if is_inside_tree():
		global_position = spawn_position
	else:
		position = spawn_position
	speed = proj_speed
	damage = proj_damage
	_color = color
	visual_scale = maxf(0.25, proj_scale)
	spin_speed = proj_spin
	var delta_pos := target_position - spawn_position
	direction = delta_pos.normalized() if delta_pos.length_squared() > 0.001 else Vector3.FORWARD
	if is_inside_tree():
		_orient_to_direction()


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	if spin_speed != 0.0:
		rotate_object_local(Vector3.FORWARD, spin_speed * delta)
	_age += delta
	if _age >= lifetime or global_position.y < -0.5:
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(damage, global_position)
		queue_free()
	elif body is StaticBody3D:
		queue_free()


func _orient_to_direction() -> void:
	var target := global_position + direction
	if global_position.distance_squared_to(target) > 0.001 and absf(direction.normalized().dot(Vector3.UP)) < 0.98:
		look_at(target, Vector3.UP)


func _build_visual() -> void:
	var shape := CollisionShape3D.new()
	var sphere_shape := SphereShape3D.new()
	sphere_shape.radius = 0.34 * visual_scale
	shape.shape = sphere_shape
	add_child(shape)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.98, 1.0)
	mat.metallic = 0.85
	mat.roughness = 0.16
	mat.emission_enabled = true
	mat.emission = _color
	mat.emission_energy_multiplier = 2.6

	var needle := MeshInstance3D.new()
	var needle_mesh := CylinderMesh.new()
	needle_mesh.top_radius = 0.001
	needle_mesh.bottom_radius = 0.11 * visual_scale
	needle_mesh.height = 1.45 * visual_scale
	needle_mesh.radial_segments = 10
	needle.mesh = needle_mesh
	needle.material_override = mat
	needle.rotation.x = -PI * 0.5 # ponta fina (+Y) para -Z, direção do voo
	add_child(needle)

	var eye := MeshInstance3D.new()
	var eye_mesh := TorusMesh.new()
	eye_mesh.inner_radius = 0.13 * visual_scale
	eye_mesh.outer_radius = 0.21 * visual_scale
	eye_mesh.rings = 18
	eye_mesh.ring_segments = 6
	eye.mesh = eye_mesh
	eye.material_override = mat
	eye.position = Vector3(0.0, 0.0, 0.72 * visual_scale)
	add_child(eye)

	var glow := MeshInstance3D.new()
	var glow_mesh := SphereMesh.new()
	glow_mesh.radius = 0.16 * visual_scale
	glow_mesh.height = 0.32 * visual_scale
	glow_mesh.radial_segments = 10
	glow_mesh.rings = 5
	glow.mesh = glow_mesh
	glow.material_override = mat
	glow.position = Vector3(0.0, 0.0, 0.45 * visual_scale)
	add_child(glow)
	_orient_to_direction()

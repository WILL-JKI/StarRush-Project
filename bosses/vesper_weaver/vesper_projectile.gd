extends Area3D
class_name VesperProjectile
## Agulha de luz da Vesper. Grupo comum boss_projectile para limpeza da arena.

@export var speed: float = 27.0
@export var damage: float = 13.0
@export var lifetime: float = 3.4

var direction: Vector3 = Vector3.FORWARD
var _age: float = 0.0
var _spawn_position := Vector3.ZERO
var _has_spawn_position: bool = false
var _eclipse: bool = false


func _ready() -> void:
	add_to_group("boss_projectile")
	body_entered.connect(_on_body_entered)
	if _has_spawn_position:
		global_position = _spawn_position
	_build_visual()
	_orient_to_direction()


func setup(spawn_position: Vector3, target_position: Vector3, proj_speed: float = 27.0, proj_damage: float = 13.0, eclipse: bool = false) -> void:
	_spawn_position = spawn_position
	_has_spawn_position = true
	speed = proj_speed
	damage = proj_damage
	_eclipse = eclipse
	if is_inside_tree():
		global_position = spawn_position
	else:
		position = spawn_position
	var delta_pos := target_position - spawn_position
	direction = delta_pos.normalized() if delta_pos.length_squared() > 0.001 else Vector3.FORWARD
	if is_inside_tree():
		_orient_to_direction()


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	rotate_object_local(Vector3.FORWARD, delta * 9.0)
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
	var sphere := SphereShape3D.new()
	sphere.radius = 0.38
	shape.shape = sphere
	add_child(shape)

	var glow_color := Color(0.72, 0.38, 1.0) if _eclipse else Color(1.0, 0.62, 0.16)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.92, 0.72)
	mat.metallic = 0.72
	mat.roughness = 0.16
	mat.emission_enabled = true
	mat.emission = glow_color
	mat.emission_energy_multiplier = 3.0

	var needle := MeshInstance3D.new()
	var needle_mesh := CylinderMesh.new()
	needle_mesh.top_radius = 0.001
	needle_mesh.bottom_radius = 0.14
	needle_mesh.height = 1.85
	needle_mesh.radial_segments = 10
	needle.mesh = needle_mesh
	needle.material_override = mat
	needle.rotation.x = -PI * 0.5 # ponta fina (+Y) para -Z, direção do voo
	needle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(needle)

	var eye := MeshInstance3D.new()
	var eye_mesh := TorusMesh.new()
	eye_mesh.inner_radius = 0.18
	eye_mesh.outer_radius = 0.29
	eye_mesh.rings = 20
	eye_mesh.ring_segments = 6
	eye.mesh = eye_mesh
	eye.material_override = mat
	eye.position = Vector3(0.0, 0.0, 0.92)
	eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(eye)

	var core := MeshInstance3D.new()
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.20
	core_mesh.height = 0.40
	core_mesh.radial_segments = 12
	core_mesh.rings = 6
	core.mesh = core_mesh
	core.material_override = mat
	core.position = Vector3(0.0, 0.0, 0.55)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
